class_name LandMaker
extends RefCounted
## Makes the tiles of a larger world from its [WorldPlan], one [LandChunk] at a time and in
## any order: the same plan always gives the same chunk, and neighbors fit together.
##
## First every cell gets its land from the plan and from noise alone (level, water, cliffs),
## a little past the chunk's edges too, so both sides of a border see the same. Then, inside
## the chunk only, whatever you can stand on is joined: stairs through cliffs, fords through
## deep water. A border with no open spot gets one both sides agree on ([method _gate]),
## unless there is only open water or the world's rim along it.
##
## Along the plan's closed borders ([PassPlanner]) stands a ridge nothing is cut through but
## the passes. In the chunks it touches the middle of each plan cell and of the sides it
## shares with the next is always clear of it, and those are what gets joined
## ([method _join_beside_ridge]): so whatever the plan says can be walked, can be.
##
## When a neighbor was stored by another version of this class, the new chunk grows out of
## that neighbor's edge instead (its levels and water), see [method make].

## Goes up whenever the same plan would give different land than before.
const VERSION := 7
## The version of a chunk that was fitted to stored neighbors.
const FITTED := 0
const SIZE := LandChunk.SIZE
## The longest bridge there is, to either side of where the road comes to the river, and how far around one the
## road and the river keep clear of it (tiles).
const BRIDGE_MOST := 24
const BRIDGE_CLEAR := 3
const RAMP := 2
## A curve of a river is so many straight pieces.
const RIVER_PIECES := 6
## Cells worked out past the chunk's edges: what smoothing, cliffs and borders look at.
const PAD := 5
const W := SIZE + PAD * 2
## Water, in the order it wins.
enum { DRY, RIVER, LAKE, OCEAN }
## Ledges smaller than this many cells, with nothing leading to them, become rock or water.
const MIN_PIECE := 14
## New land takes this many cells to leave the level of a stored neighbor.
const BLEND := 10
## What joining pieces may cut through, dearest last.
const OPEN_COST := 1
const CLIFF_COST := 7
const DEEP_COST := 9
const RIM_COST := 60
const TURN_COST := 4
## Two shores farther apart than this across a lake or a bay aren't joined: the land goes
## around ([WorldPlanner] never leaves one cut off).
const FAR_BY_WATER := 60
## The patch noise that says where the woods are, and how soft their edges are.
const WOODS := "woods"
const WOODS_EDGE := 0.25
## Broken branches lie across ways up to this many tiles wide.
const WAY_WIDE := 4
## Looks at this many narrow ways of a chunk for one to lay branches across, which must leave a
## way around of at least so many tiles (else they would only be in the way).
const WAY_TRIES := 24
const AROUND_LEAST := 12
## Around the room of a town the land is this many tiles level, and then takes as many to become what it
## would be. Nothing grows on the first few.
const SITE_LEVEL := 5
const SITE_BLEND := 14.0
const SITE_BARE := 3
## Roads are for carts (David, Dec 26): they keep to one level as long as they need to cut no deeper into the land and to be
## raised no further above it than this (levels). So far to either side of one (tiles) the land is on its level, and
## after so many more it is as it would be.
const ROAD_DIG := 1.7
const ROAD_FILL := 1.2
const ROAD_LEVEL := 1.5
const ROAD_BLEND := 8.0
## A road that has to go up or down several levels has so many of its pieces between two of them.
const ROAD_REST := 3
enum { NO_ROAD, ROAD_EW, ROAD_NS }
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]

var _plan: WorldPlan
var _world: WorldDef
var _walk: WorldDef.Walk
var _terrain: TerrainDef
var _hills: FastNoiseLite
var _bend_x: FastNoiseLite
var _bend_y: FastNoiseLite
var _rises: FastNoiseLite
## Noise channels for ground patches, by name.
var _patch_noise: Dictionary = {}
## Per plan cell: its level, how rough it is, and the level of the river or lake in it.
var _level: PackedFloat32Array = []
var _rough: PackedFloat32Array = []
var _water_level: PackedFloat32Array = []
## Per land: base ground, cliff ground (-1 = faces and tops) and patches.
var _base: PackedInt32Array = []
var _cliff_ground: PackedInt32Array = []
var _patches: Array[Array] = []
## Per chunk with a ridge in it or close by: true.
var _ridged: Dictionary = {}
var _trail: int
## How many trees there are (1 = as the data says).
var tree_amount: float = 1.0
## How many broken branches lie about (1 = as the data says).
var branch_amount: float = 1.0
## Broken branches out in the open and across a way, as in [member LandChunk.trees] (0 = none).
var _loose: int = 0
var _across: int = 0
## Per land: 1 for each ground something grows on, and the trees' indexes in [member TerrainDef.trees].
var _grows_on: Array[PackedByteArray] = []
var _tree_kinds: Array[PackedInt32Array] = []
## Which trees grow together.
var _stands: FastNoiseLite
## Chunk -> the room of the town that reaches into or near it (tiles of the world).
var _sites: Dictionary[Vector2i, Rect2i] = {}
## Chunk -> the land kept for set places that reaches into or near it (each a [WorldPlan.Reserved]).
var _reserved: Dictionary[Vector2i, Array] = {}
## Chunk -> the pieces of road in or near it: from, to, from, to... (tiles of the world).
var _roads: Dictionary[Vector2i, PackedVector2Array] = {}
## Each of the plan's roads as it winds over the land (tiles).
var traced: Array[PackedVector2Array] = []
## Plan cell (index) -> where the first road through it runs there: others that branch off start at that spot.
var bends: Dictionary[int, Vector2] = {}
## Chunk -> the pieces of road that shape the land in it: from, to (tiles), and the level of each (see [method _grade]).
var _graded: Dictionary[Vector2i, PackedVector2Array] = {}
var _grades: Dictionary[Vector2i, PackedInt32Array] = {}
## Where the roads cross rivers, and chunk -> those in or near it.
var bridges: Array[Bridge] = []
var _bridges: Dictionary[Vector2i, Array] = {}
## What state they are all in.
var wear: RoadWear
## Plan cell with a river (index) -> its course as straight pieces: from, to (tiles), half as wide as x to y.
var _river_pieces: Dictionary[int, PackedVector2Array] = {}
## Ground roles used all the time.
var _shallow: int
var _deep: int
var _sand: int
var _face: int
var _top: int


## A bridge over a river (David, Dec 25): straight across from bank to bank, as wide as the road.
class Bridge:
	extends RefCounted
	## In tiles of the world.
	var deck: Rect2i = Rect2i()
	## It goes east and west, not north and south.
	var ew: bool = false

	## The deck and the ramps that lead up to it on land, [constant RAMP] tiles at each end (David, Dec 26).
	func whole() -> Rect2i:
		return deck.grow_individual(RAMP, 0, RAMP, 0) if ew else deck.grow_individual(0, RAMP, 0, RAMP)


## The land around and in one chunk while it is being made (arrays of W x W cells).
class Draft:
	extends RefCounted
	## World tile of cell 0.
	var at: Vector2i
	var height: PackedFloat32Array = []
	var tier: PackedInt32Array = []
	var water: PackedByteArray = []
	## Water too deep to walk in, sand, rock at the world's edge, cliff: 1 = yes.
	var deep: PackedByteArray = []
	var sandy: PackedByteArray = []
	var rim: PackedByteArray = []
	var cliff: PackedByteArray = []
	var solid: PackedByteArray = []
	var land: PackedByteArray = []
	## The plan cell each cell is in, and what no way may be cut through (rock, or water too
	## deep to wade, between two sides of a closed border).
	var cell: PackedInt32Array = []
	var ridge: PackedByteArray = []
	## Cells on the way through a pass.
	var trail: PackedByteArray = []
	## Cells of a road: which way it runs there ([constant ROAD_EW], [constant ROAD_NS]).
	var road: PackedByteArray = []
	## The room of a town here (tiles of the world), or nothing.
	var site: Rect2i = Rect2i()


	func _init(corner: Vector2i) -> void:
		at = corner
		height.resize(W * W)
		tier.resize(W * W)
		water.resize(W * W)
		deep.resize(W * W)
		sandy.resize(W * W)
		rim.resize(W * W)
		cliff.resize(W * W)
		solid.resize(W * W)
		land.resize(W * W)
		cell.resize(W * W)
		ridge.resize(W * W)
		trail.resize(W * W)
		road.resize(W * W)


func _init(plan: WorldPlan, world: WorldDef, terrain: TerrainDef) -> void:
	_plan = plan
	_world = world
	_walk = world.walk
	_terrain = terrain
	_hills = _noise(1, _walk.hills, 3)
	_bend_x = _noise(2, 0.022, 4)
	_bend_y = _noise(3, 0.022, 4)
	_rises = _noise(4, 0.045, 1)
	_shallow = terrain.role("shallow")
	_deep = terrain.role("deep")
	_sand = terrain.role("beach")
	_face = terrain.role("face")
	_top = terrain.role("top")
	for l: WorldDef.Land in world.lands:
		_base.append(terrain.ground_index(l.base) if l.base != "" else terrain.role("land"))
		_cliff_ground.append(terrain.ground_index(l.cliff) if l.cliff != "" else -1)
		var patches: Array[TerrainDef.Patch] = []
		for p: WorldDef.LandPatch in l.patches:
			var patch := TerrainDef.Patch.new()
			patch.ground = terrain.ground_index(p.ground)
			patch.noise = p.noise
			patch.above = p.above
			patch.below = p.below
			patch.near = p.near
			patch.scale = p.scale
			patches.append(patch)
		_patches.append(terrain.patches if patches.is_empty() else patches)
		for patch: TerrainDef.Patch in _patches[-1]:
			_add_channel(patch.noise)
		var grows := PackedByteArray()
		grows.resize(terrain.grounds.size())
		var kinds := PackedInt32Array()
		if l.trees != null:
			_add_channel(WOODS)
			for id: String in l.trees.grounds:
				grows[terrain.ground_index(id)] = 1
			for id: String in l.trees.ids:
				kinds.append(terrain.tree_index(id))
		_grows_on.append(grows)
		_tree_kinds.append(kinds)
	_stands = _noise(5, 0.03, 2)
	for i: int in terrain.trees.size():
		if terrain.trees[i].breakable and terrain.trees[i].across:
			_across = i + 1
		elif terrain.trees[i].breakable:
			_loose = i + 1
	_trail = terrain.ground_index(world.borders.trail) if world.borders.trail != "" else -1
	_set_levels()
	_find_ridges()
	_find_sites()
	_trace_roads()
	wear = RoadWear.new(_plan, _world.territories.wear)


