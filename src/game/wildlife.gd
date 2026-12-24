class_name Wildlife
extends RefCounted
## Animals: grazing, running away (alone or as a herd), warning the hero off, hunting them, and
## their attacks. They are ordinary entries of [member GameWorld.enemies] with
## [member EnemyDef.wild] data; where they turn up is up to [Habitat].

## Higher up than this (px) nothing on the ground reaches an animal, nor it them.
const OUT_OF_REACH := 10.0
## How far (px) a calm animal strays from its home or its herd.
const ROAM := 56.0
## Looks for water or tall grass to run to this many tiles around.
const REFUGE_TILES := 9
## Animals are heard at full volume this close, and not at all [constant HEARD] px farther.
const LOUD := 60.0
const HEARD := 200.0
## Seconds between picking another way around what is in front.
const STEER := 0.2
## After running this long it may calm down or hide.
const RUN_AT_LEAST := 0.7
## Coming out of the sand takes this long (s).
const EMERGE := 0.7
## The hero is in among those buried: this near the middle of their ring, or to one of them (px).
const AMBUSH := 48.0
const STEPPED_ON := 24.0
## This long (s) inside its attack range and an animal goes for the hero.
const DECIDES := 0.7
## Out of its attack range by this much and it leaves off.
const BACKED_OFF := 1.2
## Whoever was hit doesn't leave off for this long (s).
const PROVOKED := 5.0
## The ways tried when the straight one is blocked, in radians off it.
const DETOURS: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]


## The "!" above it: a warning, or about to attack.
enum Mark { NONE, WARNING, DANGER }


## One step of an animal that isn't stunned or in the air.
static func update(w: GameWorld, e: Actors.Enemy, dt: float) -> void:
	var d := e.def.wild
	e.mood_time += dt
	e.strike_cooldown -= dt
	e.steer_time -= dt
	e.provoked -= dt
	_fly(e, dt)
	_call(w, e, dt)
	var to := Vector2(w.player.x - e.x, w.player.y - e.y)
	if e.state != Actors.Enemy.State.IDLE:
		_strike(w, e, to, dt)
	else:
		match e.mood:
			Actors.Enemy.Mood.CALM:
				_calm(w, e, to, dt)
			Actors.Enemy.Mood.HIDDEN:
				if d.buried:
					_dig_out(w, e, dt)
				else:
					_hide(w, e, to)
			Actors.Enemy.Mood.WARN:
				_stand(e, to)
				if to.length() > d.sees * 1.3 or has_ranges(w, e) and _lets_be(w, e):
					_feel(e, Actors.Enemy.Mood.CALM)
				elif has_ranges(w, e):
					_decide(w, e, to.length(), dt)
				elif e.mood_time >= d.warns:
					anger(w, e)
			Actors.Enemy.Mood.FLEE:
				_flee(w, e, to)
			Actors.Enemy.Mood.ANGRY:
				_hunt(w, e, to, dt)
			Actors.Enemy.Mood.TUCKED:
				e.vx = 0.0
				e.vy = 0.0
				if to.length() < d.curls * 1.3:
					e.mood_time = minf(e.mood_time, d.tucks * 0.5)
				if e.mood_time >= d.tucks + d.peeks:
					_feel(e, Actors.Enemy.Mood.CALM)
	e.stride += Vector2(e.vx, e.vy).length() * dt


# ------------------------------------------------------------------ what others need to know

## Means the hero no harm right now: touching it doesn't hurt, and auto-aim prefers others.
static func harmless(e: Actors.Enemy) -> bool:
	if e.def.wild == null or e.state == Actors.Enemy.State.DASH:
		return false
	if e.def.wild.curls > 0.0 and e.mood == Actors.Enemy.Mood.TUCKED and not is_peeking(e):
		return false
	return e.mood != Actors.Enemy.Mood.ANGRY and e.mood != Actors.Enemy.Mood.WARN


## Warns the hero off as long as they are near, and attacks only once they come closer still
## (David, Dec 23), instead of attacking on sight or after a while.
static func has_ranges(w: GameWorld, e: Actors.Enemy) -> bool:
	return e.def.wild != null and e.def.wild.attacks > 0.0 and w.tuning().animals_warn


