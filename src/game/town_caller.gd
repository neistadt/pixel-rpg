class_name TownCaller
extends RefCounted
## The last catch (David, Jan 1: meeting the bow and magic should be very hard to skip by accident): whoever comes to a town
## without a bow, or without a wand or staff, is walked up to by the hunter, or the carter, who gives them theirs. Works in
## worlds that were begun before there was either of them. Saying no is fine; then they ask again on the next visit.
## Part of [Mission].

const T := GridPhysics.TILE
## The hero is in town for so long (s) before somebody comes, and between the two of them.
const COMES := 2.5
## They come from out of sight: at least so far off to the side, or up or down (tiles).
const OUT_OF_SIGHT := Vector2i(9, 15)
const FAST := 1.05
## They stop beside the hero, call from so far off, and are gone once the hero is (px).
const BESIDE := 24.0
const CALLS := 110.0
const GONE := 260.0
const CALL_EVERY := 5.0
## The way is looked for so often (s), through so many tiles of street.
const LOOKS_EVERY := 0.4
const MOST := 1500

## Who it is: "hunter", "carter" or "" for nobody.
var who: String = ""
## Where (px of the world), where they look, and how far they walked.
var at: Vector2 = Vector2.ZERO
var face: Vector2 = Vector2.DOWN
var stride: float = 0.0
var moving: bool = false
## They said what they had to.
var is_done: bool = false
## The lesson about what they gave came up.
var reminded: bool = false
var _in: float = COMES
## Who was told no on this visit.
var _refused: Array[String] = []
var _way: Array[Vector2i] = []
var _looks_in: float = 0.0
var _calls_in: float = 0.0


func reset() -> void:
	_leave()
	_refused.clear()


func _leave() -> void:
	who = ""
	moving = false
	is_done = false
	reminded = false
	_in = COMES
	_way.clear()
	_looks_in = 0.0
	_calls_in = 0.0


func is_it(id: String) -> bool:
	return who == id


func on_map(w: GameWorld) -> Vector2:
	return Townsfolk.on_map(w, at)


## The hero can speak to them.
func is_near(w: GameWorld) -> bool:
	return who != "" and not is_done and on_map(w).distance_to(Vector2(w.player.x, w.player.y)) < Mission.TALK_REACH


## Who has something the hero lacks.
func _missing(w: GameWorld) -> String:
	if w.gear == null or w.mission.story.is_empty():
		return ""
	if not w.gear.owns_bow() and not _refused.has("hunter"):
		return "hunter"
	return "carter" if not w.gear.has_magic() and not _refused.has("carter") else ""


## What they just gave, while it lies in the bag, or "".
func bagged(w: GameWorld) -> String:
	if not is_done or reminded or w.gear == null:
		return ""
	if who == "hunter":
		return HunterCamp.BOW if w.gear.owns_bow() and not w.gear.has_bow() else ""
	return w.gear.magic_in_bag() if w.gear.magic_weapon() == null else ""


func update(w: GameWorld, dt: float) -> void:
	var town := w.townsfolk.town()
	var hero := Vector2(w.player.x, w.player.y) + Vector2(w.map.origin * T)
	if who != "" and (town == null or at.distance_to(hero) > GONE and is_done):
		_leave()
	if town == null:
		_refused.clear()
		_in = COMES
		return
	moving = false
	var busy := w.mission.talk != null or w.mission.recovery.in_bed or w._in_fort != null or w.map.storey > 0 or w.swim.active or Mission._is_danger(w)
	if who == "":
		var next := _missing(w)
		if next == "" or busy:
			return
		_in -= dt
		if _in <= 0.0:
			_come(w, town, next, hero)
		return
	if busy:
		return
	var far := at.distance_to(hero)
	if is_done or far < BESIDE:
		if far > 1.0:
			face = (hero - at).normalized()
	else:
		_walk(w, town, hero, dt)
	_calls_in -= dt
	if not is_done and far < CALLS and _calls_in <= 0.0:
		_calls_in = CALL_EVERY
		w.mission.bark_by(who, w.mission.quest.next_line(w, who + "_seeks"))
		w.sound("talk")


func _come(w: GameWorld, town: TownSite, next: String, hero: Vector2) -> void:
	var here := Vector2i((hero / T).floor())
	var best := Vector2i.MAX
	var least := INF
	for tile: Vector2i in town.streets:
		var off := (tile - here).abs()
		var far := Vector2(off).length() if off.x > OUT_OF_SIGHT.x or off.y > OUT_OF_SIGHT.y else 1000.0 - Vector2(off).length()
		if far < least:
			least = far
			best = tile
	if best == Vector2i.MAX:
		return
	who = next
	at = (Vector2(best) + Vector2(0.5, 0.5)) * T
	w.note("caller", who + " comes")


## Along the streets as far as they go, then straight on.
func _walk(w: GameWorld, town: TownSite, hero: Vector2, dt: float) -> void:
	_looks_in -= dt
	if _looks_in <= 0.0:
		_looks_in = LOOKS_EVERY
		_way = _way_to(town, Vector2i((at / T).floor()), Vector2i((hero / T).floor()))
	var step := w.tuning().move_speed * FAST * dt
	var before := at
	if not _way.is_empty():
		var next := (Vector2(_way[0]) + Vector2(0.5, 0.5)) * T
		at = at.move_toward(next, step)
		if at.distance_to(next) < 0.5:
			_way.pop_front()
	else:
		var here := on_map(w)
		var by := (hero - at).limit_length(step)
		var r := GridPhysics.move(w.map, here.x, here.y, 4.0, 4.0, by.x, by.y, false, true)
		at = Vector2(r.x, r.y) + Vector2(w.map.origin * T)
	var went := at - before
	moving = went.length() > step * 0.2
	stride += went.length()
	face = (went if moving else hero - at).normalized()


## Through the streets to the tile of them nearest to [param to].
static func _way_to(town: TownSite, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var best := from
	var k := 0
	while k < queue.size() and k < MOST and best != to:
		var c := queue[k]
		k += 1
		if c.distance_squared_to(to) < best.distance_squared_to(to):
			best = c
		for d: Vector2i in Terrain.N4:
			if town.streets.has(c + d) and not came.has(c + d):
				came[c + d] = c
				queue.append(c + d)
	var out: Array[Vector2i] = []
	while best != from:
		out.push_front(best)
		best = came[best]
	return out


## The talk with them is over.
func heard(w: GameWorld) -> void:
	if who == "" or is_done:
		return
	is_done = true
	var took := w.gear.owns_bow() if who == "hunter" else w.gear.has_magic()
	if not took:
		_refused.append(who)
		# What they carry stays offered, but not by running after the hero.
		reminded = true
	w.note("caller", who + (" gave" if took else " refused"))


func to_snapshot() -> Array:
	return [who, at, face, stride, is_done, reminded, _in, _refused.duplicate(), _calls_in]


func apply_snapshot(s: Array) -> void:
	reset()
	if s.size() != 9:
		return
	who = str(s[0])
	at = s[1]
	face = s[2]
	stride = float(s[3])
	is_done = bool(s[4])
	reminded = bool(s[5])
	_in = float(s[6])
	_refused.assign(s[7])
	_calls_in = float(s[8])
