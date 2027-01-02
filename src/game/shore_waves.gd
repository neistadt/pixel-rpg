class_name ShoreWaves
extends RefCounted
## Waves along the ocean's beaches: the water draws back a tile or two, then washes in over
## the sand. Only a look and a sound: what is water to walk or swim in stays the same.
## [method field] says once per map how far each cell is from the shoreline, and everything
## else follows from that and the time. The ground's shader ([GroundLayer]) does the same sums
## per pixel, so [method level], [method reach] and [method offset] must match it.

## The water draws back this far (tiles) from the shoreline...
const OUT := 1.7
## ...and washes in at most this far past it.
const IN := 1.5
## Share of a wave's time it washes in, and the share by which it has drawn back again.
const RUSH := 0.26
const DRAWN := 0.86
## Distances are stored up to this many tiles from the shoreline.
const FAR := 7.0


## Works out the waves of [param map] ahead: its [member DungeonMap.shore] and
## [member DungeonMap.shore_spots].
static func prepare(map: DungeonMap, ocean: Callable) -> void:
	map.shore = field(map, ocean)
	map.shore_spots.clear()
	if map.shore.is_empty():
		return
	# One spot in every few cells will do.
	const EVERY := 3
	var taken: Dictionary = {}
	for y: int in map.height:
		for x: int in map.width:
			var block := Vector2i(x, y) / EVERY
			if absf(distance(map, x, y)) <= 1.0 and not taken.has(block):
				taken[block] = true
				map.shore_spots.append(Vector2(x + 0.5, y + 0.5))


## Two bytes per cell of [param map]: how far it is from the shoreline (see [method distance];
## the sea is negative), and 255 where there are waves. Empty if no ocean beach is there.
## [param ocean]: func(tile: Vector2i) -> bool, whether water at that tile of the world is sea.
static func field(map: DungeonMap, ocean: Callable) -> PackedByteArray:
	var w := map.width
	var h := map.height
	var n := w * h
	var water := PackedByteArray()
	water.resize(n)
	var any := false
	# The plan is coarse, so asking once per few cells is enough.
	const STEP := 8
	for by: int in range(0, h, STEP):
		for bx: int in range(0, w, STEP):
			var sea: bool = ocean.call(map.origin + Vector2i(bx + STEP / 2, by + STEP / 2))
			for y: int in range(by, mini(h, by + STEP)):
				for x: int in range(bx, mini(w, bx + STEP)):
					var g := map.grounds[map.ground[y * w + x]]
					if g.wade or g.swim:
						water[y * w + x] = 2 if sea else 1
						any = any or sea
	if not any:
		return PackedByteArray()
	_leave_out_pools(water, w, h)
	# Tiles to the nearest beach (from the sea) and to the nearest sea (from land).
	var to_beach := PackedFloat32Array()
	var to_sea := PackedFloat32Array()
	to_beach.resize(n)
	to_sea.resize(n)
	to_beach.fill(FAR + 1.0)
	to_sea.fill(FAR + 1.0)
	var beaches := false
	for y: int in h:
		for x: int in w:
			var i := y * w + x
			if water[i] == 2:
				to_sea[i] = 0.0
			elif water[i] == 0 and map.grounds[map.ground[i]].walkable and _beside_sea(map, water, x, y):
				to_beach[i] = 0.0
				beaches = true
	if not beaches:
		return PackedByteArray()
	_spread(to_beach, w, h)
	_spread(to_sea, w, h)
	var out := PackedByteArray()
	out.resize(n * 2)
	var far := PackedFloat32Array()
	far.resize(n)
	for i: int in n:
		far[i] = clampf(to_sea[i] - 0.5 if water[i] == 0 else 0.5 - to_beach[i], -FAR, FAR)
	# Smoothed, so the waterline runs in curves instead of along the tiles.
	for _pass: int in 2:
		far = _smooth(far, w, h)
	for i: int in n:
		out[i * 2] = clampi(roundi((far[i] / FAR * 0.5 + 0.5) * 255.0), 0, 255)
		var g := map.grounds[map.ground[i]]
		# Everything a wave can touch: the sea near a beach, and low open land by the sea.
		if water[i] == 2 and to_beach[i] <= FAR or water[i] == 0 and g.walkable and to_sea[i] <= IN + 2.5 and to_beach[i] <= IN + 2.5:
			out[i * 2 + 1] = 255
	return out


