class_name EyeAdaptation
extends RefCounted
## How the eyes adjust between the bright outdoors and the dark dungeon (David, Dec 20).
## [member level] goes from 0 (used to the dark) to 1 (used to daylight), easing toward
## wherever the hero stands. Places of the other kind look off: from inside the outdoors
## glares washed-out bright, from outside the dungeon looks nearly black. Stepping through
## a doorway, the glare (or the dark) settles as the eyes catch up.

## Brightness of the outdoors to eyes used to the dark (it washes out above 1).
const GLARE := 2.4
## Brightness of the dungeon to eyes used to daylight.
const DARK := 0.3

var level: float = 1.0


## Jumps straight to the light of where you are (a new map, or the effect turned off).
func settle(outside: bool) -> void:
	level = 1.0 if outside else 0.0


## Eases toward the light of where you are over about [param seconds].
func advance(outside: bool, dt: float, seconds: float) -> void:
	if seconds <= 0.0:
		settle(outside)
		return
	var target := 1.0 if outside else 0.0
	# Fast at first, then a long gentle settle, like real eyes.
	level = lerpf(level, target, 1.0 - exp(-dt * 3.0 / seconds))
	if absf(level - target) < 0.002:
		level = target


## How bright the outdoors looks right now (1 = as it is).
func outdoor_gain() -> float:
	return lerpf(GLARE, 1.0, level)


## How bright the dungeon looks right now (1 = as it is).
func indoor_gain() -> float:
	return lerpf(1.0, DARK, level)