static func mark(w: GameWorld, e: Actors.Enemy) -> Mark:
	var d := e.def.wild
	if d == null or (d.warns <= 0.0 and not has_ranges(w, e)) or is_hidden(e):
		return Mark.NONE
	if e.state == Actors.Enemy.State.WINDUP or e.mood == Actors.Enemy.Mood.WARN and e.roused > 0.0:
		return Mark.DANGER
	if e.state != Actors.Enemy.State.IDLE:
		return Mark.NONE
	if e.mood == Actors.Enemy.Mood.ANGRY and has_ranges(w, e):
		return Mark.DANGER
	return Mark.WARNING if e.mood == Actors.Enemy.Mood.WARN else Mark.NONE


static func is_hidden(e: Actors.Enemy) -> bool:
	return e.mood == Actors.Enemy.Mood.HIDDEN


## In its shell, where nothing hurts it.
static func is_guarded(e: Actors.Enemy) -> bool:
	return e.def.wild != null and e.def.wild.hard_shell and e.mood == Actors.Enemy.Mood.TUCKED and not is_peeking(e)


## Looking out of its shell again.
static func is_peeking(e: Actors.Enemy) -> bool:
	return e.mood == Actors.Enemy.Mood.TUCKED and e.mood_time >= e.def.wild.tucks


## An animal in the middle of its attack.
static func is_charging(e: Actors.Enemy) -> bool:
	return e.def.wild != null and e.def.wild.strike != null and e.state == Actors.Enemy.State.DASH


# ------------------------------------------------------------------ what happens to them

## The hero hit it. [param grazed]: too weakly to take off a hit point yet.
static func hurt(w: GameWorld, e: Actors.Enemy, grazed: bool = false) -> void:
	var d := e.def.wild
	voice(w, e, "death" if e.hp <= 0 else "hurt")
	e.provoked = PROVOKED
	if d.spill_count > 0 and not e.spilled:
		_spill(w, e)
	if d.wakes_as != "" and e.hp > 0:
		_wake(w, e)
		return
	if e.def.immovable:
		return
	if d.placid:
		if d.tucks > 0.0:
			if not grazed:
				_feel(e, Actors.Enemy.Mood.TUCKED)
		elif e.grazing:
			# One hop is all it does about it.
			_move_on(w, e, Vector2(e.x - w.player.x, e.y - w.player.y))
		return
	match d.temper:
		WildDef.Temper.SHY, WildDef.Temper.STEADY:
			startle(w, e)
		_:
			if e.mood != Actors.Enemy.Mood.ANGRY and e.mood != Actors.Enemy.Mood.FLEE:
				anger(w, e)


## The hero and it bumped into each other. [param n] points at the hero; [param charging]: in
## its attack ([method is_charging] before the bump); [param stung]: it hurt.
static func touched(w: GameWorld, e: Actors.Enemy, n: Vector2, charging: bool, stung: bool) -> void:
	var d := e.def.wild
	if stung and d.stings_once:
		e.hp = 0
		e.stung_out = true
		voice(w, e, "death")
	if charging:
		_rest(e)
		if d.butts and stung:
			_butt(w, n)
		return
	if not harmless(e) or e.def.immovable or d.placid:
		return
	if d.temper == WildDef.Temper.SHY or d.temper == WildDef.Temper.STEADY:
		if e.mood != Actors.Enemy.Mood.FLEE:
			startle(w, e)
	else:
		anger(w, e)


## It ran into something at full speed: a long charge leaves it dazed.
static func ran_into(w: GameWorld, e: Actors.Enemy) -> void:
	if e.def.wild.strike.time < 0.5:
		return
	e.stun = 1.0
	for d: Vector2i in Woods.AROUND:
		if w.map.tree_at(floori(e.x / GridPhysics.TILE) + d.x, floori(e.y / GridPhysics.TILE) + d.y) > 0:
			w.note("tree", e.def.id)
			break
	w.shake = maxf(w.shake, w.tuning().screen_shake)
	w.sound_at("land", e.x, e.y)


