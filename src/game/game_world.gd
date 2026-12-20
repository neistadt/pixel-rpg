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
## Holding the attack button this long before slowing down, so quick taps don't stutter.
const CHARGE_SLOW_DELAY := 0.15
## A dash attack bends toward an enemy within this cone around the swipe (with auto-aim).
const DASH_ASSIST_DEGREES := 70.0
## Extra reach of a dash attack beyond touching.
const DASH_HIT_PAD := 4.0
## An elemental weapon's area attack when its top move isn't already a shockwave.
const ELEMENT_WAVE_DAMAGE := 1
const ELEMENT_WAVE_KNOCKBACK := 1.5
## Fire's damage on the hit, then again every [constant BURN_TICK] seconds while it burns.
## How long electric stuns, ice freezes and fire burns is tuning (TUNE "Elements").
const FIRE_DAMAGE := 1
const BURN_TICK := 1.0
## Piercing arrows make enemies bleed: this much damage every [constant BLEED_TICK] seconds,
## for TUNE "Bleed time".
const BLEED_DAMAGE := 1
const BLEED_TICK := 1.0
const POWER_SHOT_SPEED := 1.4
const POWER_SHOT_KNOCKBACK := 1.8
## Arrows move at most this far per collision check (world px).
const ARROW_STEP := 3.0
## A chasing enemy walks at the player once they are this close (world px).
const CHASE_SIGHT := 150.0
## Armor takes this share of a hit's knockback.
const ARMOR_PUSH := 0.5
## How hard a blast or a landing throws the player (world px/s).
const BLAST_PUSH := 220.0
const LANDING_PUSH := 160.0
## Share of the touch knockback the player still feels when the shield blocks a touch.
const SHIELD_BLOCK_PUSH := 0.35
## How fast burst minions fly out (world px/s).
const MINION_LAUNCH := 150.0
## Lines the debug event log keeps.
const MAX_EVENTS := 200
## A clinger jumping off the hero: how long the hop lasts, how high and how fast it goes.
const HOP_TIME := 0.35
const HOP_HEIGHT := 8.0
const HOP_SPEED := 90.0
## Hopping down a ledge: how long the jump takes, how high it arcs, and how long you push
## against the ledge before jumping (so brushing it doesn't throw you off).
const LEDGE_HOP_TIME := 0.4
const LEDGE_HOP_HEIGHT := 10.0
const LEDGE_PUSH_TIME := 0.12
## The widest drop (cliff cells) a hop clears.
const LEDGE_MAX_SPAN := 2
## Pickups fall back to the floor this fast (world px/s^2) and stop bouncing below
## [constant PICKUP_SETTLE] px/s. The hero collects one within [constant PICKUP_REACH] px.
const PICKUP_GRAVITY := 420.0
const PICKUP_SETTLE := 45.0
const PICKUP_REACH := 6.0
## Seconds before a fresh drop can be picked up, so it is seen popping out first.
const PICKUP_DELAY := 0.3
## How wide a punch reaches, degrees.
const PUNCH_ARC := 90.0
## The outdoors is made from the world seed plus this, so one seed reproduces both areas.
const OUTDOOR_SEED_OFFSET := 7919

var map: DungeonMap
## The two areas: the dungeon, and the outdoors its way-out door leads to (made the first
## time you go out, by [member outdoor_maker]). [member map] is the one you are in.
var dungeon: DungeonMap
var outdoors: DungeonMap = null
## Makes an outdoor area: func(seed: int, width: int, height: int) -> DungeonMap. The world
## only plays the map it gets, so any generator (today [Terrain], later a whole-world
## engine) can plug in here. Unset = no outdoors (the door does nothing).
var outdoor_maker: Callable = Callable()
## How big the outdoors is, in cells (zero = the dungeon's size).
var outdoor_size: Vector2i = Vector2i.ZERO
var player: Actors.Player
## What the hero sees (field of view) and has seen in this area.
var sight: Sight = Sight.new()
var enemies: Array[Actors.Enemy] = []
var slashes: Array[Actors.Slash] = []
var waves: Array[Actors.Wave] = []
var arrows: Array[Actors.Arrow] = []
## Enemies bursting (explode on death), for drawing.
var blasts: Array[Actors.Blast] = []
## Balls enemies shot (shooter trait), and chunks of broken shells, for drawing.
var shots: Array[Actors.Shot] = []
var chunks: Array[Actors.Chunk] = []
## Enemies dying (every one gets a death effect; none just vanishes), for drawing.
var deaths: Array[Actors.Death] = []
## A boss dying (the death ceremony), or null; and the corpses bosses left behind.
var boss_fall: Actors.BossFall = null
var corpses: Array[Actors.Corpse] = []
## What beaten enemies can drop (assets/content/pickups.json), and the drops on the floor.
var pickup_defs: Array[PickupDef] = []
var pickups: Array[Actors.Pickup] = []
var gains: Array[Actors.Gain] = []
## Arrows left in the quiver (it holds TUNE "Quiver size"). A bow can't shoot without one.
var arrows_left: int = 0
## Blinks the quiver count after trying to shoot with it empty.
var quiver_flash: float = 0.0
## Set when an empty quiver should swap to the melee set (TUNE toggle); the view does the swap.
var swap_requested: bool = false
## What a ranged weapon fires (the quiver): element, burst size, pierce, damage.
var quiver: ArrowDef = ArrowDef.basic()
## The hero's weapon: its moves come from data (assets/content/weapons.json).
var weapon: WeaponDef = WeaponDef.basic()
## The shield in the hero's other hand: how wide it blocks and how bouncy a block is.
var shield: ShieldDef = ShieldDef.basic()
## False when the shield slot or the quiver's arrow slot is empty (see [Equipment]).
var shield_equipped: bool = true
var arrows_equipped: bool = true
## Shield blocks and charging spend it; running dry makes the hero tired (see [Stamina]).
var stamina: Stamina = Stamina.new()
var shake: float = 0.0
var hitstop: float = 0.0
var camera: Vector2 = Vector2.ZERO
var time: float = 0.0
## While a menu (TUNE, GEAR) is open the world stands still: [method update] does nothing.
var paused: bool = false
## Debug event log (damage, deaths, clinger grip), oldest first, as "<seconds> <text>".
## Shown by the debug overlay; see [method log_event].
var events: Array[String] = []

## World position the movement thumb points at; only used while [member has_move_target].
var move_target: Vector2 = Vector2.ZERO
var has_move_target: bool = false

var _tuning: Tuning
var _defs: Array[EnemyDef]
var _rng := RandomNumberGenerator.new()
var _seed: int = 0
## A hop down a ledge in progress: seconds into it (negative = none), from and to.
var ledge_hop: float = -1.0
var _hop_from: Vector2 = Vector2.ZERO
var _hop_to: Vector2 = Vector2.ZERO
var _ledge_push: float = 0.0
## Enemies and corpses of the area you left, so it is as you left it when you come back.
var _stashed: Dictionary = {}
var _pending_spawns: Array[float] = []
var _attack_buffer: float = 0.0
## A swipe off the attack button while drawing a bow aims the shot that way.
var _shot_aim: Vector2 = Vector2.ZERO


func _init(start_map: DungeonMap, tuning: Tuning, defs: Array[EnemyDef], seed_value: int) -> void:
	Actors.Enemy.next_uid = 1
	map = start_map
	dungeon = start_map
	_tuning = tuning
	_defs = defs
	_rng.seed = seed_value
	_seed = seed_value
	player = Actors.Player.new(_cell_center(map.start_x), _cell_center(map.start_y))
	camera = Vector2(player.x, player.y)
	arrows_left = quiver_size()
	for _i: int in _tuning.enemy_count:
		_spawn_enemy()
	_spawn_boss()


## Adds a line to the debug event log, stamped with the world time. Keeps the newest
## [constant MAX_EVENTS] lines.
func log_event(text: String) -> void:
	events.append("%.1f %s" % [time, text])
	while events.size() > MAX_EVENTS:
		events.pop_front()


## Buffered briefly, so a press slightly before the cooldown ends still counts.
func queue_attack() -> void:
	_attack_buffer = ATTACK_BUFFER


## The attack button went down: a melee weapon swings now and charges while it stays down;
## a bow starts drawing and shoots on release.
func press_attack() -> void:
	player.charge_time = 0.0
	if weapon.ranged:
		if arrows_left <= 0 or not arrows_equipped:
			_out_of_arrows()
			return
		player.holding = true
		_shot_aim = Vector2.ZERO
		return
	queue_attack()
	# Too tired to charge: the swing still comes out.
	player.holding = weapon.levels() > 0 and not stamina.tired


## The attack button came up: release the charged move for the level reached, if any, or
## loose the arrow.
func release_attack() -> void:
	var was_holding := player.holding
	var level := charge_level()
	cancel_charge()
	if weapon.ranged:
		if was_holding and player.cooldown <= 0.0:
			_shoot(level)
		return
	if level > 0:
		_charged_attack(weapon.charged[level - 1], level == weapon.levels())


## A swipe while drawing: the shot goes that way (world, y up), still locking onto an enemy
## near that direction with auto-aim.
func aim_shot(dir: Vector2) -> void:
	if dir.length() > 0.01:
		_shot_aim = dir.normalized()


## The enemy a shot would lock onto now: the nearest one in range inside the weapon's aim
## cone around where you steer (or swiped). Null without auto-aim or when none is there.
func shot_target() -> Actors.Enemy:
	if not weapon.ranged or not _tuning.auto_aim:
		return null
	var base := _shot_base()
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var to := Vector2(e.x - player.x, e.y - player.y)
		var d := to.length()
		if d > weapon.shot_range or d >= best_d or d < 0.01:
			continue
		if not Movement.in_arc(base, to, weapon.aim_cone):
			continue
		best_d = d
		best = e
	return best


## Which way a shot would fly now.
func shot_dir() -> Vector2:
	var target := shot_target()
	if target != null:
		return Vector2(target.x - player.x, target.y - player.y).normalized()
	return _shot_base()


func _shot_base() -> Vector2:
	return _shot_aim if _shot_aim != Vector2.ZERO else player.aim


## Looses an arrow. Level 1 flies faster and hits harder; level 2 bursts the arrows' element
## where it lands (plain arrows just hit harder still).
func _shoot(level: int) -> void:
	var p := player
	if arrows_left <= 0 or not arrows_equipped:
		_out_of_arrows()
		return
	arrows_left -= 1
	var dir := shot_dir()
	var a := Actors.Arrow.new(p.x, p.y + 4.0, dir, weapon.arrow_speed, weapon.shot_range)
	a.damage = quiver.damage
	a.knockback = weapon.momentum
	a.pierce = quiver.pierce
	a.element = quiver.element
	a.aoe_radius = quiver.aoe_radius
	a.bleeds = quiver.pierce > 0
	a.level = level
	if level >= 1:
		a.speed *= POWER_SHOT_SPEED
		a.damage += 1
		a.knockback *= POWER_SHOT_KNOCKBACK
	if level >= 2:
		if quiver.element != "none":
			a.burst = true
		else:
			a.damage += 1
			a.knockback *= POWER_SHOT_KNOCKBACK
	arrows.append(a)
	p.cooldown = _tuning.attack_cooldown
	_shot_aim = Vector2.ZERO
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0


