class_name FortPlan
extends RefCounted
## A fort laid out from a seed, like something built from blocks: towers, ranges of rooms along
## the outer walls, a keep and a yard, all on one grid of tiles with several storeys. A storey is
## three blocks high (two of room, one of floor), so everything fits inside what you see from
## outside. What is on top of a room is a roof you can walk on; every edge gets a battlement.
##
## Cells count from the lower left corner, y up (north). North walls are two cells thick, because
## you see their face. There is one way in: the gate in the middle of the south side.

## What a cell of a storey is.
enum { VOID, ROOM, OPEN, WALL, DOOR, PARAPET, TIMBER, PILLAR, CHIMNEY, STAIRS }
## What floors are made of.
enum { PAVING, FLAGSTONE, PLANKS, TILES, COBBLE }

## Kinds of room, each furnished its own way ([member FortDef.rooms]).
const ROOMS: Array[String] = ["hall", "kitchen", "store", "barracks", "armory", "smithy", "guard", "workshop",
	"officers", "study", "tower", "loft", "gatehouse", "deck", "lookout", "yard", "field"]
const LEAST := Vector2i(44, 38)
const MOST := 60
## Tiles in front of the gate that belong to the fort (catapults stand there).
const FIELD := 4
const TRIES := 40
const GATE_TOWER := Vector2i(7, 10)
const PASSAGE := 4
## Blocks per storey.
const STOREY := 3


## A room, a roof to walk on, or the yard.
class Room:
	extends RefCounted
	var kind: String = ""
	var level: int = 0
	## Its floor, without walls.
	var rect: Rect2i = Rect2i()
	## Its cells -> true, where it isn't all of [member rect].
	var spots: Dictionary = {}

	func has(c: Vector2i) -> bool:
		return rect.has_point(c) and (spots.is_empty() or spots.has(c))


## A piece of furniture at its place.
class Thing:
	extends RefCounted
	var piece: FortDef.Piece
	## Its lower left cell.
	var at: Vector2i = Vector2i.ZERO
	var level: int = 0


## A window in the wall cell [member at], seen from outside in direction [member out].
class Pane:
	extends RefCounted
	var at: Vector2i = Vector2i.ZERO
	var level: int = 0
	var out: Vector2i = Vector2i.ZERO
	## An arrow slit, not a barred window.
	var slit: bool = false


## A two cells wide opening through a wall: [member rect] is the cells it goes through.
class Doorway:
	extends RefCounted
	var rect: Rect2i = Rect2i()
	var level: int = 0


## Somebody who is at home there: "keeper" (of the shop or the inn), "guest", "family" or "child".
class Dweller:
	extends RefCounted
	var who: String = ""
	var at: Vector2i = Vector2i.ZERO
	var level: int = 0


var size: Vector2i = Vector2i.ZERO
## Per storey, the ground first: what each cell is, and what its floor is made of.
var cells: Array[PackedByteArray] = []
var floors: Array[PackedByteArray] = []
var flights: Array[FortFlight] = []
var things: Array[Thing] = []
var windows: Array[Pane] = []
var openings: Array[Doorway] = []
## Wall cells with a torch: x, y, storey.
var torches: Array[Vector3i] = []
var rooms: Array[Room] = []
## Lower left cell of the stairs to the basement (a [Stairwell]), and the left cell of the
## middle of the gate.
var well: Vector2i = Vector2i.ZERO
var well_flip: bool = false
var gate: int = 0
## Stairs lead down from here.
var has_well: bool = true
## A home drawn by hand ([method from_rows]): what its walls are made of (tiles in assets/sprites/home),
## and its picture from outside, whose left edge is [member face_left] px beside that of the first cell.
var style: String = ""
var face: String = ""
var face_left: int = 0
## How far north of its walls that picture reaches (tiles).
var face_hides: int = 8
## Who is at home in it, if anybody ([Townsfolk]).
var people: Array[Dweller] = []

var _def: FortDef
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Cells nothing may be put on, per storey: at doors and stairs.
var _busy: Array[Dictionary] = []


## The fort [param seed_value] gives, its stairs down mirrored if [param flip] (see [Stairwell]).
## Null if there is none, which shouldn't happen.
static func make(def: FortDef, seed_value: int, flip: bool = false) -> FortPlan:
	for k: int in TRIES:
		var p := FortPlan.new()
		p._def = def
		p.well_flip = flip
		p._rng.seed = hash([seed_value, k, "fort"])
		if p._build():
			return p
	return null


