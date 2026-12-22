class_name MountainSite
extends DungeonSite
## A dungeon under a mountain of its own in a larger world: raw caves lead in from several
## sides (David, Dec 22: only caves, no windows), and inside is a whole ground floor joining
## them, with the stairs down somewhere in it. Below it goes on like any dungeon.
##
## The mountain steps back beside its front, so it has faces to the south at different depths:
## the main cave is in the front one, others in the ones beside it or in its west and east
## sides. Cells are counted from its lower left corner, y up.

const SHAPE := "mountain"
const GRID := Vector2i(44, 36)
## The longer side.
const SIDE := 44
## Rows of the rock face over the land at its foot, and from one ledge to the next.
const FOOT := 3
const STEP := 4
const LEDGES := 5
## The ground floor keeps this far (cells) inside the mountain's outline: a wall, and rock around it.
const SKIN := 2
## Share of the ground floor's grid that is dug out.
const DUG := 0.3
const STAIR_TRIES := 80
## Tiles in front of a cave that have to be open, dry and level with it.
const APPROACH := 3
## A place with another cave is worth going this much farther for (see [method _cost]).
const CAVE_WORTH := 100
## Mountains need more room than a hill, so they look farther for it.
const FAR := 40

## Its ways in. Before it has its place: all it could have, the main one first, then those of
## each side together.
var _caves: Array[Mouth] = []
var _choices: Array[Array] = []
var _want: int = 1
## Per cell: 0 = not the mountain, else 1 + how many levels it rises there.
var _rise: PackedByteArray = PackedByteArray()
## Per cell: 1 = floor.
var _floor: PackedByteArray = PackedByteArray()
## 1 = at least one cell inside the outline (see [method _within]).
var _core: PackedByteArray = PackedByteArray()
var _stairs_at: Vector2i = Vector2i.ZERO
var _crowd: float = 0.0


func mouths() -> Array[Mouth]:
	return _caves


func search() -> int:
	return FAR


func size() -> Vector2i:
	return GRID


func covers(c: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, GRID).has_point(c) and _rise[c.y * GRID.x + c.x] > 0


func _inside() -> Rect2i:
	return Rect2i(Vector2i.ZERO, GRID).grow(-1)


func _within(c: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, GRID).has_point(c) and _core[c.y * GRID.x + c.x] == 1


func _ledge(c: Vector2i) -> int:
	return maxi(0, _rise[c.y * GRID.x + c.x] - 1) if Rect2i(Vector2i.ZERO, GRID).has_point(c) else 0


func _door_role() -> String:
	return "cave"


func _enemies() -> float:
	return _crowd


func open_cells() -> Dictionary:
	var out: Dictionary = {}
	for i: int in _floor.size():
		if _floor[i] == 1:
			out[Vector2i(i % GRID.x, i / GRID.x)] = true
	return out


func stairs() -> Stairwell:
	var s := Stairwell.new()
	s.site = self
	s.flip = flip
	s.upper = corner + _stairs_at
	s.lower = s.upper
	return s


## Raw rock, with loose stones on the ledges.
func _rock(def: TerrainDef, c: Vector2i) -> int:
	var up := _ledge(c)
	if up == 0:
		return def.role("crag")
	for d: int in range(1, def.mountain_face_rows + 1):
		if _ledge(c + Vector2i(0, d)) > up:
			return def.role("crag")
	for side: Vector2i in Terrain.N8:
		if _ledge(c + side) > up:
			return def.role("crag")
	return def.mountain_ledges[clampi(up - 1, 0, def.mountain_ledges.size() - 1)] if not def.mountain_ledges.is_empty() else def.role("top")


# ------------------------------------------------------------------ its shape

