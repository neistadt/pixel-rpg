class_name Cove
extends RefCounted
## The beach a new world starts on (David, Dec 23: a guided beginning): rock around it on land, open
## sea with a current that carries swimmers back ([method current]), and one way out that leads inland through a narrow gap, a wide valley and
## deep mud ([CoveDef]). What teaches a move is either in the way (the gap, the mud) or somewhere
## in the valley, where you can walk around it (David, Dec 23: not a gauntlet). It is laid over the land in play
## like a dungeon's hill ([method stamp]) and stored with its world, so that a later build doesn't
## move it. Worlds from before have none.

## What a cell of it is; from [constant WAY] on, that piece of the way out.
const NOTHING := 0
const ROCK := 1
const BEACH := 2
const WAY := 3
## Open sea at the edge, where the current is.
const SEA := 255
## Land looked at around it, to see that it closes no way off.
const AROUND := 16
## Corners it cuts off become rock too, up to this many tiles of them.
const POCKETS := 60
## Places tried, best first, before giving up.
const TRIES := 80
## Tiles in front of the way out that have to be level and dry.
const FRONT := 3
## Land looked at beyond its end (tiles, on and to both sides), and what it costs if all of that is water: the way
## out should lead inland, not onto a headland with no room for a road (David, Dec 24).
const BEYOND := Vector2i(27, 20)
const NO_LAND := 80.0
## What each tile of water right in front of the gap costs: there has to be room to fight for it (David, Dec 24).
const WET_LANDING := 2.0
const FORMAT := 1
## So many rows of an open piece lead over to its middle at both ends.
const ENDS := 3
## How thick the cliffs beside the way out stay where it runs along the sea.
const CLIFFS := 5
## How strong the current is one tile out, as a part of the hero's running speed; twice that two
## tiles out and so on. Nobody swims or wades against three times this.
const CURRENT := 0.3
## With less and less open country, where there is no room for all of it.
const PARTS: Array[float] = [1.0, 0.85, 0.7, 0.55, 0.4]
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
## Per cell of the sea, the one next to it on the way back (-1 elsewhere), and how far that is
## (cells). Worked out when first needed.
var _back: PackedInt32Array = []
var _out: PackedByteArray = []
## The first tile outside.
var exit: Vector2i = Vector2i.ZERO
## Tiles of the world in front of the gap that are sand even where the sea was.
var landing: Dictionary[Vector2i, bool] = {}
## What lies here and there on the beach: tile of the world -> which of [member lying], an array of [ground, trees, how much
## grows there].
var strewn: Dictionary[Vector2i, int] = {}
var lying: Array[Array] = []
## What kind of beach and valley it is ([method CoveDef.kind]).
var kind: String = ""
## Which way it leads off the beach. Known only when just laid.
var inland: Vector2i = Vector2i.ZERO


func area() -> Rect2i:
	return Rect2i(corner, size)


## What is on that tile of the world.
func at(tile: Vector2i) -> int:
	var c := tile - corner
	return cells[c.y * size.x + c.x] if Rect2i(Vector2i.ZERO, size).has_point(c) else NOTHING


## Is that tile on its beach or its way out?
func is_inside(tile: Vector2i) -> bool:
	var k := at(tile)
	return k >= BEACH and k != SEA


## Is that tile on its way out?
func is_way(tile: Vector2i) -> bool:
	var k := at(tile)
	return k >= WAY and k != SEA


## The piece of the way out that tile is on ("beach" before it, "" outside).
func piece_at(tile: Vector2i) -> String:
	var k := at(tile)
	return pieces[k - WAY] if k >= WAY and k != SEA else ("beach" if k == BEACH else "")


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
## The same land always gives the same one. The way out leads in none of the directions [param but]. Where land is [param kept]
## for it, it is always there: what it closes off then is a spit behind the beach, which you can swim to.
static func around(store: LandStore, scene: Scenery.Placed, def: CoveDef, but: Array[Vector2i] = [], kept: bool = false) -> Cove:
	if scene.props.is_empty():
		return null
	var middle := scene.center
	var reach := ceili(maxf(def.beach.x, def.beach.y)) + def.way_length() + 8 + def.wall + AROUND
	var land := DungeonSite.Around.new(store, middle - Vector2i.ONE * reach, reach * 2 + 1)
	var ocean := _ocean(store, land)
	for part: float in PARTS:
		var cove := _find(land, ocean, scene, def.smaller(part), reach, but, kept)
		if cove != null:
			cove.open_sea(store)
			return cove
	return null