func _add_channel(name: String) -> void:
	if not _patch_noise.has(name):
		# Seeded by name, so a new channel doesn't move the others.
		_patch_noise[name] = _noise(name.hash() % 100000 + 10, _terrain.patch_frequency, 2)


## What the patch noise [param name] is on a tile (about -1 to 1).
func _patch_value(name: String, tx: float, ty: float) -> float:
	return (_patch_noise[name] as FastNoiseLite).get_noise_2d(tx, ty) * 1.6


## Notes the chunks that have a closed border in them or within a plan cell of them.
func _find_ridges() -> void:
	for i: int in _plan.side.size():
		var c := _plan.cell_at(i)
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not _in_plan(c + d) or _plan.side[i] == _plan.side[_plan.index(c + d)]:
				continue
			for y: int in range(c.y - 1, c.y + d.y + 2):
				for x: int in range(c.x - 1, c.x + d.x + 2):
					_ridged[Vector2i((Vector2(x, y) * _plan.cell_tiles / SIZE).floor())] = true


## Notes the chunks each town's room, with the land that is leveled for it, reaches into.
func _find_sites() -> void:
	for f: WorldPlan.Placed in _plan.features:
		if f.site == Vector2i.ZERO:
			continue
		var site := _plan.site_of(f)
		for c: Vector2i in _chunks_in(site.grow(SITE_LEVEL + int(SITE_BLEND) + PAD)):
			_sites[c] = site
	for r: WorldPlan.Reserved in _plan.reserved:
		for c: Vector2i in _chunks_in(r.room.grow(int(SITE_BLEND) + PAD)):
			if not _reserved.has(c):
				_reserved[c] = []
			_reserved[c].append(r)


## Every road as short straight pieces (pairs of points, in tiles), for the map.
func road_lines() -> PackedVector2Array:
	var out := PackedVector2Array()
	for road: PackedVector2Array in traced:
		for k: int in range(1, road.size()):
			out.append_array([road[k - 1], road[k]])
	return out


## Turns the plan's roads into short straight pieces that wind, but not beside a ridge, where the
## only way is through the middle of the pass, nor into the town.
func _trace_roads() -> void:
	const PIECES := 5
	for road: PackedInt32Array in _plan.roads:
		var from_town := _plan.features.any(func(f: WorldPlan.Placed) -> bool: return f.site != Vector2i.ZERO and _plan.index(f.cell) == road[0])
		var points := PackedVector2Array()
		for k: int in road.size():
			var at := Vector2(_plan.tile_of(_plan.cell_at(road[k])))
			if k < road.size() - 2 and (k > 1 or not from_town) and not _near_ridge(_plan.cell_at(road[k])):
				at += Vector2(_luck(Vector2i(road[k], k), 7) - 0.5, _luck(Vector2i(road[k], k), 8) - 0.5) * _plan.cell_tiles * 0.7
			if k == 0 and not from_town:
				at = bends.get(road[k], at)
			points.append(at)
		var last := points[0]
		var winds := PackedVector2Array([last])
		for k: int in range(1, points.size() - 1):
			# From halfway to this point to halfway to the next.
			var a := (points[k - 1] + points[k]) / 2.0 if k > 1 else points[0]
			var b := (points[k] + points[k + 1]) / 2.0 if k < points.size() - 2 else points[k + 1]
			for piece: int in range(1, PIECES + 1):
				var t := float(piece) / PIECES
				# The last stretch is straight, so that it meets the middle of the town's side.
				var to := a.lerp(points[k], t).lerp(points[k].lerp(b, t), t)
				if k == points.size() - 2:
					to = a.lerp(points[k], t * 2.0) if t <= 0.5 else points[k].lerp(b, t * 2.0 - 1.0)
				winds.append(to)
				last = to
				if piece == PIECES / 2 + 1 and not bends.has(road[k]):
					bends[road[k]] = to
		winds = _bridged(winds)
		for k: int in range(1, winds.size()):
			var area := Rect2i(Vector2i(winds[k - 1].min(winds[k]).floor()), Vector2i((winds[k - 1] - winds[k]).abs().ceil()))
			for c: Vector2i in _chunks_in(area.grow(PAD + _world.territories.road)):
				if not _roads.has(c):
					_roads[c] = PackedVector2Array()
				_roads[c].append_array([winds[k - 1], winds[k]])
		_grade(winds)
		traced.append(winds)


## Finds the level of each piece of the road [param winds], with as few ups and downs as can be: it goes straight
## on through a ridge or over a dip.
func _grade(winds: PackedVector2Array) -> void:
	var n := winds.size()
	# The levels it can be on at each point: x to y.
	var can: Array[Vector2i] = []
	for at: Vector2 in winds:
		var there := _graded_near(at)
		if there < 0:
			there = _set_level(at)
		var h := _height_near(at) - 0.5
		can.append(Vector2i(there, there) if there >= 0 else Vector2i(maxi(0, ceili(h - ROAD_DIG)), maxi(0, floori(h + ROAD_FILL))))
	var levels := PackedInt32Array()
	levels.resize(n)
	var from := 0
	while from < n:
		var both := can[from]
		var to := from + 1
		while to < n and maxi(both.x, can[to].x) <= mini(both.y, can[to].y):
			both = Vector2i(maxi(both.x, can[to].x), mini(both.y, can[to].y))
			to += 1
		var level := clampi(levels[from - 1], both.x, both.y) if from > 0 else (both.x + both.y) / 2
		for k: int in range(from, to):
			levels[k] = level
		from = to
	# One level at a time, and none on a bridge or where it ends.
	var rest := 0
	for k: int in range(1, n):
		var over := winds[k - 1].distance_to(winds[k]) > BRIDGE_CLEAR * 2 and bridges.any(func(b: Bridge) -> bool: return b.deck.grow(1).has_point(Vector2i(winds[k - 1].lerp(winds[k], 0.5))))
		if can[k].x == can[k].y:
			rest = 0
			continue
		if over or (rest > 0 and levels[k] != levels[k - 1]):
			levels[k] = levels[k - 1]
			rest -= 1
		elif levels[k] != levels[k - 1]:
			levels[k] = levels[k - 1] + signi(levels[k] - levels[k - 1])
			rest = ROAD_REST - 1
		else:
			rest -= 1
	for k: int in range(1, n):
		var area := Rect2i(Vector2i(winds[k - 1].min(winds[k]).floor()), Vector2i((winds[k - 1] - winds[k]).abs().ceil()))
		for c: Vector2i in _chunks_in(area.grow(PAD + ceili(_world.territories.road / 2.0 + ROAD_LEVEL + ROAD_BLEND))):
			if not _graded.has(c):
				_graded[c] = PackedVector2Array()
				_grades[c] = PackedInt32Array()
			_graded[c].append_array([winds[k - 1], winds[k]])
			_grades[c].append(levels[k - 1])


## The level of the road that has been there before, at [param at], or -1.
func _graded_near(at: Vector2) -> int:
	var chunk := LandChunk.of_tile(Vector2i(at.floor()))
	var pieces: PackedVector2Array = _graded.get(chunk, PackedVector2Array())
	for k: int in range(0, pieces.size(), 2):
		if Geometry2D.get_closest_point_to_segment(at, pieces[k], pieces[k + 1]).distance_to(at) < _world.territories.road + ROAD_LEVEL:
			return _grades[chunk][k / 2]
	return -1


## The level the land has at [param at] because a town or a set place is there, or -1.
func _set_level(at: Vector2) -> int:
	var tile := Vector2i(at.floor())
	var chunk := LandChunk.of_tile(tile)
	if _sites.has(chunk) and _outside(_sites[chunk], tile) <= SITE_LEVEL:
		return _site_level(_sites[chunk])
	for r: WorldPlan.Reserved in _reserved.get(chunk, []):
		if _outside(r.room, tile) <= 0.0:
			return 0
	return -1


func _site_level(site: Rect2i) -> int:
	return int(_level[_plan.index(site.get_center() / _plan.cell_tiles)])


## Close to what [method _lay_land] and what comes after it would make the height at [param at].
func _height_near(at: Vector2) -> float:
	var tiles := float(_plan.cell_tiles)
	var u := at.x / tiles - 0.5
	var v := at.y / tiles - 0.5
	var level := 0.0
	var rough := 0.0
	for k: int in 4:
		var c := Vector2i(floori(u) + (k & 1), floori(v) + (k >> 1))
		var share := absf(1.0 - (k & 1) - (u - floorf(u))) * absf(1.0 - (k >> 1) - (v - floorf(v)))
		var p := _plan.index(c.clampi(0, _plan.size - 1))
		level += _level[p] * share
		rough += _rough[p] * share
	level += _hills.get_noise_2d(at.x, at.y) * 1.5 * rough
	var cell := _plan.index(Vector2i((at / tiles).floor()).clampi(0, _plan.size - 1))
	if _plan.has_river(cell):
		level = lerpf(_water_level[cell], level, smoothstep(1.0, 7.0, _to_river(at)))
	var tile := Vector2i(at.floor())
	var chunk := LandChunk.of_tile(tile)
	if _sites.has(chunk):
		level = lerpf(_site_level(_sites[chunk]) + 0.5, level, smoothstep(0.0, SITE_BLEND, _outside(_sites[chunk], tile) - SITE_LEVEL))
	for r: WorldPlan.Reserved in _reserved.get(chunk, []):
		level = lerpf(0.5, level, smoothstep(0.0, SITE_BLEND, _outside(r.room, tile)))
	return clampf(level, 0.0, 7.9)