## Moves arrows in small steps so fast ones can't skip past an enemy or through a wall.
## How many arrows the quiver holds.
func quiver_size() -> int:
	return maxi(0, _tuning.quiver_size)


func _out_of_arrows() -> void:
	player.holding = false
	if quiver_flash <= 0.0:
		log_event("quiver empty" if arrows_equipped else "no arrows equipped")
	quiver_flash = 0.6
	if _tuning.empty_quiver_swaps:
		swap_requested = true


## The hero switched weapon sets (see [Equipment]): any charge is dropped and attacks wait
## out TUNE "Weapon swap time".
func start_swap() -> void:
	cancel_charge()
	_attack_buffer = 0.0
	player.cooldown = maxf(player.cooldown, _tuning.weapon_swap_time)
	swap_requested = false


func _update_arrows(dt: float) -> void:
	var live: Array[Actors.Arrow] = []
	var landed := false
	for a: Actors.Arrow in arrows:
		var travel := minf(a.speed * dt, a.range_left)
		while travel > 0.0 and not a.done:
			var step := minf(ARROW_STEP, travel)
			travel -= step
			a.range_left -= step
			var nx := a.x + a.dir.x * step
			var ny := a.y + a.dir.y * step
			if map.blocks_flight(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)):
				_end_arrow(a)
				break
			a.x = nx
			a.y = ny
			for e: Actors.Enemy in enemies:
				if a.hits.has(e) or Vector2(e.x - a.x, e.y - a.y).length() > e.radius + 1.5:
					continue
				a.hits.append(e)
				_hit(e, a.dir, a.damage, a.knockback, a.element, "arrow")
				if a.bleeds:
					apply_bleed(e)
				landed = true
				if a.pierce <= 0:
					_end_arrow(a)
					break
				a.pierce -= 1
			if a.range_left <= 0.0 and not a.done:
				_end_arrow(a)
		if not a.done:
			live.append(a)
	arrows = live
	if landed:
		_impact(0.6)


func _end_arrow(a: Actors.Arrow) -> void:
	a.done = true
	if a.burst:
		waves.append(Actors.Wave.new(a.x, a.y, a.aoe_radius, ELEMENT_WAVE_DAMAGE, ELEMENT_WAVE_KNOCKBACK, a.element))
		shake = maxf(shake, _tuning.screen_shake * 1.5)


func cancel_charge() -> void:
	player.holding = false
	player.charge_time = 0.0


## 0 until the first level is reached, then 1, 2, ... up to the weapon's charged moves.
func charge_level() -> int:
	if not player.holding or weapon.charge_time <= 0.0:
		return 0
	return mini(weapon.levels(), int(player.charge_time / weapon.charge_time))


## How far the charge is toward the next level (1 at the top level).
func charge_progress() -> float:
	var level := charge_level()
	if not player.holding or level >= weapon.levels() or weapon.charge_time <= 0.0:
		return 1.0 if player.holding else 0.0
	return player.charge_time / weapon.charge_time - level


func is_dashing() -> bool:
	return player.dash_timer > 0.0


## Dashes along [param dir] (world, y up). A [param strike] hits what it passes through
## and, with auto-aim, bends toward an enemy near that direction. False while on cooldown.
func dash(dir: Vector2, strike: bool) -> bool:
	var p := player
	if p.dash_cooldown > 0.0 or dir.length() < 0.01:
		return false
	var d := dir.normalized()
	if strike and _tuning.auto_aim:
		d = dash_aim(d)
	cancel_charge()
	p.dash_hits.clear()
	if _tuning.dash_shakes_clingers:
		loosen_clingers(p.dash_power)
	p.dash_dir = d
	p.dash_timer = _tuning.dash_time
	p.dash_cooldown = _tuning.dash_time + _tuning.dash_cooldown
	p.dash_strike = strike
	p.stagger = 0.0
	if absf(d.x) > 0.1:
		p.facing_left = d.x < 0.0
	return true


## The swipe direction, or the direction to the nearest enemy within a dash's reach and
## near the swipe.
func dash_aim(dir: Vector2) -> Vector2:
	var reach := _tuning.dash_speed * _tuning.dash_time + _tuning.attack_range
	var best := dir
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var to := Vector2(e.x - player.x, e.y - player.y)
		var d := to.length() - e.radius
		if d > reach or d >= best_d or to.length() < 0.01:
			continue
		if not Movement.in_arc(dir, to, DASH_ASSIST_DEGREES):
			continue
		best_d = d
		best = to.normalized()
	return best


## Recomputes what the hero sees, when they moved to another cell or TUNE changed.
func update_sight() -> void:
	var cell := Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	sight.cliff_levels = _tuning.sight_cliff_levels
	var eye := -1
	if ledge_hop >= 0.0 and not map.tiers.is_empty():
		# Mid-hop you still look out from the ledge you jumped off.
		var top := Vector2i(floori(_hop_from.x / GridPhysics.TILE), floori(_hop_from.y / GridPhysics.TILE))
		if top.x >= 0 and top.y >= 0 and top.x < map.width and top.y < map.height:
			eye = int(map.tiers[top.y * map.width + top.x])
	sight.look(map, cell, _tuning.sight_range_outdoors if map.outdoor else _tuning.sight_range, not _tuning.field_of_view or (map.outdoor and not _tuning.sight_outdoors), eye)


## True if the hero can see world point [param x], [param y] (always, with field of view off).
func in_sight(x: float, y: float) -> bool:
	return sight.sees(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))


## Starts a new world from [param seed_value]: [param new_dungeon] (made from that seed) and,
## once you go out, outdoors made from it too. You start back in the dungeon.
func regenerate(new_dungeon: DungeonMap, seed_value: int) -> void:
	_seed = seed_value
	_rng.seed = seed_value
	dungeon = new_dungeon
	outdoors = null
	_stashed.clear()
	_reset_area(new_dungeon)
	_respawn_player()
	_populate()


## Which seed a new game starts from: a forced one (dev screenshots), else the last world
## again when the title says REPLAY and there is one, else [param fresh].
static func start_seed(forced: int, same_world: bool, last: int, fresh: int) -> int:
	if forced != 0:
		return forced
	if same_world and last > 0:
		return last
	return fresh


## The seed the outdoors is made from, and its size in cells.
func outdoor_seed() -> int:
	return _seed + OUTDOOR_SEED_OFFSET


func outdoor_dims() -> Vector2i:
	return outdoor_size if outdoor_size.x > 0 else Vector2i(dungeon.width, dungeon.height)


## The seed the current world (dungeon and outdoors) was made from.
func world_seed() -> int:
	return _seed


## Goes through the door to the other area: from the dungeon outdoors (making the outdoors
## the first time) or back in. You come out just past the door on the other side. The area
## you leave keeps its enemies, corpses and drops for when you return.
func travel() -> void:
	var target := dungeon
	if not map.outdoor:
		if not outdoor_maker.is_valid():
			return
		if outdoors == null:
			var size := outdoor_dims()
			outdoors = outdoor_maker.call(outdoor_seed(), size.x, size.y)
		target = outdoors
	for e: Actors.Enemy in enemies:
		if e.attached():
			_unstick(e)
	var kept: Array[Actors.Enemy] = []
	kept.assign(enemies)
	var dead: Array[Actors.Corpse] = []
	dead.assign(corpses)
	var dropped: Array[Actors.Pickup] = []
	dropped.assign(pickups)
	_stashed[map] = [kept, dead, dropped]
	_reset_area(target)
	if _stashed.has(target):
		var back: Array = _stashed[target]
		enemies.assign(back[0])
		corpses.assign(back[1])
		pickups.assign(back[2])
		_stashed.erase(target)
	else:
		_populate()
	var p := player
	p.x = target.arrival.x
	p.y = target.arrival.y
	p.vx = 0.0
	p.vy = 0.0
	camera = Vector2(p.x, p.y)
	log_event("hero went " + ("outdoors" if target.outdoor else "back inside"))


## Puts the hero next to the door to the other area (dev shortcut).
func go_to_exit() -> void:
	if map.exit_cells.is_empty():
		return
	var door: int = map.exit_cells[map.exit_cells.size() - 1]
	var tx := door % map.width
	var ty := door / map.width
	# Inside the area, two cells past the door.
	var dy := -2 if map.outdoor else 2
	player.x = float(tx * GridPhysics.TILE)
	player.y = _cell_center(ty + dy)
	player.vx = 0.0
	player.vy = 0.0
	camera = Vector2(player.x, player.y)


## Leaves everything of the old area behind and makes [param area] current.
func _reset_area(area: DungeonMap) -> void:
	map = area
	sight.reset()
	ledge_hop = -1.0
	enemies.clear()
	_pending_spawns.clear()
	slashes.clear()
	waves.clear()
	arrows.clear()
	blasts.clear()
	shots.clear()
	chunks.clear()
	deaths.clear()
	boss_fall = null
	corpses.clear()
	pickups.clear()
	gains.clear()
	cancel_charge()
	player.dash_timer = 0.0


func _populate() -> void:
	for _i: int in _tuning.enemy_count:
		_spawn_enemy()
	_spawn_boss()


## True if an attack from direction [param from] (relative to the player) hits the shield.
func shield_blocks(from: Vector2) -> bool:
	return has_shield() and not shield_lowered() and Movement.in_arc(player.aim, from, shield.arc_degrees)


## A two-handed weapon leaves no hand for the shield.
func has_shield() -> bool:
	return _tuning.shield_enabled and shield_equipped and not weapon.two_handed and not weapon.ranged


## While charging an attack the shield hangs at the hero's side and blocks nothing.
func shield_lowered() -> bool:
	return stamina.tired or (player.holding and player.charge_time > CHARGE_SLOW_DELAY)


## Spends stamina and logs it when the hero runs dry. True if this made them tired.
func spend_stamina(amount: float, why: String) -> bool:
	if stamina.spend(amount, _tuning):
		log_event("hero out of stamina (%s): tired" % why)
		return true
	return false


## The shield stopped something: it glints and the block costs stamina (once per glint, so
## an enemy pressing on the shield for a few frames is one block, not one per frame).
func _shield_hit(what: String) -> void:
	var fresh := player.shield_flash <= 0.0
	player.shield_flash = 0.15
	log_event("shield blocks %s" % what)
	if fresh:
		spend_stamina(_tuning.stamina_block_cost, "block")


