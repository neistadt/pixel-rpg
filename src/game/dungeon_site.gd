class_name DungeonSite
extends RefCounted
## A planned dungeon ([WorldPlan.Placed]) at its place in a larger world: a rocky hill with
## an arched cave mouth, and in it a small hall with stairs down. The floors below are a map
## of their own ([member map], see [method DungeonBuilder.build_below]). Halfway down the
## stairs, where neither end is in view, the hero passes from the land to that map
## ([method GameWorld.go_below]), so there is nothing to load and nothing to see.
##
## The hill, in cells (y up; mirrored when [member flip]): the mouth is in row 0 at columns
## 4 and 5, a corridor leads north beside the stairwell to the hall, and the stairs go down
## from there.

## Tiles the hill covers.
const SIZE := Vector2i(19, 20)
## Where no trees grow (tiles of the world): on it, and in front so that its mouth isn't hidden.
func clearing() -> Rect2i:
	return area().grow(2).grow_individual(0, 3, 0, 0)


## The hall, corridor and stairs with their walls, without the mouth's row.
const INSIDE := Rect2i(3, 1, 13, 16)
const DOOR := 4
const HALL := Rect2i(4, 13, 9, 3)
const STAIRS := Vector2i(6, 1)
## How round the hill's corners are.
const ROUND := 4.0
## A place is looked for this far (tiles) from the planned one.
const SEARCH := 24
## Land looked at around the hill, to see that it closes no way off.
const AROUND := 8
## Places tried, best first, before giving up.
const TRIES := 800
const FORMAT := 1

## The plan cell it was planned in (names it: one per cell).
var cell: Vector2i = Vector2i.ZERO
## The rock's lower left tile in the world, and the level of the land at its foot.
var corner: Vector2i = Vector2i.ZERO
var level: int = 0
var flip: bool = false
## Everything below the land. Its first stairs lead back up here.
var map: DungeonMap = null


## A way in from the land: two tiles wide, straight into the rock.
class Mouth:
	extends RefCounted
	## The lower left of its two door cells (from [member DungeonSite.corner]), and the way in.
	var door: Vector2i
	var into: Vector2i

	func _init(at: Vector2i, way: Vector2i) -> void:
		door = at
		into = way

	## From one of its two cells to the other.
	func across() -> Vector2i:
		return Vector2i(absi(into.y), absi(into.x))

	## The two cells [param deep] cells further in (negative = in front of it).
	func cells(deep: int) -> Array[Vector2i]:
		return [door + into * deep, door + into * deep + across()]

	## The middle of its door.
	func middle() -> Vector2:
		return Vector2(door) + Vector2(0.5, 0.5) + Vector2(across()) / 2.0


## The ways in, the main one first.
func mouths() -> Array[Mouth]:
	return [Mouth.new(Vector2i(_mouth(), 0), Vector2i(0, 1))]


## The tile in front of the main mouth's left half.
func front() -> Vector2i:
	return front_of(mouths()[0])


## The tile in front of [param mouth].
func front_of(mouth: Mouth) -> Vector2i:
	return corner + mouth.door - mouth.into * 2


## How far (tiles) from the planned place it can end up.
func search() -> int:
	return SEARCH


## What it covers, in tiles.
func size() -> Vector2i:
	return SIZE


## The mouth's left column.
func _mouth() -> int:
	return mini(_turned(DOOR), _turned(DOOR + 1))


## Its tiles in the world.
func area() -> Rect2i:
	return Rect2i(corner, size())


## The hall, corridor and stairs with their walls, in tiles of the world.
func inside() -> Rect2i:
	return Rect2i(corner + _inside().position, _inside().size)


## Is that tile of the world inside the rock, walls included?
func is_inside(tile: Vector2i) -> bool:
	return _within(tile - corner)


## The same for a cell from [member corner].
func _within(c: Vector2i) -> bool:
	return _inside().has_point(c)


func _inside() -> Rect2i:
	return Rect2i(Vector2i(SIZE.x - INSIDE.end.x if flip else INSIDE.position.x, INSIDE.position.y), INSIDE.size)


