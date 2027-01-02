class_name DenIce
extends RefCounted
## The ice on the gate of the den in the ruins (David, Jan 1: everybody meets magic before the first town). Fire melts it,
## so the wand from the chest is cast right where it is found. Anything else only chips it, and it grows back. Part of
## [Rescue]; the cart on the town road is under the same ice ([CartIce]).

## How thick it is: what one Fire Bolt melts is 1.
const THICK := 3.0
## A blow or an arrow takes this much, but never more than leaves so much.
const CHIP := 0.3
const CORE := 2.1
## It grows back after so long (s), this fast (per s).
const RESTS := 2.0
const GROWS := 0.5
## Bolts find it by themselves from this far away, and so near the hero has something to say about it (px).
const AIMS := 150.0
const NEAR := 72.0
## So far off (px) they have left it: back there, the lesson about the wand in the bag may come again.
const LEFT := 200.0
const SPEAKS_EVERY := 7.0

var left: float = THICK
## Who speaks up before it, the start of their lines in the story, and what the play log calls it.
var speaker: String = "hero"
var words: String = "ice_"
var log: String = "ice"
## Since something last hit it, since fire last did, and since it was gone (s).
var since_hit: float = INF
var since_fire: float = INF
var since_gone: float = INF
## The lesson about the wand came up on this visit.
var reminded: bool = false
## How long the hero has been near it with a wand or staff of their own (s).
var _tried: float = 0.0
var _met: bool = false
var _speaks_in: float = 0.6


func reset() -> void:
	left = THICK
	since_hit = INF
	since_fire = INF
	since_gone = INF
	reminded = false
	_tried = 0.0
	_met = false
	_speaks_in = 0.6


## The gate is under ice.
func is_there(w: GameWorld) -> bool:
	return left > 0.0 and w.mission.rescue.is_locked() and w.map.home != null and w.below == null


## All of it: the gate, as wide as it is (px on the map).
func _whole(w: GameWorld) -> Rect2:
	var den := w.map.home.den
	return Rect2(Vector2(den.corner + Vector2i(den.plan.gate, 0) - w.map.origin) * GridPhysics.TILE, Vector2(2.0, 1.0) * GridPhysics.TILE)


static func _hero(w: GameWorld) -> Vector2:
	return Vector2(w.player.x, w.player.y)


func _far(w: GameWorld) -> float:
	var g := _whole(w)
	return _hero(w).distance_to(_hero(w).clamp(g.position, g.end))


## What a bolt goes for without an enemy around (px on the map), or INF.
func target(w: GameWorld) -> Vector2:
	if not is_there(w) or _far(w) > AIMS:
		return Vector2.INF
	var g := _whole(w)
	# Only from in front of it.
	return Vector2(g.get_center().x, g.position.y + 2.0) if w.player.y < g.position.y else Vector2.INF


## Something that flies is at [param spot] (px on the map). True if the ice stopped it.
func struck(w: GameWorld, spot: Vector2, element: String) -> bool:
	if not is_there(w) or not _whole(w).has_point(spot):
		return false
	_hit(w, element)
	return true


## A swing. True if it reached the ice.
func swung(w: GameWorld, dir: Vector2, arc: float, reach: float) -> bool:
	if not is_there(w) or _far(w) > reach:
		return false
	var g := _whole(w)
	if arc < 360.0 and not Movement.in_arc(dir, _hero(w).clamp(g.position, g.end) - _hero(w), arc):
		return false
	_hit(w, w.weapon.element)
	return true


func _hit(w: GameWorld, element: String) -> void:
	var fresh := since_hit > RESTS
	since_hit = 0.0
	if element == "fire":
		since_fire = 0.0
		left = maxf(0.0, left - 1.0)
		if left > 0.0:
			w.note(log, "melts", roundi(left))
			return
		since_gone = 0.0
		w.sound("shatter")
		w.note(log, "gone", roundi(_tried))
		w.save_wanted = true
		return
	w.sound("clank")
	if fresh:
		w.note(log, "chipped")
	if _speaks_in < SPEAKS_EVERY - 1.5:
		_speaks_in = minf(_speaks_in, 0.5)
	var least := _least(w)
	if left > least:
		left = maxf(least, left - CHIP)
		if left <= 0.0:
			since_gone = 0.0
			w.sound("shatter")
			w.note(log, "gone", roundi(_tried))
			w.save_wanted = true


## Steel gets this far. Nobody is ever stuck before the den: without any wand or staff to their name, patience does it too.
func _least(w: GameWorld) -> float:
	return CORE if w.gear == null or w.gear.has_magic() or w.mission.rescue.step < Rescue.Step.OPENED else 0.0


## The wand or staff that lies in the bag while the hero stands before the ice, or "".
func bagged(w: GameWorld) -> String:
	if not _asks(w) or w.gear == null or w.gear.magic_weapon() != null:
		return ""
	return w.gear.magic_in_bag()


## The hero is before the ice with everything else done.
func _asks(w: GameWorld) -> bool:
	return is_there(w) and w.mission.rescue.step == Rescue.Step.OPENED and _far(w) < NEAR


func update(w: GameWorld, dt: float) -> void:
	since_hit += dt
	since_fire += dt
	since_gone += dt
	if not is_there(w):
		return
	# What fire took stays gone; what was only chipped closes again.
	var whole := ceilf(left - 0.001)
	if since_hit > RESTS and left < whole:
		left = minf(whole, left + GROWS * dt)
	var far := _far(w)
	if far > LEFT:
		reminded = false
	if far > NEAR:
		return
	if _asks(w) and w.gear != null and w.gear.has_magic():
		_tried += dt
		if w.tuning().magic_mana and w.weapon.magic and w.magic.mana < w.magic.most_mana * 0.15:
			# Nobody has to wait for it here.
			w.magic.mana = w.magic.most_mana * 0.3
	_speaks_in -= dt
	var m := w.mission
	if _speaks_in > 0.0 or m.bark_left > 0.0 or m.talk != null or Mission._is_danger(w) or since_fire < 3.0:
		return
	var what := _thought(w)
	if what == "":
		return
	_speaks_in = SPEAKS_EVERY
	if what == "met":
		_met = true
		w.note(log, "met", m.rescue.step)
	m.bark_by(speaker, m.quest.next_line(w, words + what))


## Which of the lines fits.
func _thought(w: GameWorld) -> String:
	if not _met:
		return "met"
	if _asks(w) and w.gear != null and w.gear.has_magic():
		return "bag" if bagged(w) != "" else "cast" if w.weapon.magic else "swap"
	return "chips" if since_hit < 3.0 and left < THICK else ""


func to_dict() -> Dictionary:
	return {"left": left, "met": _met, "tried": _tried}


## [param melted]: the den was open already, or its key found, in a game from before there was ice.
func apply_dict(d: Dictionary, melted: bool) -> void:
	reset()
	left = float(d.get("left", 0.0 if melted else THICK))
	_met = bool(d.get("met", false))
	_tried = float(d.get("tried", 0.0))


func to_snapshot() -> Array:
	return [since_hit, since_fire, since_gone, reminded, _speaks_in]


func apply_snapshot(s: Array) -> void:
	if s.size() == 5:
		since_hit = float(s[0])
		since_fire = float(s[1])
		since_gone = float(s[2])
		reminded = bool(s[3])
		_speaks_in = float(s[4])