## Makes it run, and with it the others that notice.
static func startle(w: GameWorld, e: Actors.Enemy, alarms: bool = true) -> void:
	var d := e.def.wild
	if e.mood == Actors.Enemy.Mood.FLEE or d.placid:
		return
	_feel(e, Actors.Enemy.Mood.FLEE)
	e.state = Actors.Enemy.State.IDLE
	e.refuge = _find_refuge(w, e)
	voice(w, e, "flee")
	if not alarms or d.alarm <= 0.0:
		return
	for other: Actors.Enemy in w.enemies:
		if other == e or other.def.wild == null or other.def != e.def and other.pack != e.pack:
			continue
		if Vector2(other.x - e.x, other.y - e.y).length() > d.alarm or other.def.wild.temper > WildDef.Temper.STEADY:
			continue
		startle(w, other, false)


## Makes it go after the hero, and with it its pack.
static func anger(w: GameWorld, e: Actors.Enemy) -> void:
	for other: Actors.Enemy in w.enemies:
		if other != e and (other.pack != e.pack or other.def != e.def or other.mood == Actors.Enemy.Mood.FLEE or is_hidden(other)):
			continue
		if other.mood != Actors.Enemy.Mood.ANGRY:
			_feel(other, Actors.Enemy.Mood.ANGRY)
			# Not all of them at once.
			other.strike_cooldown = 0.0 if other == e else w.rng().randf_range(0.4, 1.4)
	if e.def.wild.warns <= 0.0 and not has_ranges(w, e):
		voice(w, e, "warn")


## Plays its sound for [param moment], fainter the farther away it is.
static func voice(w: GameWorld, e: Actors.Enemy, moment: String) -> void:
	w.sound_at(str(e.def.wild.sounds.get(moment, "")), e.x, e.y)


## How loud something [param distance] px from the hero is, 0-1.
static func loudness(distance: float) -> float:
	return clampf(1.0 - (distance - LOUD) / HEARD, 0.0, 1.0)


# ------------------------------------------------------------------ moods

static func _feel(e: Actors.Enemy, mood: Actors.Enemy.Mood) -> void:
	e.mood = mood
	e.mood_time = 0.0
	e.steer_time = 0.0
	e.grazing = false
	e.wander_timer = 0.0
	e.roused = 0.0
	e.stood = Vector2(e.x, e.y)


## Stands still, facing the hero.
static func _stand(e: Actors.Enemy, to: Vector2) -> void:
	e.vx = 0.0
	e.vy = 0.0
	if absf(to.x) > 1.0:
		e.facing_left = to.x < 0.0


static func _calm(w: GameWorld, e: Actors.Enemy, to: Vector2, dt: float) -> void:
	var d := e.def.wild
	var dist := to.length()
	if d.strike != null and d.strike.kind == WildDef.Attack.KICK and e.strike_cooldown <= 0.0 \
			and dist - e.radius - w.player.radius < d.strike.strike_range and is_behind(e, to):
		_wind_up(w, e)
		return
	if d.temper != WildDef.Temper.STEADY and dist < d.sees and not _lets_be(w, e):
		if d.temper == WildDef.Temper.SHY:
			startle(w, e)
		elif d.warns > 0.0 or has_ranges(w, e):
			_warn(w, e)
		else:
			anger(w, e)
		return
	if dist < d.curls:
		_feel(e, Actors.Enemy.Mood.TUCKED)
		voice(w, e, "warn")
		return
	if d.hides > 0.0 and e.mood_time > 1.5 and dist > d.hides * 1.5 and _in_tall_grass(w, e):
		_feel(e, Actors.Enemy.Mood.HIDDEN)
		return
	if d.flies > 0.0 and not d.perches:
		_circle(e, e.home, ROAM, e.def.speed)
		return
	e.wander_timer -= dt
	if e.wander_timer <= 0.0:
		var rng := w.rng()
		var home := _home(w, e) - Vector2(e.x, e.y)
		var way := home.normalized() if home.length() > ROAM else Vector2.from_angle(rng.randf() * TAU)
		if d.sits != Vector2.ZERO:
			if e.grazing:
				_move_on(w, e, way)
			else:
				e.grazing = true
				e.wander_timer = rng.randf_range(d.sits.x, d.sits.y)
		else:
			e.grazing = not e.grazing or rng.randf() < 0.4
			e.wander_timer = rng.randf_range(1.5, 4.5) if e.grazing else rng.randf_range(0.8, 2.0)
			e.dir = _open_way(w, e, way)
	var speed := 0.0 if e.grazing else e.def.speed
	e.vx = e.dir.x * speed
	e.vy = e.dir.y * speed


