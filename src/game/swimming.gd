class_name Swimming
extends RefCounted
## Swimming in deep water (any ground with the "swim" attribute). Pushing against it hops the
## hero in like down a ledge, also off a small cliff. In the water stamina only drains, faster
## the more the gear weighs ([method GameWorld.carried_weight]); there is no attacking, dashing
## or blocking. The hero climbs out at any shore, or up a small cliff, so every way in is also
## a way out. Out of stamina they go under and come back where they went in, with the
## health they had then (see [method Respawn.after_drowning]).

## How long you push against the water (or, swimming, against a small cliff) before hopping,
## so walking along a shore doesn't drop you in.
const PUSH_TIME := 0.2
## Going under: how long it takes, and when each bubble comes up.
const DROWN_TIME := 2.0
const BUBBLES: Array[float] = [0.25, 0.55, 0.7, 0.95, 1.1, 1.2, 1.4, 1.5, 1.7]
const SPLASH_TIME := 0.5
## Going under starts with arms beating the water at these times, before the bubbles.
const THRASHES: Array[float] = [0.02, 0.2, 0.36, 0.52]
## Arm cycles per second swimming and treading water (each cycle is one stroke per hand), and
## how far into its cycle a hand goes into the water: the drawing and the sounds share them.
const STROKE_RATE := 1.1
const TREAD_RATE := 0.7
const HAND_IN := 0.6

## In the water (also while going under).
var active: bool = false
## Seconds into going under (negative = not).
var drowning: float = -1.0
## Where the hero stood before hopping in (world px), and their hit points then.
var entry: Vector2 = Vector2.ZERO
var entry_hp: int = 0
## Splashes for drawing: x, y (world px) and age (s).
var splashes: Array[Vector3] = []
var _push: float = 0.0


func reset() -> void:
	active = false
	drowning = -1.0
	_push = 0.0
	splashes.clear()


## Everything on the map moved (see [method GameWorld._move_window]).
func shift(by: Vector2) -> void:
	entry += by
	for i: int in splashes.size():
		splashes[i] += Vector3(by.x, by.y, 0.0)


## Stamina spent per second in the water with [param weight] kg of gear.
static func drain(weight: float, t: Tuning) -> float:
	return t.swim_drain + t.swim_drain_per_kg * maxf(0.0, weight)


## Ages the splashes.
func update_splashes(dt: float) -> void:
	var live: Array[Vector3] = []
	for s: Vector3 in splashes:
		if s.z + dt < SPLASH_TIME:
			live.append(s + Vector3(0.0, 0.0, dt))
	splashes = live


## Where hand [param i] (0 or 1) is in its cycle (0 to 1) at world time [param time].
static func stroke_phase(time: float, i: int, moving: bool) -> float:
	return fmod(time * (STROKE_RATE if moving else TREAD_RATE) + i * 0.5, 1.0)


## The water sounds of this step: a stroke whenever a hand goes in, or, treading water, a
## soft lap once a cycle.
func paddle(w: GameWorld, dt: float) -> void:
	for i: int in 2:
		var now := stroke_phase(w.time, i, w.player.moving)
		var step := dt * (STROKE_RATE if w.player.moving else TREAD_RATE)
		if now < HAND_IN or now - step >= HAND_IN:
			continue
		if w.player.moving:
			w.sound("stroke" if i == 0 else "strokeOther")
		elif i == 0:
			w.sound("lap")


## Being in the water costs stamina. True once the hero has none left and goes under.
func tire(w: GameWorld, dt: float) -> bool:
	w.spend_stamina(drain(w.carried_weight(), w.tuning()) * dt, "swimming")
	if not w.tuning().stamina_enabled or w.stamina.value > 0.0:
		return false
	drowning = 0.0
	w.player.invulnerable = 0.0
	w.cancel_charge()
	w.log_event("hero goes under")
	return true


## Going under: bubbles come up, then the hero is back where they went in.
func drown(w: GameWorld, dt: float) -> void:
	var before := drowning
	drowning += dt
	w.player.vx = 0.0
	w.player.vy = 0.0
	w.player.moving = false
	for i: int in THRASHES.size():
		if before < THRASHES[i] and drowning >= THRASHES[i]:
			w.sound("thrash" if i % 2 == 0 else "stroke")
	for i: int in BUBBLES.size():
		if before < BUBBLES[i] and drowning >= BUBBLES[i]:
			# The deep one sounds odd on its own, so never first.
			w.sound("bubbleBig" if i > 0 and i % 3 == 0 else "bubble")
	if drowning >= DROWN_TIME:
		reset()
		w.respawn.after_drowning(w, entry, entry_hp)


