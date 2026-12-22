class_name FortFlight
extends RefCounted
## Stairs in a fort, along a wall from one storey to the next. The same cells are steps on the
## lower storey and an opening in the floor of the upper one. Halfway up the hero goes on from
## one to the other, on the same spot ([method GameWorld.climb]).

enum Way { NORTH, WEST, SOUTH }

## Two cells wide; so many long, by [enum Way].
const LONG: Array[int] = [3, 4, 4]
const TOWARD: Array[Vector2i] = [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
## The hero changes storeys this far (px) past the middle, so standing on it doesn't flicker.
const PAST_MIDDLE := 3.0

## Which way it climbs, its cells (from the fort's lower left) and the storey it starts on.
var way: Way = Way.NORTH
var rect: Rect2i = Rect2i()
var level: int = 0


func _init(climbs: Way, at: Vector2i, from: int) -> void:
	way = climbs
	level = from
	rect = Rect2i(at, Vector2i(2, LONG[way]) if TOWARD[way].x == 0 else Vector2i(LONG[way], 2))


## The two cells you step onto it from, on the lower storey.
func foot() -> Rect2i:
	return _beyond(-TOWARD[way])


## The two cells you step off onto, on the upper one.
func top() -> Rect2i:
	return _beyond(TOWARD[way])


func _beyond(to: Vector2i) -> Rect2i:
	match to:
		Vector2i(0, 1):
			return Rect2i(rect.position.x, rect.end.y, 2, 1)
		Vector2i(0, -1):
			return Rect2i(rect.position.x, rect.position.y - 1, 2, 1)
		Vector2i(-1, 0):
			return Rect2i(rect.position.x - 1, rect.position.y, 1, 2)
	return Rect2i(rect.end.x, rect.position.y, 1, 2)


## How far (cells) past its middle [param at] (cells from the fort's lower left) is on the way up.
func past_middle(at: Vector2) -> float:
	return (at - Vector2(rect.position) - Vector2(rect.size) / 2.0).dot(Vector2(TOWARD[way]))


## Its sides can't be climbed over, nor its far end: someone moving [param from] one spot
## [param to] another (cells) ends up at the returned one. [param upper]: on the upper storey.
func fence(from: Vector2, to: Vector2, upper: bool) -> Vector2:
	var area := Rect2(rect)
	var was := area.has_point(from)
	var is_in := area.has_point(to)
	if was == is_in:
		return to
	var out := from if is_in else to
	var open := (out - Vector2(rect.position) - Vector2(rect.size) / 2.0).dot(Vector2(TOWARD[way])) * (1.0 if upper else -1.0)
	var along := LONG[way] / 2.0
	if open >= along - 0.01:
		return to
	# One direction at a time, so they slide along it.
	for part: Vector2 in [Vector2(to.x, from.y), Vector2(from.x, to.y)]:
		if area.has_point(part) == was:
			return part
	return from