## The road [param winds] with a bridge wherever it crosses a river: it leads straight over that, and up to its ends.
func _bridged(winds: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([winds[0]])
	var k := 1
	while k < winds.size():
		var wet := _first_wet(winds[k - 1], winds[k])
		var b := _bridge_at(wet) if wet != Vector2.INF else null
		if b == null:
			out.append(winds[k])
			k += 1
			continue
		var middle := Vector2(b.deck.position) + Vector2(b.deck.size) / 2.0
		var half := Vector2(b.deck.size.x / 2.0, 0.0) if b.ew else Vector2(0.0, b.deck.size.y / 2.0)
		# On past the river: to where the road is on dry land for good, clear of the bridge.
		var on := k
		for j: int in range(k, winds.size()):
			if winds[j].distance_to(middle) > half.length() + BRIDGE_CLEAR + 8.0:
				break
			if _to_river(winds[j]) < 0.5 or _first_wet(winds[j - 1], winds[j]) != Vector2.INF or winds[j].distance_to(middle) < half.length() + BRIDGE_CLEAR:
				on = j + 1
		if on >= winds.size():
			out.append(winds[k])
			k += 1
			continue
		# Not up to the bank beside it first.
		while out.size() > 1 and out[-1].distance_to(middle) < half.length() + BRIDGE_CLEAR:
			out.remove_at(out.size() - 1)
		# Onto the end that is nearer, and off at the other.
		if (out[-1] - middle).dot(half) > (winds[on] - middle).dot(half):
			half = -half
		out.append_array([middle - half, middle + half, winds[on]])
		k = on + 1
		if not bridges.any(func(o: Bridge) -> bool: return o.deck == b.deck):
			bridges.append(b)
			for c: Vector2i in _chunks_in(b.deck.grow(PAD + BRIDGE_CLEAR)):
				if not _bridges.has(c):
					_bridges[c] = []
				_bridges[c].append(b)
	return out


## Where the way from [param a] to [param b] gets into a river, or [constant Vector2.INF].
func _first_wet(a: Vector2, b: Vector2) -> Vector2:
	var steps := maxi(1, ceili(a.distance_to(b)))
	for i: int in steps + 1:
		var at := a.lerp(b, float(i) / steps)
		if _to_river(at) < 0.0:
			return at
	return Vector2.INF


## The shorter way straight across the river at [param wet], or null if it is too far.
func _bridge_at(wet: Vector2) -> Bridge:
	var wide := _world.territories.road
	# A bridge there already serves this road too.
	for b: Bridge in bridges:
		if b.deck.grow(BRIDGE_CLEAR).has_point(Vector2i(wet)):
			return b
	var best: Bridge = null
	for ew: bool in [true, false]:
		var along := Vector2i.RIGHT if ew else Vector2i.DOWN
		var over := Vector2i.DOWN if ew else Vector2i.RIGHT
		var ends: Array[int] = []
		for way: int in [-1, 1]:
			for far: int in range(1, BRIDGE_MOST):
				var dry := true
				for side: int in wide:
					# A tile onto the land, all of its end.
					var tile := Vector2i(wet.floor()) + along * way * far + over * (side - wide / 2)
					dry = dry and _to_river(Vector2(tile) + Vector2(0.5, 0.5)) > 0.5
				if dry:
					ends.append(far)
					break
		if ends.size() < 2:
			continue
		var b := Bridge.new()
		b.ew = ew
		b.deck = Rect2i(Vector2i(wet.floor()) - along * ends[0] - over * (wide / 2), along * (ends[0] + ends[1] + 1) + over * wide)
		if best == null or b.deck.get_area() < best.deck.get_area():
			best = b
	return best


## Tiles from [param tile] to the nearest river's bank (below 0: in it), or many. As in [method _river_field].
func _to_river(tile: Vector2) -> float:
	var out := 1000.0
	var cell := Vector2i((tile / _plan.cell_tiles).floor())
	for y: int in range(maxi(0, cell.y - 2), mini(_plan.size, cell.y + 3)):
		for x: int in range(maxi(0, cell.x - 2), mini(_plan.size, cell.x + 3)):
			var i := y * _plan.size + x
			if not _plan.has_river(i):
				continue
			var pieces := _course(i)
			for k: int in range(0, pieces.size(), 3):
				var on := Geometry2D.get_closest_point_to_segment(tile, pieces[k], pieces[k + 1])
				var whole := pieces[k].distance_to(pieces[k + 1])
				var share := pieces[k].distance_to(on) / whole if whole > 0.0 else 0.0
				out = minf(out, tile.distance_to(on) - lerpf(pieces[k + 2].x, pieces[k + 2].y, share))
	return out


## The river in plan cell [param i] as straight pieces: from, to, and half its width at either (all in tiles).
func _course(i: int) -> PackedVector2Array:
	if not _river_pieces.has(i):
		var out := PackedVector2Array()
		var curves := _plan.river_curves(i)
		for k: int in range(0, curves.size(), 3):
			var halves := _halves(i, curves[k], curves[k + 1])
			var from := curves[k] * _plan.cell_tiles
			for piece: int in range(1, RIVER_PIECES + 1):
				var t := float(piece) / RIVER_PIECES
				var to := curves[k].lerp(curves[k + 1], t).lerp(curves[k + 1].lerp(curves[k + 2], t), t) * _plan.cell_tiles
				out.append_array([from, to, Vector2(lerpf(halves.x, halves.y, float(piece - 1) / RIVER_PIECES), lerpf(halves.x, halves.y, t))])
				from = to
		_river_pieces[i] = out
	return _river_pieces[i]


## Half as wide as the river is where the curve from [param start] around [param bend] in cell [param i] starts and
## ends.
func _halves(i: int, start: Vector2, bend: Vector2) -> Vector2:
	var half := _half_width(_plan.flow[i])
	var to := _plan.down[i]
	var here := _plan.river_point[i]
	var start_half := half
	var end_half := (half + _half_width(_plan.flow[to])) / 2.0 if _plan.has_river(to) else half
	var above := Vector2i((start * 2.0 - here).floor())
	if bend != here:
		start_half = end_half
	elif start != here and _in_plan(above) and _plan.has_river(_plan.index(above)):
		start_half = (_half_width(_plan.flow[_plan.index(above)]) + half) / 2.0
	return Vector2(start_half, end_half)


func _near_ridge(cell: Vector2i) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c := (cell + Vector2i(dx, dy)).clamp(Vector2i.ZERO, Vector2i.ONE * (_plan.size - 1))
			if not _plan.side.is_empty() and _plan.side[_plan.index(c)] != _plan.side[_plan.index(cell)]:
				return true
	return false


static func _chunks_in(area: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var last := LandChunk.of_tile(area.end)
	var first := LandChunk.of_tile(area.position)
	for y: int in range(first.y, last.y + 1):
		for x: int in range(first.x, last.x + 1):
			out.append(Vector2i(x, y))
	return out


func _noise(channel: int, frequency: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = (_plan.world_seed + channel * 7919) & 0x7fffffff
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = octaves
	return n


## Levels for the plan's cells. A lake lies level at its lowest shore, and a river never
## climbs on its way down.
func _set_levels() -> void:
	var n := _plan.kind.size()
	_level.resize(n)
	_rough.resize(n)
	for i: int in n:
		_level[i] = _walk.level(_plan.height[i])
		match _plan.kind[i]:
			WorldPlan.OCEAN:
				_level[i] = 0.3
			WorldPlan.MOUNTAIN, WorldPlan.RIM:
				_rough[i] = _walk.rough_mountain
			WorldPlan.HILL:
				_rough[i] = _walk.rough_hill
			WorldPlan.LOW:
				_rough[i] = _walk.rough_low
	_water_level = _level.duplicate()
	var done := PackedByteArray()
	done.resize(n)
	for from: int in n:
		if _plan.kind[from] != WorldPlan.LAKE or done[from] == 1:
			continue
		var lake := PackedInt32Array([from])
		done[from] = 1
		var lowest := INF
		var k := 0
		while k < lake.size():
			for d: Vector2i in SIDES:
				var c := _plan.cell_at(lake[k]) + d
				if not _in_plan(c):
					continue
				var j := _plan.index(c)
				if _plan.kind[j] != WorldPlan.LAKE:
					lowest = minf(lowest, _level[j])
				elif done[j] == 0:
					done[j] = 1
					lake.append(j)
			k += 1
		for i: int in lake:
			_level[i] = floorf(lowest) + 0.5
			_water_level[i] = _level[i]
	var rivers: Array[int] = []
	for i: int in n:
		if _plan.has_river(i):
			rivers.append(i)
	rivers.sort_custom(func(a: int, b: int) -> bool: return _plan.flow[a] < _plan.flow[b] or (_plan.flow[a] == _plan.flow[b] and a < b))
	for i: int in rivers:
		var to := _plan.down[i]
		if _plan.kind[to] == WorldPlan.LAKE or _plan.kind[to] == WorldPlan.OCEAN:
			_water_level[i] = maxf(_water_level[i], _water_level[to])
		else:
			_water_level[to] = minf(_water_level[to], _water_level[i])


func _in_plan(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _plan.size and c.y < _plan.size


## Chunks per side of the world.
func chunks_across() -> int:
	return ceili(float(_plan.size * _plan.cell_tiles) / SIZE)


## The chunk at [param chunk]. [param beside]: its neighbors (side -> [LandChunk]) that
## another version of this class made; it is fitted to them as they are.
func make(chunk: Vector2i, beside: Dictionary = {}) -> LandChunk:
	var d := Draft.new(chunk * SIZE - Vector2i(PAD, PAD))
	_lay_land(d)
	if _sites.has(chunk):
		_level_site(d, _sites[chunk])
	for r: WorldPlan.Reserved in _reserved.get(chunk, []):
		_level_coast(d, r)
	if _graded.has(chunk):
		_level_road(d, _graded[chunk], _grades[chunk])
	if not beside.is_empty():
		_grow_from(d, beside)
	if _ridged.has(chunk):
		_raise_ridge(d)
	if _roads.has(chunk):
		_mark_road(d, _roads[chunk], _bridges.get(chunk, []))
	_smooth(d)
	if not beside.is_empty():
		_keep_below(d, beside)
	_raise_cliffs(d)
	if not beside.is_empty():
		_copy_edges(d, beside)
	var ground := _lay_ground(d)
	if _roads.has(chunk):
		_pave(d, ground)
	_join(d, ground, chunk, beside)
	var made := _finish(d, ground)
	# Its neighbors to come can't guess these edges, so they have to be fitted to it too.
	made.version = VERSION if beside.is_empty() else FITTED
	return made


# ------------------------------------------------------------------ land from the plan

## Height, water, sand and rim for every cell of the draft.
func _lay_land(d: Draft) -> void:
	var tiles := float(_plan.cell_tiles)
	var n := _plan.size
	# Less than half a plan cell, or two of its cells side by side could lose touch.
	var wander := minf(_walk.wander, tiles * 0.45)
	var rivers := _river_field(d)
	var far: PackedFloat32Array = rivers[0]
	var river_level: PackedFloat32Array = rivers[1]
	for y: int in W:
		for x: int in W:
			var i := y * W + x
			var tx := d.at.x + x
			var ty := d.at.y + y
			var u := (tx + 0.5 + clampf(_bend_x.get_noise_2d(tx, ty) * 2.0, -1.0, 1.0) * wander) / tiles - 0.5
			var v := (ty + 0.5 + clampf(_bend_y.get_noise_2d(tx, ty) * 2.0, -1.0, 1.0) * wander) / tiles - 0.5
			var cx := floori(u)
			var cy := floori(v)
			var fx := u - cx
			var fy := v - cy
			var level := 0.0
			var rough := 0.0
			var ocean := 0.0
			var lake := 0.0
			var rim := 0.0
			var lake_level := 0.0
			for k: int in 4:
				var ix := cx + (k & 1)
				var iy := cy + (k >> 1)
				var share := (fx if k & 1 == 1 else 1.0 - fx) * (fy if k >> 1 == 1 else 1.0 - fy)
				var p := clampi(iy, 0, n - 1) * n + clampi(ix, 0, n - 1)
				level += _level[p] * share
				rough += _rough[p] * share
				match _plan.kind[p]:
					WorldPlan.OCEAN:
						ocean += share
					WorldPlan.LAKE:
						lake += share
						lake_level = maxf(lake_level, _level[p])
					WorldPlan.RIM:
						rim += share
			var c := Vector2i(clampi(roundi(u), 0, n - 1), clampi(roundi(v), 0, n - 1))
			d.cell[i] = c.y * n + c.x
			var zone := _plan.zone[d.cell[i]]
			d.land[i] = _plan.zones[zone].land if zone >= 0 else (255 if rim < ocean else 254)
			var wet := ocean + lake
			# Hills flatten out toward the shore.
			level += _hills.get_noise_2d(tx, ty) * 1.5 * rough * clampf(1.0 - wet * 1.8, 0.0, 1.0)
			# Tiles to the shore: below 0 = in the water.
			var shore := (0.5 - wet) * tiles
			var kind := DRY
			# No strips of shore along the foot of the rim, where nobody could get to.
			var by_rim := _plan.kind[c.y * n + c.x] == WorldPlan.RIM or minf(rim, wet) > 0.25
			if (rim >= 0.5 and rim >= wet) or (by_rim and shore > 0.0):
				d.rim[i] = 1
				level = maxf(level, 3.0) + maxf(0.0, rim - 0.5) * 6.0
			elif shore <= 0.0:
				kind = OCEAN if ocean >= lake else LAKE
				level = 0.3 if kind == OCEAN else lake_level
				d.deep[i] = 1 if by_rim or -shore > (_walk.ocean_shallows if kind == OCEAN else _walk.lake_shallows) else 0
			else:
				if lake > ocean and shore < 3.0:
					level = lerpf(lake_level, level, shore / 3.0)
				if far[i] < 7.0:
					var there := river_level[i]
					level = lerpf(there, level, smoothstep(1.0, 7.0, far[i]))
				if far[i] <= 0.0:
					kind = RIVER
					level = river_level[i]
					d.deep[i] = 1 if -far[i] > _walk.deep_from else 0
				elif shore < (_walk.ocean_sand if ocean >= lake else _walk.lake_sand):
					d.sandy[i] = 1
			d.water[i] = kind
			d.height[i] = clampf(level, 0.0, 7.9)
			d.tier[i] = int(d.height[i])


## How far each cell is from the nearest river's bank (below 0 = in it), and that river's
## level there.
func _river_field(d: Draft) -> Array[PackedFloat32Array]:
	var far := PackedFloat32Array()
	far.resize(W * W)
	far.fill(1000.0)
	var level := PackedFloat32Array()
	level.resize(W * W)
	var tiles := float(_plan.cell_tiles)
	var first := Vector2i((Vector2(d.at) / tiles).floor()) - Vector2i(2, 2)
	var last := Vector2i((Vector2(d.at + Vector2i(W, W)) / tiles).floor()) + Vector2i(2, 2)
	for cy: int in range(maxi(0, first.y), mini(_plan.size, last.y + 1)):
		for cx: int in range(maxi(0, first.x), mini(_plan.size, last.x + 1)):
			var i := cy * _plan.size + cx
			if not _plan.has_river(i):
				continue
			var to := _plan.down[i]
			var here := _plan.river_point[i]
			var low := _water_level[to] if _plan.has_river(to) else _water_level[i]
			var curves := _plan.river_curves(i)
			for k: int in range(0, curves.size(), 3):
				var above := Vector2i((curves[k] * 2.0 - here).floor())
				var start_level := _water_level[i]
				if curves[k] != here and _in_plan(above) and _plan.has_river(_plan.index(above)) and curves[k + 1] == here:
					start_level = (_water_level[_plan.index(above)] + _water_level[i]) / 2.0
				var end_level := (_water_level[i] + low) / 2.0
				if curves[k + 1] != here:
					start_level = end_level
				_draw_river(d, far, level, curves.slice(k, k + 3), Vector2(start_level, end_level), _halves(i, curves[k], curves[k + 1]))
	return [far, level]


func _half_width(flow: int) -> float:
	return minf(_walk.river_most, _walk.river_least + _walk.river_growth * (sqrt(float(flow) / _plan.river_flow) - 1.0))


## One curve of a river, as a few straight pieces.
func _draw_river(d: Draft, far: PackedFloat32Array, level: PackedFloat32Array, curve: PackedVector2Array, levels: Vector2, halves: Vector2) -> void:
	const REACH := 8.0
	var tiles := float(_plan.cell_tiles)
	var a := curve[0] * tiles - Vector2(d.at)
	for k: int in range(1, RIVER_PIECES + 1):
		var t := float(k) / RIVER_PIECES
		var b := curve[0].lerp(curve[1], t).lerp(curve[1].lerp(curve[2], t), t) * tiles - Vector2(d.at)
		var t0 := float(k - 1) / RIVER_PIECES
		var pad := maxf(halves.x, halves.y) + REACH
		var x0 := maxi(0, floori(minf(a.x, b.x) - pad))
		var x1 := mini(W - 1, ceili(maxf(a.x, b.x) + pad))
		var y0 := maxi(0, floori(minf(a.y, b.y) - pad))
		var y1 := mini(W - 1, ceili(maxf(a.y, b.y) + pad))
		var along := b - a
		var length := maxf(0.0001, along.length_squared())
		for y: int in range(y0, y1 + 1):
			for x: int in range(x0, x1 + 1):
				var c := Vector2(x + 0.5, y + 0.5)
				var s := clampf((c - a).dot(along) / length, 0.0, 1.0)
				var at := lerpf(t0, t, s)
				var dist := c.distance_to(a + along * s) - lerpf(halves.x, halves.y, at)
				var i := y * W + x
				if dist < far[i]:
					far[i] = dist
					level[i] = lerpf(levels.x, levels.y, at)
		a = b


## Rock along the closed borders in the draft, but for the passes. Water too deep to wade
## stays as it is there, and rivers get deep.
func _raise_ridge(d: Draft) -> void:
	var rules := _world.borders
	var tiles := float(_plan.cell_tiles)
	var reach := ceili(rules.rock)
	var wide := W + reach * 2
	var from := d.at - Vector2i(reach, reach)
	# The plan cell each cell is in as the ridge sees it: it strays less than the land does.
	var cells := PackedInt32Array()
	cells.resize(wide * wide)
	for y: int in wide:
		for x: int in wide:
			var tx := from.x + x
			var ty := from.y + y
			var cx := floori((tx + 0.5 + clampf(_bend_x.get_noise_2d(tx, ty) * 2.0, -1.0, 1.0) * rules.wander) / tiles)
			var cy := floori((ty + 0.5 + clampf(_bend_y.get_noise_2d(tx, ty) * 2.0, -1.0, 1.0) * rules.wander) / tiles)
			cells[y * wide + x] = clampi(cy, 0, _plan.size - 1) * _plan.size + clampi(cx, 0, _plan.size - 1)
	_mark_trails(d)
	var near := PackedInt32Array()
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			if Vector2(dx, dy).length() <= rules.rock + 0.3 and (dx != 0 or dy != 0):
				near.append(dy * wide + dx)
	for y: int in W:
		for x: int in W:
			var i := y * W + x
			var k := (y + reach) * wide + x + reach
			var side := _plan.side[cells[k]]
			# The land's own border follows the ridge.
			if _plan.side[d.cell[i]] != side and _plan.zone[cells[k]] >= 0 and d.land[i] < 254:
				d.land[i] = _plan.zones[_plan.zone[cells[k]]].land
			if d.trail[i] == 1:
				continue
			for o: int in near:
				if _plan.side[cells[k + o]] != side:
					d.ridge[i] = 1
					break
			if d.ridge[i] == 0 or d.rim[i] == 1 or (d.water[i] >= LAKE and d.deep[i] == 1):
				continue
			if d.water[i] == RIVER:
				d.deep[i] = 1
				continue
			d.water[i] = DRY
			d.sandy[i] = 0
			d.deep[i] = 0
			d.height[i] = clampf(d.height[i] + rules.height, 0.0, 7.9)
			d.tier[i] = int(d.height[i])


## The room of a town: level and dry, and the land around it leads up or down to that.
func _level_site(d: Draft, site: Rect2i) -> void:
	d.site = site
	var level := floorf(_level[_plan.index(site.get_center() / _plan.cell_tiles)]) + 0.5
	for y: int in W:
		for x: int in W:
			var i := y * W + x
			var far := _outside(site, d.at + Vector2i(x, y)) - SITE_LEVEL
			if far >= SITE_BLEND:
				continue
			if far <= 0.0:
				d.water[i] = DRY
				d.deep[i] = 0
				d.sandy[i] = 0
			elif d.water[i] != DRY:
				continue
			d.height[i] = lerpf(level, d.height[i], smoothstep(0.0, SITE_BLEND, far))
			d.tier[i] = int(d.height[i])


## The land along a road is on its level: cut into where it is higher, filled up where it is lower, with a slope to
## either side. [param pieces], [param levels]: see [member _graded].
func _level_road(d: Draft, pieces: PackedVector2Array, levels: PackedInt32Array) -> void:
	var flat := _world.territories.road / 2.0 + ROAD_LEVEL
	var reach := flat + ROAD_BLEND
	var far := PackedFloat32Array()
	far.resize(W * W)
	far.fill(reach)
	var level := PackedInt32Array()
	level.resize(W * W)
	for k: int in levels.size():
		var a := pieces[k * 2] - Vector2(d.at)
		var b := pieces[k * 2 + 1] - Vector2(d.at)
		var from := Vector2i((a.min(b) - Vector2.ONE * reach).floor()).maxi(0)
		var to := Vector2i((a.max(b) + Vector2.ONE * reach).ceil()).mini(W - 1)
		for y: int in range(from.y, to.y + 1):
			for x: int in range(from.x, to.x + 1):
				var c := Vector2(x + 0.5, y + 0.5)
				var off := c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b))
				if off < far[y * W + x]:
					far[y * W + x] = off
					level[y * W + x] = levels[k]
	for i: int in W * W:
		if far[i] >= reach or d.water[i] != DRY or d.rim[i] == 1 or d.site.has_area() and _outside(d.site, d.at + Vector2i(i % W, i / W)) <= SITE_LEVEL:
			continue
		d.height[i] = lerpf(level[i] + 0.5, d.height[i], smoothstep(0.0, ROAD_BLEND, far[i] - flat))
		d.tier[i] = int(d.height[i])


## The room of a set place on the coast: as level and dry as a town's, but the sea stays where it comes in at its shore.
func _level_coast(d: Draft, r: WorldPlan.Reserved) -> void:
	# That of the beach, or there would be a cliff behind it.
	var level := 0.5
	# The tile on the shore the room begins at.
	var from := r.room.position if r.inland.x + r.inland.y > 0 else r.room.end - Vector2i.ONE
	for y: int in W:
		for x: int in W:
			var i := y * W + x
			var tile := d.at + Vector2i(x, y)
			var far := _outside(r.room, tile)
			if far >= SITE_BLEND or d.rim[i] == 1:
				continue
			var off := tile - from
			if far <= 0.0 and (off.x * r.inland.x + off.y * r.inland.y >= r.shore or d.water[i] != OCEAN):
				if d.water[i] != DRY:
					d.sandy[i] = 0
				d.water[i] = DRY
				d.deep[i] = 0
			elif d.water[i] != DRY:
				continue
			d.height[i] = lerpf(level, d.height[i], smoothstep(0.0, SITE_BLEND, far))
			d.tier[i] = int(d.height[i])


## Tiles from [param tile] to [param site] (0 = in it).
static func _outside(site: Rect2i, tile: Vector2i) -> float:
	return Vector2(tile.clamp(site.position, site.end - Vector2i.ONE) - tile).length()


## Marks the cells of a road, with ragged sides. It ends where a town's room begins. Through a river there is a
## ford, and where one of [param over] ([Bridge]) goes, only right below that: so the two banks are joined there.
func _mark_road(d: Draft, pieces: PackedVector2Array, over: Array) -> void:
	var half := _world.territories.road / 2.0
	for k: int in range(0, pieces.size(), 2):
		var a := pieces[k] - Vector2(d.at)
		var b := pieces[k + 1] - Vector2(d.at)
		var way := ROAD_EW if absf(b.x - a.x) > absf(b.y - a.y) else ROAD_NS
		var from := Vector2i((a.min(b) - Vector2.ONE * half).floor()).maxi(0)
		var to := Vector2i((a.max(b) + Vector2.ONE * half).ceil()).mini(W - 1)
		for y: int in range(from.y, to.y + 1):
			for x: int in range(from.x, to.x + 1):
				var c := Vector2(x + 0.5, y + 0.5)
				var ragged := _rises.get_noise_2d((d.at.x + x) * 3.0, (d.at.y + y) * 3.0) * 0.6
				if c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) > half + ragged:
					continue
				var i := y * W + x
				if d.site.has_point(d.at + Vector2i(x, y)) or d.rim[i] == 1 or d.ridge[i] == 1 or d.water[i] >= LAKE:
					continue
				var tile := d.at + Vector2i(x, y)
				if d.water[i] == RIVER and over.any(func(b: Bridge) -> bool: return b.deck.grow(BRIDGE_CLEAR).has_point(tile)):
					continue
				d.road[i] = way
				d.deep[i] = 0
	for b: Bridge in over:
		var deck := b.deck.intersection(Rect2i(d.at, Vector2i(W, W)))
		for y: int in range(deck.position.y, deck.end.y):
			for x: int in range(deck.position.x, deck.end.x):
				var i := (y - d.at.y) * W + x - d.at.x
				if d.rim[i] == 0 and d.ridge[i] == 0:
					d.road[i] = ROAD_EW if b.ew else ROAD_NS
					d.deep[i] = 0


## Lays the roads over the finished land of [param area] (tiles; cells row by row): that isn't stored, so
## roads look the same in worlds from before. Not through water, over stairs or into a town, but with bridges.
## No tree of [param trees] is left standing on them. Returns [member DungeonMap.decks], empty without bridges.
func lay_roads(area: Rect2i, ground: PackedByteArray, solid: PackedByteArray, trees: PackedByteArray) -> PackedByteArray:
	var grounds := _terrain.ground_ids()
	var half := _world.territories.road / 2.0
	for chunk: Vector2i in _chunks_in(Rect2i(area.position, area.size - Vector2i.ONE)):
		var pieces: PackedVector2Array = _roads.get(chunk, PackedVector2Array())
		var room := Rect2i(chunk * SIZE, Vector2i.ONE * SIZE).intersection(area)
		var town: Rect2i = _sites.get(chunk, Rect2i())
		for k: int in range(0, pieces.size(), 2):
			var from := Vector2i((pieces[k].min(pieces[k + 1]) - Vector2.ONE * (half + 1.0)).floor()).max(room.position)
			var to := Vector2i((pieces[k].max(pieces[k + 1]) + Vector2.ONE * (half + 1.0)).ceil()).min(room.end - Vector2i.ONE)
			for y: int in range(from.y, to.y + 1):
				for x: int in range(from.x, to.x + 1):
					var i := (y - area.position.y) * area.size.x + x - area.position.x
					if solid[i] == 1 or town.has_point(Vector2i(x, y)) or not can_pave(_terrain.grounds[ground[i]]):
						continue
					if _is_on(Vector2i(x, y), pieces[k], pieces[k + 1], half):
						ground[i] = grounds.get(wear.ground_at(Vector2i(x, y)), ground[i])
						trees[i] = 0
	var decks := PackedByteArray()
	for b: Bridge in bridges:
		var deck := b.whole().intersection(area)
		if deck.has_area() and decks.is_empty():
			decks.resize(ground.size())
		for y: int in range(deck.position.y, deck.end.y):
			for x: int in range(deck.position.x, deck.end.x):
				var i := (y - area.position.y) * area.size.x + x - area.position.x
				var wet := _water_of(ground[i])
				if wet and b.deck.has_point(Vector2i(x, y)) or solid[i] == 0 and can_pave(_terrain.grounds[ground[i]]):
					trees[i] = 0
					var piece := wear.bridge_at(b, Vector2i(x, y))
					decks[i] = DungeonMap.DECK_EW if b.ew else DungeonMap.DECK_NS
					if piece == "":
						decks[i] |= DungeonMap.DECK_GAP
						continue
					if wet:
						decks[i] |= DungeonMap.DECK_WET
					ground[i] = grounds[piece]
					solid[i] = 0
	return decks


## Does a road lead by closer than [param reach] tiles to [param tile]?
func has_road_by(tile: Vector2i, reach: float) -> bool:
	var at := Vector2(tile) + Vector2(0.5, 0.5)
	var far := reach + _world.territories.road / 2.0
	for chunk: Vector2i in _chunks_in(Rect2i(tile, Vector2i.ZERO).grow(ceili(far))):
		var pieces: PackedVector2Array = _roads.get(chunk, PackedVector2Array())
		for k: int in range(0, pieces.size(), 2):
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, pieces[k], pieces[k + 1])) < far:
				return true
	return false