## Hops in or out when the hero, having moved with result [param r], pushes along
## [param desired] against water, a shore or a small cliff.
func check(w: GameWorld, dt: float, desired: Vector2, r: GridPhysics.MoveResult) -> void:
	var p := w.player
	if active and not w.map.is_swim(floori(p.x / GridPhysics.TILE), floori(p.y / GridPhysics.TILE)):
		_leave(w, _inside_cell(p))
		return
	var busy := p.dash_timer > 0.0 or p.holding or p.stagger > 0.0
	# Out of breath: not going in.
	if not active and (not w.tuning().swimming or w.stamina.tired):
		busy = true
	var to := Vector2.INF
	if not busy and (r.hit_x or r.hit_y):
		to = hop_spot(w.map, Vector2(p.x, p.y), desired, p.radius, not active)
	if to == Vector2.INF:
		_push = 0.0
		return
	_push += dt
	if _push < PUSH_TIME:
		return
	_push = 0.0
	if active:
		_leave(w, to)
	else:
		entry = Vector2(p.x, p.y)
		entry_hp = p.hp
		w.hop_to(to, "jumped into deep water, carrying %.1f kg" % w.carried_weight())


## A hop ended: in the water the hero starts swimming.
func landed(w: GameWorld) -> void:
	var p := w.player
	if not w.map.is_swim(floori(p.x / GridPhysics.TILE), floori(p.y / GridPhysics.TILE)):
		return
	active = true
	_splash(w, "splash")


func _leave(w: GameWorld, to: Vector2) -> void:
	_splash(w, "waterOut")
	active = false
	w.hop_to(to, "climbed out of the water")


func _splash(w: GameWorld, sound_id: String) -> void:
	splashes.append(Vector3(w.player.x, w.player.y, 0.0))
	w.sound(sound_id)


## The nearest spot to the hero wholly inside the cell they are on.
static func _inside_cell(p: Actors.Player) -> Vector2:
	var t := float(GridPhysics.TILE)
	var corner := Vector2(floorf(p.x / t), floorf(p.y / t)) * t
	return Vector2(p.x, p.y).clamp(corner + Vector2.ONE * p.radius, corner + Vector2.ONE * (t - p.radius))


## Where a hop from [param from] steering [param desired] lands: in deep water ([param into])
## right ahead or one level down past a small cliff, or, from the water, on the land one level
## up past a small cliff (a plain shore you just swim onto). Vector2.INF if nowhere.
static func hop_spot(map: DungeonMap, from: Vector2, desired: Vector2, radius: float, into: bool) -> Vector2:
	var t := float(GridPhysics.TILE)
	var cell := Vector2i(floori(from.x / t), floori(from.y / t))
	if map.tiers.is_empty() or desired.length() < 1.0 or map.ground_at(cell.x, cell.y) == null or map.zone_at(cell.x, cell.y) != DungeonMap.ZONE_OUTDOORS:
		return Vector2.INF
	var d := Vector2i(signi(roundi(desired.x)), 0) if absf(desired.x) > absf(desired.y) else Vector2i(0, signi(roundi(desired.y)))
	var here := int(map.tiers[cell.y * map.width + cell.x])
	for k: int in range(1, GameWorld.LEDGE_MAX_SPAN + 2):
		var at := cell + d * k
		var g := map.ground_at(at.x, at.y)
		if g == null or map.zone_at(at.x, at.y) != DungeonMap.ZONE_OUTDOORS:
			return Vector2.INF
		if g.swim or g.walkable:
			if g.swim != into or (k == 1 and not into) or map.is_exit(at.x, at.y):
				return Vector2.INF
			if k > 1 and int(map.tiers[at.y * map.width + at.x]) != here + (-1 if into else 1):
				return Vector2.INF
			var middle := (Vector2(at) + Vector2(0.5, 0.5)) * t
			var straight := Vector2(middle.x, from.y) if d.x != 0 else Vector2(from.x, middle.y)
			if GridPhysics.overlaps(map, straight.x, straight.y, radius, radius, into):
				return middle
			return straight
		# Only rock can be jumped over.
		if not g.blocks_shots:
			return Vector2.INF
	return Vector2.INF
