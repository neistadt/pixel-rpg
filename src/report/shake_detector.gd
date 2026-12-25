class_name ShakeDetector
extends RefCounted
## Finds out from the phone's accelerometer when it is shaken on purpose: a few hard swings back and forth in
## quick succession. Running for the bus, tapping hard or turning the phone aren't that.

const G := 9.81
## How hard, in g on top of gravity ([member Stores.Settings.shake_force]).
const USUAL := 1.5
## Swings needed, and the seconds they may take.
const SWINGS := 4
const WITHIN := 1.2
## Seconds until it can happen again.
const REST := 2.0
## How fast [member _gravity] follows (1/s).
const FOLLOW := 3.0

var _gravity: Vector3 = Vector3.ZERO
var _last: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _rest_until: float = 0.0
var _swings: Array[float] = []


## True in the moment the phone has been shaken. [param felt]: what the accelerometer says (m/s2, with gravity; zero =
## there is none), [param force]: how hard is enough (g; 0 = never).
func update(felt: Vector3, force: float, dt: float) -> bool:
	_time += dt
	if felt == Vector3.ZERO or force <= 0.0:
		_swings.clear()
		_gravity = Vector3.ZERO
		return false
	if _gravity == Vector3.ZERO:
		_gravity = felt
	_gravity = _gravity.lerp(felt, 1.0 - exp(-FOLLOW * dt))
	var push := felt - _gravity
	while not _swings.is_empty() and _swings[0] < _time - WITHIN:
		_swings.pop_front()
	if push.length() < force * G or (not _swings.is_empty() and push.dot(_last) > 0.0):
		return false
	_last = push
	_swings.append(_time)
	if _swings.size() < SWINGS or _time < _rest_until:
		return false
	_swings.clear()
	_rest_until = _time + REST
	return true