func update(dt: float) -> void:
	if paused:
		return
	time += dt
	_attack_buffer -= dt
	update_sight()
	var live_slashes: Array[Actors.Slash] = []
	for s: Actors.Slash in slashes:
		s.age += dt
		if s.age < s.duration:
			live_slashes.append(s)
	slashes = live_slashes
	var live_blasts: Array[Actors.Blast] = []
	for b: Actors.Blast in blasts:
		b.age += dt
		if b.age < Actors.Blast.DURATION:
			live_blasts.append(b)
	blasts = live_blasts
	var live_deaths: Array[Actors.Death] = []
	for d: Actors.Death in deaths:
		d.age += dt
		if d.age < Actors.Death.DURATION:
			live_deaths.append(d)
	deaths = live_deaths
	var live_gains: Array[Actors.Gain] = []
	for g: Actors.Gain in gains:
		g.age += dt
		if g.age < Actors.Gain.DURATION:
			live_gains.append(g)
	gains = live_gains
	shake = maxf(0.0, shake - dt * 25.0)
	quiver_flash -= dt
	player.shield_flash -= dt
	if hitstop > 0.0:
		hitstop -= dt
		return
	_update_boss_fall(dt)
	_update_player(dt)
	_update_arrows(dt)
	_update_shots(dt)
	_update_chunks(dt)
	_update_pickups(dt)
	_update_boss_door()
	_update_waves(dt)
	_update_enemies(dt)
	if _tuning.enemy_collisions:
		_handle_enemy_contacts()
	_handle_contacts()
	_handle_spawns(dt)
	var follow := minf(1.0, dt * 10.0)
	camera += (Vector2(player.x, player.y) - camera) * follow


func _update_player(dt: float) -> void:
	var p := player
	if ledge_hop >= 0.0:
		_update_ledge_hop(dt)
		return
	p.inv_mass = 1.0 / maxf(_tuning.player_mass, 0.1)
	var desired := Vector2.ZERO
	if has_move_target:
		desired = Movement.desired_velocity(move_target - Vector2(p.x, p.y), _tuning)
	if stamina.update(dt, _tuning):
		log_event("hero got their breath back")
	# A tired hero can't charge (a bow still shoots, undrawn). Charging costs stamina for as
	# long as it is held, past the quick-tap grace.
	if p.holding and not stamina.tired:
		p.charge_time += dt
		if p.charge_time > CHARGE_SLOW_DELAY and spend_stamina(_tuning.stamina_charge_drain * dt, "charge"):
			if _tuning.stamina_release_when_empty:
				release_attack()
			else:
				cancel_charge()
	# Charging slows you down; the shield still follows your steering.
	var speed_factor := _tuning.charge_move_factor if p.holding and p.charge_time > CHARGE_SLOW_DELAY else 1.0
	speed_factor *= cling_slow_factor()
	if stamina.tired:
		speed_factor *= _tuning.stamina_tired_speed
	speed_factor *= ground_speed(p.x, p.y, desired)
	var current := Vector2(p.vx, p.vy)
	var accel := _tuning.acceleration
	var v: Vector2
	p.dash_cooldown -= dt
	if p.dash_timer > 0.0:
		p.dash_timer -= dt
		v = p.dash_dir * _tuning.dash_speed
		if p.dash_timer <= 0.0:
			# Come out of the dash at running speed instead of stopping dead.
			v = p.dash_dir * minf(_tuning.dash_speed, _tuning.move_speed)
	# Knockback momentum carries the player for a moment before control comes back.
	elif p.stagger > 0.0:
		v = Movement.approach(current, desired, (2000.0 if accel <= 0.0 else accel) * 0.25 * dt)
	elif accel <= 0.0:
		v = desired * speed_factor
	else:
		v = Movement.approach(current, desired * speed_factor, accel * dt)
	p.stagger -= dt
	p.vx = v.x
	p.vy = v.y
	var drift := slope_drift(p.x, p.y) if p.dash_timer <= 0.0 else Vector2.ZERO
	var r := GridPhysics.move(map, p.x, p.y, p.radius, p.radius, (p.vx + drift.x) * dt, (p.vy + drift.y) * dt)
	p.x = r.x
	p.y = r.y
	if r.hit_x:
		p.vx = 0.0
	if r.hit_y:
		p.vy = 0.0
	if map.is_exit(floori(p.x / GridPhysics.TILE), floori(p.y / GridPhysics.TILE)):
		travel()
	_check_ledge(dt, desired, r)
	p.moving = Vector2(p.vx, p.vy).length() > 5.0
	if p.dash_timer > 0.0 and p.dash_strike:
		_dash_hits()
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
	if weapon.ranged:
		_shoot(0)
		return
	p.cooldown = _tuning.attack_cooldown
	if weapon.unarmed:
		_punch()
		return
	var dir := _attack_dir()
	var range_px := _tuning.attack_range * weapon.reach
	slashes.append(Actors.Slash.new(p.x, p.y, dir, _tuning.attack_arc_degrees, range_px))
	var move := weapon.swing
	if _strike(dir, _tuning.attack_arc_degrees, range_px * move.reach, move.damage, move.knockback):
		_impact(1.0)


## [param top]: released at the weapon's highest level, so an elemental weapon also sends
## out its area attack.
func _charged_attack(move: WeaponDef.Move, top: bool) -> void:
	var p := player
	p.cooldown = _tuning.attack_cooldown
	var dir := _attack_dir()
	var reach := _tuning.attack_range * weapon.reach * move.reach
	if move.kind == WeaponDef.Kind.SHOCKWAVE or (top and weapon.element != "none"):
		var damage := move.damage if move.kind == WeaponDef.Kind.SHOCKWAVE else ELEMENT_WAVE_DAMAGE
		var push := move.knockback if move.kind == WeaponDef.Kind.SHOCKWAVE else ELEMENT_WAVE_KNOCKBACK
		waves.append(Actors.Wave.new(p.x, p.y, weapon.aoe_radius, damage, push, weapon.element))
		shake = maxf(shake, _tuning.screen_shake * 2.0)
		if move.kind == WeaponDef.Kind.SHOCKWAVE:
			return
	var spin := move.kind == WeaponDef.Kind.SPIN
	var arc := 360.0 if spin else move.arc_degrees
	slashes.append(Actors.Slash.new(p.x, p.y, dir, arc, reach, Actors.Slash.SPIN_DURATION if spin else Actors.Slash.DURATION))
	if _strike(dir, arc, reach, move.damage, move.knockback, _tuning.charged_hits_clingers):
		_impact(1.5)


## Where an attack goes: at the nearest enemy in reach with auto-aim, else where you steer.
func _attack_dir() -> Vector2:
	var p := player
	var dir := p.aim
	if _tuning.auto_aim:
		var target := _nearest_enemy(_tuning.attack_range * weapon.reach * 2.5)
		if target != null:
			var to := Vector2(target.x - p.x, target.y - p.y)
			if to.length() > 0.01:
				dir = to.normalized()
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0
	return dir


## Hits every enemy within [param reach] and the arc around [param dir]. True if any was hit.
## Clingers on the hero share the damage one point each, unless [param every_clinger] (a
## charged swing, when tuned so) gives each of them all of it.
func _strike(dir: Vector2, arc: float, reach: float, damage: int, knock: float, every_clinger: bool = false) -> bool:
	var p := player
	var landed := false
	for e: Actors.Enemy in enemies:
		# Clingers on the hero take a swing's damage one point each (below).
		if e.attached():
			continue
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if d > reach + e.radius:
			continue
		if arc < 360.0 and d > 4.0 and not Movement.in_arc(dir, to, arc):
			continue
		_hit(e, to / d if d > 0.01 else dir, damage, knock, "none", "swing")
		landed = true
	if _hit_clingers(damage, every_clinger):
		landed = true
	return landed


## Damages an enemy and knocks it [param away]. Knockback is set for a mass of 3; heavier
## enemies fly less far, immovable ones not at all.
## [param source] names the attack in the event log.
func _hit(e: Actors.Enemy, away: Vector2, damage: int, knock: float, element: String = "none", source: String = "hit") -> void:
	if not _hittable(e):
		return
	if _armor_blocks(e, away):
		_guard(e, away, knock)
		log_event("%s %s blocked by armor" % [source, e.tag()])
		return
	if e.shelled():
		var shell_before := e.shell_hp
		_hit_shell(e, damage)
		log_event("%s %s shell -%d, %d->%d" % [source, e.tag(), damage, shell_before, maxi(e.shell_hp, 0)])
		return
	# A clinger on the hero: its grip takes the hit first (an area attack).
	if e.attached():
		_wear_grip(e, damage, away)
		return
	if e.cling_state == Actors.Enemy.ClingState.FLY:
		_unstick(e)
	# A hit interrupts a jump: a crouch is cancelled, and a jumper hit mid-air drops.
	if e.leap_state != Actors.Enemy.LeapState.READY:
		e.leap_state = Actors.Enemy.LeapState.READY
		e.leap_cooldown = e.def.leap.cooldown if e.def.leap != null else 0.0
	var hp_before := e.hp
	e.hp -= damage
	e.flash = 0.12
	log_event("%s %s -%d, hp %d->%d" % [source, e.tag(), damage, hp_before, maxi(e.hp, 0)])
	if not e.def.immovable:
		var push := _tuning.knockback * knock * (REFERENCE_MASS / e.def.mass)
		# Frozen enemies barely slide.
		if element == "ice":
			push *= 0.4
		e.vx = away.x * push
		e.vy = away.y * push
		e.stun = 0.25
		e.state = Actors.Enemy.State.REST
		e.timer = 0.5
	apply_element(e, element)


## Puts an element's status on an enemy: electric stuns, ice freezes (and puts out fire),
## fire burns.
func apply_element(e: Actors.Enemy, element: String) -> void:
	match element:
		"electric":
			e.stun = maxf(e.stun, _tuning.shock_time)
			e.element_timer = _tuning.shock_time
		"ice":
			# Ice puts out a fire.
			e.burn = 0.0
			e.stun = maxf(e.stun, _tuning.freeze_time)
			e.element_timer = _tuning.freeze_time
		"fire":
			_tick_damage(e, FIRE_DAMAGE, "fire")
			if e.burn <= 0.0:
				e.burn_tick = BURN_TICK
			e.burn = _tuning.burn_time
			e.element_timer = _tuning.burn_time
		_:
			return
	e.element = element


## Starts (or restarts) an enemy bleeding. The first drop of damage comes a tick later.
func apply_bleed(e: Actors.Enemy) -> void:
	if e.bleed <= 0.0:
		e.bleed_tick = BLEED_TICK
	e.bleed = _tuning.bleed_time