## Gets up and goes toward [param way] for a moment: whole hops, if that is how it moves.
static func _move_on(w: GameWorld, e: Actors.Enemy, way: Vector2) -> void:
	var d := e.def.wild
	e.grazing = false
	e.stride = 0.0
	e.dir = _open_way(w, e, way)
	e.wander_timer = AnimalLook.HOP / e.def.speed if d.hops else w.rng().randf_range(d.moves.x, d.moves.y)


## No reason to go after the hero: they swim, or are off its patch.
static func _lets_be(w: GameWorld, e: Actors.Enemy) -> bool:
	var d := e.def.wild
	if d.temper == WildDef.Temper.SHY:
		return false
	if w.swim.active and d.flies <= 0.0:
		return true
	return d.territory > 0.0 and Vector2(w.player.x, w.player.y).distance_to(e.home) > d.territory


static func _warn(w: GameWorld, e: Actors.Enemy) -> void:
	_feel(e, Actors.Enemy.Mood.WARN)
	voice(w, e, "warn")
	w.note("warned", e.def.id)


## Warning the hero, [param dist] px away: attacks once they have been too close for a moment.
static func _decide(w: GameWorld, e: Actors.Enemy, dist: float, dt: float) -> void:
	if dist > e.def.wild.attacks * (BACKED_OFF if e.roused > 0.0 else 1.0):
		if e.roused > 0.0:
			w.note("backed off", e.def.id)
		e.roused = 0.0
		return
	e.roused += dt
	if e.roused >= DECIDES:
		w.note("roused", e.def.id)
		anger(w, e)


## The hero got away from it, or from where it made up its mind: it goes back to warning them.
static func _leaves_off(w: GameWorld, e: Actors.Enemy, to: Vector2) -> bool:
	if e.provoked > 0.0 or not has_ranges(w, e):
		return false
	var hero := Vector2(e.x, e.y) + to
	if maxf(to.length(), hero.distance_to(e.stood)) <= e.def.wild.attacks * BACKED_OFF:
		return false
	e.state = Actors.Enemy.State.IDLE
	w.note("backed off", e.def.id)
	_warn(w, e)
	return true


static func _hide(w: GameWorld, e: Actors.Enemy, to: Vector2) -> void:
	e.vx = 0.0
	e.vy = 0.0
	if to.length() > e.def.wild.hides:
		return
	if e.def.wild.temper == WildDef.Temper.SHY:
		startle(w, e)
	else:
		_warn(w, e)


## Calls the whole ring of [param e] out of the sand, one just after the other.
static func _ambush(w: GameWorld, e: Actors.Enemy) -> void:
	var n := 0
	for other: Actors.Enemy in w.enemies:
		if other.def == e.def and other.pack == e.pack and is_hidden(other) and other.emerge == INF:
			other.emerge = EMERGE + n * 0.12
			n += 1
	w.note("ambush", e.def.id, n)


## In the sand: stays there, or is on its way out.
static func _dig_out(w: GameWorld, e: Actors.Enemy, dt: float) -> void:
	e.vx = 0.0
	e.vy = 0.0
	if e.emerge == INF:
		var hero := Vector2(w.player.x, w.player.y)
		if not w.swim.active and (hero.distance_to(e.home) < AMBUSH or hero.distance_to(Vector2(e.x, e.y)) < STEPPED_ON):
			_ambush(w, e)
		return
	var was := e.emerge
	e.emerge -= dt
	if was > EMERGE and e.emerge <= EMERGE:
		w.sound_at("stepSand", e.x, e.y)
		voice(w, e, "warn")
	if e.emerge <= 0.0:
		e.emerge = INF
		_feel(e, Actors.Enemy.Mood.ANGRY)
		# Not all of them at once.
		e.strike_cooldown = w.rng().randf_range(0.0, 1.0)


## A blow got it out of its place after all: it makes off.
static func _wake(w: GameWorld, e: Actors.Enemy) -> void:
	var next := w.def_by_id(e.def.wild.wakes_as)
	if next == null:
		return
	e.def = next
	w.ashore.fell(e)
	w.sound_at("stepSand", e.x, e.y)
	startle(w, e)