static func _find(land: DungeonSite.Around, ocean: PackedByteArray, scene: Scenery.Placed, def: CoveDef, reach: int, but: Array[Vector2i], kept: bool) -> Cove:
	var hero := scene.hero - land.corner
	var level := land.tier[hero.y * land.side + hero.x]
	var options: Array[Option] = []
	for inland: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if inland in but:
			continue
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
	var first: Cove = null
	var k := 0
	while k < options.size() and (k < TRIES / 4 or not kept):
		var cove := _lay(land, ocean, def, options[k], reach, scene)
		cove.level = level
		k += 1 if k < TRIES / 4 else skip
		if cove._keeps_ways(land):
			return cove
		if first == null:
			first = cove
	return first if kept else null


## 1 for each cell of [param land] with water of the ocean.
static func _ocean(store: LandStore, land: DungeonSite.Around) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(land.side * land.side)
	var near: Dictionary[Vector2i, bool] = {}
	for i: int in out.size():
		if land.water[i] == 1:
			out[i] = int(_is_ocean(store, land.corner + Vector2i(i % land.side, i / land.side), near))
	return out


## [param near] remembers it for each cell of the plan.
static func _is_ocean(store: LandStore, tile: Vector2i, near: Dictionary[Vector2i, bool]) -> bool:
	var cell := Vector2i((Vector2(tile) / store.plan.cell_tiles).floor())
	if not near.has(cell):
		near[cell] = Scenery._by_ocean(store.plan, tile)
	return near[cell]


