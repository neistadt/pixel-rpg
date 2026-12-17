class_name GameWorld
extends RefCounted
## All game state and rules for the dungeon. No rendering or platform code, so it is
## deterministic for a given seed and can be tested or run headless. World y points up.

const PLAYER_RADIUS := 5.0
const REFERENCE_MASS := 3.0
const INVULN_TIME := 1.0
const ATTACK_BUFFER := 0.15
const CHARGE_TRIGGER := 90.0
const WINDUP_TIME := 0.45
const DASH_TIME := 0.45
const REST_TIME := 0.8
const RESPAWN_DELAY := 3.0
const MIN_SPAWN_DIST := 120.0

var map: DungeonMap
var player: Actors.Player
var enemies: Array[Actors.Enemy] = []
var slashes: Array[Actors.Slash] = []
var shake: float = 0.0
var hitstop: float = 0.0
var camera: Vector2 = Vector2.ZERO
var time: float = 0.0

## World position the movement thumb points at; only used while [member has_move_target].
var move_target: Vector2 = Vector2.ZERO
var has_move_target: bool = false

var _tuning: Tuning
var _defs: Array[EnemyDef]
var _rng := RandomNumberGenerator.new()
var _pending_spawns: Array[float] = []
var _attack_buffer: float = 0.0


func _init(dungeon: DungeonMap, tuning: Tuning, defs: Array[EnemyDef], seed_value: int) -> void:
	map = dungeon
	_tuning = tuning
	_defs = defs
	_rng.seed = seed_value
	player = Actors.Player.new(_cell_center(map.start_x), _cell_center(map.start_y))
	camera = Vector2(player.x, player.y)
	for _i: int in _tuning.enemy_count:
		_spawn_enemy()


## Buffered briefly, so a press slightly before the cooldown ends still counts.
func queue_attack() -> void:
	_attack_buffer = ATTACK_BUFFER


func regenerate(dungeon: DungeonMap) -> void:
	map = dungeon
	enemies.clear()
	_pending_spawns.clear()
	slashes.clear()
	_respawn_player()
	for _i: int in _tuning.enemy_count:
		_spawn_enemy()


## True if an attack from direction [param from] (relative to the player) hits the shield.
func shield_blocks(from: Vector2) -> bool:
	return _tuning.shield_enabled and Movement.in_arc(player.aim, from, _tuning.shield_arc_degrees)


func update(dt: float) -> void:
	time += dt
	_attack_buffer -= dt
	var live_slashes: Array[Actors.Slash] = []
	for s: Actors.Slash in slashes:
		s.age += dt
		if s.age < Actors.Slash.DURATION:
			live_slashes.append(s)
	slashes = live_slashes
	shake = maxf(0.0, shake - dt * 25.0)
	player.shield_flash -= dt
	if hitstop > 0.0:
		hitstop -= dt
		return
	_update_player(dt)
	_update_enemies(dt)
	if _tuning.enemy_collisions:
		_handle_enemy_contacts()
	_handle_contacts()
	_handle_spawns(dt)
	var follow := minf(1.0, dt * 10.0)
	camera += (Vector2(player.x, player.y) - camera) * follow


func _update_player(dt: float) -> void:
	var p := player
	p.inv_mass = 1.0 / maxf(_tuning.player_mass, 0.1)
	var desired := Vector2.ZERO
	if has_move_target:
		desired = Movement.desired_velocity(move_target - Vector2(p.x, p.y), _tuning)
	var current := Vector2(p.vx, p.vy)
	var accel := _tuning.acceleration
	var v: Vector2
	# Knockback momentum carries the player for a moment before control comes back.
	if p.stagger > 0.0:
		v = Movement.approach(current, desired, (2000.0 if accel <= 0.0 else accel) * 0.25 * dt)
	elif accel <= 0.0:
		v = desired
	else:
		v = Movement.approach(current, desired, accel * dt)
	p.stagger -= dt
	p.vx = v.x
	p.vy = v.y
	var r := GridPhysics.move(map, p.x, p.y, p.radius, p.radius, p.vx * dt, p.vy * dt)
	p.x = r.x
	p.y = r.y
	if r.hit_x:
		p.vx = 0.0
	if r.hit_y:
		p.vy = 0.0
	p.moving = Vector2(p.vx, p.vy).length() > 5.0
	# Shield and aim follow where you are steering, not where momentum is carrying you.
	var want := desired.length()
	if want > 1.0:
		p.aim = desired / want
		if absf(desired.x) > 1.0:
			p.facing_left = desired.x < 0.0
	p.invulnerable -= dt
	p.cooldown -= dt
	if _attack_buffer > 0.0 and p.cooldown <= 0.0:
		_attack()