static func _flee(w: GameWorld, e: Actors.Enemy, to: Vector2) -> void:
	var d := e.def.wild
	var dist := to.length()
	var gap := dist - e.radius - w.player.radius
	if d.temper == WildDef.Temper.SHY and d.strike != null and gap < d.strike.strike_range and e.strike_cooldown <= 0.0:
		# Cornered.
		_wind_up(w, e)
		return
	if e.mood_time > RUN_AT_LEAST:
		if e.refuge != Vector2.INF and _arrived(w, e, dist):
			return
		if dist > d.safe:
			if d.flies > 0.0:
				e.mood = Actors.Enemy.Mood.GONE
				return
			_feel(e, Actors.Enemy.Mood.CALM)
			e.home = Vector2(e.x, e.y)
			return
	if e.steer_time <= 0.0:
		e.steer_time = STEER
		var away := -to / dist if dist > 0.01 else Vector2.RIGHT
		var want := away
		if e.refuge != Vector2.INF:
			var there := e.refuge - Vector2(e.x, e.y)
			# Not past the hero.
			if there.length() > 1.0 and there.normalized().dot(away) > -0.35:
				want = there.normalized()
		if d.sideways:
			want = away.orthogonal() * e.spin + away * 0.35
		e.dir = _open_way(w, e, want)
		if d.sideways and e.dir.dot(want) < 0.5:
			e.spin = -e.spin
	var v := e.dir * d.run_speed
	if d.zigzag > 0.0 and gap > 12.0:
		v = v.rotated(sin(e.mood_time * 9.0) * d.zigzag)
	e.vx = v.x
	e.vy = v.y


## At the water or tall grass it ran for? Then it dives in, or hides if the hero isn't too close.
static func _arrived(w: GameWorld, e: Actors.Enemy, dist: float) -> bool:
	if e.def.wild.refuge == "water":
		var g := w.map.ground_at(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE))
		if g == null or not g.wade:
			return false
		w.sound_at("frogSplash", e.x, e.y)
		w.swim.splashes.append(Vector3(e.x, e.y, 0.0))
		e.mood = Actors.Enemy.Mood.GONE
		return true
	if dist < e.def.wild.hides * 2.0 or not _in_tall_grass(w, e):
		return false
	_feel(e, Actors.Enemy.Mood.HIDDEN)
	e.home = Vector2(e.x, e.y)
	return true


static func _hunt(w: GameWorld, e: Actors.Enemy, to: Vector2, dt: float) -> void:
	var d := e.def.wild
	var p := w.player
	var dist := to.length()
	if d.needs_pack and e.pack_size > 1 and _pack_left(w, e) <= 1:
		startle(w, e)
		return
	if d.hates_water and (w.swim.active or _wading(w)):
		startle(w, e)
		return
	if dist > d.gives_up or _lets_be(w, e):
		_feel(e, Actors.Enemy.Mood.CALM)
		return
	if _leaves_off(w, e, to):
		return
	var gap := dist - e.radius - p.radius
	if d.strike != null and d.strike.kind == WildDef.Attack.POUNCE:
		var was := e.leap_state
		if w._leap_ground(e, dt):
			if was == Actors.Enemy.LeapState.READY:
				voice(w, e, "attack")
			return
		if e.leap_cooldown > e.def.leap.cooldown - 0.8:
			# Catches its breath after a pounce: the time to hit it.
			_stand(e, to)
			return
	elif d.strike != null and e.strike_cooldown <= 0.0 and gap < d.strike.strike_range and _my_turn(w, e):
		_wind_up(w, e)
		return
	if d.circle > 0.0:
		_circle(e, Vector2(p.x, p.y), d.circle, d.run_speed)
		if d.flies <= 0.0:
			_around(w, e)
		return
	if gap < 2.0 and d.strike != null:
		_stand(e, to)
		return
	if e.steer_time <= 0.0:
		e.steer_time = STEER
		e.dir = _open_way(w, e, to.normalized())
	var v := e.dir * d.run_speed
	if d.zigzag > 0.0:
		v = v.rotated(sin(e.mood_time * 7.0 + e.uid) * d.zigzag)
	e.vx = v.x
	e.vy = v.y


