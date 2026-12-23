class_name Cove
extends RefCounted
## The beach a new world starts on (David, Dec 23: a guided beginning): rock all around it, also
## out in the water, and one way out that leads inland through a narrow gap, a wide valley and
## deep mud ([CoveDef]). What teaches a move is either in the way (the gap, the mud) or somewhere
## in the valley, where you can walk around it (David, Dec 23: not a gauntlet). It is laid over the land in play
## like a dungeon's hill ([method stamp]) and stored with its world, so that a later build doesn't
## move it. Worlds from before have none.

## What a cell of it is; from [constant WAY] on, that piece of the way out.
const NOTHING := 0
const ROCK := 1
const BEACH := 2
const WAY := 3
## Land looked at around it, to see that it closes no way off.
const AROUND := 16
## Corners it cuts off become rock too, up to this many tiles of them.
const POCKETS := 60
## Places tried, best first, before giving up.
const TRIES := 80
## Tiles in front of the way out that have to be level and dry.
const FRONT := 3
const FORMAT := 1
## With less and less open country, where there is no room for all of it.
const PARTS: Array[float] = [1.0, 0.85, 0.7]
## Part of the tiles something grows on in coves stored before each piece had its own.
const GROWN := 0.09
## How far from whoever waits nothing grows (tiles).
const CLEAR := 1.6

## Its lower left tile in the world, and its cells row by row.
var corner: Vector2i = Vector2i.ZERO
var size: Vector2i = Vector2i.ZERO
var cells: PackedByteArray = []
## The level of its ground.
var level: int = 0
## Whoever waits in it: enemy ids and where (tiles of the world).
var foes: PackedStringArray = []
var posts: PackedVector2Array = []
## The ids, grounds and trees of the pieces of the way out and the places in them, and how
## much grows there. The last one is the end of the way.
var pieces: PackedStringArray = []
var grounds: PackedStringArray = []
var trees: PackedStringArray = []
var grown: PackedFloat32Array = []
## The first tile outside.
var exit: Vector2i = Vector2i.ZERO


func area() -> Rect2i:
	return Rect2i(corner, size)


## What is on that tile of the world.
func at(tile: Vector2i) -> int:
	var c := tile - corner
	return cells[c.y * size.x + c.x] if Rect2i(Vector2i.ZERO, size).has_point(c) else NOTHING


## Is that tile on its beach or its way out?
func is_inside(tile: Vector2i) -> bool:
	return at(tile) >= BEACH


## The piece of the way out that tile is on ("beach" before it, "" outside).
func piece_at(tile: Vector2i) -> String:
	var k := at(tile)
	return pieces[k - WAY] if k >= WAY else ("beach" if k == BEACH else "")


# ------------------------------------------------------------------ finding a place

## Which way inland, and how far off the middle (tiles) the pieces after each open one go on.
class Option:
	extends RefCounted
	var cost: float = 0.0
	var inland: Vector2i
	## At the gate, and after each open piece.
	var shifts: Array[int] = []
	var longer: int = 0


## Shuts in the beach around the wreck [param scene], or null if that would close off other land.
## The same land always gives the same one.
static func around(store: LandStore, scene: Scenery.Placed, def: CoveDef) -> Cove:
	if scene.props.is_empty():
		return null
	var middle := scene.center
	var reach := ceili(maxf(def.beach.x, def.beach.y)) + def.way_length() + 8 + def.wall + AROUND
	var land := DungeonSite.Around.new(store, middle - Vector2i.ONE * reach, reach * 2 + 1)
	for part: float in PARTS:
		var cove := _find(land, scene, def.smaller(part), reach)
		if cove != null:
			return cove
	return null


static func _find(land: DungeonSite.Around, scene: Scenery.Placed, def: CoveDef, reach: int) -> Cove:
	var hero := scene.hero - land.corner
	var level := land.tier[hero.y * land.side + hero.x]
	var options: Array[Option] = []
	for inland: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		for gate: int in [def.gate, -def.gate, def.gate - 4, 4 - def.gate, 0]:
			for turn: int in [-8, 8, -4, 4, 0]:
				for longer: int in [0, 2, 4, 6, 8]:
					var o := Option.new()
					o.inland = inland
					o.shifts = [gate]
					for p: CoveDef.Piece in def.way:
						if p.open:
							# Its far end is off to one side.
							o.shifts.append(o.shifts[-1] + turn)
							turn = -turn
					o.longer = longer
					o.cost = _cost(land, def, o, level, reach)
					if o.cost < INF:
						options.append(o)
	options.sort_custom(func(a: Option, b: Option) -> bool: return a.cost < b.cost)
	# The best ones, then some of all the others: neighbors often fail for the same reason.
	var skip := maxi(1, ceili(float(options.size() - TRIES / 4) / (TRIES * 3 / 4)))
	var k := 0
	while k < options.size():
		var cove := _lay(land, def, options[k], reach, scene)
		k += 1 if k < TRIES / 4 else skip
		if cove._keeps_ways(land):
			cove.level = level
			return cove
	return null