## From a tile of the world to the cell of [member map]'s ground level at the same place over
## its floors.
func over_plan() -> Vector2i:
	return map.stairs[0].lower - stairs().upper + map.plan_shift(1)


func _turned(x: int) -> int:
	return SIZE.x - 1 - x if flip else x


# ------------------------------------------------------------------ finding a place

## The land around a planned place, one entry per tile.
class Around:
	extends RefCounted
	var corner: Vector2i
	var side: int
	var open: PackedByteArray = []
	var water: PackedByteArray = []
	var tier: PackedByteArray = []
	## Deep water and deep mud.
	var hard: PackedByteArray = []

	func _init(store: LandStore, from: Vector2i, length: int) -> void:
		const S := LandChunk.SIZE
		corner = from
		side = length
		open.resize(side * side)
		water.resize(side * side)
		tier.resize(side * side)
		hard.resize(side * side)
		for y: int in side:
			for x: int in side:
				var t := corner + Vector2i(x, y)
				var c := store.chunk(LandChunk.of_tile(t))
				var j := posmod(t.y, S) * S + posmod(t.x, S)
				var g := store.terrain.grounds[c.ground[j]]
				var i := y * side + x
				open[i] = 1 - c.solid[j]
				water[i] = 1 if g.wade or g.swim else 0
				tier[i] = c.tiers[j]
				hard[i] = 1 if g.swim or g.mire else 0


## Finds the hill's place as near as possible to [param tile]: level dry land if there is
## any, never closing off a way. False if there is none. The same land always gives the same
## place.
func find_place(store: LandStore, tile: Vector2i) -> bool:
	var far := search()
	var land := Around.new(store, tile - Vector2i.ONE * (far + AROUND) - size() / 2, far * 2 + AROUND * 2 + maxi(size().x, size().y))
	var cove := store.start_cove()
	var home := store.start_home()
	var options: Array[Vector3i] = []
	for dy: int in range(0, far * 2 + 1, 2):
		for dx: int in range(0, far * 2 + 1, 2):
			var at := Vector2i(AROUND + dx, AROUND + dy)
			# Nor in front of the way off the first beach.
			if cove != null and cove.area().grow(4).intersects(Rect2i(land.corner + at, size())):
				continue
			if home != null and home.reserves(Rect2i(land.corner + at, size())):
				continue
			var cost := _cost(land, at)
			if cost >= 0:
				options.append(Vector3i(cost + int(Vector2(dx - far, dy - far).length() * 3.0), at.x, at.y))
	options.sort()
	for k: int in mini(options.size(), TRIES):
		var at := Vector2i(options[k].y, options[k].z)
		if _keeps_ways(land, at):
			corner = land.corner + at
			var foot := at + mouths()[0].cells(-1)[0]
			level = land.tier[foot.y * land.side + foot.x]
			_settle(land, at)
			return true
	return false


## The place is found: whatever depends on it can be decided now.
func _settle(_land: Around, _at: Vector2i) -> void:
	pass


## How badly the hill fits at [param at] (0 = level open land); -1 = not at all, because you
## can't walk up to the mouth.
func _cost(land: Around, at: Vector2i) -> int:
	var door := at.x + _mouth()
	var foot := land.tier[(at.y - 1) * land.side + door]
	for y: int in range(at.y - 3, at.y):
		for x: int in range(door - 1, door + 3):
			var i := y * land.side + x
			if land.open[i] == 0 or land.water[i] == 1 or land.tier[i] != foot:
				return -1
	var cost := 0
	for y: int in range(at.y - 1, at.y + SIZE.y + 1):
		for x: int in range(at.x - 1, at.x + SIZE.x + 1):
			var i := y * land.side + x
			cost += land.water[i] * 12 + (2 if land.tier[i] != foot else 0)
	return cost