## Runs around [param center], [param radius] px away from it.
static func _circle(e: Actors.Enemy, center: Vector2, radius: float, speed: float) -> void:
	var from := Vector2(e.x, e.y) - center
	var ahead := center + Vector2.from_angle(from.angle() + 0.6 * e.spin) * radius
	var v := (ahead - Vector2(e.x, e.y)).normalized() * speed
	e.vx = v.x
	e.vy = v.y


## Something is in the way of its circle: turns back the other way.
static func _around(w: GameWorld, e: Actors.Enemy) -> void:
	if e.steer_time > 0.0:
		return
	e.steer_time = STEER
	if not _is_open(w, e, Vector2(e.vx, e.vy).normalized(), 12.0):
		e.spin = -e.spin
		e.steer_time = STEER * 4.0


# ------------------------------------------------------------------ attacks

static func _wind_up(w: GameWorld, e: Actors.Enemy) -> void:
	e.state = Actors.Enemy.State.WINDUP
	e.timer = e.def.wild.strike.windup
	e.vx = 0.0
	e.vy = 0.0
	if e.def.wild.strike.kind == WildDef.Attack.DIVE:
		voice(w, e, "warn")
	# The rest of the pack holds back meanwhile.
	for other: Actors.Enemy in w.enemies:
		if other != e and other.pack == e.pack and other.def == e.def:
			other.strike_cooldown = maxf(other.strike_cooldown, e.timer + 0.7)


## The attack itself: the tell, the blow, then a rest.
static func _strike(w: GameWorld, e: Actors.Enemy, to: Vector2, dt: float) -> void:
	var s := e.def.wild.strike
	e.timer -= dt
	match e.state:
		Actors.Enemy.State.WINDUP:
			if _leaves_off(w, e, to):
				return
			if s.kind == WildDef.Attack.KICK:
				e.vx = 0.0
				e.vy = 0.0
			else:
				_stand(e, to)
			if e.timer <= 0.0:
				_launch(w, e, to)
		Actors.Enemy.State.DASH:
			var runs := s.kind == WildDef.Attack.CHARGE or s.kind == WildDef.Attack.DIVE
			e.vx = e.dir.x * e.dash_speed if runs else 0.0
			e.vy = e.dir.y * e.dash_speed if runs else 0.0
			if e.timer <= 0.0:
				_rest(e)
		Actors.Enemy.State.REST:
			e.vx = 0.0
			e.vy = 0.0
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.IDLE
				if s != null and s.kind == WildDef.Attack.KICK:
					startle(w, e)
				elif e.def.wild.leaves_after > 0 and e.strikes >= e.def.wild.leaves_after:
					startle(w, e)


static func _launch(w: GameWorld, e: Actors.Enemy, to: Vector2) -> void:
	var s := e.def.wild.strike
	e.state = Actors.Enemy.State.DASH
	e.timer = s.time
	e.strike_cooldown = s.time + s.rest + s.cooldown
	e.strikes += 1
	e.dir = to.normalized() if to.length() > 0.01 else Vector2.RIGHT
	e.dash_speed = s.speed
	voice(w, e, "attack")
	if s.kind == WildDef.Attack.DIVE:
		# Comes down right where the hero is now.
		e.dash_speed = clampf(to.length() / s.time, 30.0, s.speed * 2.0)
	elif s.kind != WildDef.Attack.CHARGE:
		if s.kind == WildDef.Attack.KICK:
			e.dir = Vector2.RIGHT if e.facing_left else Vector2.LEFT
		_blow(w, e, to)


## A swipe or a kick: hits the hero if they are within its reach and arc.
static func _blow(w: GameWorld, e: Actors.Enemy, to: Vector2) -> void:
	var s := e.def.wild.strike
	w.claws.append(Actors.Slash.new(e.x, e.y, e.dir, s.arc, e.radius + s.reach, 0.22))
	w.shake = maxf(w.shake, w.tuning().screen_shake)
	if to.length() > e.radius + s.reach + w.player.radius or not Movement.in_arc(e.dir, to, s.arc):
		return
	var from := Vector2(e.x, e.y)
	if w.shield_blocks(-to):
		w.shield_hit(e.tag() + " blow")
		w._throw_player(from, s.knockback * 0.5)
	elif w.player.invulnerable <= 0.0 and w.player.dash_timer <= 0.0:
		if not w._hurt_player(s.damage, e.tag() + " blow", e.def.attack):
			w._throw_player(from, s.knockback)


