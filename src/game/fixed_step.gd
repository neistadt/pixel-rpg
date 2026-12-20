class_name FixedStep
extends RefCounted
## Turns the time between drawn frames into whole rule steps of [member step] seconds, so
## the game rules run the same on a 30, 60, 90 or 120 Hz screen. Leftover time carries over
## to the next frame.

## At most this many steps per frame: after a long hitch the game slows down for a moment
## instead of running dozens of steps to catch up.
const MAX_STEPS := 8
## Float slack, so that frames of exactly 1/30 s give exactly 4 steps of 1/120 s.
const EPSILON := 0.000001

var step: float = 1.0 / 120.0
var _carry: float = 0.0


## The number of steps to run for a frame that took [param dt] seconds.
func steps_for(dt: float, rate: int) -> int:
	step = 1.0 / float(maxi(rate, 1))
	_carry += dt
	var n := floori((_carry + EPSILON) / step)
	if n > MAX_STEPS:
		n = MAX_STEPS
		_carry = 0.0
		return n
	_carry = maxf(0.0, _carry - n * step)
	return n


## Forgets leftover time (when switching fixed steps on, or after a pause).
func reset() -> void:
	_carry = 0.0
