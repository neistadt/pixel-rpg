class_name AnimalLook
extends RefCounted
## Which picture of an animal to show ([method PixelAssets.parse_frames]) and how high off the
## ground, by what it is up to.

## Px covered per full stride (all its pictures once): walking, hurrying with only a walk drawn,
## and at a run.
const WALK := 12.0
const HURRY := 18.0
const RUN := 44.0
## Px per hop.
const HOP := 26.0
const HOP_HEIGHT := 6.0
## Faster than this (px/s) it runs.
const RUNS := 45.0


## The picture to show, "" for the one standing still. [param counts]: name -> how many there are.
static func frame(e: Actors.Enemy, time: float, counts: Dictionary) -> String:
	var beat := time + e.uid * 0.37
	if e.airborne():
		return _pick("strike", counts, 0)
	if e.leap_state == Actors.Enemy.LeapState.CROUCH:
		return _pick("windup", counts, 0)
	match e.state:
		Actors.Enemy.State.WINDUP:
			return _pick("windup" if counts.has("windup") else "warn", counts, int(beat * 8.0))
		Actors.Enemy.State.DASH:
			return _stride("strike", counts, e.stride / RUN)
	if e.altitude > 0.0:
		# Birds glide in between; bees never do.
		if counts.has("glide") and e.mood == Actors.Enemy.Mood.CALM and fmod(beat, 3.0) > 1.0:
			return _pick("glide", counts, 0)
		return _pick("fly", counts, int(beat * (24.0 if e.def.wild.perches or e.altitude < 10.0 else 9.0)))
	if e.mood == Actors.Enemy.Mood.TUCKED:
		return _pick("peek" if Wildlife.is_peeking(e) else "hide", counts, 0)
	if e.mood == Actors.Enemy.Mood.WARN:
		return _pick("windup" if e.roused > 0.0 and counts.has("windup") else "warn", counts, int(beat * 12.0))
	var speed := Vector2(e.vx, e.vy).length()
	if speed < 3.0:
		if e.grazing and fmod(beat, 5.0) > 1.2:
			return _pick("graze", counts, int(beat * 4.0))
		# The nest has bees about it.
		return _pick("walk", counts, int(beat * 6.0)) if e.def.immovable else ""
	if e.def.wild.hops:
		if counts.has("run"):
			return _stride("run", counts, e.stride / HOP)
		return _pick("walk", counts, 1 if hop(e) > 1.5 else 0)
	if speed <= RUNS:
		return _stride("walk", counts, e.stride / WALK)
	if counts.has("run"):
		return _stride("run", counts, e.stride / RUN)
	return _stride("walk", counts, e.stride / HURRY)


## How high it is in its hop (px).
static func hop(e: Actors.Enemy) -> float:
	if not e.def.wild.hops or Vector2(e.vx, e.vy).length() < 3.0 or e.stun > 0.0:
		return 0.0
	return absf(sin(PI * e.stride / HOP)) * HOP_HEIGHT


## How far its picture, [param height] px tall, goes up so that its feet are at the bottom of
## its body: animals come in all sizes.
static func feet(def: EnemyDef, height: float) -> float:
	return height / 2.0 - def.radius - 1.0 if def.wild != null else 0.0


## The picture [param strides] strides on (1.5 = halfway through the second).
static func _stride(name: String, counts: Dictionary, strides: float) -> String:
	var n: int = counts.get(name, 0)
	return _pick(name, counts, int(fposmod(strides, 1.0) * n))


static func _pick(name: String, counts: Dictionary, k: int) -> String:
	var n: int = counts.get(name, 0)
	return "%s:%d" % [name, k % n] if n > 0 else ""