static func _across(inland: Vector2i) -> Vector2i:
	return Vector2i(-inland.y, inland.x)


## How badly the land fits (0 = level and dry), INF = there is no walking on from its end.
static func _cost(land: DungeonSite.Around, def: CoveDef, o: Option, level: int, reach: int) -> float:
	var side := _across(o.inland)
	var start := ceili(def.beach.y)
	var end := start + def.way_length() + o.longer
	var center := Vector2i(reach, reach)
	for u: int in range(end, end + FRONT):
		for v: int in range(-2, 3):
			var c := center + o.inland * u + side * (o.shifts[-1] + v)
			var i := c.y * land.side + c.x
			if land.open[i] == 0 or land.water[i] == 1 or land.tier[i] != level:
				return INF
	var cost := (absi(def.gate) - absi(o.shifts[0])) * 0.5 + (0.0 if o.shifts[1] != o.shifts[0] else 1.0) + o.longer * 3.0
	var wide := 0
	for p: CoveDef.Piece in def.way:
		wide = maxi(wide, p.width)
	for u: int in range(start, end, 2):
		for v: int in range(-wide / 2, wide / 2 + 1, 3):
			var c := center + o.inland * u + side * ((o.shifts[0] + o.shifts[1]) / 2 + v)
			var i := c.y * land.side + c.x
			cost += land.water[i] * 4.0 + (1.0 if land.tier[i] != level or land.open[i] == 0 else 0.0)
	return cost


static func _lay(land: DungeonSite.Around, def: CoveDef, o: Option, reach: int, scene: Scenery.Placed) -> Cove:
	var cove := Cove.new()
	var open: Dictionary = {}
	var side := _across(o.inland)
	var center := Vector2i(reach, reach)
	var rough := func(a: int, b: int) -> int: return absi(hash([land.corner, a, b]))
	# The beach, ragged, with the wreck and everything around it.
	var far := ceili(maxf(def.beach.x, def.beach.y))
	for u: int in range(-far, far + 1):
		for v: int in range(-far, far + 1):
			var ragged := int(rough.call(floori(u / 2.0), floori(v / 2.0))) % 5 * 0.05
			if Vector2(v / def.beach.x, u / def.beach.y).length() < 1.0 - ragged:
				open[center + o.inland * u + side * v] = BEACH
	for t: Vector2i in scene.kept:
		open[t - land.corner] = BEACH
	# The way out. It starts at the middle of the beach, whose edge is too ragged to
	# count on nearer to it.
	var u0 := ceili(def.beach.y)
	for u: int in range(0, u0):
		for v: int in 2:
			open[center + o.inland * u + side * (o.shifts[0] + v)] = BEACH
	var shift := 0
	# Which side things are on.
	var hand := 1 if rough.call(7, 7) % 2 == 0 else -1
	for k: int in def.way.size():
		var p := def.way[k]
		var code := cove._add_piece(p.id, p.ground, p.trees, p.grown)
		var length := p.length + (o.longer if k == def.way.size() - 1 else 0)
		var middle := o.shifts[shift]
		if p.open:
			middle = floori((o.shifts[shift] + o.shifts[shift + 1]) / 2.0)
			shift += 1
		var left := middle - (p.width - 1) / 2
		for u: int in length:
			var cut := Vector2i.ZERO
			if p.open:
				# Ragged, with bays, and rounded at both ends.
				var round_off := maxi(0, 4 - mini(u, length - 1 - u))
				for s: int in 2:
					var bay := sin(u * 0.45 + int(rough.call(k, s)) % 63 / 10.0) * 1.5 + 1.5
					cut[s] = round_off + roundi(bay) + int(rough.call(k * 100 + u / 2, s + 1)) % 2
			for v: int in range(cut.x, p.width - cut.y):
				open[center + o.inland * (u0 + u) + side * (left + v)] = code
		var base := Vector2(center) + Vector2(0.5, 0.5) + Vector2(o.inland) * (u0 - 0.5) + Vector2(side) * (left + (p.width - 1) / 2.0)
		cove._add_foes(p.foes, base, o.inland, side * hand, land.corner)
		for spot: CoveDef.Spot in p.spots:
			var there := cove._add_piece(spot.id, spot.ground, spot.trees, spot.grown)
			var at := base + Vector2(o.inland) * spot.at.x + Vector2(side * hand) * spot.at.y
			var far_off := ceili(maxf(spot.reach.x, spot.reach.y)) + 1
			for dy: int in range(-far_off, far_off + 1):
				for dx: int in range(-far_off, far_off + 1):
					var c := Vector2i(at.floor()) + Vector2i(dx, dy)
					var off := Vector2(c) + Vector2(0.5, 0.5) - at
					var ragged := int(rough.call(c.x / 2, c.y / 2)) % 4 * 0.05
					if int(open.get(c, NOTHING)) >= code and Vector2(off.dot(o.inland) / spot.reach.x, off.dot(side) / spot.reach.y).length() < 1.0 - ragged:
						open[c] = there
			cove._add_foes(spot.foes, at, o.inland, side * hand, land.corner)
		u0 += length
	cove.exit = center + o.inland * u0 + side * o.shifts[-1] + land.corner
	# Rock around all of it, but for the end of the way.
	var rock: Dictionary = {}
	var low := center
	var high := center
	var around: Array[Vector2i] = []
	for dy: int in range(-def.wall, def.wall + 1):
		for dx: int in range(-def.wall, def.wall + 1):
			if dx * dx + dy * dy <= def.wall * def.wall + 2:
				around.append(Vector2i(dx, dy))
	for c: Vector2i in open:
		# Only its edge has any beside it.
		if open.has(c + Vector2i.UP) and open.has(c + Vector2i.DOWN) and open.has(c + Vector2i.LEFT) and open.has(c + Vector2i.RIGHT):
			continue
		for off: Vector2i in around:
			var r := c + off
			if rock.has(r) or open.has(r) or (r.x - center.x) * o.inland.x + (r.y - center.y) * o.inland.y >= u0:
				continue
			rock[r] = true
			low = low.min(r)
			high = high.max(r)
	cove.corner = low + land.corner
	cove.size = high - low + Vector2i.ONE
	cove.cells.resize(cove.size.x * cove.size.y)
	for r: Vector2i in rock:
		cove.cells[(r.y - low.y) * cove.size.x + r.x - low.x] = ROCK
	for c: Vector2i in open:
		cove.cells[(c.y - low.y) * cove.size.x + c.x - low.x] = open[c]
	return cove


