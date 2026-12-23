class_name Mud
extends RefCounted
## Deep mud (any ground with the "mire" attribute) and what sticks to the hero (David, Dec 23).
## It is swum through like deep water ([Swimming]), but walked into, without a hop. Whoever comes
## out is covered in it and slow until it is off: it wears off in time, a spin flings it away, and
## water washes it off. That last one the player is to find out alone: no tip or hint may tell.

## Seconds until it is off by itself, wading in water, and swimming in it.
const WADING := 1.6
const SWIMMING := 0.6
## How long the flung-off mud flies, for drawing (s).
const FLING := 0.45

## How much of the hero is covered, 0-1.
var coat: float = 0.0
## Has the hero ever made it through? Before that, it tires but nobody goes under.
var crossed: bool = false
## Seconds since it was flung off by a spin, negative = not.
var flung: float = -1.0


func reset() -> void:
	coat = 0.0
	flung = -1.0


## Every step.
func update(w: GameWorld, dt: float) -> void:
	if flung >= 0.0:
		flung = flung + dt if flung + dt < FLING else -1.0
	if w.swim.in_mud:
		coat = 1.0
		return
	if coat <= 0.0:
		return
	var takes := maxf(0.1, w.tuning().mud_lasts)
	var how := "dried"
	if w.swim.active:
		takes = SWIMMING
		how = "washed"
	else:
		var g := w.map.ground_at(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE))
		if g != null and g.wade and w.ledge_hop < 0.0:
			takes = WADING
			how = "washed"
	coat = maxf(0.0, coat - dt / takes)
	if coat <= 0.0:
		w.note("mud", how)


## The hero spun around with their weapon.
func fling(w: GameWorld) -> void:
	if coat <= 0.0 or w.swim.active:
		return
	coat = 0.0
	flung = 0.0
	w.sound("stepMud")
	w.sound("land")
	w.note("mud", "spun")


## Walking speed multiplier.
func slows(t: Tuning) -> float:
	return t.mud_slow if coat > 0.0 else 1.0


func to_dict() -> Dictionary:
	return {"coat": coat, "crossed": crossed}


func apply_dict(d: Dictionary) -> void:
	reset()
	coat = clampf(float(d.get("coat", 0.0)), 0.0, 1.0)
	crossed = bool(d.get("crossed", false))