## Can a road lie on that ground?
static func can_pave(g: GroundDef) -> bool:
	return g.walkable and not g.wade and not g.swim and not g.id.begins_with("ramp") and not g.id.begins_with("bridge") and not g.id.begins_with("cave")


## Is [param tile] on the road from [param a] to [param b]? Its sides are ragged.
func _is_on(tile: Vector2i, a: Vector2, b: Vector2, half: float) -> bool:
	var c := Vector2(tile) + Vector2(0.5, 0.5)
	return c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) <= half + _rises.get_noise_2d(tile.x * 3.0, tile.y * 3.0) * 0.6


## Lays the road's ground. Where it meets a cliff it goes up on a slope, with no stairs in the way of carts.
func _pave(d: Draft, ground: PackedByteArray) -> void:
	for y: int in range(PAD - 1, PAD + SIZE + 1):
		for x: int in range(PAD - 1, PAD + SIZE + 1):
			var i := y * W + x
			if d.road[i] == NO_ROAD:
				continue
			if d.cliff[i] == 1:
				_open(d, ground, i, d.road[i] == ROAD_NS)
				if _trail >= 0:
					ground[i] = _trail
			elif d.water[i] == DRY and _trail >= 0:
				# Land nobody owns takes its roads back.
				if wear.at(Vector2(d.at + Vector2i(x, y))) < RoadWear.LAPSED or _terrain.grounds[ground[i]].mire or not can_pave(_terrain.grounds[ground[i]]):
					ground[i] = _trail