## Drawn as text, the north first: "#" wall, "W" a wall with a window, "D" the door out, and floor:
## "." planks, "," flagstones, ":" tiles, "|" the same as "." in a way through a wall. [param upper] is the storey
## above, if there is one: stairs lead there, whose lower left cell is [param stairs].
static func from_rows(rows: Array[String], upper: Array[String] = [], stairs: Vector2i = Vector2i.ZERO) -> FortPlan:
	var p := FortPlan.new()
	p.has_well = false
	p.size = Vector2i(rows[0].length(), rows.size())
	p._levels(1 if upper.is_empty() else 2)
	p._draw(rows, 0)
	if not upper.is_empty():
		p._draw(upper, 1)
		p.flights.append(FortFlight.new(FortFlight.Way.NORTH, stairs, 0))
	return p


func _draw(rows: Array[String], level: int) -> void:
	for y: int in size.y:
		var row := rows[size.y - 1 - y]
		for x: int in size.x:
			var c := Vector2i(x, y)
			match row[x]:
				"#", "W":
					_lay(c, level, WALL)
				"D":
					_lay(c, level, DOOR, PLANKS)
				".", "|":
					_lay(c, level, ROOM, PLANKS)
				",":
					_lay(c, level, ROOM, FLAGSTONE)
				":":
					_lay(c, level, ROOM, TILES)
	for y: int in size.y:
		for x: int in size.x:
			var c := Vector2i(x, y)
			var sign := rows[size.y - 1 - y][x]
			if sign == "W":
				var pane := Pane.new()
				pane.at = c
				pane.level = level
				for d: Vector2i in Terrain.N4:
					if at(c + d, level) == VOID:
						pane.out = d
				windows.append(pane)
			elif sign == "D" and at(c + Vector2i(-1, 0), level) != DOOR:
				var way := Doorway.new()
				way.rect = Rect2i(c, Vector2i(2, 1))
				way.level = level
				openings.append(way)
				gate = x


func levels() -> int:
	return cells.size()