func _plan(def: DungeonDef, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7177
	_want = rng.randi_range(def.mouths.x, def.mouths.y)
	_crowd = def.ground_enemies
	# The front reaches from column a to b; beside it the mountain starts farther back.
	var a := rng.randi_range(10, 13)
	var b := GRID.x - rng.randi_range(10, 13)
	var back_west := rng.randi_range(4, 8)
	var back_east := rng.randi_range(4, 8)
	var south := PackedInt32Array()
	for x: int in GRID.x:
		south.append(back_west if x < a else (0 if x < b else back_east))
	# The sides are a little uneven.
	var from := PackedInt32Array()
	var to := PackedInt32Array()
	for y: int in GRID.y:
		from.append(rng.randi_range(0, 1) if y % 5 == 0 else from[y - 1])
		to.append(GRID.x - rng.randi_range(0, 1) if y % 5 == 0 else to[y - 1])
	_raise(south, from, to, rng.randi_range(0, 999))
	_choices = [[], [], [], []]
	for k: int in 3:
		_choices[0].append(Mouth.new(Vector2i(rng.randi_range(a + 4, b - 6), 0), Vector2i(0, 1)))
		_choices[1].append(Mouth.new(Vector2i(rng.randi_range(4, a - 5), back_west), Vector2i(0, 1)))
		_choices[2].append(Mouth.new(Vector2i(rng.randi_range(b + 3, GRID.x - 6), back_east), Vector2i(0, 1)))
		# In the sides: on rows that share one edge.
		var row := 5 * rng.randi_range(3, 5) + 1
		_choices[3].append(Mouth.new(Vector2i(from[row], row), Vector2i(1, 0)) if (k + a) % 2 == 0 else Mouth.new(Vector2i(to[row] - 1, row), Vector2i(-1, 0)))
	# The main cave comes first, the other sides in any order.
	for k: int in [3, 2]:
		var j := rng.randi_range(1, k)
		var kept := _choices[k]
		_choices[k] = _choices[j]
		_choices[j] = kept
	_caves = [_choices[0][0]]


## Works out how high the mountain is everywhere: a face over the land, then ledges.
func _raise(south: PackedInt32Array, from: PackedInt32Array, to: PackedInt32Array, salt: int) -> void:
	_rise.resize(GRID.x * GRID.y)
	for y: int in GRID.y:
		for x: int in GRID.x:
			# Round at the two corners behind.
			var off := Vector2(maxf(0.0, maxf(6.0 - x, x - GRID.x + 7.0)), maxf(0.0, y - GRID.y + 7.0))
			if y < south[x] or x < from[y] or x >= to[y] or off.length() > 6.5:
				continue
			var into := y - south[x]
			var up := 0
			while up < LEDGES and into >= FOOT + up * STEP + (Overworld._wobble(x + salt, up, 2) if up > 0 else 0):
				up += 1
			# The sides are steeper, and the back goes down again.
			var side := mini(x - from[y], to[y] - 1 - x)
			var slope := absi(hash(Vector2i(y / 3, salt))) % 2
			for k: int in range(LEDGES, 0, -1):
				if side < 1 + (k - 1) * 3 + (slope if k > 1 else 0) or GRID.y - 1 - y < k * 2 - 1:
					up = mini(up, k - 1)
			_rise[y * GRID.x + x] = 1 + up
	_core = _shrunk(1)


## 1 for the cells with only mountain for [param by] cells around them.
func _shrunk(by: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(GRID.x * GRID.y)
	for y: int in range(by, GRID.y - by):
		for x: int in range(by, GRID.x - by):
			var all := true
			for dy: int in range(-by, by + 1):
				for dx: int in range(-by, by + 1):
					all = all and _rise[(y + dy) * GRID.x + x + dx] > 0
			out[y * GRID.x + x] = 1 if all else 0
	return out


# ------------------------------------------------------------------ its place

## Can the hero walk up to [param mouth] with the mountain at [param at]? Always on the level
## of the main cave: the floor inside is level.
func _walk_up(land: Around, at: Vector2i, mouth: Mouth, foot: int) -> bool:
	for deep: int in range(1, APPROACH + 1):
		for wide: int in range(-1, 3):
			var c := at + mouth.door - mouth.into * deep + mouth.across() * wide
			var i := c.y * land.side + c.x
			if land.open[i] == 0 or land.water[i] == 1 or land.tier[i] != foot:
				return false
	return true


## The caves there can be with the mountain at [param at], at most one per side.
func _fitting(land: Around, at: Vector2i, foot: int) -> Array[Mouth]:
	var out: Array[Mouth] = []
	for side: Array in _choices:
		for mouth: Mouth in side:
			if (side != _choices[0] or mouth == _caves[0]) and _walk_up(land, at, mouth, foot):
				out.append(mouth)
				break
	return out


func _foot(land: Around, at: Vector2i) -> int:
	var c := at + _caves[0].cells(-1)[0]
	return land.tier[c.y * land.side + c.x]


func _cost(land: Around, at: Vector2i) -> int:
	var foot := _foot(land, at)
	if not _walk_up(land, at, _caves[0], foot):
		return -1
	# A look at some of the tiles will do.
	var cost := 0
	for y: int in range(at.y, at.y + GRID.y, 3):
		for x: int in range(at.x, at.x + GRID.x, 3):
			var i := y * land.side + x
			cost += land.water[i] * 12 + (1 if land.tier[i] > foot + 1 else 0)
	return cost + maxi(0, _want - _fitting(land, at, foot).size()) * CAVE_WORTH


func _settle(land: Around, at: Vector2i) -> void:
	_caves = _fitting(land, at, _foot(land, at))
	_caves.resize(mini(_caves.size(), _want))
	_choices.clear()
	# Rock face over a cave in a side, so it is a hole in a wall and not in a ledge.
	for mouth: Mouth in _caves:
		for deep: int in 3 if mouth.into.x != 0 else 0:
			for row: int in range(-1, 5):
				var c := mouth.door + mouth.into * deep + Vector2i(0, row)
				if covers(c):
					_rise[c.y * GRID.x + c.x] = 1


# ------------------------------------------------------------------ its ground floor

func _build(_def: DungeonDef, seed_value: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 9929
	var room := _shrunk(SKIN)
	if not _place_stairs(room, rng):
		return false
	# What the cave has to stay out of: the rock around it, row by row, and the stairs.
	var taken: Array[Rect2i] = [Rect2i(_stairs_at, Stairwell.SIZE)]
	for y: int in GRID.y:
		var x := 0
		while x < GRID.x:
			var start := x
			while x < GRID.x and room[y * GRID.x + x] == 0:
				x += 1
			if x > start:
				taken.append(Rect2i(start, y, x - start, 1))
			x += 1
	var grid := DungeonMap.generate(GRID.x, GRID.y, seed_value, DUG, false, false, taken)
	var s := Stairwell.new()
	s.flip = flip
	s.upper = _stairs_at
	s.lower = _stairs_at
	DungeonBuilder._add_stairs(grid, s, false, taken)
	for mouth: Mouth in _caves:
		var first := mouth.cells(2)[0]
		DungeonBuilder.dig_way(grid, Vector2i(mini(first.x, first.x + mouth.into.x), first.y), taken)
		for deep: int in 2:
			for c: Vector2i in mouth.cells(deep):
				grid.dig(c.x, c.y)
	_floor.resize(GRID.x * GRID.y)
	for i: int in _floor.size():
		_floor[i] = 1 - grid._solid[i]
	return true


## The stairs go far from the main cave, clear of all of them and of the middle, where the
## digging starts.
func _place_stairs(room: PackedByteArray, rng: RandomNumberGenerator) -> bool:
	var clear: Array[Rect2i] = [Rect2i(GRID / 2, Vector2i.ONE).grow(3)]
	for mouth: Mouth in _caves:
		clear.append(Rect2i(mouth.cells(3)[0], Vector2i.ONE).grow(3))
	var best := -1.0
	for _try: int in STAIR_TRIES:
		var at := Vector2i(rng.randi_range(1, GRID.x - Stairwell.SIZE.x - 1), rng.randi_range(1, GRID.y - Stairwell.SIZE.y - 3))
		var taken := Rect2i(at, Stairwell.SIZE)
		var fits := true
		for r: Rect2i in clear:
			fits = fits and not r.intersects(taken)
		# Two rows more, for the way to its opening at the top.
		for y: int in range(at.y, taken.end.y + 2) if fits else []:
			for x: int in range(at.x, taken.end.x):
				fits = fits and (_core if y < taken.end.y else room)[y * GRID.x + x] == 1
		var far := Vector2(taken.get_center() - _caves[0].door).length()
		if fits and far > best:
			best = far
			_stairs_at = at
	return best >= 0.0


# ------------------------------------------------------------------ storage

func _store_shape(out: Dictionary) -> void:
	var caves: Array[Array] = []
	for mouth: Mouth in _caves:
		caves.append([mouth.door, mouth.into])
	out["shape"] = SHAPE
	out["caves"] = caves
	out["stairsAt"] = _stairs_at
	out["crowd"] = _crowd
	out["rise"] = _rise.compress(FileAccess.COMPRESSION_ZSTD)
	out["floor"] = _floor.compress(FileAccess.COMPRESSION_ZSTD)


func _restore_shape(stored: Dictionary, _fort: FortDef) -> bool:
	for item: Array in stored["caves"]:
		_caves.append(Mouth.new(item[0], item[1]))
	_stairs_at = stored["stairsAt"]
	_crowd = float(stored["crowd"])
	var n := GRID.x * GRID.y
	_rise = (stored["rise"] as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
	_floor = (stored["floor"] as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if _rise.size() != n or _floor.size() != n or _caves.is_empty():
		return false
	_core = _shrunk(1)
	return true