## Trodden or not: the trail's sides are ragged.
func _on_trail(tx: int, ty: int) -> bool:
	return _rises.get_noise_2d(tx * 3.0, ty * 3.0) > -0.35


## The ways through the passes: straight from the middle of one plan cell to the next.
func _mark_trails(d: Draft) -> void:
	var half := _world.borders.width / 2
	var whole := Rect2i(d.at, Vector2i(W, W))
	for p: Vector2i in _plan.passes:
		var a := _plan.tile_of(_plan.cell_at(p.x))
		var b := _plan.tile_of(_plan.cell_at(p.y))
		var way := Rect2i(a.min(b), (b - a).abs()).grow_individual(half, half, half, half).intersection(whole)
		for y: int in range(way.position.y, way.end.y):
			for x: int in range(way.position.x, way.end.x):
				d.trail[(y - d.at.y) * W + x - d.at.x] = 1


## Clears specks: a land cell with fewer than 3 neighbors on its level joins the lowest
## level next to it.
func _smooth(d: Draft) -> void:
	for pass_of: int in 2:
		var next := d.tier.duplicate()
		for y: int in range(1 + pass_of, W - 1 - pass_of):
			for x: int in range(1 + pass_of, W - 1 - pass_of):
				var i := y * W + x
				if d.water[i] != DRY:
					continue
				var t := d.tier[i]
				var same := 0
				var other := 99
				for j: int in [i - 1, i + 1, i - W, i + W, i - W - 1, i - W + 1, i + W - 1, i + W + 1]:
					if d.tier[j] == t:
						same += 1
					else:
						other = mini(other, d.tier[j])
				if same < 3 and other < 99:
					next[i] = other
		d.tier = next