## A bleeding enemy takes [constant BLEED_DAMAGE] every [constant BLEED_TICK] seconds.
func _update_bleed(e: Actors.Enemy, dt: float) -> void:
	if e.bleed <= 0.0:
		return
	e.bleed -= dt
	e.bleed_tick -= dt
	if e.bleed_tick <= 0.001:
		e.bleed_tick += BLEED_TICK
		_tick_damage(e, BLEED_DAMAGE, "bleed")
		e.flash = 0.08
	if e.bleed <= 0.001:
		e.bleed = 0.0


## Damage from a status (fire, burn, bleed), logged.
func _tick_damage(e: Actors.Enemy, damage: int, why: String) -> void:
	var hp_before := e.hp
	e.hp -= damage
	log_event("%s %s -%d, hp %d->%d" % [why, e.tag(), damage, hp_before, maxi(e.hp, 0)])


## A burning enemy takes [constant FIRE_DAMAGE] every [constant BURN_TICK] seconds.
func _update_burn(e: Actors.Enemy, dt: float) -> void:
	if e.burn <= 0.0:
		return
	e.burn -= dt
	e.burn_tick -= dt
	# A small margin so a 3 s burn reliably ticks at 1, 2 and 3 s.
	if e.burn_tick <= 0.001:
		e.burn_tick += BURN_TICK
		_tick_damage(e, FIRE_DAMAGE, "burn")
		e.flash = 0.08
	if e.burn <= 0.001:
		e.burn = 0.0


func _impact(strength: float) -> void:
	hitstop = maxf(hitstop, _tuning.hitstop * strength)
	shake = maxf(shake, _tuning.screen_shake * strength)


## A dash attack hits each enemy it touches once, knocking it forward and aside.
func _dash_hits() -> void:
	var p := player
	var landed := false
	var move := weapon.dash_strike
	for e: Actors.Enemy in enemies:
		# A dash never damages clingers, even the ones it just tore loose.
		if p.dash_hits.has(e) or e.attached() or e.hopping():
			continue
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if d > p.radius + e.radius + DASH_HIT_PAD:
			continue
		p.dash_hits.append(e)
		var away := (to / d if d > 0.01 else p.dash_dir) + p.dash_dir
		var dir := away.normalized() if away.length() > 0.01 else p.dash_dir
		if weapon.unarmed:
			_punch_hit(e, dir, move.knockback, "dash punch")
		else:
			_hit(e, dir, move.damage, move.knockback, "none", "dash")
		landed = true
	if landed:
		_impact(1.0)


## A wave freezes the game only on its first hit: enemies at different distances meet it on
## different frames, and a fresh hitstop for each made the game stutter.
func _update_waves(dt: float) -> void:
	var live: Array[Actors.Wave] = []
	var landed := false
	for w: Actors.Wave in waves:
		w.age += dt
		var r := w.radius()
		for e: Actors.Enemy in enemies:
			if w.hits.has(e) or (e.attached() and not _tuning.aoe_hits_clingers):
				continue
			var to := Vector2(e.x - w.x, e.y - w.y)
			var d := to.length()
			if d - e.radius > r:
				continue
			w.hits.append(e)
			_hit(e, to / d if d > 0.01 else Vector2.RIGHT, w.damage, w.knockback, w.element, "wave")
			if not w.impacted:
				w.impacted = true
				landed = true
		if w.age < Actors.Wave.DURATION:
			live.append(w)
	waves = live
	if landed:
		_impact(1.5)


func _nearest_enemy(max_dist: float) -> Actors.Enemy:
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var d := Vector2(e.x - player.x, e.y - player.y).length() - e.radius
		if d < best_d:
			best_d = d
			best = e
	return best if best_d <= max_dist else null


func _update_enemies(dt: float) -> void:
	for e: Actors.Enemy in enemies:
		e.flash -= dt
		e.element_timer -= dt
		e.guard_flash -= dt
		if e.held and not e.attached():
			e.vx = 0.0
			e.vy = 0.0
			continue
		_update_burn(e, dt)
		_update_bleed(e, dt)
		if e.attached():
			_stick(e, dt)
			continue
		if e.hopping():
			_hop(e, dt)
			continue
		if e.fusing():
			e.fuse = maxf(0.0, e.fuse - dt)
			e.stun = 0.0
			var slide := maxf(0.0, 1.0 - dt * 5.0)
			e.vx *= slide
			e.vy *= slide
		elif e.airborne():
			_leap_air(e, dt)
		elif e.stun > 0.0:
			e.stun -= dt
			var friction := maxf(0.0, 1.0 - dt * 8.0)
			e.vx *= friction
			e.vy *= friction
		elif e.def.leap != null and _leap_ground(e, dt):
			pass
		elif e.def.cling != null and _cling_ground(e, dt):
			pass
		elif e.guarding and not _aggro(e):
			_return_home(e)
		elif _update_burst(e, dt) or _update_fist(e, dt):
			pass
		elif e.def.behavior == EnemyDef.Behavior.CHARGE:
			_charge(e, dt)
		elif e.def.behavior == EnemyDef.Behavior.CHASE:
			_chase(e, dt)
		else:
			_wander(e, dt, _move_speed(e))
		if e.def.shooter != null and e.stun <= 0.0 and not e.fusing() and not e.airborne() and (not e.guarding or _aggro(e)):
			_update_shooter(e, dt)
		if e.def.armor != null and e.stun <= 0.0 and not e.fusing():
			_turn_toward_player(e, dt)
		# Ground and hills change how far it walks, not its velocity (so knockback doesn't
		# shrink frame after frame); in the air nothing does.
		var step := Vector2(e.vx, e.vy) * dt
		if not e.airborne() and not e.attached():
			step = step * ground_speed(e.x, e.y, step) + slope_drift(e.x, e.y) * dt
		var r := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, step.x, step.y)
		e.x = r.x
		e.y = r.y
		if e.airborne() and e.leap_time >= e.def.leap.air_time:
			_land(e)
		if (r.hit_x or r.hit_y) and e.cling_state == Actors.Enemy.ClingState.FLY:
			_unstick(e)
		if r.hit_x or r.hit_y:
			if e.state == Actors.Enemy.State.DASH:
				e.state = Actors.Enemy.State.REST
				e.timer = REST_TIME
				e.vx = 0.0
				e.vy = 0.0
			else:
				e.wander_timer = 0.0
		if e.def.armor != null:
			if absf(e.face.x) > 0.1:
				e.facing_left = e.face.x < 0.0
		elif absf(e.vx) > 1.0:
			e.facing_left = e.vx < 0.0
	var alive: Array[Actors.Enemy] = []
	var bursting: Array[Actors.Enemy] = []
	var fallen_bosses: Array[int] = []
	for e: Actors.Enemy in enemies:
		if e.hp > 0 or e.hopping():
			alive.append(e)
		elif e.attached():
			# Killed while stuck (burning, bleeding): it still jumps off, and dies on landing.
			_jump_off(e, e.cling_offset)
			alive.append(e)
		elif e.def.boss and _tuning.boss_death_ceremony:
			_start_boss_fall(e)
		elif e.def.boss:
			# A boss falls apart into a shower of chunks.
			_scatter_chunks(e, 24, 1.4)
			shake = maxf(shake, _tuning.screen_shake * 4.0)
			log_event("%s dies" % e.tag())
			drop_loot(e.def, Vector2(e.x, e.y))
			fallen_bosses.append(e.uid)
		elif e.def.explode != null:
			# Dying lights the fuse; it bursts once the fuse runs out.
			if not e.fusing():
				e.fuse = e.def.explode.fuse
				e.leap_state = Actors.Enemy.LeapState.READY
				alive.append(e)
			elif e.fuse > 0.0:
				alive.append(e)
			else:
				bursting.append(e)
		else:
			deaths.append(Actors.Death.new(e.x, e.y, e.def, e.facing_left))
			log_event("%s dies" % e.tag())
			drop_loot(e.def, Vector2(e.x, e.y))
	enemies = alive
	for e: Actors.Enemy in bursting:
		_burst(e)
	for uid: int in fallen_bosses:
		_kill_minions(uid)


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


## Player vs enemy bumps. Momentum is traded by mass (see [Collisions]). Touching an enemy
## hurts and throws the player back (TUNE: "Touching enemies always hurts"; off = only above
## aggression speed). The shield turns that into a block: no damage, a small push for the
## player and a shove for the enemy. Clingers and fusing exploders never hurt by touch.
func _handle_contacts() -> void:
	var p := player
	for e: Actors.Enemy in enemies:
		if e.held or e.airborne() or e.attached() or e.hopping() or e.cling_state == Actors.Enemy.ClingState.FLY:
			continue
		var delta := Vector2(p.x - e.x, p.y - e.y)
		var d := delta.length()
		var min_dist := p.radius + e.radius
		if d >= min_dist:
			continue
		# Clingers stick on any touch, unless just thrown off (stunned) or the hero is dashing.
		if e.def.cling != null and e.stun <= 0.0 and p.dash_timer <= 0.0 and not e.fusing():
			_attach(e)
			continue
		if d < 0.01:
			delta = Vector2.RIGHT
			d = 1.0
		var n := delta / d

		# How fast the enemy is driving into the player, before the bump changes anything.
		var enemy_approach := e.vx * n.x + e.vy * n.y
		var harmless := e.fusing() or e.def.cling != null
		var attacking := not harmless and (_tuning.touch_always_hurts or enemy_approach > _tuning.aggression_speed)
		var blocked := shield_blocks(-n)
		var restitution := shield.bounce if blocked else _tuning.bump_restitution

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

		if attacking and p.dash_timer <= 0.0:
			if blocked:
				_shield_hit(e.tag() + " bump")
				shake = maxf(shake, 1.0)
				_shove_off_shield(e, -n)
				_knock_player(n, _tuning.touch_knockback * SHIELD_BLOCK_PUSH)
			else:
				if _hurt_player(1, e.tag() + " bump"):
					return
				_knock_player(n, _tuning.touch_knockback)


## Enemy vs enemy bumps: the same momentum trade as with the player, so a heavy charger
## bowls light enemies aside and a knocked-back enemy can knock into others. No damage.
func _handle_enemy_contacts() -> void:
	var count := enemies.size()
	for i: int in count:
		var a := enemies[i]
		if a.held or a.airborne() or a.attached() or a.hopping():
			continue
		for k: int in range(i + 1, count):
			var b := enemies[k]
			if b.held or b.airborne() or b.attached() or b.hopping():
				continue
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
	for e: Actors.Enemy in enemies:
		if e.attached():
			_unstick(e)
	p.hp = Actors.Player.MAX_HP
	arrows_left = quiver_size()
	stamina.refill()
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
		# The boss room is kept for the boss.
		if map.in_boss_room(idx % map.width, idx / map.width):
			continue
		var x := _cell_center(idx % map.width)
		var y := _cell_center(idx / map.width)
		var far_enough := Vector2(x - player.x, y - player.y).length() > MIN_SPAWN_DIST
		if far_enough and not GridPhysics.overlaps(map, x, y, def.radius, def.radius):
			enemies.append(Actors.Enemy.new(def, x, y))
			if def.swarm != null and _rng.randf() < def.swarm.chance * _tuning.swarm_chance_factor:
				_spawn_swarm(def, Vector2(x, y), _rng.randi_range(def.swarm.min_count, def.swarm.max_count) - 1)
			return


