class_name WorldPlanner
extends RefCounted
## Plans a whole world in rough form from a seed (see [WorldPlan]), in layers that each only
## read the ones before: land (height, coast, rivers, lakes), then zones that follow the
## land, then difficulty, then features, then names. What there is to choose from is data
## ([WorldDef]); the sizes are [Options].

const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]
const AROUND: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP,
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
## Heights are compared in this many steps when water finds its way down.
const STEPS := 4096
## Zones grow a cell at a time; these make a cell harder to grow into, so that borders
## settle on rivers, shores and the feet of mountains.
const STEP_COST := 10
const RIVER_COST := 90
const KIND_COST := 45
const CLIMB_COST := 700.0
const PASS_TILES := 240
## Share of the zones with a mountain dungeon, unless TUNE says otherwise (as in world.json).
const MOUNTAIN_DUNGEONS := 0.2
## The same for forts.
const FORTS := 0.25
## The same for forests, which are zones of their own.
const FORESTS := 0.25


## Sizes and amounts to plan a world with (TUNE Worldgen).
class Options:
	extends RefCounted
	## Tiles per side.
	var world_tiles: int = 2048
	## A typical zone is this many tiles across.
	var zone_tiles: int = 400
	## Smallest and largest zone, as shares of the typical zone's area.
	var smallest: float = 0.35
	var largest: float = 2.0
	## 1 = normal, more = more and smaller rivers.
	var rivers: float = 1.0
	## Chance for a zone in the near half to be a dangerous pocket.
	var pockets: float = 0.12
	## Tiles from one mountain pass to the next along a border; 0 = mountains are open.
	var pass_tiles: int = PASS_TILES
	## Share of the zones that are forest.
	var forests: float = FORESTS
	## Feature id -> share of zones, instead of the data's.
	var density: Dictionary = {}


	## Names these choices (a stored world belongs to them, see [LandStore]).
	func key() -> String:
		var parts: Array = [world_tiles, zone_tiles, smallest, largest, rivers, pockets, density]
		# Later additions only count when changed, so that worlds from before them are found.
		if pass_tiles != PASS_TILES:
			parts.append(pass_tiles)
		if not is_equal_approx(forests, FORESTS):
			parts.append("forests %s" % forests)
		return "%08x" % str(parts).hash()


	static func from_tuning(t: Tuning) -> Options:
		var o := Options.new()
		o.world_tiles = t.world_tiles
		o.zone_tiles = t.zone_tiles
		o.smallest = t.zone_smallest
		o.largest = t.zone_largest
		o.rivers = t.river_amount
		o.pockets = t.danger_pockets
		o.pass_tiles = t.pass_tiles
		o.forests = t.forest_share
		o.density = {"dungeon": t.dungeon_density}
		if not is_equal_approx(t.mountain_dungeon_density, MOUNTAIN_DUNGEONS):
			o.density["mountain_dungeon"] = t.mountain_dungeon_density
		if not is_equal_approx(t.fort_density, FORTS):
			o.density["fort"] = t.fort_density
		return o


## Hands back what was pushed cheapest first (same cost: first in, first out). Costs are
## whole numbers, and never below one already popped.
class CostQueue:
	extends RefCounted
	var _buckets: Array[PackedInt32Array] = []
	var _at: int = 0
	var _next: int = 0

	func push(cost: int, item: int) -> void:
		while _buckets.size() <= cost:
			_buckets.append(PackedInt32Array())
		_buckets[cost].append(item)

	## The cheapest item, or -1 when empty.
	func pop() -> int:
		while _at < _buckets.size():
			if _next < _buckets[_at].size():
				_next += 1
				return _buckets[_at][_next - 1]
			_buckets[_at] = PackedInt32Array()
			_at += 1
			_next = 0
		return -1