## Cells below a neighbor are cliff. Not in a river: where it drops a level it runs down
## rapids you can wade.
func _raise_cliffs(d: Draft) -> void:
	for y: int in range(1, W - 1):
		for x: int in range(1, W - 1):
			var i := y * W + x
			if d.rim[i] == 1:
				d.cliff[i] = 1
				d.solid[i] = 1
				continue
			if d.ridge[i] == 1:
				d.cliff[i] = 1 - d.deep[i]
				d.solid[i] = 1
				continue
			var t := d.tier[i]
			var higher := false
			for j: int in [i - 1, i + 1, i - W, i + W, i - W - 1, i - W + 1, i + W - 1, i + W + 1]:
				if d.tier[j] > t:
					higher = true
					break
			if higher and d.water[i] == RIVER:
				d.deep[i] = 0
			elif higher:
				d.cliff[i] = 1
				d.deep[i] = 0
			d.solid[i] = 1 if d.cliff[i] == 1 or d.deep[i] == 1 else 0


## Ground for the chunk's own cells and one around it, before anything is joined.
func _lay_ground(d: Draft) -> PackedByteArray:
	var ground := PackedByteArray()
	ground.resize(W * W)
	for y: int in range(PAD - 1, PAD + SIZE + 1):
		for x: int in range(PAD - 1, PAD + SIZE + 1):
			var i := y * W + x
			var land := d.land[i]
			var known := land < _base.size()
			if d.cliff[i] == 1:
				var rock := _cliff_ground[land] if known else -1
				if land == 254 or d.rim[i] == 1 or _by_ridge(d, i):
					rock = _terrain.role("crag")
				if rock < 0:
					# A face when the higher ground is north (or diagonally north past a corner).
					var t := d.tier[i]
					var face := d.tier[i + W] > t or (d.tier[i + W - 1] > t and d.tier[i - 1] <= t) or (d.tier[i + W + 1] > t and d.tier[i + 1] <= t)
					rock = _face if face else _top
				ground[i] = rock
			elif d.water[i] != DRY:
				ground[i] = _deep if d.deep[i] == 1 else _shallow
			elif d.trail[i] == 1 and _trail >= 0 and _on_trail(d.at.x + x, d.at.y + y):
				ground[i] = _trail
			elif d.sandy[i] == 1:
				ground[i] = _sand
			elif not known:
				ground[i] = _sand if land == 255 else _terrain.role("land")
			else:
				ground[i] = _base[land]
				for p: TerrainDef.Patch in _patches[land]:
					# Nobody builds a town in the mud.
					var g := _terrain.grounds[p.ground]
					if d.site.has_area() and (g.slide > 0.0 or g.mire) and _outside(d.site, d.at + Vector2i(x, y)) <= SITE_LEVEL:
						continue
					if p.matches(_patch_value(p.noise, (d.at.x + x) * p.scale, (d.at.y + y) * p.scale)):
						ground[i] = p.ground
						break
	return ground


## Is that cell rock of a ridge, or a cliff at its foot?
func _by_ridge(d: Draft, i: int) -> bool:
	for j: int in [i, i - 1, i + 1, i - W, i + W, i - W - 1, i - W + 1, i + W - 1, i + W + 1]:
		if d.ridge[j] == 1:
			return true
	return false


# ------------------------------------------------------------------ joining

## Makes sure of a way over each border, then joins all pieces of ground in the chunk.
func _join(d: Draft, ground: PackedByteArray, chunk: Vector2i, beside: Dictionary) -> void:
	var doors := PackedInt32Array()
	# Past a side with a ridge about, only the doors are sure to lead anywhere.
	var sure := PackedByteArray()
	sure.resize(W * W)
	sure.fill(1)
	for side: Vector2i in SIDES:
		if _ridged.has(chunk) or _ridged.has(chunk + side):
			doors.append_array(_doors(d, ground, side, beside.has(side)))
			for k: int in SIZE:
				sure[_edge(side, k) + side.y * W + side.x] = 0
		else:
			doors.append_array(_gate(d, ground, side, beside.has(side)))
	if _ridged.has(chunk):
		_join_beside_ridge(d, ground, doors)
		return
	# Pieces of ground: which one each cell is in (-1 = none).
	var piece := PackedInt32Array()
	piece.resize(W * W)
	piece.fill(-1)
	var pieces: Array[PackedInt32Array] = []
	var keep: Array[bool] = []
	for y: int in range(PAD, PAD + SIZE):
		for x: int in range(PAD, PAD + SIZE):
			var from := y * W + x
			if d.solid[from] == 1 or piece[from] >= 0:
				continue
			var cells := PackedInt32Array([from])
			var id := pieces.size()
			piece[from] = id
			var leads := false
			var k := 0
			while k < cells.size():
				var i := cells[k]
				k += 1
				for s: Vector2i in SIDES:
					var j := i + s.y * W + s.x
					if d.solid[j] == 1:
						continue
					if not _inside(j):
						leads = leads or sure[j] == 1
					elif piece[j] < 0:
						piece[j] = id
						cells.append(j)
			for i: int in doors:
				leads = leads or piece[i] == id
			pieces.append(cells)
			keep.append(leads)
	var any := keep.has(true)
	var main := -1
	for id: int in pieces.size():
		# With no way in at all, nothing here can be walked: it all goes.
		if not any or (not keep[id] and pieces[id].size() < MIN_PIECE):
			_fill(d, ground, pieces[id])
			for i: int in pieces[id]:
				piece[i] = -1
			pieces[id] = PackedInt32Array()
		elif main < 0 or pieces[id].size() > pieces[main].size():
			main = id
	if main < 0:
		return
	var joined := pieces[main].duplicate()
	for i: int in joined:
		piece[i] = main
	var left := 0
	for id: int in pieces.size():
		left += 1 if id != main and not pieces[id].is_empty() else 0
	while left > 0:
		var reached := _cut_way(d, ground, piece, joined, main)
		if reached < 0:
			break
		left -= 1


static func _inside(i: int) -> bool:
	var x := i % W
	var y := i / W
	return x >= PAD and y >= PAD and x < PAD + SIZE and y < PAD + SIZE


## Draft cell [param k] along the chunk's own edge on [param side].
static func _edge(side: Vector2i, k: int) -> int:
	var x := k if side.x == 0 else (PAD if side.x < 0 else PAD + SIZE - 1) - PAD
	var y := k if side.y == 0 else (PAD if side.y < 0 else PAD + SIZE - 1) - PAD
	return (y + PAD) * W + x + PAD