func _pick_def() -> EnemyDef:
	var only := def_by_id(_tuning.spawn_only)
	if only != null:
		return only
	var total := 0
	for def: EnemyDef in _defs:
		total += def.weight
	var roll := _rng.randi_range(0, total - 1)
	for def: EnemyDef in _defs:
		roll -= def.weight
		if roll < 0:
			return def
	return _defs[_defs.size() - 1]


## How high the hero is in a ledge hop (world px; 0 on the ground).
func hop_height() -> float:
	if ledge_hop < 0.0:
		return 0.0
	return sin(PI * clampf(ledge_hop / LEDGE_HOP_TIME, 0.0, 1.0)) * LEDGE_HOP_HEIGHT


## Pushing against a small cliff from the high side (TUNE "Hop down small cliffs") jumps
## you down to the lower ground past it. You can never climb back up that way: only stairs
## go up, so the hop shows which side is high.
func _check_ledge(dt: float, desired: Vector2, r: GridPhysics.MoveResult) -> void:
	var d := ledge_drop(player.x, player.y, desired)
	if not _tuning.ledge_hop or player.dash_timer > 0.0 or _hop_blocked() or (not r.hit_x and not r.hit_y) or d == Vector2.INF:
		_ledge_push = 0.0
		return
	_ledge_push += dt
	if _ledge_push < LEDGE_PUSH_TIME:
		return
	_ledge_push = 0.0
	hop_to(d)


## Starts a hop down a ledge to [param land] (world px).
func hop_to(land: Vector2) -> void:
	ledge_hop = 0.0
	_hop_from = Vector2(player.x, player.y)
	_hop_to = land
	cancel_charge()
	log_event("hero hopped down a ledge")


## Busy with something that rules out a hop (charging, staggered).
func _hop_blocked() -> bool:
	return player.holding or player.stagger > 0.0


## Where a hop from (x, y) steering [param desired] would land, or Vector2.INF if there is
## no small drop that way: up to [constant LEDGE_MAX_SPAN] cliff cells, then open ground one
## level below where you stand.
func ledge_drop(x: float, y: float, desired: Vector2) -> Vector2:
	if not map.outdoor or desired.length() < 1.0:
		return Vector2.INF
	var d := Vector2i(signi(roundi(desired.x)), 0) if absf(desired.x) > absf(desired.y) else Vector2i(0, signi(roundi(desired.y)))
	var cell := Vector2i(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))
	var here: int = map.tiers[cell.y * map.width + cell.x]
	for k: int in range(1, LEDGE_MAX_SPAN + 2):
		var at := cell + d * k
		var g := map.ground_at(at.x, at.y)
		if g == null:
			return Vector2.INF
		if g.walkable:
			# Small cliffs only: one level down.
			if k == 1 or map.tiers[at.y * map.width + at.x] != here - 1 or map.is_exit(at.x, at.y):
				return Vector2.INF
			var land := Vector2(x, y)
			if d.x != 0:
				land.x = (at.x + 0.5) * GridPhysics.TILE
			else:
				land.y = (at.y + 0.5) * GridPhysics.TILE
			if GridPhysics.overlaps(map, land.x, land.y, player.radius, player.radius):
				return Vector2.INF
			return land
		# Only rock you can jump over (not water).
		if not g.blocks_shots:
			return Vector2.INF
	return Vector2.INF


func _update_ledge_hop(dt: float) -> void:
	var p := player
	ledge_hop += dt
	var t := clampf(ledge_hop / LEDGE_HOP_TIME, 0.0, 1.0)
	var at := _hop_from.lerp(_hop_to, t)
	p.x = at.x
	p.y = at.y
	p.vx = 0.0
	p.vy = 0.0
	p.invulnerable -= dt
	p.cooldown -= dt
	p.dash_cooldown -= dt
	if t >= 1.0:
		ledge_hop = -1.0


## Walking speed multiplier at (x, y) going [param dir]: the ground type's speed (TUNE
## "Ground types change speed") times the hill (slower uphill, faster downhill).
func ground_speed(x: float, y: float, dir: Vector2) -> float:
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	var f := 1.0
	var g := map.ground_at(tx, ty)
	if g != null and _tuning.ground_speeds:
		f *= g.speed
	if _tuning.slope_speed > 0.0:
		f *= Terrain.slope_speed(dir, hill_slope(tx, ty), _tuning.slope_speed)
	return f


## Which way the ground rises at a cell (tiers per tile, x right, y up): only on bank
## pieces with TUNE "Hills: half-step pieces", else the smooth hills.
func hill_slope(tx: int, ty: int) -> Vector2:
	return map.bank_slope(tx, ty) if _tuning.hill_pieces else map.slope_at(tx, ty)


## Slippery ground (its "slide" attribute, e.g. mud) pulls bodies downhill by TUNE "Hills
## pull downhill"; most ground gives sure footing. World px/s.
func slope_drift(x: float, y: float) -> Vector2:
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	var g := map.ground_at(tx, ty)
	if g == null or g.slide <= 0.0 or _tuning.slope_pull <= 0.0:
		return Vector2.ZERO
	return -hill_slope(tx, ty) * _tuning.slope_pull * g.slide


func _cell_center(cell: int) -> float:
	return cell * GridPhysics.TILE + GridPhysics.TILE / 2.0



func def_by_id(id: String) -> EnemyDef:
	for def: EnemyDef in _defs:
		if def.id == id:
			return def
	return null


## Test spawner: puts an enemy a short way in front of the hero (or wherever there's room),
## held still for a moment so it doesn't strike at once. Null if there's no room.
func spawn_near_player(def: EnemyDef) -> Actors.Enemy:
	var p := player
	var ahead := p.aim if p.aim.length() > 0.01 else Vector2.RIGHT
	for dist: float in [48.0, 36.0, 64.0, 28.0]:
		for step: int in 8:
			# Straight ahead first, then fanning out to either side.
			var angle := floorf((step + 1) / 2.0) * (PI / 4.0) * (1.0 if step % 2 == 1 else -1.0)
			var spot := Vector2(p.x, p.y) + ahead.rotated(angle) * (dist + def.radius)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
			var e := Actors.Enemy.new(def, spot.x, spot.y)
			e.stun = 0.6
			e.face = (Vector2(p.x, p.y) - spot).normalized()
			enemies.append(e)
			# Swarm types come as a group, so you can test the swarm.
			if def.swarm != null:
				_spawn_swarm(def, spot, def.swarm.max_count - 1)
			return e
	return null


func clear_enemies() -> void:
	enemies.clear()
	_pending_spawns.clear()


## Hurts the player unless they are dashing or still invulnerable. True if that killed them
## (they respawn at the start).
## [param source] names the attacker in the event log.
func _hurt_player(damage: int, source: String = "hit") -> bool:
	var p := player
	# Nothing hurts the hero while a boss dies.
	if p.invulnerable > 0.0 or p.dash_timer > 0.0 or boss_fall != null:
		return false
	var hp_before := p.hp
	p.hp -= damage
	log_event("%s hero -%d, hp %d->%d" % [source, damage, hp_before, maxi(p.hp, 0)])
	p.invulnerable = INVULN_TIME
	shake = maxf(shake, 3.0)
	if p.hp <= 0:
		log_event("hero dies, respawns")
		_respawn_player()
		return true
	return false


## Throws the player away from [param from] (world point).
func _throw_player(from: Vector2, push: float) -> void:
	var p := player
	var away := Vector2(p.x, p.y) - from
	away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
	p.vx = away.x * push
	p.vy = away.y * push
	p.stagger = maxf(p.stagger, _tuning.stagger_time)


## Pushes the player along [param away] at no less than [param push] (keeps a faster bump).
func _knock_player(away: Vector2, push: float) -> void:
	if push <= 0.0:
		return
	var p := player
	var along := p.vx * away.x + p.vy * away.y
	if along < push:
		p.vx += away.x * (push - along)
		p.vy += away.y * (push - along)
	p.stagger = maxf(p.stagger, _tuning.stagger_time)


## An enemy that ran into the raised shield bounces off it, lighter ones further.
func _shove_off_shield(e: Actors.Enemy, away: Vector2) -> void:
	if e.def.immovable or _tuning.touch_knockback <= 0.0:
		return
	var push := _tuning.touch_knockback * (REFERENCE_MASS / e.def.mass)
	e.vx = away.x * push
	e.vy = away.y * push
	e.stun = maxf(e.stun, 0.2)
	if e.state == Actors.Enemy.State.DASH:
		e.state = Actors.Enemy.State.REST
		e.timer = REST_TIME


## Jumping enemies can't be hit in the air (unless tuned so).
func _hittable(e: Actors.Enemy) -> bool:
	return not e.hopping() and (not e.airborne() or _tuning.hit_jumpers_midair)


## True if armor takes a hit pushing the enemy along [param away] (the hit comes from the
## opposite way), because it lands inside the armored front.
func _armor_blocks(e: Actors.Enemy, away: Vector2) -> bool:
	return e.def.armor != null and not e.fusing() and Movement.in_arc(e.face, -away, e.def.armor.arc_degrees)


## A blocked hit: sparks and a shove, no damage and no element.
func _guard(e: Actors.Enemy, away: Vector2, knock: float) -> void:
	e.guard_flash = 0.15
	if not e.def.immovable:
		var push := _tuning.knockback * knock * ARMOR_PUSH * (REFERENCE_MASS / e.def.mass)
		e.vx = away.x * push
		e.vy = away.y * push
		e.stun = maxf(e.stun, 0.15)
	shake = maxf(shake, 1.0)


func _turn_toward_player(e: Actors.Enemy, dt: float) -> void:
	var to := Vector2(player.x - e.x, player.y - e.y)
	if to.length() < 0.01:
		return
	var step := deg_to_rad(e.def.armor.turn_speed * _tuning.armor_turn_factor) * dt
	e.face = e.face.rotated(clampf(e.face.angle_to(to), -step, step)).normalized()


## Walks at the player once they're in sight, otherwise wanders.
func _chase(e: Actors.Enemy, dt: float) -> void:
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	var speed := _move_speed(e)
	# Bosses always know where you are.
	if (d > CHASE_SIGHT and not e.def.boss) or d < 0.01:
		_wander(e, dt, speed)
		return
	e.vx = to.x / d * speed
	e.vy = to.y / d * speed