var _def: WorldDef
var _o: Options
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _plan: WorldPlan
var _n: int
## Cells next to each cell (4 sides), -1 past the world's edge.
var _beside: PackedInt32Array = []
## The same for all 8 neighbors, in the order of [constant AROUND].
var _around: PackedInt32Array = []
## Height each cell's water stands at on its way out, in [constant STEPS], and the cells from
## the lowest up.
var _level: PackedInt32Array = []
var _order: PackedInt32Array = []
## Zone areas in cells.
var _typical: int
var _min_area: int
var _max_area: int
## Steps from the start to each cell (-1 = can't get there), and the most of them.
var _walk: PackedInt32Array = []
var _farthest: int = 1


static func plan(def: WorldDef, options: Options, seed_value: int) -> WorldPlan:
	return WorldPlanner.new(def, options, seed_value)._run()


func _init(def: WorldDef, options: Options, seed_value: int) -> void:
	_def = def
	_o = options
	_rng.seed = seed_value
	_n = maxi(24, options.world_tiles / def.cell_tiles)
	_plan = WorldPlan.new()
	_plan.world_seed = seed_value
	_plan.size = _n
	_plan.cell_tiles = def.cell_tiles
	var across := float(options.zone_tiles) / def.cell_tiles
	_typical = maxi(9, roundi(across * across))
	_min_area = maxi(4, roundi(_typical * options.smallest))
	_max_area = maxi(_min_area * 2, roundi(_typical * options.largest))
	_beside.resize(_n * _n * 4)
	_around.resize(_n * _n * 8)
	for i: int in _n * _n:
		for s: int in 4:
			var c := _plan.cell_at(i) + SIDES[s]
			_beside[i * 4 + s] = _plan.index(c) if Rect2i(0, 0, _n, _n).has_point(c) else -1
		for a: int in 8:
			var c := _plan.cell_at(i) + AROUND[a]
			_around[i * 8 + a] = _plan.index(c) if Rect2i(0, 0, _n, _n).has_point(c) else -1


func _run() -> WorldPlan:
	_shape_land()
	_drain()
	_grow_zones()
	_pick_lands()
	_pick_start()
	_measure_walk()
	_grow_forests()
	_set_difficulty()
	_place_features()
	_name_zones()
	PassPlanner.run(_plan, _def, float(_o.pass_tiles) / _def.cell_tiles)
	return _plan


# ------------------------------------------------------------------ land

## Heights from noise, bent down to the sea along one or two edges and up into mountains
## along the others.
func _shape_land() -> void:
	var total := _n * _n
	_plan.height.resize(total)
	_plan.kind.resize(total)
	_plan.kind.fill(WorldPlan.LOW)
	var ocean := _ocean_edges()
	var rough := _noise(1.0 / (_o.zone_tiles * 2.4), 5)
	var bend := _noise(1.0 / (_o.zone_tiles * 0.9), 3)
	var band := _n * _def.edge_share
	# The land rises a little from each ocean edge to the far side, so more of it drains.
	var tilt := Vector2(int(ocean[0]) - int(ocean[1]), int(ocean[2]) - int(ocean[3])) * _def.tilt
	for i: int in total:
		var c := _plan.cell_at(i)
		var tile := Vector2(c) * _def.cell_tiles
		var h := 0.5 + rough.get_noise_2dv(tile) * 0.5
		h += tilt.dot(Vector2(c) / _n - Vector2(0.5, 0.5))
		var wobble := bend.get_noise_2dv(tile) * band
		var to_edge := [c.x, _n - 1 - c.x, c.y, _n - 1 - c.y]
		for s: int in 4:
			var d := int(to_edge[s])
			var near := clampf(1.0 - (d + wobble) / band, 0.0, 1.0)
			if ocean[s]:
				h -= near * 0.55
				if d < 2:
					h = 0.0
			else:
				h += near * 0.3
		_plan.height[i] = clampf(h, 0.0, 1.0)
	_flood_ocean(ocean)
	for i: int in total:
		var c := _plan.cell_at(i)
		var to_edge := [c.x, _n - 1 - c.x, c.y, _n - 1 - c.y]
		for s: int in 4:
			if not ocean[s] and int(to_edge[s]) < _def.rim_cells and _plan.kind[i] != WorldPlan.OCEAN:
				_plan.kind[i] = WorldPlan.RIM
	_keep_mainland()