static func _rest(e: Actors.Enemy) -> void:
	e.state = Actors.Enemy.State.REST
	e.timer = e.def.wild.strike.rest
	e.vx = 0.0
	e.vy = 0.0


## Butted off a ledge: a hero thrown toward a small drop goes over it.
static func _butt(w: GameWorld, n: Vector2) -> void:
	var p := w.player
	if w.swim.active or w.ledge_hop >= 0.0:
		return
	var way := Vector2(signf(n.x), 0.0) if absf(n.x) > absf(n.y) else Vector2(0.0, signf(n.y))
	for k: int in 3:
		var at := Vector2(p.x, p.y) + way * GridPhysics.TILE * k
		if GridPhysics.overlaps(w.map, at.x, at.y, p.radius, p.radius):
			return
		var land := w.ledge_drop(at.x, at.y, way * 100.0)
		if land != Vector2.INF:
			w.hop_to(land, "was butted off a ledge")
			return


## Lets out what lives in it (bees), all after the hero.
static func _spill(w: GameWorld, e: Actors.Enemy) -> void:
	e.spilled = true
	var def := w.def_by_id(e.def.wild.spills)
	if def == null:
		return
	for i: int in e.def.wild.spill_count:
		var way := Vector2.from_angle(TAU * i / e.def.wild.spill_count)
		var m := Actors.Enemy.new(def, e.x + way.x * 6.0, e.y + way.y * 6.0)
		m.pack = e.uid
		m.spin = 1.0 if i % 2 == 0 else -1.0
		m.vx = way.x * 90.0
		m.vy = way.y * 90.0
		m.stun = 0.4
		m.mood = Actors.Enemy.Mood.ANGRY
		w.spawned.append(m)
		if i == 0:
			voice(w, m, "warn")


## Where a pounce would come down: as near [param to] as there is room, over rock no higher than
## where it jumps from. Vector2.INF if it would have to stay on the ground.
static func pounce_landing(w: GameWorld, e: Actors.Enemy, to: Vector2) -> Vector2:
	var map := w.map
	if map.tiers.is_empty():
		return Vector2.INF
	var from := Vector2(e.x, e.y)
	var here := _tier(map, from)
	var steps := maxi(1, ceili(from.distance_to(to) / 8.0))
	for k: int in steps + 1:
		if _tier(map, from.lerp(to, float(k) / steps)) > here:
			return Vector2.INF
	for by: Vector2 in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		if not GridPhysics.overlaps(map, to.x + by.x, to.y + by.y, e.radius, e.radius):
			return to + by
	return Vector2.INF


static func _tier(map: DungeonMap, at: Vector2) -> int:
	var tx := floori(at.x / GridPhysics.TILE)
	var ty := floori(at.y / GridPhysics.TILE)
	return int(map.tiers[ty * map.width + tx]) if map.ground_at(tx, ty) != null else 99


# ------------------------------------------------------------------ odds and ends

## [param to] the hero points at its tail end.
static func is_behind(e: Actors.Enemy, to: Vector2) -> bool:
	var tail := Vector2.RIGHT if e.facing_left else Vector2.LEFT
	return Movement.in_arc(tail, to, e.def.wild.strike.arc)


static func _fly(e: Actors.Enemy, dt: float) -> void:
	var d := e.def.wild
	if d.flies <= 0.0:
		return
	var up := d.flies if not d.perches or e.mood == Actors.Enemy.Mood.FLEE else 0.0
	var rate := 70.0
	if d.strike != null and d.strike.kind == WildDef.Attack.DIVE and (e.state == Actors.Enemy.State.DASH or e.state == Actors.Enemy.State.REST):
		up = 0.0
		rate = d.flies / d.strike.time
	e.altitude = move_toward(e.altitude, up, rate * dt)


