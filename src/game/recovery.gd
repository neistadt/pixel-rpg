class_name Recovery
extends RefCounted
## A hero who dies while they look for the neighbor's pet wakes up in the neighbor's bed (David, Dec 24): they were
## found and brought back. The neighbor sits up with them and stays in the house until the hero is on their way again.
## Only while the first mission is under way; any other time [Respawn] decides. Part of [Mission].

## In bed for this long (s) before the neighbor speaks; the eyes open a little sooner.
const SLEEPS := 2.2
const EYES_OPEN := 1.5
## It gets light between these (s).
const DARK := Vector2(0.3, 1.4)
## The neighbor goes back to the yard once the hero is this far from the house (px), out of sight.
const AWAY := 420.0

## The neighbor is in the house, by the bed.
var nursing: bool = false
## The hero lies in bed and does nothing you say, until the neighbor has spoken.
var in_bed: bool = false
var age: float = 0.0
var _spoken: bool = false


func reset() -> void:
	nursing = false
	in_bed = false
	age = 0.0
	_spoken = false


## Would the neighbor of [param home] bring the hero home if they died now?
static func applies(m: Mission, home: Homestead) -> bool:
	return home != null and home.house != null and bed(home) != null and not m.story.is_empty() and m.quest.marked.has("home") and m.quest.stage != "new" and not m.quest.is_over()


## The hero is brought to the bed. Returns the tile beside it, where they get up.
func begin(home: Homestead) -> Vector2i:
	reset()
	nursing = true
	in_bed = true
	return bedside(home)


func update(w: GameWorld, home: Homestead, dt: float) -> void:
	if in_bed:
		age += dt
		w.player.invulnerable = maxf(w.player.invulnerable, 0.1)
		if not _spoken and age >= SLEEPS:
			_spoken = true
			w.mission.face(w, w.mission.person_at(w))
			w.mission.quest.open(w, "woken")
		elif _spoken:
			in_bed = false
	if not nursing:
		return
	var middle := Mission._spot(w, home.house.corner + home.house.plan.size / 2)
	nursing = in_bed or middle.distance_to(Vector2(w.player.x, w.player.y)) < AWAY
	# Nobody stands in the yard meanwhile.
	var c := home.person - w.map.origin
	if c.x >= 0 and c.y >= 0 and c.x < w.map.width and c.y < w.map.height:
		w.map._solid[c.y * w.map.width + c.x] = 0 if nursing else 1


## How black the picture is, 0-1.
func darkness() -> float:
	return 1.0 - smoothstep(DARK.x, DARK.y, age) if in_bed else 0.0


# ------------------------------------------------------------------ where

## The bed the hero gets, or null.
static func bed(home: Homestead) -> FortPlan.Thing:
	for t: FortPlan.Thing in home.house.plan.things:
		if t.piece.pillow != Vector2i.ZERO:
			return t
	return null


## The free tile next to the bed (tiles of the world).
static func bedside(home: Homestead) -> Vector2i:
	var b := bed(home)
	var area := Rect2i(b.at, b.piece.size)
	var free := home.house.plan.walkable(0)
	for c: Vector2i in _around(area):
		if free.has(c):
			return home.house.corner + c
	return home.house.hearth_side()


## The cells beside it, from the pillow down, then those at its foot.
static func _around(area: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(area.end.y - 1, area.position.y - 1, -1):
		out.append(Vector2i(area.position.x - 1, y))
		out.append(Vector2i(area.end.x, y))
	for x: int in range(area.position.x, area.end.x):
		out.append(Vector2i(x, area.position.y - 1))
	return out


## Where the neighbor stands meanwhile: two steps from there, still in the room (tiles of the world).
static func nurse_at(home: Homestead) -> Vector2i:
	var hero := bedside(home) - home.house.corner
	var best := hero
	var least := INF
	for c: Vector2i in home.house.plan.walkable(0):
		var far := Vector2(c).distance_to(hero)
		if far < 1.5:
			continue
		# Rather below the bed than behind it, where they see each other.
		var off := absf(far - 2.0) + (0.5 if c.y > hero.y else 0.0)
		if off < least:
			least = off
			best = c
	return home.house.corner + best


func to_data() -> Array:
	return [nursing, in_bed, age, _spoken]


func apply_data(d: Array) -> void:
	reset()
	if d.size() == 4:
		nursing = bool(d[0])
		in_bed = bool(d[1])
		age = float(d[2])
		_spoken = bool(d[3])
