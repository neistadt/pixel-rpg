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