## Only the sea goes on past the edge of the map. Water that doesn't is a pool on the beach, which no tide reaches
## (David, Jan 1): turns its cells in [param water] from sea (2) into other water (1).
static func _leave_out_pools(water: PackedByteArray, w: int, h: int) -> void:
	const REACHED := 3
	var open: PackedInt32Array = []
	for i: int in w * h:
		var x := i % w
		if water[i] == 2 and (x == 0 or x == w - 1 or i < w or i >= w * (h - 1)):
			water[i] = REACHED
			open.append(i)
	while not open.is_empty():
		var i := open[-1]
		open.remove_at(open.size() - 1)
		var x := i % w
		for j: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
			if j >= 0 and j < water.size() and water[j] == 2:
				water[j] = REACHED
				open.append(j)
	for i: int in w * h:
		if water[i] >= 2:
			water[i] = 2 if water[i] == REACHED else 1


## Land right by the sea, on the sea's level.
static func _beside_sea(map: DungeonMap, water: PackedByteArray, x: int, y: int) -> bool:
	for dy: int in range(maxi(0, y - 1), mini(map.height, y + 2)):
		for dx: int in range(maxi(0, x - 1), mini(map.width, x + 2)):
			var i := dy * map.width + dx
			if water[i] == 2 and map.tiers[i] == map.tiers[y * map.width + x]:
				return true
	return false


## Counts on from the cells already at 0: forward, then back.
static func _spread(d: PackedFloat32Array, w: int, h: int) -> void:
	for y: int in h:
		for x: int in w:
			var i := y * w + x
			var best := d[i]
			if x > 0:
				best = minf(best, d[i - 1] + 1.0)
			if y > 0:
				best = minf(best, d[i - w] + 1.0)
				if x > 0:
					best = minf(best, d[i - w - 1] + 1.4)
				if x < w - 1:
					best = minf(best, d[i - w + 1] + 1.4)
			d[i] = best
	for y: int in range(h - 1, -1, -1):
		for x: int in range(w - 1, -1, -1):
			var i := y * w + x
			var best := d[i]
			if x < w - 1:
				best = minf(best, d[i + 1] + 1.0)
			if y < h - 1:
				best = minf(best, d[i + w] + 1.0)
				if x < w - 1:
					best = minf(best, d[i + w + 1] + 1.4)
				if x > 0:
					best = minf(best, d[i + w - 1] + 1.4)
			d[i] = best


## Each cell the average of the 3x3 around it, near the shoreline.
static func _smooth(d: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var out := d.duplicate()
	for y: int in range(1, h - 1):
		for x: int in range(1, w - 1):
			var i := y * w + x
			if absf(d[i]) >= FAR:
				continue
			out[i] = (d[i - w - 1] + d[i - w] + d[i - w + 1] + d[i - 1] + d[i] + d[i + 1] + d[i + w - 1] + d[i + w] + d[i + w + 1]) / 9.0
	return out


## How far (tiles) cell [param x], [param y] is from the shoreline: sea negative, land positive.
## INF where there are no waves.
static func distance(map: DungeonMap, x: int, y: int) -> float:
	if map.shore.is_empty() or x < 0 or y < 0 or x >= map.width or y >= map.height:
		return INF
	var i := (y * map.width + x) * 2
	if map.grounds[map.ground[i / 2]].id.begins_with("bridge"):
		# High and dry.
		return INF
	return (map.shore[i] / 255.0 * 2.0 - 1.0) * FAR if map.shore[i + 1] > 0 else INF


## Waves don't come in everywhere at once: how much later (in waves) at [param tile] of the
## world.
static func offset(tile: Vector2) -> float:
	return 0.07 * sin(tile.x * 0.21 + tile.y * 0.13) + 0.05 * sin(tile.x * 0.09 - tile.y * 0.17)


## How far wave number [param wave] washes in, in tiles: some farther than others.
static func reach(wave: float) -> float:
	return IN * (0.8 + 0.2 * sin(wave * 2.4))


## Where the water's edge is (tiles from the shoreline) after [param waves] waves.
static func level(waves: float) -> float:
	var c := waves - floorf(waves)
	var to := reach(floorf(waves))
	if c < RUSH:
		var k := 1.0 - c / RUSH
		return lerpf(to, -OUT, k * k)
	return lerpf(to, -OUT, smoothstep(RUSH, DRAWN, c))


## How deep (tiles from the water's edge) a world pixel of the map is in the waves: negative
## is out of the water. INF where there are no waves.
static func depth(map: DungeonMap, x: float, y: float, waves: float) -> float:
	var at := Vector2(x, y) / GridPhysics.TILE
	var far := distance(map, floori(at.x), floori(at.y))
	return level(waves - offset(at + Vector2(map.origin))) - far if is_finite(far) else INF


## The shoreline nearest to [param from] (cells of the map), in cells, or Vector2.INF.
static func nearest(map: DungeonMap, from: Vector2) -> Vector2:
	var best := Vector2.INF
	for at: Vector2 in map.shore_spots:
		if at.distance_squared_to(from) < best.distance_squared_to(from):
			best = at
	return best
