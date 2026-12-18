class_name Stamina
extends RefCounted
## The hero's stamina: shield blocks and charging attacks spend it, plain attacks don't.
## It refills after a short pause with nothing spent. Running dry makes the hero tired:
## slower, no shield and no charging, and a longer pause before it starts refilling.
## Tired lasts until stamina is back to TUNE "Tired until" (a share of the bar).

const MAX := 100.0

var value: float = MAX
var tired: bool = false
## Seconds left before stamina starts refilling.
var pause: float = 0.0


func fraction() -> float:
	return clampf(value / MAX, 0.0, 1.0)


## Spends [param amount] (no-op with stamina turned off). True if this ran it dry, so the
## hero just became tired.
func spend(amount: float, t: Tuning) -> bool:
	if not t.stamina_enabled or amount <= 0.0:
		return false
	value = maxf(0.0, value - amount)
	if value <= 0.0 and not tired:
		tired = true
		pause = t.stamina_tired_delay
		return true
	if not tired:
		pause = t.stamina_regen_delay
	return false


## Counts down the pause, then refills. True on the frame the hero stops being tired.
func update(dt: float, t: Tuning) -> bool:
	if not t.stamina_enabled:
		refill()
		return false
	if pause > 0.0:
		pause -= dt
		return false
	value = minf(MAX, value + t.stamina_regen_rate * dt)
	if tired and value >= MAX * clampf(t.stamina_tired_until, 0.05, 1.0) - 0.001:
		tired = false
		return true
	return false


func refill() -> void:
	value = MAX
	tired = false
	pause = 0.0