func _attack() -> void:
	var p := player
	_attack_buffer = 0.0
	p.cooldown = _tuning.attack_cooldown
	var dir := p.aim
	if _tuning.auto_aim:
		var target := _nearest_enemy(_tuning.attack_range * 2.5)
		if target != null:
			var to := Vector2(target.x - p.x, target.y - p.y)
			if to.length() > 0.01:
				dir = to.normalized()
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0
	slashes.append(Actors.Slash.new(p.x, p.y, dir, _tuning.attack_arc_degrees, _tuning.attack_range))

	var landed := false
	for e: Actors.Enemy in enemies:
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if d > _tuning.attack_range + e.radius:
			continue
		if d > 4.0 and not Movement.in_arc(dir, to, _tuning.attack_arc_degrees):
			continue
		e.hp -= 1
		e.flash = 0.12
		landed = true
		if e.def.immovable:
			continue
		# Knockback is set for a mass of 3; heavier enemies fly less far.
		var k := to / d if d > 0.01 else dir
		var push := _tuning.knockback * (REFERENCE_MASS / e.def.mass)
		e.vx = k.x * push
		e.vy = k.y * push
		e.stun = 0.25
		e.state = Actors.Enemy.State.REST
		e.timer = 0.5
	if landed:
		hitstop = _tuning.hitstop
		shake = maxf(shake, _tuning.screen_shake)


func _nearest_enemy(max_dist: float) -> Actors.Enemy:
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		var d := Vector2(e.x - player.x, e.y - player.y).length() - e.radius
		if d < best_d:
			best_d = d
			best = e
	return best if best_d <= max_dist else null


func _update_enemies(dt: float) -> void:
	for e: Actors.Enemy in enemies:
		e.flash -= dt
		if e.stun > 0.0:
			e.stun -= dt
			var friction := maxf(0.0, 1.0 - dt * 8.0)
			e.vx *= friction
			e.vy *= friction
		elif e.def.behavior == EnemyDef.Behavior.CHARGE:
			_charge(e, dt)
		else:
			_wander(e, dt, e.def.speed)
		var r := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, e.vx * dt, e.vy * dt)
		e.x = r.x
		e.y = r.y
		if r.hit_x or r.hit_y:
			if e.state == Actors.Enemy.State.DASH:
				e.state = Actors.Enemy.State.REST
				e.timer = REST_TIME
				e.vx = 0.0
				e.vy = 0.0
			else:
				e.wander_timer = 0.0
		if absf(e.vx) > 1.0:
			e.facing_left = e.vx < 0.0
	var alive: Array[Actors.Enemy] = []
	for e: Actors.Enemy in enemies:
		if e.hp > 0:
			alive.append(e)
	enemies = alive


func _wander(e: Actors.Enemy, dt: float, speed: float) -> void:
	e.wander_timer -= dt
	if e.wander_timer <= 0.0:
		e.wander_timer = 1.0 + _rng.randf() * 1.5
		if _rng.randf() < 0.3:
			e.dir = Vector2.ZERO
		else:
			e.dir = Vector2.RIGHT.rotated(_rng.randf() * TAU)
	e.vx = e.dir.x * speed
	e.vy = e.dir.y * speed


## Wander until the player is close, telegraph with a windup, dash, then rest.
func _charge(e: Actors.Enemy, dt: float) -> void:
	e.timer -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	match e.state:
		Actors.Enemy.State.IDLE:
			_wander(e, dt, e.def.speed)
			if d - e.radius < CHARGE_TRIGGER:
				e.state = Actors.Enemy.State.WINDUP
				e.timer = WINDUP_TIME
		Actors.Enemy.State.WINDUP:
			e.vx = 0.0
			e.vy = 0.0
			if d > 0.01:
				e.dir = to / d
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.DASH
				e.timer = DASH_TIME
		Actors.Enemy.State.DASH:
			e.vx = e.dir.x * e.def.charge_speed
			e.vy = e.dir.y * e.def.charge_speed
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.REST
				e.timer = REST_TIME
		Actors.Enemy.State.REST:
			e.vx = 0.0
			e.vy = 0.0
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.IDLE


## Player vs enemy bumps. Momentum is traded by mass (see [Collisions]). Touching only hurts
## when the enemy is moving into the player faster than aggression speed, and the shield
## turns that into a bouncy block instead.
func _handle_contacts() -> void:
	var p := player
	for e: Actors.Enemy in enemies:
		var delta := Vector2(p.x - e.x, p.y - e.y)
		var d := delta.length()
		var min_dist := p.radius + e.radius
		if d >= min_dist:
			continue
		if d < 0.01:
			delta = Vector2.RIGHT
			d = 1.0
		var n := delta / d

		# How fast the enemy is driving into the player, before the bump changes anything.
		var enemy_approach := e.vx * n.x + e.vy * n.y
		var attacking := enemy_approach > _tuning.aggression_speed
		var blocked := shield_blocks(-n)
		var restitution := _tuning.shield_bounce if blocked else _tuning.bump_restitution

		var p_v_before := Vector2(p.vx, p.vy)
		var impulse := Collisions.resolve(p, e, n, restitution)

		# Push apart so they don't overlap, the lighter one moving more.
		var shares := Collisions.separation_shares(p, e)
		var overlap := min_dist - d
		if shares.x > 0.0:
			var rp := GridPhysics.move(map, p.x, p.y, p.radius, p.radius, n.x * overlap * shares.x, n.y * overlap * shares.x)
			p.x = rp.x
			p.y = rp.y
		if shares.y > 0.0:
			var re := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, -n.x * overlap * shares.y, -n.y * overlap * shares.y)
			e.x = re.x
			e.y = re.y

		if impulse > 0.0:
			_take_bump(e, impulse)
			var kick := (Vector2(p.vx, p.vy) - p_v_before).length()
			if kick > 40.0:
				p.stagger = maxf(p.stagger, _tuning.stagger_time)

		if attacking:
			if blocked:
				p.shield_flash = 0.15
				shake = maxf(shake, 1.0)
			elif p.invulnerable <= 0.0:
				p.hp -= 1
				p.invulnerable = INVULN_TIME
				shake = maxf(shake, 3.0)
				if p.hp <= 0:
					_respawn_player()
					return


