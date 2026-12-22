class_name Surf
extends RefCounted
## Keeps the time of the ocean's waves (see [ShoreWaves]) and plays their sounds: the rush as
## a wave washes in at the beach nearest to the hero, the hiss as it draws back, softer the
## farther away.

## The surf is heard this far (tiles).
const HEARD := 20
## The nearest beach is looked for again after this many seconds.
const LOOK_EVERY := 1.0

## Waves so far; the fraction is how far along the one coming in is.
var waves: float = 0.0
## The nearest beach (tile of the world), or Vector2.INF, and how loud the surf is there, 0-1.
var beach: Vector2 = Vector2.INF
var volume: float = 0.0
var _look: float = 0.0
var _last: float = 0.0


## Moves on by [param dt] seconds with a wave every [param every] seconds. Returns the sound
## to play now ("" = none).
func update(map: DungeonMap, hero: Vector2, dt: float, every: float) -> String:
	waves += dt / maxf(every, 1.0)
	if map.shore.is_empty():
		beach = Vector2.INF
		volume = 0.0
		return ""
	_look -= dt
	if _look <= 0.0:
		_find(map, hero)
	if not beach.is_finite():
		return ""
	var now := waves - ShoreWaves.offset(beach)
	var before := _last
	_last = now
	if floorf(now) > floorf(before):
		return "surfIn"
	var out := ShoreWaves.RUSH + 0.04
	if floorf(now) == floorf(before) and now - floorf(now) >= out and before - floorf(before) < out:
		return "surfOut"
	return ""


## Makes a wave start washing in at the beach nearest to the hero in [param seconds].
func time_wave(map: DungeonMap, hero: Vector2, seconds: float, every: float) -> void:
	_find(map, hero)
	if beach.is_finite():
		waves = ceilf(waves) + 1.0 + ShoreWaves.offset(beach) - seconds / maxf(every, 1.0)
		_last = waves - ShoreWaves.offset(beach)


func _find(map: DungeonMap, hero: Vector2) -> void:
	_look = LOOK_EVERY
	var cell := hero / GridPhysics.TILE
	var at := ShoreWaves.nearest(map, cell)
	if at.is_finite() and at.distance_to(cell) > HEARD:
		at = Vector2.INF
	beach = at + Vector2(map.origin) if at.is_finite() else Vector2.INF
	volume = clampf(1.0 - at.distance_to(cell) / HEARD, 0.0, 1.0) if at.is_finite() else 0.0
	if at.is_finite():
		_last = waves - ShoreWaves.offset(beach)