## The ways over a border with a ridge about, the same seen from either side: in the middle
## of each side two dry plan cells share, if the plan lets you walk there. Returns the
## chunk's own cells in them.
func _doors(d: Draft, ground: PackedByteArray, side: Vector2i, stored: bool) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var tiles := _plan.cell_tiles
	var step := side.y * W + side.x
	for part: int in SIZE / tiles:
		var middle := part * tiles + tiles / 2 - 1
		var i := _edge(side, middle)
		var here := (d.at + Vector2i(i % W, i / W)) / tiles
		if not _in_plan(here) or not _in_plan(here + side):
			continue
		var a := _plan.index(here)
		var b := _plan.index(here + side)
		if not _plan.is_dry(a) or not _plan.is_dry(b) or not _plan.is_open(a, b):
			continue
		if stored and d.solid[i + step] == 1:
			# Can't be opened any further: the closest open spot instead.
			var best := -1
			for k: int in range(part * tiles, (part + 1) * tiles):
				var m := _edge(side, k)
				if d.solid[m + step] == 0 and d.ridge[m] == 0 and (best < 0 or absi(k - middle) < absi(best - middle)):
					best = k
			if best < 0:
				continue
			middle = best
		for k: int in 2:
			var m := _edge(side, mini(middle + k, SIZE - 1))
			if d.ridge[m] == 1 or (stored and d.solid[m + step] == 1):
				continue
			cells.append(m)
			_open(d, ground, m, side.y != 0)
			_open(d, ground, m + step, side.y != 0)
	return cells


## Joins the ground in a chunk with a ridge: all that can be without cutting through it. A
## piece with no way to the middle of a plan cell or to a door goes; the plan makes sure that
## those can all be walked to.
func _join_beside_ridge(d: Draft, ground: PackedByteArray, doors: PackedInt32Array) -> void:
	var sure := PackedByteArray()
	sure.resize(W * W)
	for i: int in doors:
		sure[i] = 1
	var tiles := _plan.cell_tiles
	for y: int in range(PAD + tiles / 2 - 1, PAD + SIZE, tiles):
		for x: int in range(PAD + tiles / 2 - 1, PAD + SIZE, tiles):
			var cell := (d.at + Vector2i(x, y)) / tiles
			if not _in_plan(cell) or not _plan.is_dry(_plan.index(cell)):
				continue
			for i: int in [y * W + x, y * W + x + 1, (y + 1) * W + x, (y + 1) * W + x + 1]:
				_open(d, ground, i, true)
				sure[i] = 1
	var piece := PackedInt32Array()
	piece.resize(W * W)
	piece.fill(-1)
	var pieces: Array[PackedInt32Array] = []
	for y: int in range(PAD, PAD + SIZE):
		for x: int in range(PAD, PAD + SIZE):
			var from := y * W + x
			if d.solid[from] == 1 or piece[from] >= 0:
				continue
			var cells := PackedInt32Array([from])
			piece[from] = pieces.size()
			var leads := sure[from] == 1
			var k := 0
			while k < cells.size():
				for s: Vector2i in SIDES:
					var j := cells[k] + s.y * W + s.x
					if _inside(j) and d.solid[j] == 0 and piece[j] < 0:
						piece[j] = pieces.size()
						cells.append(j)
						leads = leads or sure[j] == 1
				k += 1
			if not leads and cells.size() < MIN_PIECE:
				_fill(d, ground, cells)
				for i: int in cells:
					piece[i] = -1
				cells = PackedInt32Array()
			pieces.append(cells)
	while true:
		var main := -1
		for id: int in pieces.size():
			if not pieces[id].is_empty() and (main < 0 or pieces[id].size() > pieces[main].size()):
				main = id
		if main < 0:
			return
		var joined := pieces[main].duplicate()
		pieces[main] = PackedInt32Array()
		while true:
			var reached := _cut_way(d, ground, piece, joined, main, true)
			if reached < 0:
				break
			pieces[reached] = PackedInt32Array()
		var leads := false
		for i: int in joined:
			leads = leads or sure[i] == 1
			# Done with these: no other piece can get to them.
			piece[i] = -1
		if not leads:
			_fill(d, ground, joined)


## The way over one border, the same seen from either side: nothing to do where there is an
## open spot already; none where open water or the rim closes it all along. Otherwise two cells
## wide at the cheapest place, near the middle. A [param stored] neighbor can't be opened any
## further, so there it leads to an open spot. Returns the chunk's own cells in it.
func _gate(d: Draft, ground: PackedByteArray, side: Vector2i, stored: bool) -> PackedInt32Array:
	var mine := Vector2i(PAD if side.x <= 0 else PAD + SIZE - 1, PAD if side.y <= 0 else PAD + SIZE - 1)
	var lane := Vector2i(absi(side.y), absi(side.x))
	var step := side.y * W + side.x
	var best := -1
	var best_cost := 1 << 30
	var costs := PackedInt32Array()
	for k: int in SIZE:
		var c := mine + lane * k
		var i := c.y * W + c.x
		var j := i + step
		if d.solid[i] == 0 and d.solid[j] == 0:
			return PackedInt32Array()
		var cost := absi(k * 2 + 1 - SIZE) / 2
		for m: int in [i, j]:
			if d.rim[m] == 1 or (d.water[m] >= LAKE and d.deep[m] == 1):
				cost += 100000
			elif d.deep[m] == 1:
				cost += 40
			elif d.solid[m] == 1:
				cost += 10
		if stored and d.solid[j] == 1:
			cost = 100000
		costs.append(cost)
	for k: int in range(1, SIZE - 2):
		var cost := costs[k] if stored else costs[k] + costs[k + 1]
		if cost < best_cost:
			best_cost = cost
			best = k
	if best_cost >= 100000:
		return PackedInt32Array()
	var cells := PackedInt32Array()
	for k: int in 2:
		var c := mine + lane * (best + k)
		var i := c.y * W + c.x
		cells.append(i)
		_open(d, ground, i, side.y != 0)
		_open(d, ground, i + step, side.y != 0)
	return cells


## Turns a cell you can't stand on into one you can: a ford or stairs.
func _open(d: Draft, ground: PackedByteArray, i: int, up_down: bool) -> void:
	if d.solid[i] == 0:
		return
	if d.cliff[i] == 0:
		ground[i] = _shallow
	else:
		ground[i] = _terrain.role("rampNS" if up_down else "rampEW")
	d.solid[i] = 0
	d.deep[i] = 0
	d.cliff[i] = 0
	d.rim[i] = 0


## A small ledge nothing leads to: the water or rock around it takes it over.
func _fill(d: Draft, ground: PackedByteArray, cells: PackedInt32Array) -> void:
	for i: int in cells:
		d.solid[i] = 1
		if d.water[i] != DRY or d.tier[i] <= 1:
			d.water[i] = maxi(d.water[i], RIVER)
			d.deep[i] = 1
			ground[i] = _deep
		else:
			d.cliff[i] = 1
			ground[i] = _terrain.role("crag")


## Opens the cheapest way, two cells wide, from the ground joined so far to any other piece,
## and adds that piece. Returns which one (-1 = none left, or only one across a lot of water,
## unless [param far_too]).
func _cut_way(d: Draft, ground: PackedByteArray, piece: PackedInt32Array, joined: PackedInt32Array, main: int, far_too: bool = false) -> int:
	var queue := WorldPlanner.CostQueue.new()
	var best := PackedInt32Array()
	best.resize(W * W)
	best.fill(1 << 30)
	var from := PackedInt32Array()
	from.resize(W * W)
	from.fill(-1)
	for i: int in joined:
		best[i] = 0
		# Only its edge matters.
		if piece[i - 1] != main or piece[i + 1] != main or piece[i - W] != main or piece[i + W] != main:
			queue.push(0, i)
	var goal := -1
	var done := PackedByteArray()
	done.resize(W * W)
	while goal < 0:
		var i := queue.pop()
		if i < 0:
			return -1
		if done[i] == 1:
			continue
		done[i] = 1
		if piece[i] >= 0 and piece[i] != main:
			if not far_too and best[i] > FAR_BY_WATER and d.water[from[i]] >= LAKE:
				return -1
			goal = i
			break
		for s: Vector2i in SIDES:
			var step := s.y * W + s.x
			var j := i + step
			if not _inside(j) or done[j] == 1 or d.ridge[j] == 1:
				continue
			var cost := OPEN_COST
			if d.rim[j] == 1:
				cost = RIM_COST
			elif d.cliff[j] == 1:
				cost = CLIFF_COST
			elif d.solid[j] == 1:
				cost = DEEP_COST
			if from[i] >= 0 and i - from[i] != step:
				cost += TURN_COST
			if best[i] + cost < best[j]:
				best[j] = best[i] + cost
				from[j] = i
				queue.push(best[j], j)
	var way := PackedInt32Array()
	var at := goal
	while from[at] >= 0:
		var step := at - from[at]
		var up_down := absi(step) == W
		var other := 1 if up_down else W
		for i: int in [from[at], at]:
			var twin: int = i + other if _inside(i + other) else i - other
			if d.ridge[twin] == 1:
				twin = i
			for m: int in [i, twin]:
				_open(d, ground, m, up_down)
				way.append(m)
		at = from[at]
	var id := piece[goal]
	# Everything the opened cells touch is joined now, as is the piece reached.
	for m: int in way:
		if piece[m] < 0:
			piece[m] = main
			joined.append(m)
	var k := 0
	var spread := PackedInt32Array([goal])
	piece[goal] = main
	joined.append(goal)
	while k < spread.size():
		for s: Vector2i in SIDES:
			var j := spread[k] + s.y * W + s.x
			if _inside(j) and piece[j] == id:
				piece[j] = main
				joined.append(j)
				spread.append(j)
		k += 1
	return id


# ------------------------------------------------------------------ result

func _finish(d: Draft, ground: PackedByteArray) -> LandChunk:
	var c := LandChunk.new()
	c.changed = true
	for y: int in SIZE:
		for x: int in SIZE:
			var from := (y + PAD) * W + x + PAD
			var i := y * SIZE + x
			c.ground[i] = ground[from]
			c.tiers[i] = d.tier[from]
			c.solid[i] = d.solid[from]
			c.heights[i] = clampi(roundi(d.height[from] * 32.0), 0, 255)
			var g := _terrain.grounds[ground[from]]
			if d.solid[from] == 0 and not g.wade and not g.mire and g.layer >= 0 and _rises.get_noise_2d(d.at.x + x + PAD, d.at.y + y + PAD) > _walk.rises:
				c.rise[i] = 0 if _is_bare(d, from) else 1
	_shut_way(d, c)
	_plant(d, ground, c)
	return c


