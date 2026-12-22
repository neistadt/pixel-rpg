class_name Clingers
extends RefCounted
## Clinger enemies (swarm pips): leaping onto the hero, crawling around them and slowing
## them, losing grip to hits and dashes, and hopping off. They are ordinary entries of
## [member GameWorld.enemies] with [member EnemyDef.cling] data.

## A clinger jumping off the hero: how long the hop lasts, how high and how fast it goes.
const HOP_TIME := 0.35
const HOP_HEIGHT := 8.0
const HOP_SPEED := 90.0


## How much of the hero's speed is left with clingers on: each takes its share, down to the
## tuned cap.
static func slow_factor(w: GameWorld) -> float:
	var slow := 0.0
	for e: Actors.Enemy in w.enemies:
		if e.attached():
			slow += e.def.cling.slow * w.tuning().cling_slow_factor
	return 1.0 - minf(slow, w.tuning().cling_max_slow)


static func count(w: GameWorld) -> int:
	var n := 0
	for e: Actors.Enemy in w.enemies:
		if e.attached():
			n += 1
	return n


## A clinger on the ground: waits until the player is close, tenses (the tell), then shoots
## at them. True while it controls the enemy.
static func ground(w: GameWorld, e: Actors.Enemy, dt: float) -> bool:
	var c := e.def.cling
	var to := Vector2(w.player.x - e.x, w.player.y - e.y)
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
				w.sound("hop")
				e.cling_time = 0.0
				e.cling_dir = to.normalized() if to.length() > 0.01 else Vector2.RIGHT
		Actors.Enemy.ClingState.FLY:
			e.cling_time += dt
			e.vx = e.cling_dir.x * c.launch_speed
			e.vy = e.cling_dir.y * c.launch_speed
			var reach := e.radius + w.player.radius + 2.0
			if to.length() <= reach:
				if w.tuning().shield_blocks_clingers and w.shield_blocks(-to):
					w.shield_hit(e.tag() + " leap")
					e.vx = -e.cling_dir.x * c.launch_speed * 0.5
					e.vy = -e.cling_dir.y * c.launch_speed * 0.5
					unstick(w, e)
				elif w.player.dash_timer <= 0.0:
					attach(w, e)
			elif e.cling_time > (c.aggro_range * 1.6) / c.launch_speed:
				unstick(w, e)
	if absf(to.x) > 0.1:
		e.facing_left = to.x < 0.0
	return true


## Sticks a clinger on the hero on the side it touched them.
static func attach(w: GameWorld, e: Actors.Enemy) -> void:
	var away := Vector2(e.x - w.player.x, e.y - w.player.y)
	e.cling_state = Actors.Enemy.ClingState.ATTACHED
	e.cling_angle = away.angle() if away.length() > 0.01 else 0.0
	e.cling_spin = w.rng().randf_range(0.7, 1.6) * (1.0 if w.rng().randf() < 0.5 else -1.0)
	e.cling_height = w.rng().randf_range(-3.0, 7.0)
	e.stun = 0.0
	e.grip = full_grip(w, e)
	w.log_event("%s sticks, grip %d, hp %d" % [e.tag(), e.grip, e.hp])
	stick(w, e)


## Keeps a clinger on the hero, crawling around them on a flattened ring (so it passes
## behind and in front), bobbing up and down their body and now and then turning back.
static func stick(w: GameWorld, e: Actors.Enemy, dt: float = 0.0) -> void:
	e.cling_angle = wrapf(e.cling_angle + e.cling_spin * dt, -PI, PI)
	if w.rng().randf() < dt * 0.4:
		e.cling_spin = -e.cling_spin
	var ring := w.player.radius + e.radius * 0.6 + 1.0
	var phase := e.cling_spin * 3.0 + e.cling_height
	var bob := e.cling_height + 1.5 * sin(w.time * 6.0 + phase)
	var around := Vector2(cos(e.cling_angle) * ring, sin(e.cling_angle) * ring * 0.5)
	e.cling_offset = around + Vector2(0.0, bob)
	e.x = w.player.x + e.cling_offset.x
	e.y = w.player.y + e.cling_offset.y
	e.vx = 0.0
	e.vy = 0.0
	# Faces the way it crawls: across the front that's sideways one way, behind the other.
	var heading := -sin(e.cling_angle) * e.cling_spin
	if absf(heading) > 0.05:
		e.facing_left = heading < 0.0