## The leap on the ground: waits for its cooldown and for the player to come in range, then
## crouches and takes off at where the player stands. True while it controls the enemy.
func _leap_ground(e: Actors.Enemy, dt: float) -> bool:
	var lp := e.def.leap
	e.leap_cooldown -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	match e.leap_state:
		Actors.Enemy.LeapState.READY:
			if e.leap_cooldown > 0.0 or to.length() > lp.jump_range:
				return false
			e.leap_state = Actors.Enemy.LeapState.CROUCH
			e.leap_time = 0.0
		Actors.Enemy.LeapState.CROUCH:
			e.leap_time += dt
			if e.leap_time >= lp.windup:
				e.leap_state = Actors.Enemy.LeapState.AIR
				e.leap_time = 0.0
				e.leap_from = Vector2(e.x, e.y)
				# Locks onto where the player is now, so moving or dashing away dodges it.
				e.leap_to = e.leap_from + to.limit_length(lp.jump_range * 1.25)
	e.vx = 0.0
	e.vy = 0.0
	if to.length() > 0.01:
		e.dir = to.normalized()
		e.facing_left = to.x < 0.0
	return true


func _leap_air(e: Actors.Enemy, dt: float) -> void:
	e.leap_time += dt
	var v := (e.leap_to - e.leap_from) / e.def.leap.air_time
	e.vx = v.x
	e.vy = v.y


## Comes down: whoever is under it gets hurt and thrown, shield or not.
func _land(e: Actors.Enemy) -> void:
	var lp := e.def.leap
	e.leap_state = Actors.Enemy.LeapState.READY
	e.leap_cooldown = lp.cooldown
	e.vx = 0.0
	e.vy = 0.0
	shake = maxf(shake, _tuning.screen_shake)
	var spot := Vector2(e.x, e.y)
	if (Vector2(player.x, player.y) - spot).length() > e.radius + player.radius + lp.land_radius:
		return
	if player.invulnerable <= 0.0 and player.dash_timer <= 0.0 and not _hurt_player(lp.damage, e.tag() + " landing"):
		_throw_player(spot, LANDING_PUSH)


## The fuse ran out: hurts the player (a raised shield stops it only if tuned so) and every
## other enemy in the blast, which can set off more of them.
func _burst(e: Actors.Enemy) -> void:
	var ex := e.def.explode
	var at := Vector2(e.x, e.y)
	blasts.append(Actors.Blast.new(at.x, at.y, ex.blast_radius))
	log_event("%s bursts" % e.tag())
	drop_loot(e.def, at)
	shake = maxf(shake, _tuning.screen_shake * 2.5)
	hitstop = maxf(hitstop, _tuning.hitstop)
	var to_player := Vector2(player.x, player.y) - at
	if to_player.length() <= ex.blast_radius + player.radius:
		var blocked := _tuning.shield_blocks_explosions and shield_blocks(-to_player)
		if blocked:
			_shield_hit(e.tag() + " blast")
			_throw_player(at, BLAST_PUSH * 0.5)
		elif player.invulnerable <= 0.0 and player.dash_timer <= 0.0:
			if not _hurt_player(ex.damage, e.tag() + " blast"):
				_throw_player(at, BLAST_PUSH)
	for other: Actors.Enemy in enemies:
		var to := Vector2(other.x, other.y) - at
		var d := to.length()
		if other == e or d > ex.blast_radius + other.radius:
			continue
		_hit(other, to / d if d > 0.01 else Vector2.RIGHT, ex.damage, 2.0, "none", e.tag() + " blast")



func boss_def() -> EnemyDef:
	for def: EnemyDef in _defs:
		if def.boss:
			return def
	return null


## Still fighting or still dying (the door stays shut until its death ceremony ends).
func boss_alive() -> bool:
	if boss_fall != null:
		return true
	# A boss stays in the list until the end of the frame it dies in.
	for e: Actors.Enemy in enemies:
		if e.def.boss:
			return true
	return false


## The boss waits in the upper part of the boss room, facing the door.
func _spawn_boss() -> void:
	var def := boss_def()
	if def == null or not map.has_boss_room():
		return
	var room := map.boss_room
	var x := _cell_center(room.position.x + room.size.x / 2) - GridPhysics.TILE / 2.0
	var y := _cell_center(room.position.y + room.size.y * 2 / 3)
	var e := Actors.Enemy.new(def, x, y)
	e.face = Vector2(0, -1)
	e.guarding = true
	e.home = Vector2(x, y)
	enemies.append(e)


## Once you step into the boss room the door locks behind you (tuning), until the boss is
## beaten or you end up outside it again (respawning after a death, or a TUNE jump).
func _update_boss_door() -> void:
	if not map.has_boss_room():
		return
	var alive := boss_alive()
	var tx := floori(player.x / GridPhysics.TILE)
	var ty := floori(player.y / GridPhysics.TILE)
	if map.door_locked:
		if not alive or not _tuning.boss_door_locks or not map.in_boss_room(tx, ty):
			map.door_locked = false
		return
	if not alive or not _tuning.boss_door_locks:
		return
	# Fully inside: past the door row, so the closing door can't trap the hero in the wall.
	if map.in_boss_room(tx, floori((player.y - player.radius) / GridPhysics.TILE)) and map.in_boss_room(tx, ty):
		map.door_locked = true
		shake = maxf(shake, _tuning.screen_shake * 1.5)