## Now and then broken branches lie across a narrow way between rocks. Only where there is
## another way around within the chunk, and never on its border: whoever has no blade gets everywhere
## all the same, and nobody is ever shut in.
func _shut_way(d: Draft, c: LandChunk) -> void:
	var chunk := LandChunk.of_tile(d.at + Vector2i(PAD, PAD))
	if _across == 0 or _luck(chunk, 5) >= _walk.shut_ways * branch_amount:
		return
	var ways: Array[Vector3i] = []
	for along: int in 2:
		# Cells to the next one in the row (column), and to the next row (column).
		var step := 1 if along == 0 else SIZE
		var over := SIZE if along == 0 else 1
		for line: int in range(1, SIZE - 1):
			var open := 0
			for k: int in range(1, SIZE):
				var i := line * over + k * step
				if c.solid[i] == 0:
					open += 1
					continue
				var first := i - open * step
				if open > 0 and open <= WAY_WIDE and k - open > 0 and _is_rock(c, i) and _is_rock(c, first - step):
					ways.append(Vector3i(first, open, along))
				open = 0
	for tries: int in mini(WAY_TRIES, ways.size()):
		var way: Vector3i = ways[int(_luck(chunk, 6 + tries) * ways.size())]
		var step := 1 if way.z == 0 else SIZE
		var over := SIZE if way.z == 0 else 1
		var cells := PackedInt32Array()
		var fits := true
		for k: int in way.y:
			var i := way.x + k * step
			cells.append(i)
			var g := _terrain.grounds[c.ground[i]]
			fits = fits and not g.wade and g.layer >= 0 and c.ground[i] != _trail
			# Both sides of it are open, on the same level.
			for side: int in [i - over, i + over]:
				fits = fits and c.solid[side] == 0 and c.tiers[side] == c.tiers[i]
		if fits and _way_around(c, cells, over) >= AROUND_LEAST:
			for i: int in cells:
				c.trees[i] = _across
			return


## Is cell [param i] of the draft kept bare: a road, or the room of a town?
func _is_bare(d: Draft, i: int) -> bool:
	return d.road[i] != NO_ROAD or d.site.has_area() and d.site.grow(SITE_BARE).has_point(d.at + Vector2i(i % W, i / W))


func _is_rock(c: LandChunk, i: int) -> bool:
	return c.solid[i] == 1 and not _water_of(c.ground[i])


## How far it is from one side of [param cells] to the other when they are shut, or -1 if
## there is no way. [param over]: from one of them to the cell on its far side.
static func _way_around(c: LandChunk, cells: PackedInt32Array, over: int) -> int:
	var far := PackedInt32Array()
	far.resize(LandChunk.CELLS)
	far.fill(-1)
	for i: int in cells:
		far[i] = 1 << 20
	var list := PackedInt32Array([cells[0] - over])
	far[list[0]] = 0
	var k := 0
	while k < list.size():
		var i := list[k]
		k += 1
		var x := i % SIZE
		for s: Vector2i in SIDES:
			var j := i + s.y * SIZE + s.x
			if j < 0 or j >= LandChunk.CELLS or x + s.x < 0 or x + s.x >= SIZE or c.solid[j] == 1 or far[j] >= 0:
				continue
			far[j] = far[i] + 1
			list.append(j)
	var least := 1 << 20
	for i: int in cells:
		if far[i - over] < 0 or far[i + over] < 0:
			return -1
		least = mini(least, far[i + over])
	return least


## Trees for a finished chunk: more of them in the woods, never two side by side. None in the
## last row and column, so that the neighbors' never touch these.
func _plant(d: Draft, ground: PackedByteArray, c: LandChunk) -> void:
	var spots: Array[Vector2i] = []
	for y: int in SIZE - 1:
		for x: int in SIZE - 1:
			var from := (y + PAD) * W + x + PAD
			var land := d.land[from]
			if _is_bare(d, from) or d.solid[from] == 1 or land >= _tree_kinds.size() or _grows_on[land][ground[from]] == 0:
				continue
			var tile := Vector2i(x, y) + d.at + Vector2i(PAD, PAD)
			var luck := _luck(tile, 0)
			var t := _world.lands[land].trees
			if _loose > 0 and _luck(tile, 4) < t.branches * branch_amount:
				# Before any tree: these are rare.
				spots.append(Vector2i(-1, y * SIZE + x))
				continue
			if luck >= t.dense * tree_amount:
				continue
			var woods := smoothstep(t.woods_from - WOODS_EDGE, t.woods_from + WOODS_EDGE, _patch_value(WOODS, tile.x, tile.y))
			if luck < lerpf(t.open, t.dense, woods) * tree_amount:
				spots.append(Vector2i(int(luck * 1000000.0), y * SIZE + x))
	# Where two are too close, the luckier one stands.
	spots.sort()
	for s: Vector2i in spots:
		var x := s.y % SIZE
		var y := s.y / SIZE
		var free := true
		for n: Vector2i in Woods.AROUND:
			var at := Vector2i(x, y) + n
			free = free and (at.x < 0 or at.y < 0 or c.trees[at.y * SIZE + at.x] == 0)
		if free:
			c.trees[s.y] = _loose if s.x < 0 else 1 + _tree_kind(d.land[(y + PAD) * W + x + PAD], Vector2i(x, y) + d.at + Vector2i(PAD, PAD))


func _tree_kind(land: int, tile: Vector2i) -> int:
	var t := _world.lands[land].trees
	var total := 0.0
	for weight: float in t.weights:
		total += weight
	var at := clampf(0.5 + _stands.get_noise_2d(tile.x, tile.y) * 1.1 + (_luck(tile, 1) - 0.5) * 0.7, 0.0, 0.9999) * total
	for k: int in t.weights.size():
		at -= t.weights[k]
		if at < 0.0:
			return _tree_kinds[land][k]
	return _tree_kinds[land][-1]


## A number from 0 to 1 that belongs to a tile of this world.
func _luck(tile: Vector2i, what: int) -> float:
	return float(hash(Vector4i(tile.x, tile.y, _plan.world_seed, what)) & 0xffffff) / 0x1000000


# ------------------------------------------------------------------ next to stored land

## Bends the new land to the levels and water at the edges of stored neighbors.
func _grow_from(d: Draft, beside: Dictionary) -> void:
	for side: Vector2i in beside:
		var other: LandChunk = beside[side]
		var lane := Vector2i(absi(side.y), absi(side.x))
		var edge := Vector2i(PAD if side.x <= 0 else PAD + SIZE - 1, PAD if side.y <= 0 else PAD + SIZE - 1)
		for k: int in SIZE:
			var there := _edge_cell(side, k)
			var c := edge + lane * k
			var i := c.y * W + c.x
			var shift := other.tiers[there] + 0.5 - d.height[i]
			var wet := _water_of(other.ground[there])
			for depth: int in BLEND:
				var at := c - side * depth
				var j := at.y * W + at.x
				if d.water[j] == DRY and d.rim[j] == 0:
					d.height[j] = clampf(d.height[j] + shift * (1.0 - float(depth) / BLEND), 0.0, 7.9)
					d.tier[j] = int(d.height[j])
			# The first two cells carry on its water, or its shore.
			for depth: int in 2:
				var at := c - side * depth
				var j := at.y * W + at.x
				if wet and d.water[j] == DRY:
					d.water[j] = RIVER
				elif not wet and other.solid[there] == 0:
					d.water[j] = DRY
					d.rim[j] = 0
				d.deep[j] = 1 if d.water[j] != DRY and other.solid[there] == 1 and depth == 0 else d.deep[j] if d.water[j] != DRY else 0
				d.tier[j] = other.tiers[there]


func _water_of(ground: int) -> bool:
	return ground == _deep or ground == _shallow


## Cell [param k] along the edge of the neighbor on [param side] that touches this chunk.
static func _edge_cell(side: Vector2i, k: int) -> int:
	if side.x != 0:
		return k * SIZE + (SIZE - 1 if side.x < 0 else 0)
	return (SIZE - 1 if side.y < 0 else 0) * SIZE + k


## The stored side can't grow a cliff any more, so new land may not stand above it there.
func _keep_below(d: Draft, beside: Dictionary) -> void:
	for side: Vector2i in beside:
		var other: LandChunk = beside[side]
		var lane := Vector2i(absi(side.y), absi(side.x))
		var edge := Vector2i(PAD if side.x <= 0 else PAD + SIZE - 1, PAD if side.y <= 0 else PAD + SIZE - 1)
		for k: int in SIZE:
			var there := _edge_cell(side, k)
			var c := edge + lane * k
			var i := c.y * W + c.x
			if other.solid[there] == 0:
				d.tier[i] = mini(d.tier[i], other.tiers[there])
			for depth: int in range(1, PAD + 1):
				d.tier[i + (side.y * W + side.x) * depth] = other.tiers[there]


## What is past the chunk's edge on a stored side is what is stored, not what would be made.
func _copy_edges(d: Draft, beside: Dictionary) -> void:
	for side: Vector2i in beside:
		var other: LandChunk = beside[side]
		var lane := Vector2i(absi(side.y), absi(side.x))
		var edge := Vector2i(PAD - 1 if side.x < 0 else PAD + SIZE if side.x > 0 else PAD, PAD - 1 if side.y < 0 else PAD + SIZE if side.y > 0 else PAD)
		for k: int in SIZE:
			var there := _edge_cell(side, k)
			var c := edge + lane * k
			var i := c.y * W + c.x
			d.solid[i] = other.solid[there]
			d.rim[i] = 0
			d.cliff[i] = 1 if other.solid[there] == 1 and not _water_of(other.ground[there]) else 0
			d.deep[i] = 1 if other.ground[there] == _deep else 0
			d.water[i] = (OCEAN if d.water[i] == OCEAN else RIVER) if _water_of(other.ground[there]) else DRY