## Which of the four edges (in the order of [constant SIDES]) are ocean: one, or two.
func _ocean_edges() -> Array[bool]:
	var edges: Array[bool] = [false, false, false, false]
	var first := _rng.randi_range(0, 3)
	edges[first] = true
	if _rng.randf() < 0.5:
		edges[(first + _rng.randi_range(1, 3)) % 4] = true
	return edges


func _noise(frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = octaves
	noise.frequency = frequency
	noise.seed = _rng.randi() & 0x7fffffff
	return noise


## Low ground is ocean where it reaches an ocean edge.
func _flood_ocean(ocean: Array[bool]) -> void:
	var open := PackedInt32Array()
	for k: int in _n:
		var edge_cells := [k * _n, k * _n + _n - 1, k, (_n - 1) * _n + k]
		for s: int in 4:
			var i := int(edge_cells[s])
			if ocean[s] and _plan.kind[i] != WorldPlan.OCEAN:
				_plan.kind[i] = WorldPlan.OCEAN
				open.append(i)
	while not open.is_empty():
		var i := open[-1]
		open.resize(open.size() - 1)
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if j >= 0 and _plan.kind[j] != WorldPlan.OCEAN and _plan.height[j] < _def.sea:
				_plan.kind[j] = WorldPlan.OCEAN
				open.append(j)


## Only the largest stretch of land stays: islands sink, so everywhere can be walked to.
func _keep_mainland() -> void:
	var all := PackedByteArray()
	all.resize(_n * _n)
	for i: int in _n * _n:
		all[i] = 1 if _plan.kind[i] == WorldPlan.LOW else 0
	var parts := _parts(all)
	var main := 0
	for p: int in parts.size():
		if parts[p].size() > parts[main].size():
			main = p
	for p: int in parts.size():
		if p != main:
			for i: int in parts[p]:
				_plan.kind[i] = WorldPlan.OCEAN


## The connected groups of cells marked 1 in [param of].
func _parts(of: PackedByteArray) -> Array[PackedInt32Array]:
	var left := of.duplicate()
	var parts: Array[PackedInt32Array] = []
	for from: int in _n * _n:
		if left[from] == 0:
			continue
		var part := PackedInt32Array([from])
		left[from] = 0
		var k := 0
		while k < part.size():
			for s: int in 4:
				var j := _beside[part[k] * 4 + s]
				if j >= 0 and left[j] == 1:
					left[j] = 0
					part.append(j)
			k += 1
		parts.append(part)
	return parts


## Lets water shape the land, then fills the lakes and marks the rivers. A few rounds of
## running water carve valleys, so streams gather into rivers the way real ones do.
func _drain() -> void:
	for round_of: int in _def.erosion_rounds:
		_find_ways_down()
		_erode()
	_find_ways_down()
	_plan.river_flow = maxi(6, roundi(_typical * 0.12 / maxf(0.05, _o.rivers)))
	var sunk := PackedByteArray()
	sunk.resize(_n * _n)
	for i: int in _n * _n:
		if _plan.kind[i] != WorldPlan.LOW:
			continue
		var h := _plan.height[i]
		if _level[i] / float(STEPS) - h > _def.lake_depth:
			sunk[i] = 1
		elif h >= _def.mountains:
			_plan.kind[i] = WorldPlan.MOUNTAIN
		elif h >= _def.hills:
			_plan.kind[i] = WorldPlan.HILL
	for part: PackedInt32Array in _parts(sunk):
		if part.size() >= _def.lake_cells:
			_fill_lake(part, sunk)
	_bridge_lakes()
	_bend_rivers()


## Every cell's way down to the ocean (about its steepest neighbor, once dips are filled to their
## lowest rim) and how much land drains through it, so every river ends in the ocean.
func _find_ways_down() -> void:
	var total := _n * _n
	_level.resize(total)
	_level.fill(-1)
	_plan.down.resize(total)
	_plan.down.fill(-1)
	_plan.flow.resize(total)
	_plan.flow.fill(1)
	var queue := CostQueue.new()
	for i: int in total:
		if _plan.kind[i] == WorldPlan.OCEAN:
			_level[i] = 0
			queue.push(0, i)
	_order.clear()
	while true:
		var i := queue.pop()
		if i < 0:
			break
		_order.append(i)
		for a: int in 8:
			var j := _around[i * 8 + a]
			if j < 0 or _level[j] >= 0:
				continue
			# Always a little higher than the way out, unevenly, so that water crossing a filled
			# dip wanders.
			_level[j] = maxi(_level[i] + _rng.randi_range(1, 12), int(_plan.height[j] * STEPS))
			queue.push(_level[j], j)
	for i: int in _order:
		if _plan.kind[i] == WorldPlan.OCEAN:
			continue
		var steepest := 0.0
		for a: int in 8:
			var j := _around[i * 8 + a]
			if j < 0:
				continue
			var drop := (_level[i] - _level[j]) * (1.0 if a < 4 else 0.7071) * _rng.randf_range(0.55, 1.0)
			if drop > steepest:
				steepest = drop
				_plan.down[i] = j
	# Lower cells come first in the order, so going back through it adds up all that is above.
	for k: int in range(_order.size() - 1, -1, -1):
		var i := _order[k]
		if _plan.down[i] >= 0:
			_plan.flow[_plan.down[i]] += _plan.flow[i]


## One round of running water: each cell sinks toward the one it drains to, the more water
## the further; dips silt up part of the way.
func _erode() -> void:
	for i: int in _order:
		var to := _plan.down[i]
		if to < 0 or _plan.kind[i] == WorldPlan.RIM:
			continue
		var h := lerpf(_plan.height[i], _level[i] / float(STEPS), _def.silting)
		var pull := _def.erosion * sqrt(_plan.flow[i])
		_plan.height[i] = (h + pull * minf(h, _plan.height[to])) / (1.0 + pull)


## Where in its cell each river runs: off the middle, so that rivers bend.
func _bend_rivers() -> void:
	_plan.river_point.resize(_n * _n)
	for i: int in _n * _n:
		_plan.river_point[i] = Vector2(_plan.cell_at(i)) + Vector2(_rng.randf_range(0.12, 0.88), _rng.randf_range(0.12, 0.88))


## Land a lake cuts off from the rest gets a strip of dry land across it, or drowns when it
## is only an islet, so everywhere can be walked to.
func _bridge_lakes() -> void:
	const ISLET := 6
	var dry := PackedByteArray()
	dry.resize(_n * _n)
	for i: int in _n * _n:
		dry[i] = 1 if _plan.kind[i] > WorldPlan.LAKE else 0
	var parts := _parts(dry)
	var main := 0
	for p: int in parts.size():
		if parts[p].size() > parts[main].size():
			main = p
	for i: int in parts[main]:
		dry[i] = 2
	for p: int in parts.size():
		if p == main:
			continue
		if parts[p].size() <= ISLET:
			for i: int in parts[p]:
				_plan.kind[i] = WorldPlan.LAKE
				dry[i] = 0
			continue
		var from: Dictionary = {}
		var open := parts[p].duplicate()
		for i: int in open:
			from[i] = -1
		var k := 0
		while k < open.size():
			var i := open[k]
			k += 1
			if dry[i] == 2:
				while i >= 0:
					if _plan.kind[i] == WorldPlan.LAKE:
						_plan.kind[i] = WorldPlan.LOW
					dry[i] = 2
					i = int(from[i])
				break
			for s: int in 4:
				var j := _beside[i * 4 + s]
				if j >= 0 and not from.has(j) and _is_land(j):
					from[j] = i
					open.append(j)
		for i: int in parts[p]:
			dry[i] = 2


## Fills a dip from its deepest cell outward, lowest first, up to the largest lake; the rest
## of a big dip stays dry land, so water never swallows whole zones.
func _fill_lake(dip: PackedInt32Array, sunk: PackedByteArray) -> void:
	var deepest := dip[0]
	for i: int in dip:
		if _plan.height[i] < _plan.height[deepest]:
			deepest = i
	var queue := CostQueue.new()
	queue.push(0, deepest)
	sunk[deepest] = 0
	var left := maxi(_def.lake_cells, roundi(_typical * _def.lake_share))
	var surface := 0
	while left > 0:
		var i := queue.pop()
		if i < 0:
			break
		_plan.kind[i] = WorldPlan.LAKE
		surface = maxi(surface, int(_plan.height[i] * STEPS))
		left -= 1
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if j >= 0 and sunk[j] == 1:
				sunk[j] = 0
				queue.push(maxi(surface, int(_plan.height[j] * STEPS)), j)


# ------------------------------------------------------------------ zones

func _is_land(i: int) -> bool:
	return _plan.kind[i] >= WorldPlan.LAKE


## Zones spread out from scattered spots, slowed by rivers, climbs and changes of land, so
## they meet there. None passes the largest size; what is left over starts new zones, and
## ones below the smallest size join a neighbor.
func _grow_zones() -> void:
	var total := _n * _n
	_plan.zone.resize(total)
	_plan.zone.fill(WorldPlan.NO_ZONE)
	var land := PackedInt32Array()
	for i: int in total:
		if _is_land(i):
			land.append(i)
	var areas := PackedInt32Array()
	var speeds := PackedFloat32Array()
	var spots := _scatter(land, maxi(1, roundi(float(land.size()) / _typical)))
	while not spots.is_empty():
		_spread(spots, areas, speeds)
		var left := PackedByteArray()
		left.resize(total)
		for i: int in land:
			left[i] = 1 if _plan.zone[i] == WorldPlan.NO_ZONE else 0
		spots = PackedInt32Array()
		for part: PackedInt32Array in _parts(left):
			spots.append(part[_rng.randi_range(0, part.size() - 1)])
	_merge_small(areas)


## [param count] cells of [param from], well apart from each other.
func _scatter(from: PackedInt32Array, count: int) -> PackedInt32Array:
	var spots := PackedInt32Array()
	for k: int in count:
		var best := -1
		var best_apart := -1
		for attempt: int in 6:
			var i := from[_rng.randi_range(0, from.size() - 1)]
			var apart := _n * _n * 2
			for j: int in spots:
				apart = mini(apart, _plan.cell_at(i).distance_squared_to(_plan.cell_at(j)))
			if apart > best_apart:
				best_apart = apart
				best = i
		if best_apart > 0:
			spots.append(best)
	return spots


## Starts a zone at each of [param spots] and grows them all over the free land they reach.
func _spread(spots: PackedInt32Array, areas: PackedInt32Array, speeds: PackedFloat32Array) -> void:
	var queue := CostQueue.new()
	var cost := PackedInt32Array()
	cost.resize(_n * _n)
	cost.fill(0x7fffffff)
	var claim := PackedInt32Array()
	claim.resize(_n * _n)
	for i: int in spots:
		claim[i] = areas.size()
		cost[i] = 0
		queue.push(0, i)
		areas.append(0)
		# Some grow faster and end up bigger.
		speeds.append(pow(2.0, _rng.randf_range(-0.8, 0.8)))
	while true:
		var i := queue.pop()
		if i < 0:
			break
		var z := claim[i]
		if _plan.zone[i] != WorldPlan.NO_ZONE or areas[z] >= _max_area:
			continue
		_plan.zone[i] = z
		areas[z] += 1
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if j < 0 or _plan.zone[j] != WorldPlan.NO_ZONE or not _is_land(j):
				continue
			var step := STEP_COST + absf(_plan.height[j] - _plan.height[i]) * CLIMB_COST
			if _plan.has_river(j) and not _plan.has_river(i):
				step += RIVER_COST
			if _plan.kind[j] != _plan.kind[i]:
				step += KIND_COST
			var c := cost[i] + maxi(1, roundi(step / speeds[z]))
			# A full zone's claim must not keep others out.
			if c < cost[j] or areas[claim[j]] >= _max_area:
				cost[j] = c
				claim[j] = z
				queue.push(c, j)


## Joins each zone below the smallest size to its smallest neighbor, then numbers the zones
## left 0, 1, 2...
func _merge_small(areas: PackedInt32Array) -> void:
	var cells: Array[PackedInt32Array] = []
	for z: int in areas.size():
		cells.append(PackedInt32Array())
	for i: int in _n * _n:
		if _plan.zone[i] >= 0:
			cells[_plan.zone[i]].append(i)
	while true:
		var small := -1
		for z: int in cells.size():
			if not cells[z].is_empty() and cells[z].size() < _min_area and (small < 0 or cells[z].size() < cells[small].size()):
				small = z
		if small < 0:
			break
		var into := -1
		for i: int in cells[small]:
			for s: int in 4:
				var j := _beside[i * 4 + s]
				var other := _plan.zone[j] if j >= 0 else WorldPlan.NO_ZONE
				if other >= 0 and other != small and (into < 0 or cells[other].size() < cells[into].size()):
					into = other
		if into < 0:
			break
		for i: int in cells[small]:
			_plan.zone[i] = into
		cells[into].append_array(cells[small])
		cells[small] = PackedInt32Array()
	for z: int in cells.size():
		if cells[z].is_empty():
			continue
		for i: int in cells[z]:
			_plan.zone[i] = _plan.zones.size()
		var made := WorldPlan.Zone.new()
		made.cells = cells[z].size()
		_plan.zones.append(made)
	_find_centers()


## Each zone's cell farthest from its border.
func _find_centers() -> void:
	var depth := PackedInt32Array()
	depth.resize(_n * _n)
	depth.fill(-1)
	var open := PackedInt32Array()
	for i: int in _n * _n:
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if _plan.zone[i] >= 0 and (j < 0 or _plan.zone[j] != _plan.zone[i]):
				depth[i] = 0
				open.append(i)
				break
	var k := 0
	while k < open.size():
		var i := open[k]
		k += 1
		# The last one reached is the deepest.
		_plan.zones[_plan.zone[i]].center = _plan.cell_at(i)
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if j >= 0 and depth[j] < 0 and _plan.zone[j] == _plan.zone[i]:
				depth[j] = depth[i] + 1
				open.append(j)


## Each zone gets the first land its cells fit.
func _pick_lands() -> void:
	var shares: Array[Dictionary] = []
	for z: WorldPlan.Zone in _plan.zones:
		shares.append({"mountain": 0, "hill": 0, "lake": 0, "shore": 0, "any": z.cells})
	for i: int in _n * _n:
		if _plan.zone[i] < 0:
			continue
		var share := shares[_plan.zone[i]]
		match _plan.kind[i]:
			WorldPlan.MOUNTAIN:
				share["mountain"] += 1
			WorldPlan.HILL:
				share["hill"] += 1
			WorldPlan.LAKE:
				share["lake"] += 1
		if _on_shore(i):
			share["shore"] += 1
	for z: int in _plan.zones.size():
		for l: int in _def.lands.size():
			var land := _def.lands[l]
			if land.share > 0.0:
				continue
			if float(shares[z][land.measure]) / _plan.zones[z].cells >= land.at_least:
				_plan.zones[z].land = l
				break


## Lands with a share take zones over from others: the one nearest to the start, so that there is
## always one to find early on, then any. Its own dice leave the rest of the world as it was.
func _grow_forests() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([_plan.world_seed, "forests"])
	for l: int in _def.lands.size():
		var land := _def.lands[l]
		if land.share <= 0.0:
			continue
		# The data's share, unless TUNE says otherwise.
		var share := land.share * _o.forests / FORESTS
		var free: Array[Vector2] = []
		for z: int in _plan.zones.size():
			if z != _plan.start_zone() and land.from.has(_def.lands[_plan.zones[z].land].id):
				free.append(Vector2(dice.randf(), z))
		var nearest := -1
		for k: int in free.size():
			if nearest < 0 or _plan.zones[int(free[k].y)].distance < _plan.zones[int(free[nearest].y)].distance:
				nearest = k
		if nearest >= 0:
			free[nearest].x = -1.0
		free.sort()
		for k: int in mini(free.size(), roundi(share * _plan.zones.size())):
			_plan.zones[int(free[k].y)].land = l


func _on_shore(i: int) -> bool:
	for s: int in 4:
		var j := _beside[i * 4 + s]
		if j >= 0 and _plan.kind[j] == WorldPlan.OCEAN:
			return true
	return false


# ------------------------------------------------------------------ start and difficulty

## A beach: low, dry land by the ocean, in a zone of the start land if there is one. Among
## some at random, the one farthest from the mountains.
func _pick_start() -> void:
	var want := _def.land_index(_def.start_land)
	var beaches := PackedInt32Array()
	var others := PackedInt32Array()
	for i: int in _n * _n:
		if _plan.zone[i] < 0 or _plan.kind[i] == WorldPlan.LAKE or _plan.has_river(i) or not _on_shore(i):
			continue
		if _plan.kind[i] == WorldPlan.LOW and _plan.zones[_plan.zone[i]].land == want:
			beaches.append(i)
		else:
			others.append(i)
	if beaches.is_empty():
		beaches = others
	if beaches.is_empty():
		_plan.start = _plan.zones[0].center
		return
	var best := beaches[0]
	var lowest := INF
	for attempt: int in 12:
		var i := beaches[_rng.randi_range(0, beaches.size() - 1)]
		var h := 0.0
		var c := _plan.cell_at(i)
		for step: Vector2i in AROUND:
			var to := (c + step * 4).clamp(Vector2i.ZERO, Vector2i(_n - 1, _n - 1))
			h += _plan.height[_plan.index(to)]
		if h < lowest:
			lowest = h
			best = i
	_plan.start = _plan.cell_at(best)


## Steps over land from the start to everywhere.
func _measure_walk() -> void:
	_walk.resize(_n * _n)
	_walk.fill(-1)
	var open := PackedInt32Array([_plan.index(_plan.start)])
	_walk[open[0]] = 0
	var k := 0
	while k < open.size():
		var i := open[k]
		k += 1
		_farthest = maxi(_farthest, _walk[i])
		for s: int in 4:
			var j := _beside[i * 4 + s]
			if j >= 0 and _walk[j] < 0 and _is_land(j):
				_walk[j] = _walk[i] + 1
				open.append(j)
	for z: WorldPlan.Zone in _plan.zones:
		z.distance = _distance(_plan.index(z.center))


func _distance(i: int) -> float:
	return float(_walk[i]) / _farthest


## Zones get harder with distance from the start. A few in the near half are dangerous
## pockets, never the one you start in.
func _set_difficulty() -> void:
	var levels := _def.difficulty_levels
	var home := _plan.start_zone()
	for id: int in _plan.zones.size():
		var z := _plan.zones[id]
		var roll := _rng.randf()
		if id == home:
			continue
		z.difficulty = clampi(1 + roundi(z.distance * (levels - 1)), 1, levels)
		if z.distance < 0.5 and roll < _o.pockets:
			z.pocket = true
			z.difficulty = mini(levels, z.difficulty + _def.pocket_extra)


# ------------------------------------------------------------------ features and names

## The required features first, then the rest up to each one's share of the zones.
func _place_features() -> void:
	for r: WorldDef.Required in _def.required:
		var f := _def.feature(r.feature)
		var best := PackedInt32Array()
		var best_off := INF
		for i: int in _n * _n:
			if not _fits(f, i):
				continue
			var d := _distance(i)
			var off := maxf(0.0, maxf(r.nearest - d, d - r.farthest))
			if off < best_off:
				best_off = off
				best.clear()
			if off == best_off:
				best.append(i)
		_place(f, best)
	for f: WorldDef.Feature in _def.features:
		var share := float(_o.density.get(f.id, f.per_zone))
		var want := roundi(share * _plan.zones.size()) - _count(f.id)
		var free: Array[int] = []
		for z: int in _plan.zones.size():
			free.append(z)
		_shuffle(free)
		var by_zone: Array[PackedInt32Array] = []
		for z: int in _plan.zones.size():
			by_zone.append(PackedInt32Array())
		for i: int in _n * _n:
			if _fits(f, i):
				by_zone[_plan.zone[i]].append(i)
		for z: int in free:
			if want <= 0:
				break
			if not by_zone[z].is_empty() and _place(f, by_zone[z]):
				want -= 1


func _count(feature: String) -> int:
	var count := 0
	for p: WorldPlan.Placed in _plan.features:
		if p.feature == feature:
			count += 1
	return count


## Can [param f] stand on cell [param i]? Dry land inside a zone it likes, off the zone's
## border and the start, in a zone without one yet.
func _fits(f: WorldDef.Feature, i: int) -> bool:
	var z := _plan.zone[i]
	if z < 0 or _plan.kind[i] == WorldPlan.LAKE or _plan.has_river(i) or _walk[i] < 2:
		return false
	if not f.lands.is_empty() and not f.lands.has(_def.lands[_plan.zones[z].land].id):
		return false
	for s: int in 4:
		var j := _beside[i * 4 + s]
		if j < 0 or _plan.zone[j] != z:
			return false
	for p: WorldPlan.Placed in _plan.features:
		var off := (p.cell - _plan.cell_at(i)).abs()
		if maxi(off.x, off.y) < maxi(f.room, _def.feature(p.feature).room) or (p.zone == z and p.feature == f.id):
			return false
	return true


## Puts [param f] on one of [param cells]: of a few at random, the one it likes best.
func _place(f: WorldDef.Feature, cells: PackedInt32Array) -> bool:
	if cells.is_empty():
		return false
	var best := cells[_rng.randi_range(0, cells.size() - 1)]
	var sign_of := 1.0 if f.likes == "high" else -1.0
	for attempt: int in 5:
		var i := cells[_rng.randi_range(0, cells.size() - 1)]
		if f.likes != "" and _plan.height[i] * sign_of > _plan.height[best] * sign_of:
			best = i
	var p := WorldPlan.Placed.new()
	p.feature = f.id
	p.cell = _plan.cell_at(best)
	p.zone = _plan.zone[best]
	_plan.features.append(p)
	return true


func _shuffle(list: Array[int]) -> void:
	for k: int in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, k)
		var kept := list[k]
		list[k] = list[j]
		list[j] = kept


## Names from each land's words ("Saltmarsh Reach"), none twice while there are enough.
func _name_zones() -> void:
	var used: Dictionary = {}
	for z: WorldPlan.Zone in _plan.zones:
		var land := _def.lands[z.land]
		for attempt: int in 40:
			z.name = "%s%s %s" % [_word(land.first), _word(land.second), _word(land.places)]
			if not used.has(z.name):
				break
		used[z.name] = true


func _word(words: PackedStringArray) -> String:
	return words[_rng.randi_range(0, words.size() - 1)]