## A guarding enemy wakes up only while the player is in its area: a boss's room.
func _aggro(e: Actors.Enemy) -> bool:
	if e.def.boss and map.has_boss_room():
		return map.in_boss_room(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	return Vector2(player.x - e.home.x, player.y - e.home.y).length() < CHASE_SIGHT


## Walks back to its spot and waits there, facing the way the player would come in.
func _return_home(e: Actors.Enemy) -> void:
	var to := e.home - Vector2(e.x, e.y)
	e.fist_state = Actors.Enemy.FistState.READY
	e.shaking = 0.0
	if to.length() < 2.0:
		e.vx = 0.0
		e.vy = 0.0
		return
	var speed := _move_speed(e)
	e.vx = to.x / to.length() * speed
	e.vy = to.y / to.length() * speed


func _move_speed(e: Actors.Enemy) -> float:
	if e.shelled():
		return e.def.speed * e.def.shell.speed_factor
	return e.def.speed


## The shell takes the hit: it flashes and cracks, and breaks off once its hp runs out.
func _hit_shell(e: Actors.Enemy, damage: int) -> void:
	e.shell_hp -= damage
	e.flash = 0.1
	e.guard_flash = 0.12
	shake = maxf(shake, 1.0)
	if e.shell_hp > 0:
		return
	e.shell_hp = 0
	_scatter_chunks(e, 18, 1.0)
	e.fist_state = Actors.Enemy.FistState.READY
	e.stun = 0.8
	e.vx = 0.0
	e.vy = 0.0
	if e.def.burst != null:
		e.burst_cooldown = e.def.burst.every * 0.5
	shake = maxf(shake, _tuning.screen_shake * 3.0)
	hitstop = maxf(hitstop, _tuning.hitstop * 2.0)


func _scatter_chunks(e: Actors.Enemy, count: int, power: float) -> void:
	for i: int in count:
		var a := TAU * i / count + _rng.randf_range(-0.3, 0.3)
		var speed := _rng.randf_range(40.0, 120.0) * power
		var at := Vector2(e.x, e.y) + Vector2(cos(a), sin(a)) * e.radius * 0.6
		chunks.append(Actors.Chunk.new(at.x, at.y, Vector2(cos(a), sin(a)) * speed,
			_rng.randf_range(40.0, 110.0) * power, _rng.randi_range(2, 4)))


func _update_chunks(dt: float) -> void:
	var live: Array[Actors.Chunk] = []
	for c: Actors.Chunk in chunks:
		c.age += dt
		c.x += c.vx * dt
		c.y += c.vy * dt
		c.vz -= 400.0 * dt
		c.z = maxf(0.0, c.z + c.vz * dt)
		if c.z <= 0.0:
			# Rolls to a stop once it has landed.
			c.vx *= maxf(0.0, 1.0 - dt * 6.0)
			c.vy *= maxf(0.0, 1.0 - dt * 6.0)
		if c.age < Actors.Chunk.DURATION:
			live.append(c)
	chunks = live


## The fist: winds up while tracking the player, then punches out along that line. True
## while it holds the enemy still.
func _update_fist(e: Actors.Enemy, dt: float) -> bool:
	var f := e.def.fist
	if f == null or not e.in_phase(f.phase):
		e.fist_state = Actors.Enemy.FistState.READY
		return false
	var to := Vector2(player.x - e.x, player.y - e.y)
	match e.fist_state:
		Actors.Enemy.FistState.READY:
			e.fist_cooldown -= dt
			if e.fist_cooldown > 0.0 or to.length() - e.radius - player.radius > f.reach + f.size:
				return false
			e.fist_state = Actors.Enemy.FistState.WINDUP
			e.fist_time = 0.0
			e.fist_landed = false
			if to.length() > 0.01:
				e.fist_dir = to.normalized()
		Actors.Enemy.FistState.WINDUP:
			e.fist_time += dt
			if to.length() > 0.01:
				e.fist_dir = to.normalized()
			if e.fist_time >= f.windup:
				e.fist_state = Actors.Enemy.FistState.SWING
				e.fist_time = 0.0
		Actors.Enemy.FistState.SWING:
			e.fist_time += dt
			if not e.fist_landed:
				var fp := e.fist_pos()
				if (Vector2(player.x, player.y) - fp).length() <= f.size * 0.5 + player.radius + 1.0:
					e.fist_landed = true
					_fist_hits_player(e)
			if e.fist_time >= f.swing_time:
				e.fist_state = Actors.Enemy.FistState.READY
				e.fist_cooldown = f.cooldown
	e.vx = 0.0
	e.vy = 0.0
	if absf(e.fist_dir.x) > 0.1:
		e.facing_left = e.fist_dir.x < 0.0
	return true


func _fist_hits_player(e: Actors.Enemy) -> void:
	var f := e.def.fist
	var from := Vector2(e.x - player.x, e.y - player.y)
	shake = maxf(shake, _tuning.screen_shake * 1.5)
	if _tuning.shield_blocks_fist and shield_blocks(from):
		_shield_hit(e.tag() + " fist")
		_throw_player(Vector2(e.x, e.y), f.knockback * 0.6)
		return
	if player.invulnerable > 0.0 or player.dash_timer > 0.0:
		return
	if not _hurt_player(f.damage, e.tag() + " fist"):
		_throw_player(Vector2(e.x, e.y), f.knockback)


func _update_shooter(e: Actors.Enemy, dt: float) -> void:
	var sh := e.def.shooter
	if not e.in_phase(sh.phase) or e.shaking > 0.0 or e.fist_state != Actors.Enemy.FistState.READY:
		return
	e.shot_cooldown -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	if e.shot_cooldown > 0.0 or d > sh.shot_range or d < 0.01:
		return
	var dir := to / d
	var shot := Actors.Shot.new(e.x + dir.x * e.radius, e.y + dir.y * e.radius, dir, sh.speed, sh.shot_range * 1.3)
	shot.damage = sh.damage
	shot.source = e.tag() + " ball"
	shot.size = sh.size
	shots.append(shot)
	e.shot_cooldown = sh.cooldown


## Moves shots in small steps. The shield stops one coming from in front.
func _update_shots(dt: float) -> void:
	var live: Array[Actors.Shot] = []
	for b: Actors.Shot in shots:
		b.age += dt
		var travel := minf(b.speed * dt, b.range_left)
		while travel > 0.0 and not b.done:
			var step := minf(ARROW_STEP, travel)
			travel -= step
			b.range_left -= step
			b.x += b.dir.x * step
			b.y += b.dir.y * step
			if map.blocks_flight(floori(b.x / GridPhysics.TILE), floori(b.y / GridPhysics.TILE)):
				b.done = true
				break
			if Vector2(player.x - b.x, player.y - b.y).length() <= b.size + player.radius:
				b.done = true
				if shield_blocks(-b.dir):
					_shield_hit(b.source)
				elif player.invulnerable <= 0.0 and player.dash_timer <= 0.0:
					_hurt_player(b.damage, b.source)
			if b.range_left <= 0.0:
				b.done = true
		if not b.done:
			live.append(b)
	shots = live


## Every so often it stops, shakes (the tell), then bursts out a handful of minions. True
## while it is shaking.
func _update_burst(e: Actors.Enemy, dt: float) -> bool:
	var b := e.def.burst
	if b == null or not e.in_phase(b.phase):
		return false
	if e.shaking > 0.0:
		e.shaking -= dt
		e.vx = 0.0
		e.vy = 0.0
		if e.shaking <= 0.0:
			_burst_minions(e)
		return true
	e.burst_cooldown -= dt
	if e.burst_cooldown > 0.0 or e.fist_state != Actors.Enemy.FistState.READY:
		return false
	if minion_count(e) >= _minion_cap(e):
		# Full house: check again in a moment instead of bursting out nothing.
		e.burst_cooldown = minf(b.every, 1.0)
		return false
	e.shaking = b.shake
	e.burst_cooldown = b.every
	return true


func _burst_minions(e: Actors.Enemy) -> void:
	var b := e.def.burst
	var count := mini(_rng.randi_range(b.min_count, b.max_count), _minion_cap(e) - minion_count(e))
	if count <= 0:
		return
	var start := _rng.randf() * TAU
	for i: int in count:
		var def := def_by_id(b.minions[_rng.randi_range(0, b.minions.size() - 1)])
		if def == null:
			continue
		var dir := Vector2.RIGHT.rotated(start + TAU * i / count)
		var spot := Vector2(e.x, e.y) + dir * (e.radius + def.radius + 1.0)
		if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
			spot = Vector2(e.x, e.y) + dir * (e.radius * 0.5)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
		var m := Actors.Enemy.new(def, spot.x, spot.y)
		m.vx = dir.x * MINION_LAUNCH
		m.vy = dir.y * MINION_LAUNCH
		m.stun = 0.35
		m.summoner = e.uid
		enemies.append(m)
	shake = maxf(shake, _tuning.screen_shake * 2.0)


## How many minions [param e] burst out are still around.
func minion_count(e: Actors.Enemy) -> int:
	var n := 0
	for m: Actors.Enemy in enemies:
		if m.summoner == e.uid:
			n += 1
	return n


## A boss keeps at most this many minions alive (TUNE); other enemies have no cap.
func _minion_cap(e: Actors.Enemy) -> int:
	return _tuning.boss_max_minions if e.def.boss else 1000


## The boss died: the room freezes and its death ceremony starts (see [Actors.BossFall]).
func _start_boss_fall(e: Actors.Enemy) -> void:
	boss_fall = Actors.BossFall.new(e, _tuning.boss_death_time)
	log_event("%s falls" % e.tag())
	shots.clear()
	hitstop = maxf(hitstop, 0.25)
	shake = maxf(shake, _tuning.screen_shake * 4.0)
	var d := boss_fall.duration
	for other: Actors.Enemy in enemies:
		if other == e:
			continue
		if other.summoner == e.uid:
			other.held = true
			# They collapse one after another while it melts.
			other.collapse_at = _rng.randf_range(0.4, 0.85) * d
		elif map.in_boss_room(floori(other.x / GridPhysics.TILE), floori(other.y / GridPhysics.TILE)):
			other.held = true


## Explosions ripple across the dying boss, faster and faster, then it melts while its
## minions collapse. At the end it leaves its corpse and the room comes back to life.
func _update_boss_fall(dt: float) -> void:
	var bf := boss_fall
	if bf == null:
		return
	bf.age += dt
	bf.flash -= dt
	var t := bf.progress()
	if t < Actors.BossFall.POPS_UNTIL:
		bf.next_pop -= dt
		if bf.next_pop <= 0.0:
			bf.next_pop = lerpf(0.28, 0.07, t / Actors.BossFall.POPS_UNTIL) * bf.duration / 3.5
			# A second one at once as the ripple builds up.
			for _k: int in 1 + int(t > 0.25) + int(t > 0.45):
				_boss_pop(bf)
	var collapsing: Array[Actors.Enemy] = []
	for m: Actors.Enemy in enemies:
		if m.collapse_at >= 0.0 and (bf.age >= m.collapse_at or t >= 1.0):
			collapsing.append(m)
	for m: Actors.Enemy in collapsing:
		_collapse(m)
	if t < 1.0:
		return
	if bf.def.corpse_path != "":
		corpses.append(Actors.Corpse.new(bf.x, bf.y, bf.def, bf.facing_left))
	drop_loot(bf.def, Vector2(bf.x, bf.y))
	for m: Actors.Enemy in enemies:
		m.held = false
	log_event("%s collapses" % bf.tag)
	shake = maxf(shake, _tuning.screen_shake * 2.0)
	boss_fall = null


## One explosion somewhere on the dying boss's body (only for show: it hurts nobody).
func _boss_pop(bf: Actors.BossFall) -> void:
	var r := bf.def.radius
	var at := Vector2(bf.x + _rng.randf_range(-r, r) * 0.85, bf.y + _rng.randf_range(-r * 0.8, r * 0.5))
	var pop := Actors.Blast.new(at.x, at.y, _rng.randf_range(r * 0.3, r * 0.55))
	pop.light = 0.35
	blasts.append(pop)
	bf.flash = 0.04
	shake = maxf(shake, _tuning.screen_shake * 2.0)


## A minion of a dead boss dies on the spot with the usual death effect.
func _collapse(m: Actors.Enemy) -> void:
	enemies.erase(m)
	deaths.append(Actors.Death.new(m.x, m.y, m.def, m.facing_left))
	log_event("%s collapses" % m.tag())


## Without the ceremony a dead boss's minions still die with it.
func _kill_minions(uid: int) -> void:
	var minions: Array[Actors.Enemy] = []
	for m: Actors.Enemy in enemies:
		if m.summoner == uid:
			minions.append(m)
	for m: Actors.Enemy in minions:
		_collapse(m)


## Puts the hero in the corridor just outside the boss room's door (dev shortcut).
func go_to_boss_door() -> void:
	if not map.has_boss_room() or map.door_cells.is_empty():
		return
	var door: int = map.door_cells[map.door_cells.size() - 1]
	player.x = float((door % map.width) * GridPhysics.TILE)
	player.y = _cell_center(door / map.width - 2)
	player.vx = 0.0
	player.vy = 0.0
	player.aim = Vector2(0, 1)
	camera = Vector2(player.x, player.y)



## Targets for auto-aim: not mid-jump (unless tuned) and not stuck on the hero.
func _targetable(e: Actors.Enemy) -> bool:
	return _hittable(e) and not e.attached()


## Packs [param count] more of a swarm around [param at], each on open floor.
func _spawn_swarm(def: EnemyDef, at: Vector2, count: int) -> void:
	for _i: int in count:
		for _attempt: int in 8:
			var spot := at + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(def.radius * 2.0, 28.0)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
			var m := Actors.Enemy.new(def, spot.x, spot.y)
			m.stun = 0.3
			enemies.append(m)
			break


## How much of the hero's speed is left with clingers on: each takes its share, down to the
## tuned cap.
func cling_slow_factor() -> float:
	var slow := 0.0
	for e: Actors.Enemy in enemies:
		if e.attached():
			slow += e.def.cling.slow * _tuning.cling_slow_factor
	return 1.0 - minf(slow, _tuning.cling_max_slow)


func clinger_count() -> int:
	var n := 0
	for e: Actors.Enemy in enemies:
		if e.attached():
			n += 1
	return n


## A clinger on the ground: waits until the player is close, tenses (the tell), then shoots
## at them. True while it controls the enemy.
func _cling_ground(e: Actors.Enemy, dt: float) -> bool:
	var c := e.def.cling
	var to := Vector2(player.x - e.x, player.y - e.y)
	match e.cling_state:
		Actors.Enemy.ClingState.READY:
			e.cling_cooldown -= dt
			if e.cling_cooldown > 0.0 or to.length() > c.aggro_range:
				return false
			e.cling_state = Actors.Enemy.ClingState.AIM
			e.cling_time = 0.0
			e.vx = 0.0
			e.vy = 0.0
		Actors.Enemy.ClingState.AIM:
			e.cling_time += dt
			e.vx = 0.0
			e.vy = 0.0
			if e.cling_time >= c.aim:
				e.cling_state = Actors.Enemy.ClingState.FLY
				e.cling_time = 0.0
				e.cling_dir = to.normalized() if to.length() > 0.01 else Vector2.RIGHT
		Actors.Enemy.ClingState.FLY:
			e.cling_time += dt
			e.vx = e.cling_dir.x * c.launch_speed
			e.vy = e.cling_dir.y * c.launch_speed
			var reach := e.radius + player.radius + 2.0
			if to.length() <= reach:
				if _tuning.shield_blocks_clingers and shield_blocks(-to):
					_shield_hit(e.tag() + " leap")
					e.vx = -e.cling_dir.x * c.launch_speed * 0.5
					e.vy = -e.cling_dir.y * c.launch_speed * 0.5
					_unstick(e)
				elif player.dash_timer <= 0.0:
					_attach(e)
			elif e.cling_time > (c.aggro_range * 1.6) / c.launch_speed:
				_unstick(e)
	if absf(to.x) > 0.1:
		e.facing_left = to.x < 0.0
	return true


## Keeps a clinger on the hero, wobbling a little.
## Sticks a clinger on the hero on the side it touched them.
func _attach(e: Actors.Enemy) -> void:
	var away := Vector2(e.x - player.x, e.y - player.y)
	e.cling_state = Actors.Enemy.ClingState.ATTACHED
	e.cling_angle = away.angle() if away.length() > 0.01 else 0.0
	e.cling_spin = _rng.randf_range(0.7, 1.6) * (1.0 if _rng.randf() < 0.5 else -1.0)
	e.cling_height = _rng.randf_range(-3.0, 7.0)
	e.stun = 0.0
	e.grip = full_grip(e)
	log_event("%s sticks, grip %d, hp %d" % [e.tag(), e.grip, e.hp])
	_stick(e)


## Keeps a clinger on the hero, crawling around them on a flattened ring (so it passes
## behind and in front), bobbing up and down their body and now and then turning back.
func _stick(e: Actors.Enemy, dt: float = 0.0) -> void:
	e.cling_angle = wrapf(e.cling_angle + e.cling_spin * dt, -PI, PI)
	if _rng.randf() < dt * 0.4:
		e.cling_spin = -e.cling_spin
	var ring := player.radius + e.radius * 0.6 + 1.0
	var phase := e.cling_spin * 3.0 + e.cling_height
	var bob := e.cling_height + 1.5 * sin(time * 6.0 + phase)
	var around := Vector2(cos(e.cling_angle) * ring, sin(e.cling_angle) * ring * 0.5)
	e.cling_offset = around + Vector2(0.0, bob)
	e.x = player.x + e.cling_offset.x
	e.y = player.y + e.cling_offset.y
	e.vx = 0.0
	e.vy = 0.0
	# Faces the way it crawls: across the front that's sideways one way, behind the other.
	var heading := -sin(e.cling_angle) * e.cling_spin
	if absf(heading) > 0.05:
		e.facing_left = heading < 0.0


## Lets go (thrown off, blocked or missed): back to the ground for a moment before it can try
## again.
func _unstick(e: Actors.Enemy) -> void:
	e.cling_state = Actors.Enemy.ClingState.READY
	e.cling_cooldown = e.def.cling.cooldown if e.def.cling != null else 0.0
	e.stun = maxf(e.stun, 0.3)


## A clinger's grip on a fresh stick: its data value plus the TUNE bonus.
func full_grip(e: Actors.Enemy) -> int:
	if e.def.cling == null:
		return 0
	return maxi(1, e.def.cling.grip + _tuning.cling_grip_bonus)


## A dash tears [param power] grip off every clinger, never hurting them; the ones whose grip
## runs out jump off (and the dash strike leaves them alone).
func loosen_clingers(power: int) -> void:
	for e: Actors.Enemy in enemies:
		if not e.attached():
			continue
		var before := e.grip
		e.grip = maxi(0, e.grip - power)
		e.flash = 0.08
		log_event("dash: %s grip %d->%d%s" % [e.tag(), before, e.grip, ", jumps off" if e.grip == 0 else ""])
		if e.grip <= 0:
			_jump_off(e, e.cling_offset)
			player.dash_hits.append(e)


## [param damage] points on one clinger: they wear its grip down first, and only what's left
## hurts it. Once the grip is gone it jumps off along [param away].
func _wear_grip(e: Actors.Enemy, damage: int, away: Vector2) -> void:
	var on_grip := mini(damage, e.grip)
	var grip_before := e.grip
	var hp_before := e.hp
	e.grip -= on_grip
	e.hp -= damage - on_grip
	e.flash = 0.12
	var line := "%s hit %d: grip %d->%d" % [e.tag(), damage, grip_before, e.grip]
	if e.hp != hp_before:
		line += ", hp %d->%d" % [hp_before, e.hp]
	log_event(line + (", jumps off" if e.grip <= 0 else ""))
	if e.grip <= 0:
		_jump_off(e, away)


## A swing's damage on the clingers: each point goes to one of them, weakest first (going
## around again if there are more points than clingers), so they're chipped off one at a
## time. With [param every_clinger] each one takes all of it. True if any was hit.
func _hit_clingers(damage: int, every_clinger: bool = false) -> bool:
	var stuck: Array[Actors.Enemy] = []
	for e: Actors.Enemy in enemies:
		if e.attached():
			stuck.append(e)
	if stuck.is_empty():
		return false
	var points: Array[int] = []
	points.resize(stuck.size())
	if every_clinger:
		points.fill(damage)
	else:
		stuck.sort_custom(func(a: Actors.Enemy, b: Actors.Enemy) -> bool: return a.grip + a.hp < b.grip + b.hp)
		points.fill(0)
		for i: int in damage:
			points[i % stuck.size()] += 1
	for i: int in stuck.size():
		if points[i] > 0:
			_wear_grip(stuck[i], points[i], stuck[i].cling_offset)
	return true


## Grip gone: the clinger always jumps off the hero along [param away], in a little arc, and
## lands on the ground (dying there if it took a killing hit).
func _jump_off(e: Actors.Enemy, away: Vector2) -> void:
	var out := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
	e.cling_state = Actors.Enemy.ClingState.HOP
	e.hop_time = 0.0
	e.vx = out.x * HOP_SPEED
	e.vy = out.y * HOP_SPEED
	if absf(out.x) > 0.1:
		e.facing_left = out.x < 0.0


## Flying off the hero: slides outward until it lands, then sits stunned a moment.
func _hop(e: Actors.Enemy, dt: float) -> void:
	e.hop_time += dt
	var t := minf(1.0, e.hop_time / HOP_TIME)
	e.hop_height = sin(PI * t) * HOP_HEIGHT
	var r := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, e.vx * dt, e.vy * dt)
	e.x = r.x
	e.y = r.y
	if t >= 1.0:
		e.hop_height = 0.0
		_unstick(e)
		e.vx *= 0.3
		e.vy *= 0.3
		e.stun = maxf(e.stun, 0.4)