## Can you still walk everywhere around the hill that you could before?
func _keeps_ways(land: Around, at: Vector2i) -> bool:
	var region := Rect2i(at, size()).grow(AROUND).intersection(Rect2i(0, 0, land.side, land.side))
	var from := at + mouths()[0].cells(-1)[0]
	# From the mouth, and then from wherever you can come in from farther away, which finds
	# corners of other levels that only the way over the rock's place led to.
	for from_edges: bool in [false, true]:
		var before := reach(land, region, from, Callable(), from_edges)
		var after := reach(land, region, from, func(c: Vector2i) -> bool: return covers(c - at), from_edges)
		for i: int in before.size():
			if before[i] == 1 and after[i] == 0 and not covers(Vector2i(i % region.size.x, i / region.size.x) + region.position - at):
				return false
	return true


## 1 for each cell of [param region] (row by row) that can be walked to from [param from] with
## rock wherever [param covered] says so (func(cell) -> bool), or also from all around ([param from_edges]).
static func reach(land: Around, region: Rect2i, from: Vector2i, covered: Callable, from_edges: bool) -> PackedByteArray:
	var w := region.size.x
	# 2 = not to be walked on; so are the sides, which saves looking for them.
	var came := PackedByteArray()
	came.resize(w * region.size.y)
	for y: int in region.size.y:
		for x: int in w:
			var c := region.position + Vector2i(x, y)
			if land.open[c.y * land.side + c.x] == 0 or (covered.is_valid() and covered.call(c)):
				came[y * w + x] = 2
	var start := (from.y - region.position.y) * w + from.x - region.position.x
	came[start] = 1
	var queue := PackedInt32Array([start])
	if from_edges:
		for i: int in came.size():
			if came[i] == 0 and (i % w == 0 or i % w == w - 1 or i < w or i + w >= came.size()):
				came[i] = 1
				queue.append(i)
	var k := 0
	while k < queue.size():
		var i := queue[k]
		k += 1
		var x := i % w
		if x > 0 and came[i - 1] == 0:
			came[i - 1] = 1
			queue.append(i - 1)
		if x < w - 1 and came[i + 1] == 0:
			came[i + 1] = 1
			queue.append(i + 1)
		if i >= w and came[i - w] == 0:
			came[i - w] = 1
			queue.append(i - w)
		if i + w < came.size() and came[i + w] == 0:
			came[i + w] = 1
			queue.append(i + w)
	return came


# ------------------------------------------------------------------ the hill

## How far (cells) into the hill a cell of it is; 0 or less = outside.
static func _depth(x: int, y: int) -> float:
	var half := Vector2(SIZE) / 2.0
	var q := (Vector2(x + 0.5, y + 0.5) - half).abs() - half + Vector2(ROUND, ROUND)
	return ROUND - q.max(Vector2.ZERO).length() - minf(maxf(q.x, q.y), 0.0)


## Is that cell (from [member corner]) part of the rock?
func covers(c: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, SIZE).has_point(c) and _depth(c.x, c.y) > 0.2


## The ledges: how many levels above the land at its foot the hill is there.
func _ledge(c: Vector2i) -> int:
	if not covers(c):
		return 0
	# The rock over the mouth is two cells high.
	var into := minf(_depth(c.x, c.y), c.y - 1.5)
	if into < 1.0:
		return 0
	# Uneven edges, so it doesn't look built.
	var uneven := (absi(hash((corner + c) / 3)) % 100) / 40.0
	return 1 if into < 3.6 + uneven else 2


## What of the hill can be walked on: the mouth, corridor, hall and stairs (cells from
## [member corner]) -> true.
func open_cells() -> Dictionary:
	var out: Dictionary = {}
	for y: int in HALL.end.y:
		for dx: int in 2:
			out[Vector2i(_turned(DOOR + dx), y)] = true
	for y: int in range(HALL.position.y, HALL.end.y):
		for x: int in range(HALL.position.x, HALL.end.x):
			out[Vector2i(_turned(x), y)] = true
	var s := stairs()
	for c: Vector2i in Stairwell.steps(flip):
		out[s.upper - corner + c] = true
	for c: Vector2i in s.opening(false):
		out[c - corner] = true
	return out


## The stairs down from the hall, in tiles of the world (the lower copy is on [member map]).
func stairs() -> Stairwell:
	var s := Stairwell.new()
	s.site = self
	s.flip = flip
	s.upper = corner + Vector2i(SIZE.x - STAIRS.x - Stairwell.SIZE.x if flip else STAIRS.x, STAIRS.y)
	s.lower = s.upper
	return s


