class_name HunterCamp
extends RefCounted
## The hunter on the way to the ruins of the first mission (David, Jan 1: the choice between sword, bow and magic comes
## early). Whatever broke their arm is in there, so they can't draw their bow: the hero gets it, and cuts down the pack
## that hangs in the tree, out of reach of a sword. What is said is in the quest; here is what happens. Part of [Mission].

const BOW := "bow"
const ARROWS := "arrows"
const TREE := "pack_tree"
## Where the pack hangs: from the lower left corner of the tree's tile (px), and how high above the ground it lands on.
const HANGS := Vector2(-20.0, 30.0)
const DROP := 24.0
## The limb it hangs from, above the tree's foot (px).
const ROPE := 43.0
## An arrow this near to it cuts the rope (px).
const HIT := 11.0
## Shots find the pack by themselves from this far away (px).
const AIMS := 170.0
## It falls so fast (px/s2), and lies there this long (s) before the hunter speaks.
const FALL := 420.0
const PAUSE := 0.7
## A reminder comes this often (s), and the hero may walk this far off (px) before it is over.
const REMINDS := 6.0
const LEAVES := 260.0

## The hunter asked for it, and waits for the shot.
var waits: bool = false
var is_down: bool = false
## Since the rope was cut (s), how many arrows flew, and when the next reminder is due.
var since: float = INF
var shots: int = 0
var _reminds_in: float = REMINDS


func reset() -> void:
	waits = false
	is_down = false
	since = INF
	shots = 0
	_reminds_in = 1.0


func is_here(w: GameWorld) -> bool:
	return w.map.home != null and w.map.windowed and w.below == null and w.map.home.has_camp()


## Where the hunter stands (px on the map), or INF.
func at(w: GameWorld) -> Vector2:
	return Mission._spot(w, w.map.home.hunter) if is_here(w) else Vector2.INF


## Where the pack is right now (its middle, px on the map).
func pack_at(w: GameWorld) -> Vector2:
	return _hangs_at(w) - Vector2(0.0, fallen())


## How far it fell so far (px), with a little hop where it lands.
func fallen() -> float:
	if not is_down:
		return 0.0
	var lands := sqrt(2.0 * DROP / FALL)
	if since < lands:
		return FALL * since * since / 2.0
	return DROP - maxf(0.0, sin((since - lands) / 0.16 * PI)) * 3.0 if since < lands + 0.16 else DROP


func _hangs_at(w: GameWorld) -> Vector2:
	for p: Scenery.Prop in w.map.home.props:
		if p.def.id == TREE:
			return (p.at - Vector2(w.map.origin)) * GridPhysics.TILE + HANGS
	return Vector2.INF


## The hunter asks for the shot.
func ask(w: GameWorld) -> void:
	if is_down:
		return
	waits = true
	_reminds_in = REMINDS
	w.refill_quiver()
	w.note("hunter", "asks", shots)


## What a shot goes for without an enemy around (px on the map), or INF.
func target(w: GameWorld) -> Vector2:
	if not waits or is_down or not is_here(w):
		return Vector2.INF
	var pack := _hangs_at(w)
	return pack if pack.distance_to(Vector2(w.player.x, w.player.y)) < AIMS else Vector2.INF


## An arrow is at [param spot] (px on the map). True if it cut the rope.
func struck(w: GameWorld, spot: Vector2) -> bool:
	if is_down or not is_here(w) or spot.distance_to(_hangs_at(w)) > HIT:
		return false
	is_down = true
	since = 0.0
	w.sound("chop")
	w.note("hunter", "pack down", shots)
	w.save_wanted = true
	return true


## The hero shot an arrow.
func shot(w: GameWorld) -> void:
	if target(w) != Vector2.INF:
		shots += 1
		_reminds_in = maxf(_reminds_in, 1.6)


func update(w: GameWorld, dt: float) -> void:
	if not is_here(w):
		return
	if is_down and since < INF:
		var before := since
		since += dt
		if before < 0.34 and since >= 0.34:
			w.sound("thud")
		if since >= PAUSE and w.mission.talk == null and not Mission._is_danger(w):
			since = INF
			if waits:
				waits = false
				w.mission.face(w, at(w))
				w.mission.quest.open(w, "shooting")
		return
	if not waits:
		_reminds_in -= dt
		var m := w.mission
		if _reminds_in <= 0.0 and m.bark_left <= 0.0 and m.talk == null and m.hunter_has_news(w) and at(w).distance_to(Vector2(w.player.x, w.player.y)) < Mission.HEAR_REACH:
			_reminds_in = Mission.BARK_EVERY
			m.bark_by("hunter", m.quest.next_line(w, "hunter_barks"))
		return
	if at(w).distance_to(Vector2(w.player.x, w.player.y)) > LEAVES:
		waits = false
		w.note("hunter", "left", shots)
		return
	_reminds_in -= dt
	if _reminds_in > 0.0 or w.mission.talk != null:
		return
	_reminds_in = REMINDS
	var what := ""
	if not w.weapon.ranged:
		what = "hunter_swap" if w.gear != null and w.gear.has_bow() else "hunter_bag"
	elif w.arrows_left <= 0:
		w.refill_quiver()
		what = "hunter_arrows"
	else:
		what = "hunter_aim"
	w.mission.bark_by("hunter", w.mission.quest.next_line(w, what))


func to_dict() -> Dictionary:
	return {"down": is_down, "shots": shots}


func apply_dict(d: Dictionary) -> void:
	reset()
	is_down = bool(d.get("down", false))
	shots = int(d.get("shots", 0))


func to_snapshot() -> Array:
	return [waits, since, _reminds_in]


func apply_snapshot(s: Array) -> void:
	if s.size() == 3:
		waits = bool(s[0])
		since = float(s[1])
		_reminds_in = float(s[2])