## Enemy vs enemy bumps: the same momentum trade as with the player, so a heavy charger
## bowls light enemies aside and a knocked-back enemy can knock into others. No damage.
func _handle_enemy_contacts() -> void:
	var count := enemies.size()
	for i: int in count:
		var a := enemies[i]
		for k: int in range(i + 1, count):
			var b := enemies[k]
			var delta := Vector2(a.x - b.x, a.y - b.y)
			var min_dist := a.radius + b.radius
			var d2 := delta.length_squared()
			if d2 >= min_dist * min_dist:
				continue
			var d := sqrt(d2)
			if d < 0.01:
				delta = Vector2.RIGHT
				d = 1.0
			var n := delta / d
			var impulse := Collisions.resolve(a, b, n, _tuning.bump_restitution)
			var shares := Collisions.separation_shares(a, b)
			var overlap := min_dist - d
			if shares.x > 0.0:
				var ra := GridPhysics.move(map, a.x, a.y, a.radius, a.radius, n.x * overlap * shares.x, n.y * overlap * shares.x)
				a.x = ra.x
				a.y = ra.y
			if shares.y > 0.0:
				var rb := GridPhysics.move(map, b.x, b.y, b.radius, b.radius, -n.x * overlap * shares.y, -n.y * overlap * shares.y)
				b.x = rb.x
				b.y = rb.y
			if impulse > 0.0:
				_take_bump(a, impulse)
				_take_bump(b, impulse)


## A hard enough bump stuns an enemy so it keeps the momentum it was given instead of
## steering it away, and ends a charge.
func _take_bump(e: Actors.Enemy, impulse: float) -> void:
	if e.inv_mass > 0.0 and impulse * e.inv_mass > 15.0:
		e.stun = maxf(e.stun, 0.2)
		if e.state == Actors.Enemy.State.DASH:
			e.state = Actors.Enemy.State.REST
			e.timer = REST_TIME


func _respawn_player() -> void:
	var p := player
	p.hp = Actors.Player.MAX_HP
	p.x = _cell_center(map.start_x)
	p.y = _cell_center(map.start_y)
	p.vx = 0.0
	p.vy = 0.0
	p.stagger = 0.0
	p.invulnerable = 1.5
	camera = Vector2(p.x, p.y)


func _handle_spawns(dt: float) -> void:
	var waiting: Array[float] = []
	var ready := 0
	for t: float in _pending_spawns:
		var left := t - dt
		if left <= 0.0:
			ready += 1
		else:
			waiting.append(left)
	_pending_spawns = waiting
	for _i: int in ready:
		if enemies.size() < _tuning.enemy_count:
			_spawn_enemy()
	var deficit := _tuning.enemy_count - enemies.size() - _pending_spawns.size()
	for _i: int in maxi(0, deficit):
		_pending_spawns.append(RESPAWN_DELAY)


func _spawn_enemy() -> void:
	if _defs.is_empty():
		return
	var cells := map.floor_cells()
	if cells.is_empty():
		return
	var def := _pick_def()
	for _attempt: int in 60:
		var idx: int = cells[_rng.randi_range(0, cells.size() - 1)]
		var x := _cell_center(idx % map.width)
		var y := _cell_center(idx / map.width)
		var far_enough := Vector2(x - player.x, y - player.y).length() > MIN_SPAWN_DIST
		if far_enough and not GridPhysics.overlaps(map, x, y, def.radius, def.radius):
			enemies.append(Actors.Enemy.new(def, x, y))
			return


func _pick_def() -> EnemyDef:
	var total := 0
	for def: EnemyDef in _defs:
		total += def.weight
	var roll := _rng.randi_range(0, total - 1)
	for def: EnemyDef in _defs:
		roll -= def.weight
		if roll < 0:
			return def
	return _defs[_defs.size() - 1]


func _cell_center(cell: int) -> float:
	return cell * GridPhysics.TILE + GridPhysics.TILE / 2.0