## Returns what its cells are.
func _add_piece(id: String, ground: String, some: String, part: float) -> int:
	pieces.append(id)
	grounds.append(ground)
	trees.append(some)
	grown.append(part)
	return WAY + pieces.size() - 1


func _add_foes(some: Array[CoveDef.Foe], from: Vector2, inland: Vector2i, side: Vector2i, off: Vector2i) -> void:
	for f: CoveDef.Foe in some:
		foes.append(f.enemy)
		posts.append(from + Vector2(inland) * f.at.x + Vector2(side) * f.at.y + Vector2(off))


## Can you still walk everywhere around it that you could before? A few corners that it cuts off
## are filled with rock.
func _keeps_ways(land: DungeonSite.Around) -> bool:
	var region := area().grow(AROUND)
	region.position -= land.corner
	region = region.intersection(Rect2i(0, 0, land.side, land.side))
	var from := exit - land.corner
	var lost: Dictionary = {}
	for from_edges: bool in [false, true]:
		var before := DungeonSite.reach(land, region, from, Callable(), from_edges)
		var after := DungeonSite.reach(land, region, from, func(c: Vector2i) -> bool: return at(c + land.corner) != NOTHING, from_edges)
		for i: int in before.size():
			var tile := Vector2i(i % region.size.x, i / region.size.x) + region.position + land.corner
			if before[i] == 1 and after[i] == 0 and at(tile) == NOTHING:
				lost[tile] = true
				if lost.size() > POCKETS:
					return false
	if not lost.is_empty():
		_fill(lost)
	return true


## Turns [param tiles] of the world into rock too.
func _fill(tiles: Dictionary) -> void:
	var all := area()
	for t: Vector2i in tiles:
		all = all.merge(Rect2i(t, Vector2i.ONE))
	var now := PackedByteArray()
	now.resize(all.size.x * all.size.y)
	for y: int in all.size.y:
		for x: int in all.size.x:
			var t := all.position + Vector2i(x, y)
			now[y * all.size.x + x] = ROCK if tiles.has(t) else at(t)
	corner = all.position
	size = all.size
	cells = now


# ------------------------------------------------------------------ in play