## Lets go (thrown off, blocked or missed): back to the ground for a moment before it can try
## again.
static func unstick(w: GameWorld, e: Actors.Enemy) -> void:
	e.cling_state = Actors.Enemy.ClingState.READY
	e.cling_cooldown = e.def.cling.cooldown if e.def.cling != null else 0.0
	e.stun = maxf(e.stun, 0.3)


## A clinger's grip on a fresh stick: its data value plus the TUNE bonus.
static func full_grip(w: GameWorld, e: Actors.Enemy) -> int:
	if e.def.cling == null:
		return 0
	return maxi(1, e.def.cling.grip + w.tuning().cling_grip_bonus)


## A dash tears [param power] grip off every clinger, never hurting them; the ones whose grip
## runs out jump off (and the dash strike leaves them alone).
static func loosen(w: GameWorld, power: int) -> void:
	for e: Actors.Enemy in w.enemies:
		if not e.attached():
			continue
		var before := e.grip
		e.grip = maxi(0, e.grip - power)
		e.flash = 0.08
		w.log_event("dash: %s grip %d->%d%s" % [e.tag(), before, e.grip, ", jumps off" if e.grip == 0 else ""])
		if e.grip <= 0:
			jump_off(w, e, e.cling_offset)
			w.player.dash_hits.append(e)


## [param damage] points on one clinger: they wear its grip down first, and only what's left
## hurts it. Once the grip is gone it jumps off along [param away].
static func wear_grip(w: GameWorld, e: Actors.Enemy, damage: int, away: Vector2) -> void:
	var on_grip := mini(damage, e.grip)
	var grip_before := e.grip
	var hp_before := e.hp
	e.grip -= on_grip
	e.hp -= damage - on_grip
	e.flash = 0.12
	var line := "%s hit %d: grip %d->%d" % [e.tag(), damage, grip_before, e.grip]
	if e.hp != hp_before:
		line += ", hp %d->%d" % [hp_before, e.hp]
	w.log_event(line + (", jumps off" if e.grip <= 0 else ""))
	if e.grip <= 0:
		jump_off(w, e, away)


## A swing's damage on the clingers: each point goes to one of them, weakest first (going
## around again if there are more points than clingers), so they're chipped off one at a
## time. With [param every_clinger] each one takes all of it. True if any was hit.
static func hit(w: GameWorld, damage: int, every_clinger: bool = false) -> bool:
	var stuck: Array[Actors.Enemy] = []
	for e: Actors.Enemy in w.enemies:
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
			wear_grip(w, stuck[i], points[i], stuck[i].cling_offset)
	return true


## Grip gone: the clinger always jumps off the hero along [param away], in a little arc, and
## lands on the ground (dying there if it took a killing hit).
static func jump_off(w: GameWorld, e: Actors.Enemy, away: Vector2) -> void:
	var out := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
	e.cling_state = Actors.Enemy.ClingState.HOP
	w.sound("hop")
	e.hop_time = 0.0
	e.vx = out.x * HOP_SPEED
	e.vy = out.y * HOP_SPEED
	if absf(out.x) > 0.1:
		e.facing_left = out.x < 0.0


## Flying off the hero: slides outward until it lands, then sits stunned a moment.
static func hop(w: GameWorld, e: Actors.Enemy, dt: float) -> void:
	e.hop_time += dt
	var t := minf(1.0, e.hop_time / HOP_TIME)
	e.hop_height = sin(PI * t) * HOP_HEIGHT
	var r := GridPhysics.move(w.map, e.x, e.y, e.radius, e.radius, e.vx * dt, e.vy * dt)
	e.x = r.x
	e.y = r.y
	if t >= 1.0:
		e.hop_height = 0.0
		unstick(w, e)
		e.vx *= 0.3
		e.vy *= 0.3
		e.stun = maxf(e.stun, 0.4)