## From the stairs in the land window [param window] to the same stairs on [member map]
## (world px).
func way_down(window: DungeonMap) -> Vector2:
	return Vector2(map.stairs[0].lower - (stairs().upper - window.origin)) * GridPhysics.TILE


## Gets [param window] ready for places with an inside.
static func _make_zones(window: DungeonMap) -> void:
	var n := window.width * window.height
	if window.zone.is_empty():
		window.zone.resize(n)
		window.roof.resize(n)
		window.cover_ground.resize(n)
		window.cover_ground.fill(DungeonMap.NO_COVER)
		window.cover_tiers.resize(n)
		# The halls: at ground level, and nobody lives there.
		var hall := DungeonMap.Floor.new()
		hall.enemies = 0.0
		window.floors = [hall]


## Puts the hill into a window on the land, over whatever was there.
func stamp(window: DungeonMap) -> void:
	var def := window.terrain
	_make_zones(window)
	window.floors[0].enemies += _enemies()
	var room := Rect2i(0, 0, window.width, window.height)
	var at := corner - window.origin
	var hall_area := _inside()
	window.halls.append(Rect2i(hall_area.position + at, hall_area.size).intersection(room))
	var s := stairs()
	window.stairs.append(s.moved(-window.origin))
	var open := open_cells()
	var crag := def.role("crag")
	# Doors are part of the land; the first steps behind them can be looked into from there.
	var doors: Dictionary = {}
	var shown: Dictionary = {}
	for mouth: Mouth in mouths():
		for deep: int in Overworld.MOUTH + 1:
			for c: Vector2i in mouth.cells(deep):
				shown[c] = true
				if deep == 0:
					doors[c] = true
	for y: int in size().y:
		for x: int in size().x:
			var c := Vector2i(x, y)
			if not room.has_point(at + c) or not covers(c):
				continue
			var i := (at.y + y) * window.width + at.x + x
			var up := _ledge(c)
			var is_open := open.has(c)
			window._solid[i] = 0 if is_open else 1
			window.rise[i] = 0
			window.tiers[i] = level + up
			window.ground[i] = def.role(_door_role() if doors.has(c) else "door") if is_open else _rock(def, c)
			if up > 0:
				window.heights[i] = level + up + 0.5
			if doors.has(c):
				continue
			window.cover_ground[i] = _rock(def, c)
			window.cover_tiers[i] = level + up
			if _within(c):
				window.zone[i] = DungeonMap.ZONE_DUNGEON
				window.roof[i] = 0 if shown.has(c) else 1
				window.heights[i] = level + 0.5
				window.tiers[i] = level if is_open else Terrain.HIGH
				if not is_open:
					window.ground[i] = crag


## The ground of its doors (decides how they are painted, see [GroundBaker]).
func _door_role() -> String:
	return "door"


## How many enemies live on its ground floor (1 = TUNE "Enemy count"): nobody in the hall.
func _enemies() -> float:
	return 0.0


## The hill's ground at a cell: rock where it rises, fitted stone around the mouth, loose
## stones on its ledges.
func _rock(def: TerrainDef, c: Vector2i) -> int:
	var up := _ledge(c)
	var from_door := maxi(_mouth() - c.x, c.x - _mouth() - 1)
	if up == 0:
		return def.role("face") if c.y <= def.mountain_foot_rows and from_door <= def.mountain_arch_rock else def.role("crag")
	for d: int in range(1, def.mountain_face_rows + 1):
		if _ledge(c + Vector2i(0, d)) > up:
			return def.role("crag")
	for side: Vector2i in Terrain.N8:
		if _ledge(c + side) > up:
			return def.role("crag")
	return def.mountain_ledges[clampi(up - 1, 0, def.mountain_ledges.size() - 1)] if not def.mountain_ledges.is_empty() else def.role("top")


# ------------------------------------------------------------------ storage