## No rock out in the sea off the beach (David, Dec 23): there the current keeps swimmers in. The way out
## keeps its cliffs, also where it runs along the sea, or somebody could swim from the beach to it.
func open_sea(store: LandStore) -> void:
	var near: Dictionary[Vector2i, bool] = {}
	var cliffs: Dictionary[int, bool] = {}
	for i: int in cells.size():
		var c := Vector2i(i % size.x, i / size.x)
		if not is_way(corner + c) or Terrain.N8.all(func(d: Vector2i) -> bool: return is_way(corner + c + d)):
			continue
		for dy: int in range(-CLIFFS, CLIFFS + 1):
			for dx: int in range(-CLIFFS, CLIFFS + 1):
				var n := c + Vector2i(dx, dy)
				if dx * dx + dy * dy <= CLIFFS * CLIFFS + 2 and Rect2i(Vector2i.ZERO, size).has_point(n):
					cliffs[n.y * size.x + n.x] = true
	for i: int in cells.size():
		if cells[i] != ROCK or cliffs.has(i):
			continue
		var tile := corner + Vector2i(i % size.x, i / size.x)
		var c := store.chunk(LandChunk.of_tile(tile))
		var g := store.terrain.grounds[c.ground[posmod(tile.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(tile.x, LandChunk.SIZE)]]
		if (g.wade or g.swim) and _is_ocean(store, tile, near):
			cells[i] = SEA
	_back.clear()


## Joins the beach to the gap where they don't meet: a build of Dec 23 could leave a few rocks between.
func join_gate() -> void:
	for i: int in cells.size():
		if cells[i] != WAY:
			continue
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var c := Vector2i(i % size.x, i / size.x) + d
			if at(corner + c) == BEACH:
				_join(c, d)
				return


## From [param from], just before the gap, on along [param d] until it is a real beach.
func _join(from: Vector2i, d: Vector2i) -> void:
	var here: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
	var k := 0
	while k < queue.size():
		for s: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := queue[k] + s
			if not here.has(n) and at(corner + n) == BEACH:
				here[n] = true
				queue.append(n)
		k += 1
	if here.size() * 2 > cells.count(BEACH):
		return
	var c := from
	while at(corner + c) == BEACH or at(corner + c) == ROCK:
		if at(corner + c) == BEACH and not here.has(c):
			return
		cells[c.y * size.x + c.x] = BEACH
		here[c] = true
		c += d


## How the sea carries someone at [param at_px] (px of the world), as a part of their running speed: back
## to where they came from, more and more farther out.
func current(at_px: Vector2) -> Vector2:
	var tile := Vector2i((at_px / GridPhysics.TILE).floor())
	if at(tile) != SEA:
		return Vector2.ZERO
	if _back.is_empty():
		_chart_current()
	var c := tile - corner
	var i := c.y * size.x + c.x
	if _back[i] < 0:
		return Vector2.ZERO
	var to := Vector2(corner + Vector2i(_back[i] % size.x, _back[i] / size.x)) + Vector2(0.5, 0.5)
	return (to * GridPhysics.TILE - at_px).normalized() * CURRENT * _out[i]


## How many tiles out in the current [param tile] is (0 = not in it).
func steps_out(tile: Vector2i) -> int:
	if at(tile) != SEA:
		return 0
	if _back.is_empty():
		_chart_current()
	var c := tile - corner
	return _out[c.y * size.x + c.x]


func _chart_current() -> void:
	_back.resize(cells.size())
	_back.fill(-1)
	_out.resize(cells.size())
	_out.fill(0)
	var queue: Array[Vector2i] = []
	for i: int in cells.size():
		if cells[i] >= BEACH and cells[i] != SEA:
			queue.append(Vector2i(i % size.x, i / size.x))
	var k := 0
	while k < queue.size():
		var c := queue[k]
		k += 1
		for d: Vector2i in Terrain.N8:
			var n := c + d
			var j := n.y * size.x + n.x
			if at(corner + n) == SEA and _back[j] < 0:
				_back[j] = c.y * size.x + c.x
				_out[j] = _out[c.y * size.x + c.x] + 1
				queue.append(n)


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
	for off: Vector2i in _landing(def):
		var c := center + o.inland * (start + off.x) + side * (o.shifts[0] + off.y)
		cost += land.water[c.y * land.side + c.x] * WET_LANDING
	var wet := 0
	var all := 0
	for u: int in range(end, end + BEYOND.x, 3):
		for v: int in range(-BEYOND.y, BEYOND.y + 1, 4):
			var c := center + o.inland * u + side * (o.shifts[-1] + v)
			wet += land.water[c.y * land.side + c.x]
			all += 1
	return cost + NO_LAND * wet / all


## The open beach in front of the gap: tiles inland from it (all negative) and to the side.
static func _landing(def: CoveDef) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for u: int in range(-floori(def.landing.y), 0):
		for v: int in range(-floori(def.landing.x), floori(def.landing.x) + 1):
			if Vector2(v / (def.landing.x + 0.5), (u + 1) / def.landing.y).length() < 1.0:
				out.append(Vector2i(u, v))
	return out


static func _lay(land: DungeonSite.Around, ocean: PackedByteArray, def: CoveDef, o: Option, reach: int, scene: Scenery.Placed) -> Cove:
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
	# All that is seen while the hero wakes up is beach.
	for v: Rect2 in scene.views:
		for y: int in range(floori(v.position.y), ceili(v.end.y)):
			for x: int in range(floori(v.position.x), ceili(v.end.x)):
				open[Vector2i(x, y) - land.corner] = BEACH
	# Out to sea it goes on, for a swim.
	var wide := def.beach + Vector2.ONE * def.sea
	var queue: Array[Vector2i] = []
	queue.assign(open.keys())
	var done := 0
	while done < queue.size():
		var c := queue[done]
		done += 1
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := c + d
			var off := Vector2(n - center)
			var u := off.dot(o.inland)
			if not open.has(n) and ocean[n.y * land.side + n.x] == 1 and u < def.beach.y * 0.5 and Vector2(off.dot(side) / wide.x, u / wide.y).length() < 1.0:
				open[n] = BEACH
				queue.append(n)
	# The way out. It starts at the middle of the beach, whose edge is too ragged to
	# count on nearer to it.
	var u0 := ceili(def.beach.y)
	for u: int in range(0, u0):
		for v: int in 2:
			open[center + o.inland * u + side * (o.shifts[0] + v)] = BEACH
	for off: Vector2i in _landing(def):
		var c := center + o.inland * (u0 + off.x) + side * (o.shifts[0] + off.y)
		open[c] = BEACH
		cove.landing[c + land.corner] = true
	cove.inland = o.inland
	cove.kind = def.kind()
	cove._strew(land, open, def, o, center, scene)
	var shift := 0
	# Where each piece begins that has a wandering edge: [its first row, its code].
	var edges: Array[Vector2i] = []
	# Which side things are on.
	var hand := 1 if rough.call(7, 7) % 2 == 0 else -1
	for k: int in def.way.size():
		var p := def.way[k]
		var code := cove._add_piece(p.id, p.ground, p.trees, p.grown)
		var length := p.length + (o.longer if k == def.way.size() - 1 else 0)
		var middle := o.shifts[shift]
		if p.open:
			middle = floori((o.shifts[shift] + o.shifts[shift + 1]) / 2.0)
			# A small one may lie beside what leads to it and on from it.
			for at_end: int in 2:
				var to := o.shifts[shift + at_end]
				for u: int in ENDS:
					for v: int in range(mini(to, middle), maxi(to, middle) + 2):
						open[center + o.inland * (u0 + (length - 1 - u if at_end == 1 else u)) + side * v] = code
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
			elif p.wander > 0.0 and p.width < 9:
				cut = Vector2i(int(rough.call(k * 100 + u, 3)) % 2, int(rough.call(k * 100 + u, 4)) % 2)
			elif p.wander > 0.0:
				for s: int in 2:
					cut[s] = clampi(roundi(sin(u * 0.9 + int(rough.call(k / 3, s + 50)) % 63 / 10.0) * 1.2 + 0.8), 0, 2) + int(rough.call(k * 100 + u, s + 3)) % 2
			for v: int in range(cut.x, p.width - cut.y):
				open[center + o.inland * (u0 + u) + side * (left + v)] = code
		if p.wander > 0.0:
			edges.append(Vector2i(u0, k))
		var base := Vector2(center) + Vector2(0.5, 0.5) + Vector2(o.inland) * (u0 - 0.5) + Vector2(side) * (left + (p.width - 1) / 2.0)
		cove._add_foes(p.foes, base, o.inland, side * hand, land.corner)
		for spot: CoveDef.Spot in p.spots:
			var there := NOTHING if spot.rock else cove._add_piece(spot.id, spot.ground, spot.trees, spot.grown)
			var at := base + Vector2(o.inland) * spot.at.x + Vector2(side * hand) * spot.at.y
			if spot.roam > 0.0:
				var n := cove.pieces.size() * 10 + p.spots.find(spot)
				at += Vector2(int(rough.call(n, 61)) % 201 - 100, int(rough.call(n, 62)) % 201 - 100) / 100.0 * spot.roam
			var far_off := ceili(maxf(spot.reach.x, spot.reach.y)) + 1
			for dy: int in range(-far_off, far_off + 1):
				for dx: int in range(-far_off, far_off + 1):
					var c := Vector2i(at.floor()) + Vector2i(dx, dy)
					var off := Vector2(c) + Vector2(0.5, 0.5) - at
					var ragged := int(rough.call(c.x / 2, c.y / 2)) % 4 * 0.05
					var across := off.dot(side)
					var along := off.dot(o.inland)
					if spot.wind > 0.0:
						# From the middle of the piece, so that what winds alike stays together.
						var far_out := (Vector2(c) - base).dot(side) if spot.reach.y > spot.reach.x else (Vector2(c) - base).dot(o.inland)
						var bend := sin(far_out * 0.32 + int(rough.call(k, 77)) % 63 / 10.0) * spot.wind
						if spot.reach.y > spot.reach.x:
							along -= bend
						else:
							across -= bend
						ragged *= 0.3
					if int(open.get(c, NOTHING)) >= code and Vector2(along / spot.reach.x, across / spot.reach.y).length() < 1.0 - ragged:
						if spot.rock:
							open.erase(c)
						else:
							open[c] = there
			cove._add_foes(spot.foes, at, o.inland, side * hand, land.corner)
		u0 += length
	_wander(open, def, edges, center, o, rough)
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


## Puts outcrops, pools, grass and trees on the beach, as its kind has them ([CoveDef.Shore]): only on dry level sand, and clear of
## the wreck, the sword, the gap and all that is seen while the hero wakes up. There is always a way around each.
func _strew(land: DungeonSite.Around, open: Dictionary, def: CoveDef, o: Option, center: Vector2i, scene: Scenery.Placed) -> void:
	if def.shore == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([land.corner, def.shore.id])
	var side := _across(o.inland)
	var u0 := ceili(def.beach.y)
	var here := land.tier[center.y * land.side + center.x]
	# Tiles nothing may lie on.
	var off_limits: Dictionary[Vector2i, bool] = {}
	for t: Vector2i in scene.kept:
		_keep_clear(off_limits, Rect2i(t - land.corner, Vector2i.ONE).grow(1))
	_keep_clear(off_limits, Rect2i(Vector2i(scene.loot_at.floor()) - land.corner, Vector2i.ONE).grow(3))
	for v: Rect2 in scene.views:
		_keep_clear(off_limits, Rect2i(Vector2i(v.position.floor()) - land.corner, Vector2i(v.size.ceil()) + Vector2i.ONE).grow_individual(1, 4, 1, 0))
	for t: Vector2i in landing:
		_keep_clear(off_limits, Rect2i(t - land.corner, Vector2i.ONE).grow(1))
	for u: int in range(0, u0):
		_keep_clear(off_limits, Rect2i(center + o.inland * u + side * o.shifts[0], Vector2i.ONE).grow(1))
	for patch: CoveDef.Patch in def.shore.patches:
		var one := -1
		if not patch.rock:
			one = lying.size()
			lying.append([patch.ground, patch.trees, patch.grown])
		for _n: int in patch.count:
			for _try: int in 60:
				var at := Vector2(center) + Vector2(0.5, 0.5) + Vector2(side) * rng.randf_range(-1.0, 1.0) * def.beach.x + Vector2(o.inland) * rng.randf_range(-0.6, 1.0) * def.beach.y
				var reach := patch.reach * rng.randf_range(0.75, 1.2)
				var cells_of: Array[Vector2i] = []
				var far := ceili(maxf(reach.x, reach.y)) + 1
				for dy: int in range(-far, far + 1):
					for dx: int in range(-far, far + 1):
						var c := Vector2i(at.floor()) + Vector2i(dx, dy)
						var off := Vector2(c) + Vector2(0.5, 0.5) - at
						if Vector2(off.dot(side) / reach.x, off.dot(o.inland) / reach.y).length() < 1.0 - rng.randf() * 0.12:
							cells_of.append(c)
				if not cells_of.all(func(c: Vector2i) -> bool: return _is_free(land, open, off_limits, c, here)):
					continue
				for c: Vector2i in cells_of:
					if patch.rock:
						open.erase(c)
					else:
						strewn[c + land.corner] = one
				for c: Vector2i in cells_of:
					_keep_clear(off_limits, Rect2i(c, Vector2i.ONE).grow(2 if patch.rock else 1))
				break


static func _keep_clear(off_limits: Dictionary[Vector2i, bool], room: Rect2i) -> void:
	for y: int in range(room.position.y, room.end.y):
		for x: int in range(room.position.x, room.end.x):
			off_limits[Vector2i(x, y)] = true


## Dry level beach all around [param c], where nothing is yet?
static func _is_free(land: DungeonSite.Around, open: Dictionary, off_limits: Dictionary[Vector2i, bool], c: Vector2i, here: int) -> bool:
	if off_limits.has(c):
		return false
	for d: Vector2i in Terrain.N8 + [Vector2i.ZERO]:
		var n := c + d
		var i := n.y * land.side + n.x
		if int(open.get(n, NOTHING)) != BEACH or land.open[i] == 0 or land.water[i] == 1 or land.tier[i] != here:
			return false
	return true


## No straight lines across the way: where pieces that wander begin, their edges wind, each a bit differently, so that
## a rim is wide here and gone there. None is ever thinner than half of what it should be, so what lies
## across the way still does.
static func _wander(open: Dictionary, def: CoveDef, edges: Array[Vector2i], center: Vector2i, o: Option, rough: Callable) -> void:
	if edges.is_empty():
		return
	var side := _across(o.inland)
	var codes: Dictionary[int, int] = {}
	var code := WAY
	for k: int in def.way.size():
		codes[k] = code
		code += 1 + def.way[k].spots.filter(func(at: CoveDef.Spot) -> bool: return not at.rock).size()
	var reach := 0
	for e: Vector2i in edges:
		reach = maxi(reach, def.way[e.y].width / 2 + 1)
	var end := edges[-1].x + def.way[edges[-1].y].length + o.longer
	for v: int in range(-reach, reach + 1):
		var starts: Array[int] = []
		for n: int in edges.size():
			var p := def.way[edges[n].y]
			var wave := sin(v * 0.6 + int(rough.call(n, 31)) % 63 / 10.0) + 0.6 * sin(v * 1.3 + int(rough.call(n, 32)) % 63 / 10.0)
			var at := edges[n].x + roundi(wave * p.wander / 1.6 + (int(rough.call(v, n + 40)) % 3 - 1) * 0.4)
			if n > 0:
				at = maxi(at, starts[-1] + def.way[edges[n - 1].y].length / 2)
			starts.append(at)
		for u: int in range(mini(starts[0], edges[0].x), end):
			var c := center + o.inland * u + side * (o.shifts[-1] + v)
			if not open.has(c):
				continue
			var k := edges[0].y - 1
			for n: int in starts.size():
				if u >= starts[n]:
					k = edges[n].y
			open[c] = codes[k]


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
	var strewn_on: Array[int] = []
	var strewn_trees: Array[Array] = []
	for l: Array in lying:
		strewn_on.append(def.ground_index(str(l[0])))
		strewn_trees.append(Array(str(l[1]).split(",", false)).map(func(id: String) -> int: return def.tree_index(id) + 1))
	var sand := def.role("beach")
	# Nothing in the way right outside.
	for d: Vector2i in Terrain.N8 + [Vector2i.ZERO]:
		var out := exit + d - window.origin
		if room.has_point(out):
			growing[out.y * window.width + out.x] = 0
	for y: int in size.y:
		for x: int in size.x:
			var k := cells[y * size.x + x]
			var c := corner - window.origin + Vector2i(x, y)
			if k == NOTHING or not room.has_point(c):
				continue
			var i := c.y * window.width + c.x
			var g := def.grounds[window.ground[i]]
			if k == SEA:
				if g.wade or g.swim:
					window.rise[i] = 0
					window.tiers[i] = level
				continue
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
				if landing.has(corner + Vector2i(x, y)) or (plant > 0 and def.trees[plant - 1].across):
					growing[i] = 0
				# The sea comes in, everything else is flat beach.
				if (g.wade or g.swim) and not landing.has(corner + Vector2i(x, y)):
					window.tiers[i] = level
					continue
				if g.wade or g.swim or window._solid[i] == 1 or window.tiers[i] != level:
					window.ground[i] = sand
					growing[i] = 0
				var one: int = strewn.get(corner + Vector2i(x, y), -1)
				if one >= 0:
					window.ground[i] = strewn_on[one]
					growing[i] = _plant(strewn_trees[one], float(lying[one][2]), corner + Vector2i(x, y))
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
	return var_to_bytes([FORMAT, corner, size, cells, level, foes, posts, pieces, grounds, exit, trees, grown, landing.keys(), strewn, lying, kind])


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
	if d.size() > 12:
		for t: Vector2i in d[12]:
			c.landing[t] = true
	if d.size() > 15:
		c.strewn.assign(d[13])
		c.lying.assign(d[14])
		c.kind = str(d[15])
	return c if c.cells.size() == c.size.x * c.size.y else null