func has(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func at(c: Vector2i, level: int) -> int:
	return cells[level][c.y * size.x + c.x] if has(c) and level >= 0 and level < cells.size() else VOID


func floor_at(c: Vector2i, level: int) -> int:
	return floors[level][c.y * size.x + c.x]


## Under a ceiling, walls included (doors to the open are part of the open).
func is_inside(c: Vector2i, level: int) -> bool:
	match at(c, level):
		ROOM, WALL, PILLAR, STAIRS:
			return true
		DOOR:
			for d: Vector2i in Terrain.N4:
				var n := at(c + d, level)
				if n == OPEN or (n == VOID and c.y == 0):
					return false
			return true
	return false


## The cells of a storey that can be walked on -> true. Things stand in the way.
func walkable(level: int) -> Dictionary:
	var out: Dictionary = {}
	for i: int in size.x * size.y:
		var kind := cells[level][i]
		if kind == ROOM or kind == OPEN or kind == DOOR:
			out[Vector2i(i % size.x, i / size.x)] = true
	if level == 0 and has_well:
		for c: Vector2i in Stairwell.steps(well_flip):
			out[well + c] = true
		for c: Vector2i in _well().opening(false):
			out[c] = true
	for t: Thing in things:
		if t.level == level and not t.piece.hangs:
			for c: Vector2i in t.piece.blocks:
				out.erase(t.at + c)
	for f: FortFlight in flights:
		if f.level == level and f.way == FortFlight.Way.NORTH:
			# The steps go on up over the floor there.
			for c: Vector2i in _of(f.top()):
				out.erase(c)
	return out


## Every place someone coming through the gate can walk to: (x, y, storey) -> true.
func reached() -> Dictionary:
	var open: Array[Dictionary] = []
	for k: int in levels():
		open.append(walkable(k))
	var start := Vector3i(gate, 0, 0)
	var seen: Dictionary = {start: true}
	var queue: Array[Vector3i] = [start]
	var on: Dictionary = {}
	for f: FortFlight in flights:
		for c: Vector2i in _of(f.rect):
			on[Vector3i(c.x, c.y, f.level)] = f
			on[Vector3i(c.x, c.y, f.level + 1)] = f
	var k := 0
	while k < queue.size():
		var here := queue[k]
		k += 1
		var next: Array[Vector3i] = []
		var f: FortFlight = on.get(here)
		if f != null:
			next.append(Vector3i(here.x, here.y, f.level + 1 if here.z == f.level else f.level))
		for d: Vector2i in Terrain.N4:
			var to := here + Vector3i(d.x, d.y, 0)
			var g: FortFlight = on.get(to)
			if f != g and not _steps_on(f, here, to) and not _steps_on(g, to, here):
				continue
			next.append(to)
		for to: Vector3i in next:
			if not seen.has(to) and open[to.z].has(Vector2i(to.x, to.y)):
				seen[to] = true
				queue.append(to)
	return seen


## Does [param outside] lie at the open end of [param f], beside its cell [param inside]?
static func _steps_on(f: FortFlight, inside: Vector3i, outside: Vector3i) -> bool:
	if f == null:
		return false
	return (f.foot() if inside.z == f.level else f.top()).has_point(Vector2i(outside.x, outside.y))


static func _of(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


func _well() -> Stairwell:
	var s := Stairwell.new()
	s.upper = well
	s.lower = well
	s.flip = well_flip
	return s


# ------------------------------------------------------------------ building it

func _build() -> bool:
	var r := _rng
	size = Vector2i(r.randi_range(_def.smallest.x, _def.largest.x), r.randi_range(_def.smallest.y, _def.largest.y))
	var top := size.y - 1
	var room := (size.x - LEAST.x) / 5
	var widest := mini(_def.tower_width.y, 8 + room)
	# Corner towers: south west, south east, north west, north east.
	var towers: Array[Rect2i] = []
	var high: Array[int] = []
	for k: int in 4:
		var s := Vector2i(r.randi_range(_def.tower_width.x, widest), r.randi_range(_def.tower_depth.x, _def.tower_depth.y))
		towers.append(Rect2i(Vector2i(0 if k % 2 == 0 else size.x - s.x, 0 if k < 2 else size.y - s.y), s))
		high.append(r.randi_range(_def.tower_storeys.x, _def.tower_storeys.y))
	var most := 0
	for n: int in high:
		most = maxi(most, n)
	_levels(maxi(most, 4) + 1)
	# The keep, with the way down to the basement in one of its front corners.
	var keep := Rect2i(0, 0, r.randi_range(20, 20 + room * 2), r.randi_range(17, 19))
	keep.position = Vector2i((size.x - keep.size.x) / 2 + r.randi_range(-1, 1), size.y - keep.size.y)
	well = Vector2i(keep.position.x if well_flip else keep.end.x - Stairwell.SIZE.x, keep.position.y)
	# Ranges of rooms along the outer walls.
	var north := r.randi_range(8, 9)
	var west_end := r.randf() < 0.5
	for side: int in 2:
		var from := towers[2].end.x - 1 if side == 0 else keep.end.x - 1
		var to := keep.position.x if side == 0 else towers[3].position.x
		_box(Rect2i(from, top - north, to - from + 1, north), 0, 1, TILES if (side == 0) == west_end else FLAGSTONE, "kitchen" if (side == 0) == west_end else "store")
	var kinds: Array[String] = ["barracks", "armory", "barracks", "smithy", "armory", "barracks"]
	var swap := r.randf() < 0.5
	for side: int in 2:
		var low := towers[side]
		var up := towers[2 + side]
		var wide := r.randi_range(8, 8 + mini(2, room))
		var span := Rect2i(1 if side == 0 else size.x - 1 - wide, low.end.y - 1, wide, up.position.y - low.end.y + 2)
		var mine: Array[String] = kinds.slice(0, 3) if (side == 0) != swap else kinds.slice(3, 6)
		_split(span, mine)
	var middle := size.x / 2 + r.randi_range(-2, 2)
	gate = middle - 1
	var south := r.randi_range(7, 8)
	var gates: Array[Rect2i] = [Rect2i(Vector2i(middle - 2 - GATE_TOWER.x, 0), GATE_TOWER), Rect2i(Vector2i(middle + 2, 0), GATE_TOWER)]
	var works := r.randf() < 0.5
	for side: int in 2:
		var from := towers[0].end.x - 1 if side == 0 else gates[1].end.x - 1
		var to := gates[0].position.x if side == 0 else towers[1].position.x
		_box(Rect2i(from, 1, to - from + 1, south), 0, 1, FLAGSTONE, "guard" if (side == 0) == works else "workshop")
	# The keep gets narrower toward the top.
	_box(keep, 0, 2, PLANKS, "hall")
	rooms[-1].kind = "officers"
	var upper := Rect2i(keep.position.x + r.randi_range(2, 5), 0, 0, r.randi_range(11, 13))
	upper.size.x = keep.size.x - (upper.position.x - keep.position.x) - r.randi_range(2, 5)
	upper.position.y = size.y - upper.size.y
	var tall := r.randf() < 0.7
	if tall:
		_box(upper, 2, 3, PLANKS, "study")
	for c: Vector2i in _of(Rect2i(well, Stairwell.SIZE)):
		_lay(c, 0, STAIRS)
	for c: Vector2i in _well().opening(false):
		_busy[0][c + Vector2i(0, 1)] = true
	# The gate: a passage between two towers, with a room over it.
	_box(Rect2i(middle - 3, 0, PASSAGE + 2, GATE_TOWER.y), 1, 2, PLANKS, "gatehouse")
	for y: int in GATE_TOWER.y:
		for x: int in PASSAGE:
			_lay(Vector2i(middle - 2 + x, y), 0, DOOR if y == 0 or y == GATE_TOWER.y - 1 else ROOM, COBBLE)
	for g: Rect2i in gates:
		_box(g, 0, r.randi_range(_def.gate_storeys.x, _def.gate_storeys.y), PLANKS, "tower")
	var timber: Array[bool] = []
	for k: int in 4:
		_box(towers[k], 0, high[k], PLANKS, "tower")
		timber.append(r.randf() < _def.timber_roofs)
		if timber[k]:
			for c: Vector2i in _of(towers[k]):
				_lay(c, high[k], TIMBER)
	_yard()
	if r.randf() < 0.8:
		# A balcony over the yard.
		var wide := r.randi_range(6, 9)
		var from := r.randi_range(keep.position.x + 1, keep.end.x - 1 - wide)
		for c: Vector2i in _of(Rect2i(from, keep.position.y - 3, wide, 3)):
			_lay(c, 1, OPEN, PAVING)
	_roofs()
	# Stairs, each storey on the next wall round.
	for k: int in 4:
		for level: int in high[k] - (1 if timber[k] else 0):
			if not _climb(towers[k], level, level):
				return false
	for g: Rect2i in gates:
		var n := 0
		while at(g.position + Vector2i(2, 3), n) == ROOM:
			if not _climb(g, n, 0):
				return false
			n += 1
	if not _climb(keep, 0, r.randi_range(0, 2)) or not _climb(upper if tall else keep, 1, r.randi_range(0, 2)):
		return false
	if tall and not _climb(upper, 2, r.randi_range(0, 2)):
		return false
	_doors()
	_pillars(keep)
	if not _all_reached():
		return false
	_windows()
	_furnish()
	_chimneys()
	return true


func _levels(count: int) -> void:
	for k: int in count:
		var none := PackedByteArray()
		none.resize(size.x * size.y)
		cells.append(none)
		floors.append(none.duplicate())
		_busy.append({})


func _lay(c: Vector2i, level: int, kind: int, made_of: int = FLAGSTONE) -> void:
	cells[level][c.y * size.x + c.x] = kind
	floors[level][c.y * size.x + c.x] = made_of


## Walls round [param r] and a room in them, on the storeys from [param from] to before [param to].
func _box(r: Rect2i, from: int, to: int, upstairs: int, kind: String) -> void:
	for level: int in range(from, to):
		var made_of := upstairs if level > 0 or kind == "kitchen" else (PLANKS if kind == "barracks" else FLAGSTONE)
		for c: Vector2i in _of(r):
			var edge := c.x == r.position.x or c.x == r.end.x - 1 or c.y == r.position.y or c.y >= r.end.y - 2
			_lay(c, level, WALL if edge else ROOM, made_of)
		var room := Room.new()
		room.kind = "loft" if kind == "tower" and level > 0 else kind
		room.level = level
		room.rect = Rect2i(r.position + Vector2i.ONE, r.size - Vector2i(2, 3))
		rooms.append(room)


## A long range as several rooms, one after the other from the south.
func _split(span: Rect2i, kinds: Array[String]) -> void:
	var count := clampi(span.size.y / 11, 1, kinds.size())
	var from := span.position.y
	for k: int in count:
		var to := span.end.y if k == count - 1 else span.position.y + span.size.y * (k + 1) / count + _rng.randi_range(-1, 1)
		# They share the wall between them.
		_box(Rect2i(span.position.x, from, span.size.x, to - from), 0, 1, FLAGSTONE, kinds[k])
		from = to - 1


## Whatever is walled in and not built on is the yard.
func _yard() -> void:
	var out: Dictionary = {}
	var queue: Array[Vector2i] = []
	for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
		if (c.x == 0 or c.y == 0 or c.x == size.x - 1 or c.y == size.y - 1) and at(c, 0) == VOID:
			out[c] = true
			queue.append(c)
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in Terrain.N4:
			var n := c + d
			if has(n) and at(n, 0) == VOID and not out.has(n):
				out[n] = true
				queue.append(n)
	var yard := Room.new()
	yard.kind = "yard"
	for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
		if at(c, 0) == VOID and not out.has(c):
			_lay(c, 0, OPEN, COBBLE)
			yard.spots[c] = true
			yard.rect = yard.rect.merge(Rect2i(c, Vector2i.ONE)) if yard.rect.has_area() else Rect2i(c, Vector2i.ONE)
	rooms.append(yard)


## Is there something with a flat top on that storey?
func _carries(c: Vector2i, level: int) -> bool:
	return at(c, level) in [ROOM, WALL, DOOR, STAIRS]


## Everything with nothing on it is a roof to walk on, with a battlement along its edges.
func _roofs() -> void:
	for level: int in range(1, levels()):
		var edge: Array[Vector2i] = []
		for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
			if at(c, level) == VOID and _carries(c, level - 1):
				_lay(c, level, OPEN, PAVING)
		for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
			if at(c, level) == OPEN:
				for d: Vector2i in Terrain.N8:
					if at(c + d, level) == VOID:
						edge.append(c)
						break
		for c: Vector2i in edge:
			_lay(c, level, PARAPET, PAVING)
		# Each roof on its own, for what stands on it.
		var seen: Dictionary = {}
		for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
			if at(c, level) != OPEN or seen.has(c):
				continue
			var room := Room.new()
			room.level = level
			room.rect = Rect2i(c, Vector2i.ONE)
			for n: Vector2i in _region(c, level):
				seen[n] = true
				room.spots[n] = true
				room.rect = room.rect.merge(Rect2i(n, Vector2i.ONE))
			room.kind = "deck" if level == 1 else "lookout"
			rooms.append(room)


## The cells of the same kind joined to [param c].
func _region(c: Vector2i, level: int) -> Array[Vector2i]:
	var kind := at(c, level)
	var out: Array[Vector2i] = [c]
	var seen: Dictionary = {c: true}
	var k := 0
	while k < out.size():
		for d: Vector2i in Terrain.N4:
			var n := out[k] + d
			if not seen.has(n) and has(n) and at(n, level) == kind:
				seen[n] = true
				out.append(n)
		k += 1
	return out


# ------------------------------------------------------------------ stairs and doors

## Stairs up from [param level] in the building [param box], on wall number [param turn] if they fit.
func _climb(box: Rect2i, level: int, turn: int) -> bool:
	var inner := Rect2i(box.position + Vector2i.ONE, box.size - Vector2i(2, 3))
	for k: int in 6:
		var way := (turn + k) % 3 as FortFlight.Way
		var other := k >= 3
		var spots: Array[Vector2i] = []
		var long := FortFlight.LONG[way]
		if way == FortFlight.Way.WEST:
			var y := inner.position.y if other else inner.end.y - 2
			for x: int in range(inner.end.x - long - 1, inner.position.x, -1):
				spots.append(Vector2i(x, y))
		else:
			var east := (way == FortFlight.Way.NORTH) != other
			var x := inner.end.x - 2 if east else inner.position.x
			for y: int in range(inner.end.y - long - 1, inner.position.y, -1):
				spots.append(Vector2i(x, y))
		for spot: Vector2i in spots:
			var f := FortFlight.new(way, spot, level)
			if _climbs(f):
				flights.append(f)
				for c: Vector2i in _of(f.rect.merge(f.foot())) + _of(f.top()):
					_busy[level][c] = true
				for c: Vector2i in _of(f.rect.merge(f.top())):
					_busy[level + 1][c] = true
				return true
	return false


func _climbs(f: FortFlight) -> bool:
	for c: Vector2i in _of(f.rect.merge(f.foot())) + _of(f.top()):
		if at(c, f.level) != ROOM or _busy[f.level].has(c):
			return false
	for c: Vector2i in _of(f.rect.merge(f.top())):
		if not at(c, f.level + 1) in [ROOM, OPEN]:
			return false
	return true


## A way through a wall there could be.
class Way:
	extends RefCounted
	var opening: Doorway
	var cost: float = 0.0
	var between: Vector2i


## Doors: on the ground every room gets a way from the yard, some more; higher up every roof
## opens to all the rooms beside it.
func _doors() -> void:
	for level: int in levels():
		var label: Dictionary = {}
		var kinds: Array[int] = []
		for c: Vector2i in _of(Rect2i(Vector2i.ZERO, size)):
			if at(c, level) in [ROOM, OPEN] and not label.has(c):
				for n: Vector2i in _region(c, level):
					label[n] = kinds.size()
				kinds.append(at(c, level))
		# The best place for a door between any two.
		var best: Dictionary = {}
		for c: Vector2i in label:
			for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var way := _way(c, step, level, label)
				if way != null and (not best.has(way.between) or (best[way.between] as Way).cost > way.cost):
					best[way.between] = way
		var ways: Array[Way] = []
		ways.assign(best.values())
		# To the yard first, facing south so you see them from there.
		for w: Way in ways:
			var out := int(kinds[w.between.x] == OPEN) + int(kinds[w.between.y] == OPEN)
			w.cost = _rng.randf() + (0.0 if out > 0 and w.opening.rect.size.x == 2 else 1.0 if out > 0 else 2.0)
		ways.sort_custom(func(a: Way, b: Way) -> bool: return a.cost < b.cost)
		var joined := PackedInt32Array(range(kinds.size()))
		if level == 0:
			# The passage opens onto the yard by itself.
			_unite(joined, label[Vector2i(gate, 2)], label[Vector2i(gate, GATE_TOWER.y)])
		for w: Way in ways:
			var new := joined[w.between.x] != joined[w.between.y]
			var dines := level == 0 and _is_kind(w.opening, "kitchen") and _is_kind(w.opening, "hall")
			if not new and level == 0 and not dines and _rng.randf() > 0.3:
				continue
			if not _is_free(w.opening):
				continue
			_unite(joined, w.between.x, w.between.y)
			_cut(w.opening)


## Is a room of that kind on one side of it?
func _is_kind(o: Doorway, kind: String) -> bool:
	for room: Room in rooms:
		if room.kind == kind and room.level == o.level and room.rect.intersects(_reach(o)):
			return true
	return false


static func _unite(joined: PackedInt32Array, a: int, b: int) -> void:
	var from := joined[a]
	var to := joined[b]
	for i: int in joined.size():
		if joined[i] == from:
			joined[i] = to


## The way through the wall next to [param c] in direction [param step], two cells wide.
func _way(c: Vector2i, step: Vector2i, level: int, label: Dictionary) -> Way:
	var side := Vector2i(absi(step.y), absi(step.x))
	var deep := 0
	while deep < 3 and at(c + step * (deep + 1), level) == WALL and at(c + side + step * (deep + 1), level) == WALL:
		deep += 1
	var over := c + step * (deep + 1)
	if deep == 0 or not label.has(over) or label.get(c + side, -1) != label[c] or label.get(over + side, -1) != label[over] or label[c] == label[over]:
		return null
	var o := Doorway.new()
	o.level = level
	o.rect = Rect2i(c + step, Vector2i.ONE).merge(Rect2i(c + side + step * deep, Vector2i.ONE))
	if not _is_free(o):
		return null
	# In the middle of the stretch of wall they share, more or less.
	var room := 0
	for way: int in [-1, 1]:
		var k := 1
		while k < 6 and at(c + side * k * way + step, level) == WALL and label.get(c + side * k * way, -1) == label[c] and label.get(over + side * k * way, -1) == label[over]:
			k += 1
		room += k * k
	var w := Way.new()
	w.opening = o
	w.cost = room + _rng.randf() * 3.0
	w.between = Vector2i(label[c], label[over])
	return w


## Nothing in the way of a door there, on both sides, and nothing but wall beside it.
func _is_free(o: Doorway) -> bool:
	var along: Rect2i = o.rect.grow_individual(1, 0, 1, 0) if o.rect.size.x == 2 and _is_across(o) else o.rect.grow_individual(0, 1, 0, 1)
	for c: Vector2i in _of(along):
		if at(c, o.level) in [DOOR, STAIRS] or _busy[o.level].has(c):
			return false
	for c: Vector2i in _of(_reach(o)):
		if _busy[o.level].has(c):
			return false
	return true


## Does it lead north and south?
func _is_across(o: Doorway) -> bool:
	return at(o.rect.position + Vector2i(0, -1), o.level) in [ROOM, OPEN] and at(o.rect.position + Vector2i(1, -1), o.level) in [ROOM, OPEN] \
		and at(Vector2i(o.rect.position.x, o.rect.end.y), o.level) in [ROOM, OPEN]


## It with the cells before and behind it.
func _reach(o: Doorway) -> Rect2i:
	return o.rect.grow_individual(0, 1, 0, 1) if _is_across(o) else o.rect.grow_individual(1, 0, 1, 0)


func _cut(o: Doorway) -> void:
	for c: Vector2i in _of(_reach(o)):
		_busy[o.level][c] = true
	for c: Vector2i in _of(o.rect):
		var inside := at(o.rect.position - (Vector2i(0, 1) if _is_across(o) else Vector2i(1, 0)), o.level) == ROOM
		var from := o.rect.position - Vector2i(0, 1) if inside else o.rect.end - Vector2i(1, 0)
		_busy[o.level][c] = true
		floors[o.level][c.y * size.x + c.x] = floor_at(from, o.level) if has(from) and at(from, o.level) == ROOM else FLAGSTONE
	for c: Vector2i in _of(o.rect):
		cells[o.level][c.y * size.x + c.x] = DOOR
	openings.append(o)


## Pillars carry the ceiling of a wide hall.
func _pillars(keep: Rect2i) -> void:
	var hall := Rect2i(keep.position + Vector2i.ONE, keep.size - Vector2i(2, 3))
	for y: int in [hall.position.y + 4, hall.position.y + 10]:
		for x: int in [hall.position.x + 3, hall.end.x - 4]:
			var c := Vector2i(x, y)
			for level: int in 2:
				var alone := true
				for n: Vector2i in _of(Rect2i(c, Vector2i.ONE).grow(1)):
					alone = alone and at(n, level) == ROOM and not _busy[level].has(n)
				if alone:
					_lay(c, level, PILLAR, floor_at(c + Vector2i.LEFT, level))
					var t := Thing.new()
					t.piece = _def.pieces["pillar"]
					t.at = c
					t.level = level
					things.append(t)


## Can you get everywhere from the gate?
func _all_reached() -> bool:
	var seen := reached()
	for level: int in levels():
		for c: Vector2i in walkable(level):
			if not seen.has(Vector3i(c.x, c.y, level)):
				return false
	return true


# ------------------------------------------------------------------ what is in it

func _windows() -> void:
	for level: int in levels():
		for room: Room in rooms:
			if room.level != level or at(room.rect.position, level) == OPEN or room.kind in ["deck", "lookout", "yard"]:
				continue
			var tower := room.kind in ["tower", "loft"]
			var south := room.rect.position.y - 1
			var gap := 3 if room.rect.size.x > 6 else 4
			var x := room.rect.position.x + 1
			while x < room.rect.end.x:
				if _add_window(Vector2i(x, south), Vector2i(0, -1), level, tower):
					x += gap
				else:
					x += 1
			for east: bool in [false, true]:
				var y := room.rect.position.y + 2
				while y < room.rect.end.y:
					var c := Vector2i(room.rect.end.x if east else room.rect.position.x - 1, y)
					if _add_window(c, Vector2i.RIGHT if east else Vector2i.LEFT, level, true):
						y += 5
					else:
						y += 1


func _add_window(c: Vector2i, out: Vector2i, level: int, slit: bool) -> bool:
	# Only into the open, and in plain wall.
	if at(c, level) != WALL or not at(c + out, level) in [VOID, OPEN, PARAPET] or at(c - out, level) != ROOM:
		return false
	for side: int in [-1, 1]:
		var n := c + Vector2i(out.y, out.x).abs() * side
		if at(n, level) != WALL or _busy[level].has(n):
			return false
	for f: FortFlight in flights:
		if f.level <= level and f.level + 1 >= level and f.rect.grow(1).has_point(c):
			return false
	var w := Pane.new()
	w.at = c
	w.level = level
	w.out = out
	w.slit = slit
	windows.append(w)
	return true


func _furnish() -> void:
	# In front of the walls, clear of the way to the gate.
	var field := Room.new()
	field.kind = "field"
	field.rect = Rect2i(0, -FIELD, size.x, FIELD)
	rooms.append(field)
	for room: Room in rooms:
		if room.kind in ["deck", "lookout"] and room.rect.size.y < 4:
			# The balcony stays clear.
			continue
		var wants: Array[FortDef.Want] = []
		wants.assign(_def.rooms[room.kind])
		for w: FortDef.Want in wants:
			for _i: int in _rng.randi_range(w.least, w.most):
				_put(room, w.pieces[_rng.randi_range(0, w.pieces.size() - 1)])
		if room.level >= 0 and at(room.rect.position, room.level) != OPEN and room.kind not in ["deck", "lookout", "yard", "field"]:
			_light(room)


## Over every fire a chimney comes out of the roof.
func _chimneys() -> void:
	for t: Thing in things:
		if not t.piece.hangs or t.piece.glow <= 0.0:
			continue
		var level := t.level
		var c := t.at + Vector2i(1, 2)
		while level < levels() and at(c, level) == WALL:
			level += 1
		for x: int in 2 if level < levels() else 0:
			var n := c + Vector2i(x, 0)
			if at(n, level) in [OPEN, PARAPET] and not _busy[level].has(n) and not _taken.has(Vector3i(n.x, n.y, level)):
				_lay(n, level, CHIMNEY, PAVING)


## Is that cell free for something to stand on?
func _clear(c: Vector2i, room: Room, level: int) -> bool:
	if room.kind == "field":
		return room.rect.has_point(c) and not _taken.has(Vector3i(c.x, c.y, 0)) and absi(c.x - gate) > 5
	return room.has(c) and at(c, level) in [ROOM, OPEN] and not _busy[level].has(c) and not _taken.has(Vector3i(c.x, c.y, level))


## Cells with something on them (x, y, storey) -> true.
var _taken: Dictionary = {}


func _put(room: Room, piece: FortDef.Piece) -> void:
	var level := room.level
	var options: Array[Vector2i] = []
	var from := room.rect.position
	var to := room.rect.end - piece.size
	for y: int in range(from.y, to.y + 1):
		if (piece.hangs or piece.place == "north") and y != to.y:
			continue
		for x: int in range(from.x, to.x + 1):
			var c := Vector2i(x, y)
			var fits := true
			for b: Vector2i in piece.blocks:
				fits = fits and _clear(c + b, room, level)
			if not fits:
				continue
			var walled := piece.place != "north" and not piece.hangs
			for dx: int in piece.size.x if not walled else 0:
				fits = fits and at(Vector2i(x + dx, y + piece.size.y), level) == WALL
			match piece.place:
				"side":
					fits = fits and (x == from.x or x == to.x)
				"wall":
					fits = fits and (x == from.x or x == to.x or y == to.y or y == from.y)
				"middle":
					fits = fits and x > from.x and x < to.x and y > from.y and y < to.y
			if fits:
				options.append(c)
	for _try: int in mini(options.size(), 6):
		var c: Vector2i = options.pop_at(_rng.randi_range(0, options.size() - 1))
		if room.kind == "field" or piece.hangs or _leaves_ways(room, c, piece):
			var t := Thing.new()
			t.piece = piece
			t.at = c
			t.level = level
			things.append(t)
			for b: Vector2i in piece.blocks:
				_taken[Vector3i(c.x + b.x, c.y + b.y, level)] = true
			return


## With [param piece] at [param c], can you still walk to every free cell around the room?
func _leaves_ways(room: Room, c: Vector2i, piece: FortDef.Piece) -> bool:
	var free: Dictionary = {}
	var covered: Dictionary = {}
	for b: Vector2i in piece.blocks:
		covered[c + b] = true
	for n: Vector2i in _of(room.rect):
		var hung := false
		if room.has(n) and at(n, room.level) in [ROOM, OPEN] and not covered.has(n):
			if _taken.has(Vector3i(n.x, n.y, room.level)):
				hung = _hung(n, room.level)
			if hung or not _taken.has(Vector3i(n.x, n.y, room.level)):
				free[n] = true
	for f: FortFlight in flights:
		if f.level == room.level:
			for n: Vector2i in _of(f.rect.merge(f.top()) if f.way == FortFlight.Way.NORTH else f.rect):
				free.erase(n)
		elif f.level == room.level - 1:
			for n: Vector2i in _of(f.rect):
				free.erase(n)
	if free.is_empty():
		return false
	var queue: Array[Vector2i] = [free.keys()[0]]
	free.erase(queue[0])
	while not queue.is_empty():
		var n: Vector2i = queue.pop_back()
		for d: Vector2i in Terrain.N4:
			if free.has(n + d):
				free.erase(n + d)
				queue.append(n + d)
	return free.is_empty()


func _hung(c: Vector2i, level: int) -> bool:
	for t: Thing in things:
		if t.level == level and t.piece.hangs and Rect2i(t.at, t.piece.size).has_point(c):
			return true
	return false


## Torches on the wall you look at, where nothing hangs.
func _light(room: Room) -> void:
	var y := room.rect.end.y
	var last := -10
	for x: int in range(room.rect.position.x + _rng.randi_range(0, 1), room.rect.end.x):
		var c := Vector2i(x, y)
		if x - last < 6 or at(c, room.level) != WALL or _busy[room.level].has(c) or _hung(c + Vector2i(0, -1), room.level):
			continue
		var clear := at(c + Vector2i(0, -1), room.level) == ROOM
		for f: FortFlight in flights:
			clear = clear and not (f.level == room.level and f.rect.grow(1).has_point(c + Vector2i(0, -1)))
		if clear:
			torches.append(Vector3i(c.x, c.y, room.level))
			last = x


# ------------------------------------------------------------------ storage

func to_dict() -> Dictionary:
	var stored: Array[Array] = []
	for t: Thing in things:
		stored.append([t.piece.id, t.at, t.level])
	var ways: Array[Array] = []
	for f: FortFlight in flights:
		ways.append([int(f.way), f.rect.position, f.level])
	var views: Array[Array] = []
	for w: Pane in windows:
		views.append([w.at, w.level, w.out, w.slit])
	var doors: Array[Array] = []
	for o: Doorway in openings:
		doors.append([o.rect, o.level])
	return {"size": size, "cells": cells, "floors": floors, "things": stored, "flights": ways, "windows": views,
		"openings": doors, "torches": torches, "well": well, "wellFlip": well_flip, "gate": gate}


## Null if [param d] isn't a stored fort. Pieces that [param def] no longer has are left out.
static func from_dict(d: Dictionary, def: FortDef) -> FortPlan:
	var p := FortPlan.new()
	p.size = d["size"]
	p.cells.assign(d["cells"])
	p.floors.assign(d["floors"])
	for item: Array in d["things"]:
		if not def.pieces.has(str(item[0])):
			continue
		var t := Thing.new()
		t.piece = def.pieces[str(item[0])]
		t.at = item[1]
		t.level = int(item[2])
		p.things.append(t)
	for item: Array in d["flights"]:
		p.flights.append(FortFlight.new(int(item[0]) as FortFlight.Way, item[1], int(item[2])))
	for item: Array in d["windows"]:
		var w := Pane.new()
		w.at = item[0]
		w.level = int(item[1])
		w.out = item[2]
		w.slit = bool(item[3])
		p.windows.append(w)
	for item: Array in d["openings"]:
		var o := Doorway.new()
		o.rect = item[0]
		o.level = int(item[1])
		p.openings.append(o)
	p.torches.assign(d["torches"])
	p.well = d["well"]
	p.well_flip = bool(d["wellFlip"])
	p.gate = int(d["gate"])
	if p.cells.is_empty() or p.floors.size() != p.cells.size() or p.cells[0].size() != p.size.x * p.size.y:
		return null
	return p