## The place and all floors, with what the hero has [param seen] of them.
func to_bytes(seen: PackedByteArray) -> PackedByteArray:
	var floors: Array[Array] = []
	for f: DungeonMap.Floor in map.floors:
		floors.append([f.depth, f.rect, f.over, f.enemies, f.tough])
	var ways: Array[Array] = []
	for s: Stairwell in map.stairs:
		ways.append([s.depth, s.upper, s.lower, s.flip])
	var out := {
		"format": FORMAT, "cell": cell, "corner": corner, "level": level, "flip": flip,
		"size": Vector2i(map.width, map.height), "rows": map.plan_rows, "floors": floors, "stairs": ways,
		"boss": map.boss_room, "doors": map.door_cells,
		"solid": map._solid.compress(FileAccess.COMPRESSION_ZSTD), "seen": seen.compress(FileAccess.COMPRESSION_ZSTD),
	}
	_store_shape(out)
	return var_to_bytes(out)


## Adds what else has to be stored to know its shape, and takes it back.
func _store_shape(_out: Dictionary) -> void:
	pass


func _restore_shape(_stored: Dictionary, _fort: FortDef) -> bool:
	return true


## A new one of the shape [param shape].
static func _shaped(shape: String) -> DungeonSite:
	match shape:
		MountainSite.SHAPE:
			return MountainSite.new()
		FortSite.SHAPE:
			return FortSite.new()
	return DungeonSite.new()


## Null if [param bytes] isn't a stored dungeon. [param fort]: what forts are made of.
static func from_bytes(bytes: PackedByteArray, fort: FortDef = null) -> DungeonSite:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Dictionary or int((stored as Dictionary).get("format", 0)) != FORMAT:
		return null
	var d: Dictionary = stored
	var site := _shaped(str(d.get("shape", "")))
	site.cell = d["cell"]
	site.corner = d["corner"]
	site.level = int(d["level"])
	site.flip = bool(d["flip"])
	if not site._restore_shape(d, fort):
		return null
	var grid: Vector2i = d["size"]
	var n := grid.x * grid.y
	var solid := (d["solid"] as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
	var seen := (d["seen"] as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if solid.size() != n or seen.size() != n:
		return null
	var m := DungeonMap.new(grid.x, grid.y, solid, grid.x / 2, grid.x / 2)
	m.plan_rows = int(d["rows"])
	m.boss_room = d["boss"]
	m.door_cells = d["doors"]
	m.seen = seen
	for item: Array in d["floors"]:
		var f := DungeonMap.Floor.new()
		f.depth = int(item[0])
		f.rect = item[1]
		f.over = item[2]
		f.enemies = float(item[3])
		f.tough = float(item[4])
		m.floors.append(f)
	for item: Array in d["stairs"]:
		var s := Stairwell.new()
		s.depth = int(item[0])
		s.upper = item[1]
		s.lower = item[2]
		s.flip = bool(item[3])
		m.stairs.append(s)
	site._own(m)
	return site


## Decides its shape, before a place is looked for, and what is inside once it has one (false:
## that can't be done).
func _plan(_def: DungeonDef, _seed_value: int) -> void:
	pass


func _build(_def: DungeonDef, _seed_value: int) -> bool:
	return true


## Takes [param below] as its floors and gets them ready to walk into.
func _own(below: DungeonMap) -> void:
	map = below
	map.stairs[0].site = self
	if map.seen.is_empty():
		map.seen.resize(map.width * map.height)
	map.floor_cells()
	for z: int in map.zones():
		map.zone_floor(z)
	Sight.prepare(map)


## The dungeon planned at [param at], made now: null if the land has no room for its rock.
static func make(store: LandStore, at: Vector2i, def: DungeonDef, floors: int, most_stairs: int) -> DungeonSite:
	var site := _shaped(def.shape)
	site.cell = at
	var seed_value := absi(hash([store.plan.world_seed, at])) % 1_000_000_007
	var below := DungeonBuilder.build_below(def, floors, most_stairs, seed_value)
	# The hall is mirrored the way its stairs are.
	site.flip = below.stairs[0].flip
	site._plan(def, seed_value)
	if not site.find_place(store, store.plan.tile_of(at)) or not site._build(def, seed_value):
		return null
	site._own(below)
	return site