## Now and then a calm animal makes itself heard.
static func _call(w: GameWorld, e: Actors.Enemy, dt: float) -> void:
	e.call_in -= dt
	if e.call_in > 0.0:
		return
	var first := e.call_in < -900.0
	e.call_in = w.rng().randf_range(1.0, 14.0) if first else w.rng().randf_range(7.0, 18.0)
	if not first and (e.mood == Actors.Enemy.Mood.CALM or e.def.wild.flies > 0.0):
		voice(w, e, "call")


## Where it stays around: the leader of its herd, or its own home.
static func _home(w: GameWorld, e: Actors.Enemy) -> Vector2:
	if e.pack != 0 and e.pack != e.uid:
		for other: Actors.Enemy in w.enemies:
			if other.uid == e.pack:
				return Vector2(other.x, other.y)
	return e.home


static func _pack_left(w: GameWorld, e: Actors.Enemy) -> int:
	var n := 0
	for other: Actors.Enemy in w.enemies:
		if other.pack == e.pack and other.def == e.def and other.hp > 0:
			n += 1
	return n


## One of a pack attacks at a time.
static func _my_turn(w: GameWorld, e: Actors.Enemy) -> bool:
	if e.pack == 0:
		return true
	for other: Actors.Enemy in w.enemies:
		if other != e and other.pack == e.pack and other.def == e.def:
			if other.state == Actors.Enemy.State.WINDUP or other.state == Actors.Enemy.State.DASH:
				return false
	return true


static func _wading(w: GameWorld) -> bool:
	var g := w.map.ground_at(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE))
	return g != null and g.wade


static func _in_tall_grass(w: GameWorld, e: Actors.Enemy) -> bool:
	var g := w.map.ground_at(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE))
	return g != null and is_tall_grass(g)


## Ground that covers a body and isn't water.
static func is_tall_grass(g: GroundDef) -> bool:
	return g.hides > 0.0 and not g.wade and not g.mire


## The nearest water or tall grass that isn't toward the hero, or Vector2.INF.
static func _find_refuge(w: GameWorld, e: Actors.Enemy) -> Vector2:
	var d := e.def.wild
	if d.refuge == "":
		return Vector2.INF
	var here := Vector2(e.x, e.y)
	var hero := Vector2(w.player.x, w.player.y)
	var cell := Vector2i((here / GridPhysics.TILE).floor())
	var best := Vector2.INF
	var best_d := INF
	for dy: int in range(-REFUGE_TILES, REFUGE_TILES + 1):
		for dx: int in range(-REFUGE_TILES, REFUGE_TILES + 1):
			var g := w.map.ground_at(cell.x + dx, cell.y + dy)
			if g == null or not g.walkable or not (g.wade if d.refuge == "water" else is_tall_grass(g)):
				continue
			var at := (Vector2(cell + Vector2i(dx, dy)) + Vector2(0.5, 0.5)) * GridPhysics.TILE
			var far := here.distance_to(at)
			# Hiding right where it was seen fools nobody.
			if far >= best_d or at.distance_to(hero) < far or d.refuge == "tall_grass" and far < 40.0:
				continue
			best = at
			best_d = far
	return best


## The direction nearest [param want] with room to walk.
static func _open_way(w: GameWorld, e: Actors.Enemy, want: Vector2) -> Vector2:
	if e.def.wild.flies > 0.0:
		return want.normalized()
	var way := want.normalized()
	var short := Vector2.ZERO
	for turn: float in DETOURS:
		var v := way.rotated(turn * e.spin)
		if not _is_open(w, e, v, 8.0):
			continue
		if _is_open(w, e, v, 22.0):
			return v
		if short == Vector2.ZERO:
			short = v
	if short != Vector2.ZERO:
		return short
	# In a narrow passage: straight along it, however slanted the way it wanted.
	var along := Vector2(signf(way.x), 0.0)
	var across := Vector2(0.0, signf(way.y))
	for v: Vector2 in [along, across] if absf(way.x) > absf(way.y) else [across, along]:
		if v != Vector2.ZERO and _is_open(w, e, v, 8.0):
			return v
	return Vector2.ZERO


static func _is_open(w: GameWorld, e: Actors.Enemy, way: Vector2, ahead: float) -> bool:
	return not GridPhysics.overlaps(w.map, e.x + way.x * ahead, e.y + way.y * ahead, e.radius, e.radius)
