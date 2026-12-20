class_name EyeAdaptation
extends RefCounted
## The eyes adjusting after a doorway (David, Dec 20): stepping outdoors the sunny world
## starts washed out bright and settles; stepping inside it starts nearly black and the
## dungeon comes up out of the dark. The view draws [method amount] as a bright or dark wash.

## Seconds the full glare or dark holds before it starts to ease off.
const HOLD := 0.12

## Seconds since the last doorway (negative = eyes are adjusted).
var age: float = -1.0
var duration: float = 1.6
## True: adjusting to bright daylight (glare). False: adjusting to the dark.
var to_bright: bool = false


func start(bright: bool, seconds: float) -> void:
	to_bright = bright
	duration = maxf(0.0, seconds)
	age = 0.0 if duration > 0.0 else -1.0


func advance(dt: float) -> void:
	if age < 0.0:
		return
	age += dt
	if age >= HOLD + duration:
		age = -1.0


func active() -> bool:
	return age >= 0.0


## How strong the glare or the dark is, 1 (just came through) easing down to 0.
func amount() -> float:
	if age < 0.0:
		return 0.0
	if age <= HOLD:
		return 1.0
	var t := clampf((age - HOLD) / duration, 0.0, 1.0)
	# Fast at first, then a long gentle settle, like real eyes.
	return (1.0 - t) * (1.0 - t)
