class_name Gestures
extends RefCounted
## Combat touch gestures as pure logic (screen pixels, seconds), so they can be tested.


## A press on the attack button that may turn into a swipe off it.
class AttackSwipe:
	extends RefCounted
	var start: Vector2
	var threshold: float
	var swiped: bool = false

	func _init(at: Vector2, min_distance: float) -> void:
		start = at
		threshold = min_distance

	## The swipe direction (screen space, y down) the first time the thumb travels past the
	## threshold; Vector2.ZERO otherwise.
	func move(to: Vector2) -> Vector2:
		if swiped:
			return Vector2.ZERO
		var off := to - start
		if off.length() < threshold:
			return Vector2.ZERO
		swiped = true
		return off.normalized()


## Two quick taps of the steering thumb. The second touch keeps steering as normal.
class DoubleTap:
	extends RefCounted
	## A touch this short counts as a tap.
	const TAP_TIME := 0.22
	## The next touch must land this soon after the tap lifts.
	const GAP := 0.3
	var _down_at: float = -100.0
	var _up_at: float = -100.0
	var _last_was_tap: bool = false
	var _ignore_next_up: bool = false

	## Call when the steering thumb touches down. True when this touch completes a double tap.
	func down(time: float) -> bool:
		var double := _last_was_tap and time - _up_at <= GAP
		_down_at = time
		_last_was_tap = false
		# The touch that triggered a dash can't also start the next double tap.
		_ignore_next_up = double
		return double

	func up(time: float) -> void:
		_last_was_tap = not _ignore_next_up and time - _down_at <= TAP_TIME
		_ignore_next_up = false
		_up_at = time


## A press on the attack button with a staff or wand in hand ([Magic]): a flick picks the spell on that side of the
## wheel, sliding back to the middle picks none, and a quick tap asks for the last one again.
class SpellFlick:
	extends RefCounted
	const NONE := -1
	const LAST := -2
	## A touch this short is a tap (s).
	const TAP_TIME := 0.22
	var start: Vector2
	var threshold: float
	var ways: Array[Vector2]

	## [param inward]: as in [method ways_for].
	func _init(at: Vector2, min_distance: float, count: int, inward: float) -> void:
		start = at
		threshold = min_distance
		ways = ways_for(count, inward)

	## Where each slot lies (screen, y down): slices of half a circle that no thumb covers (David, Dec 31), from just below
	## the side toward the middle of the screen ([param inward]: -1 left, 1 right) over the top and partly down the other.
	static func ways_for(count: int, inward: float) -> Array[Vector2]:
		var out: Array[Vector2] = []
		for i: int in count:
			var turn := (i + 0.5) * PI / count - PI / 6.0
			out.append(Vector2(inward * cos(turn), -sin(turn)))
		return out

	## The slot that the thumb at [param to] points at, or [constant NONE].
	func pick(to: Vector2) -> int:
		var off := to - start
		if off.length() < threshold:
			return NONE
		var best := NONE
		# Down and outward is nowhere.
		var nearest := 0.6
		for i: int in ways.size():
			var along := off.normalized().dot(ways[i])
			if along > nearest:
				nearest = along
				best = i
		return best

	## What lifting the thumb at [param to] casts, after [param seconds]: a slot, [constant LAST] or [constant NONE].
	func release(to: Vector2, seconds: float) -> int:
		if to.distance_to(start) < threshold:
			return LAST if seconds <= TAP_TIME else NONE
		return pick(to)