# ------------------------------------------------------------------ drops

## What the hero has and has room for, as [Loot] sees it.
func loot_need() -> Loot.Need:
	return Loot.Need.new(player.hp, Actors.Player.MAX_HP, arrows_left, quiver_size())


## Rolls what a beaten enemy drops (see [Loot]) and pops it out of the body at [param at]:
## each pickup flies off in its own direction, spread around, and bounces to a stop.
func drop_loot(def: EnemyDef, at: Vector2) -> void:
	var got := Loot.roll(def, loot_need(), pickup_defs, _tuning.drop_rate_factor, _tuning.drop_need_boost, _rng)
	var start := _rng.randf() * TAU
	for i: int in got.size():
		var angle := start + TAU * i / got.size() + _rng.randf_range(-0.4, 0.4)
		var speed := _rng.randf_range(28.0, 46.0) + 6.0 * def.scale
		var height := def.radius * 0.8
		pickups.append(Actors.Pickup.new(got[i], at.x, at.y, Vector2.from_angle(angle) * speed, height, _rng.randf_range(85.0, 110.0)))
		log_event("%s drops %s" % [def.id, got[i].id])


func _update_pickups(dt: float) -> void:
	var p := player
	var live: Array[Actors.Pickup] = []
	for k: Actors.Pickup in pickups:
		k.age += dt
		if not k.landed:
			var r := GridPhysics.move(map, k.x, k.y, 2.0, 2.0, k.vx * dt, k.vy * dt)
			k.x = r.x
			k.y = r.y
			if r.hit_x:
				k.vx = -k.vx * 0.5
			if r.hit_y:
				k.vy = -k.vy * 0.5
			k.vz -= PICKUP_GRAVITY * dt
			k.z += k.vz * dt
			if k.z <= 0.0:
				k.z = 0.0
				if absf(k.vz) < PICKUP_SETTLE:
					k.landed = true
					k.vx = 0.0
					k.vy = 0.0
				else:
					# Bounce, lower each time, and slow down along the floor.
					k.vz = -k.vz * 0.4
					k.vx *= 0.55
					k.vy *= 0.55
		if _tuning.pickup_lifetime > 0.0 and k.age >= _tuning.pickup_lifetime:
			log_event("%s fades" % k.def.id)
			continue
		var close := Vector2(k.x - p.x, k.y - p.y).length() <= p.radius + PICKUP_REACH
		if close and k.age >= PICKUP_DELAY and k.z < 4.0 and _collect(k):
			continue
		live.append(k)
	pickups = live


## Takes a pickup if the hero has room for what it gives. False leaves it on the floor.
func _collect(k: Actors.Pickup) -> bool:
	var p := player
	var heal := mini(k.def.heal, Actors.Player.MAX_HP - p.hp)
	var more := mini(k.def.arrows, quiver_size() - arrows_left)
	if heal <= 0 and more <= 0:
		return false
	p.hp += heal
	arrows_left += more
	if heal > 0:
		log_event("hero picks up %s, hp %d->%d" % [k.def.id, p.hp - heal, p.hp])
		gains.append(Actors.Gain.new(p.x, p.y + 10.0, "+%d" % heal, true))
	if more > 0:
		log_event("hero picks up %s, arrows %d->%d" % [k.def.id, arrows_left - more, arrows_left])
		gains.append(Actors.Gain.new(p.x, p.y + 10.0, "+%d" % more, false))
	return true


## Fills the quiver (gear screen and respawn).
func refill_quiver() -> void:
	arrows_left = quiver_size()


# ------------------------------------------------------------------ fists

## Nothing in hand: a short jab at whatever is in reach in front, clingers included. It can't
## charge (Fists have no charge levels).
func _punch() -> void:
	var p := player
	var dir := _attack_dir()
	var reach := _tuning.attack_range * weapon.reach
	slashes.append(Actors.Slash.new(p.x, p.y, dir, PUNCH_ARC, reach))
	var landed := false
	for e: Actors.Enemy in enemies:
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if not e.attached():
			if d > reach + e.radius or (d > 4.0 and not Movement.in_arc(dir, to, PUNCH_ARC)):
				continue
		_punch_hit(e, to / d if d > 0.01 else dir, weapon.swing.knockback, "punch")
		landed = true
	if landed:
		_impact(0.5)


## A punch does only TUNE "Punch damage" (a fraction of a hit). Fractions add up on each
## enemy, so every few punches take off a whole hit point.
func _punch_hit(e: Actors.Enemy, away: Vector2, knock: float, source: String) -> void:
	e.chip += _tuning.punch_damage
	var damage := floori(e.chip + 0.0001)
	e.chip -= damage
	if damage > 0:
		_hit(e, away, damage, knock, "none", source)
		return
	if not _hittable(e) or e.attached():
		return
	# Too weak to hurt yet: it still flinches.
	e.flash = 0.06
	log_event("%s %s (%d%% of a hit)" % [source, e.tag(), roundi(e.chip * 100.0)])
	if not e.def.immovable:
		var push := _tuning.knockback * knock * 0.5 * (REFERENCE_MASS / e.def.mass)
		e.vx = away.x * push
		e.vy = away.y * push