## Puts it into a window on the land, over whatever was there. [param growing] is what grows on
## each of its cells ([method Woods.lay]): cleared or planted where the land changes.
func stamp(window: DungeonMap, growing: PackedByteArray) -> void:
	var def := window.terrain
	var room := Rect2i(Vector2i.ZERO, Vector2i(window.width, window.height))
	if not Rect2i(corner - window.origin, size).intersects(room):
		return
	var deep := _depths()
	var kinds: Array[Array] = []
	for ids: String in grounds:
		kinds.append(Array(ids.split(",")).map(func(id: String) -> int: return def.ground_index(id)))
	var plants: Array[Array] = []
	for ids: String in trees:
		plants.append(Array(ids.split(",", false)).map(func(id: String) -> int: return def.tree_index(id) + 1))
	var sand := def.role("beach")
	for y: int in size.y:
		for x: int in size.x:
			var k := cells[y * size.x + x]
			var c := corner - window.origin + Vector2i(x, y)
			if k == NOTHING or not room.has_point(c):
				continue
			var i := c.y * window.width + c.x
			var g := def.grounds[window.ground[i]]
			window.rise[i] = 0
			if k == ROCK:
				var up := _ledge(deep, x, y)
				window._solid[i] = 1
				window.tiers[i] = level + up
				window.heights[i] = level + up + 0.5
				window.ground[i] = _rock(def, deep, x, y, up)
				continue
			if k == BEACH:
				# Branches across a way take a sword to clear, which may lie on their other side.
				var plant := growing[i] & ~LandChunk.CUT
				if plant > 0 and def.trees[plant - 1].across:
					growing[i] = 0
				# The sea comes in, everything else is flat beach.
				if g.wade or g.swim:
					window.tiers[i] = level
					continue
				if window._solid[i] == 1 or window.tiers[i] != level:
					window.ground[i] = sand
					growing[i] = 0
			else:
				var some := kinds[k - WAY]
				window.ground[i] = int(some[absi(hash([corner, (x + y / 2) / 3, (y + x / 3) / 3])) % some.size()])
				growing[i] = _plant(plants[k - WAY], grown[k - WAY], corner + Vector2i(x, y))
			window._solid[i] = 0
			window.tiers[i] = level
			window.heights[i] = level + 0.5


## What grows on [param tile] of a piece where [param some] do (0 = nothing).
func _plant(some: Array, part: float, tile: Vector2i) -> int:
	var roll := absi(hash([corner, tile]))
	if some.is_empty() or roll % 1000 >= part * 1000.0:
		return 0
	for at_post: Vector2 in posts:
		if at_post.distance_to(Vector2(tile) + Vector2(0.5, 0.5)) < CLEAR:
			return 0
	return int(some[roll / 1000 % some.size()])


## How many cells into the rock each one is (0 = not rock), row by row.
func _depths() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(cells.size())
	for i: int in cells.size():
		out[i] = 9 if cells[i] == ROCK else 0
	for back: bool in [false, true]:
		for n: int in cells.size():
			var i := cells.size() - 1 - n if back else n
			if out[i] == 0:
				continue
			var c := Vector2i(i % size.x, i / size.x)
			for step: Vector2i in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
				var o := c + (-step if back else step)
				var there := out[o.y * size.x + o.x] if Rect2i(Vector2i.ZERO, size).has_point(o) else 0
				out[i] = mini(out[i], there + 1)
	return out


## How many levels the rock rises above the beach there: a foot, then ledges.
func _ledge(deep: PackedByteArray, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return 0
	return clampi(deep[y * size.x + x] - 1, 0, 2)


func _rock(def: TerrainDef, deep: PackedByteArray, x: int, y: int, up: int) -> int:
	if up == 0:
		return def.role("crag")
	for side: Vector2i in Terrain.N8:
		if _ledge(deep, x + side.x, y + side.y) > up:
			return def.role("crag")
	return def.mountain_ledges[clampi(up - 1, 0, def.mountain_ledges.size() - 1)] if not def.mountain_ledges.is_empty() else def.role("top")


# ------------------------------------------------------------------ storage

func to_bytes() -> PackedByteArray:
	return var_to_bytes([FORMAT, corner, size, cells, level, foes, posts, pieces, grounds, exit, trees, grown])


## Null if [param bytes] isn't one.
static func from_bytes(bytes: PackedByteArray) -> Cove:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Array or (stored as Array).size() < 11 or int((stored as Array)[0]) != FORMAT:
		return null
	var d: Array = stored
	var c := Cove.new()
	c.corner = d[1]
	c.size = d[2]
	c.cells = d[3]
	c.level = int(d[4])
	c.foes = d[5]
	c.posts = d[6]
	c.pieces = d[7]
	c.grounds = d[8]
	c.exit = d[9]
	c.trees = d[10]
	if d.size() > 11:
		c.grown = d[11]
	else:
		c.grown.resize(c.pieces.size())
		c.grown.fill(GROWN)
	return c if c.cells.size() == c.size.x * c.size.y else null
