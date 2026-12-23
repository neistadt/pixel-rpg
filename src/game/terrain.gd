class_name Terrain
extends RefCounted
## Builds outdoor maps from a height field (pure rules: the view only draws the result).
##
## Every cell gets a smooth height. Heights snap into tiers (levels): neighbors on the same
## tier join by walkable slopes, and a cell next to higher ground becomes cliff (a rock face
## when the higher ground is north of it, so you see the wall below the ledge, else a rocky
## rim). Depressions fill with water up to their rim; water next to the shore is shallow
## (walkable, wading), the rest deep. Ramps (stairs) are cut through cliffs until every
## level is reachable from the cave door. Open land picks its ground type from noise
## patches in the data (assets/content/terrain.json).

## Border cells around the map: high rock nobody walks on.
const BORDER := 2
const HIGH := 255
## Longest cliff a ramp cuts through (cells).
const MAX_RAMP := 3
## The clearing in front of the cave door stays flat and dry this far around it.
const CLEARING := 4
const CLEARING_FADE := 4

## Raised patches (hill pieces) smaller than this many cells are flattened.
const MIN_RISE := 40
const N8: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const N4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func generate(def: TerrainDef, w: int, h: int, seed_value: int) -> DungeonMap:
	var n := w * h
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var door_x := w / 2
	var door_y := h - 1 - BORDER
	var clearing := Vector2(door_x - 0.5, door_y - CLEARING)
	var heights := _height_field(def, w, h, seed_value, clearing)
	var border := PackedByteArray()
	border.resize(n)
	for ty: int in h:
		for tx: int in w:
			if tx < BORDER or ty < BORDER or tx >= w - BORDER or ty >= h - BORDER:
				border[ty * w + tx] = 1

	# Water: fill every depression up to its rim, plus the lowest lowland.
	var filled := _fill_depressions(heights, border, w, h)
	var water := PackedByteArray()
	water.resize(n)
	var sorted := PackedFloat32Array()
	for i: int in n:
		if border[i] == 0:
			sorted.append(heights[i])
	sorted.sort()
	var lowland := sorted[clampi(int(sorted.size() * def.lowland_water), 0, sorted.size() - 1)] if def.lowland_water > 0.0 else -1.0
	for i: int in n:
		if border[i] == 1 or _near(i, w, clearing, CLEARING + 1):
			continue
		if heights[i] < lowland:
			filled[i] = maxf(filled[i], lowland)
		if filled[i] - heights[i] > def.lake_depth or heights[i] < lowland:
			water[i] = 1

	# Tiers: land by its height, water by its flat surface.
	var tiers := PackedByteArray()
	tiers.resize(n)
	for i: int in n:
		if border[i] == 1:
			tiers[i] = HIGH
		else:
			var level := filled[i] if water[i] == 1 else heights[i]
			tiers[i] = clampi(floori(level), 0, def.tiers - 1)
	for _p: int in def.smooth_passes:
		_smooth_tiers(tiers, water, border, w, h)

	# Cliffs, then water depth and land ground types.
	var ground := PackedByteArray()
	ground.resize(n)
	var solid := PackedByteArray()
	solid.resize(n)
	var cliff := PackedByteArray()
	cliff.resize(n)
	for ty: int in h:
		for tx: int in w:
			var i := ty * w + tx
			if border[i] == 1:
				cliff[i] = 1
				ground[i] = def.role("top")
				continue
			var higher := false
			for d: Vector2i in N8:
				var j := _index(tx + d.x, ty + d.y, w, h)
				higher = higher or (j >= 0 and tiers[j] > tiers[i])
			if higher:
				# A face when the higher ground is north (or diagonally north past a corner).
				var up := func(dx: int, dy: int) -> bool:
					var j := _index(tx + dx, ty + dy, w, h)
					return j >= 0 and tiers[j] > tiers[i]
				var face: bool = up.call(0, 1) or (up.call(-1, 1) and not up.call(-1, 0)) or (up.call(1, 1) and not up.call(1, 0))
				cliff[i] = 1
				ground[i] = def.role("face") if face else def.role("top")
	var beach := _distance_to_water(water, cliff, tiers, w, h, def.beach_width)
	var noises: Dictionary = {}
	for p: TerrainDef.Patch in def.patches:
		if not noises.has(p.noise):
			var f := FastNoiseLite.new()
			f.seed = seed_value + 101 * (noises.size() + 1)
			f.frequency = def.patch_frequency
			f.fractal_octaves = 2
			noises[p.noise] = f
	for ty: int in h:
		for tx: int in w:
			var i := ty * w + tx
			if cliff[i] == 1:
				continue
			if water[i] == 1:
				var shore := false
				for d: Vector2i in N8:
					var j := _index(tx + d.x, ty + d.y, w, h)
					if j >= 0 and water[j] == 0 and cliff[j] == 0:
						shore = true
				ground[i] = def.role("shallow") if shore else def.role("deep")
			elif beach[i] <= def.beach_width:
				ground[i] = def.role("beach")
			else:
				ground[i] = def.role("land")
				for p: TerrainDef.Patch in def.patches:
					var f: FastNoiseLite = noises[p.noise]
					if p.matches(f.get_noise_2d(tx, ty) * 1.6):
						ground[i] = p.ground
						break

	# The cave door back inside, in the cliff face under the north border.
	var exits := PackedInt32Array()
	for dx: int in [-1, 0]:
		var i := door_y * w + door_x + dx
		ground[i] = def.role("door")
		cliff[i] = 0
		exits.append(i)
	for i: int in n:
		solid[i] = 0 if def.grounds[ground[i]].walkable else 1
	var start := Vector2i(door_x, door_y - 3)
	var reached := _cut_ramps(def, ground, solid, cliff, water, w, h, start, rng)
	_flood_pits(def, ground, solid, tiers, reached, w, h)
	var rise := _half_steps(def, heights, tiers, ground, w, h, clearing)

	var map := DungeonMap.new(w, h, solid, start.x, start.y)
	map.outdoor = true
	map.grounds = def.grounds
	map.terrain = def
	map.ground = ground
	map.tiers = tiers
	map.heights = heights
	map.rise = rise
	map.banks = _banks(def, rise, tiers, ground, w, h)
	map.exit_cells = exits
	map.arrival = Vector2(door_x * GridPhysics.TILE, (start.y + 0.5) * GridPhysics.TILE)
	var spawnable := PackedInt32Array()
	for i: int in n:
		if reached[i] == 1 and not exits.has(i):
			spawnable.append(i)
	map.set_floor_cells(spawnable)
	return map


## Walking on [param ground] at a slope: [param slope] is the uphill vector (tiers per tile),
## [param dir] where you go. Uphill is slower and downhill faster, by [param strength].
static func slope_speed(dir: Vector2, slope: Vector2, strength: float) -> float:
	if dir.length_squared() < 0.0001:
		return 1.0
	return clampf(1.0 - strength * dir.normalized().dot(slope), 0.5, 1.5)


## Smooth heights in tiers (0 to [member TerrainDef.tiers]), flattened around the clearing.
static func _height_field(def: TerrainDef, w: int, h: int, seed_value: int, clearing: Vector2) -> PackedFloat32Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = def.height_frequency
	noise.fractal_octaves = def.octaves
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	var lo := INF
	var hi := -INF
	for i: int in w * h:
		var v := noise.get_noise_2d(i % w, i / w)
		heights[i] = v
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var span := maxf(0.0001, hi - lo)
	var top := float(def.tiers) - 0.001
	for i: int in w * h:
		heights[i] = (heights[i] - lo) / span * top
	# The clearing sits mid-level on its tier, blending out into the hills.
	var at := clampi(int(clearing.y), 0, h - 1) * w + clampi(int(clearing.x), 0, w - 1)
	var flat := floorf(heights[at]) + 0.5
	for i: int in w * h:
		var d := Vector2(i % w, i / w).distance_to(clearing)
		if d < CLEARING + CLEARING_FADE:
			var k := clampf((CLEARING + CLEARING_FADE - d) / CLEARING_FADE, 0.0, 1.0)
			heights[i] = lerpf(heights[i], flat, k * k * (3.0 - 2.0 * k))
	return heights


## Priority flood from the map's edge: each cell's water surface is the lowest rim it would
## spill over. Uses a bucket queue on quantized heights (cheap, and exact enough for tiles).
static func _fill_depressions(heights: PackedFloat32Array, border: PackedByteArray, w: int, h: int) -> PackedFloat32Array:
	const BUCKETS := 512
	var hi := 0.0
	for v: float in heights:
		hi = maxf(hi, v)
	var scale := (BUCKETS - 1) / maxf(0.0001, hi)
	var filled := heights.duplicate()
	var done := PackedByteArray()
	done.resize(w * h)
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(BUCKETS)
	for b: int in BUCKETS:
		buckets[b] = PackedInt32Array()
	for i: int in w * h:
		if border[i] == 1:
			done[i] = 1
			continue
		var tx := i % w
		var ty := i / w
		var edge := false
		for d: Vector2i in N4:
			var j := _index(tx + d.x, ty + d.y, w, h)
			edge = edge or j < 0 or border[j] == 1
		if edge:
			done[i] = 1
			buckets[clampi(int(filled[i] * scale), 0, BUCKETS - 1)].append(i)
	for b: int in BUCKETS:
		var k := 0
		while k < buckets[b].size():
			var i: int = buckets[b][k]
			k += 1
			for d: Vector2i in N4:
				var j := _index(i % w + d.x, i / w + d.y, w, h)
				if j < 0 or done[j] == 1:
					continue
				done[j] = 1
				filled[j] = maxf(heights[j], filled[i])
				buckets[clampi(int(filled[j] * scale), b, BUCKETS - 1)].append(j)
	return filled


## A land cell with fewer than 3 same-tier neighbors takes its neighbors' most common tier.
static func _smooth_tiers(tiers: PackedByteArray, water: PackedByteArray, border: PackedByteArray, w: int, h: int) -> void:
	var next := tiers.duplicate()
	for ty: int in h:
		for tx: int in w:
			var i := ty * w + tx
			if border[i] == 1 or water[i] == 1:
				continue
			var counts: Dictionary = {}
			var same := 0
			for d: Vector2i in N8:
				var j := _index(tx + d.x, ty + d.y, w, h)
				if j < 0 or tiers[j] == HIGH:
					continue
				var t: int = tiers[j]
				counts[t] = int(counts.get(t, 0)) + 1
				if t == tiers[i]:
					same += 1
			if same >= 3:
				continue
			var best := int(tiers[i])
			var best_count := -1
			for t: int in counts.keys():
				var c: int = counts[t]
				if c > best_count or (c == best_count and t < best):
					best = t
					best_count = c
			next[i] = best
	for i: int in tiers.size():
		tiers[i] = next[i]


## Steps from each land cell to water on its own level (beyond [param limit] = far).
static func _distance_to_water(water: PackedByteArray, cliff: PackedByteArray, tiers: PackedByteArray, w: int, h: int, limit: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(w * h)
	dist.fill(limit + 1)
	var queue := PackedInt32Array()
	for i: int in w * h:
		if water[i] == 1 and cliff[i] == 0:
			dist[i] = 0
			queue.append(i)
	var k := 0
	while k < queue.size():
		var i: int = queue[k]
		k += 1
		if dist[i] >= limit:
			continue
		for d: Vector2i in N8:
			var j := _index(i % w + d.x, i / w + d.y, w, h)
			if j < 0 or cliff[j] == 1 or tiers[j] != tiers[i] or dist[j] <= dist[i] + 1:
				continue
			dist[j] = dist[i] + 1
			queue.append(j)
	return dist


## Cuts two-wide stairs through cliffs until every level you can stand on is reachable from
## [param start] (or no cliff is thin enough to cut). North-south stairs first: they read
## best from above. Returns which cells are reachable.
static func _cut_ramps(def: TerrainDef, ground: PackedByteArray, solid: PackedByteArray, cliff: PackedByteArray, water: PackedByteArray, w: int, h: int, start: Vector2i, rng: RandomNumberGenerator) -> PackedByteArray:
	var reached := _reach(solid, w, h, start)
	# A ramp starts on a cliff cell: only those are worth checking (same order as a full
	# scan, so a seed makes the same map).
	var cliffs := PackedInt32Array()
	for ty: int in range(BORDER, h - BORDER):
		for tx: int in range(BORDER, w - BORDER):
			if cliff[ty * w + tx] == 1:
				cliffs.append(ty * w + tx)
	for _round: int in 128:
		var vertical: Array[Vector3i] = []
		var sideways: Array[Vector3i] = []
		for i: int in cliffs:
			if cliff[i] == 0:
				continue
			var tx := i % w
			var ty := i / w
			for vert: bool in [true, false]:
				var d := Vector2i(0, 1) if vert else Vector2i(1, 0)
				var lane := Vector2i(1, 0) if vert else Vector2i(0, 1)
				var length := _ramp_span(cliff, solid, water, reached, w, h, Vector2i(tx, ty), d)
				if length == 0 or _ramp_span(cliff, solid, water, reached, w, h, Vector2i(tx, ty) + lane, d) != length:
					continue
				var c := Vector3i(tx, ty, length)
				if vert:
					vertical.append(c)
				else:
					sideways.append(c)
		var vert_pick := not vertical.is_empty()
		var options := vertical if vert_pick else sideways
		if options.is_empty():
			break
		var c: Vector3i = options[rng.randi_range(0, options.size() - 1)]
		var d := Vector2i(0, 1) if vert_pick else Vector2i(1, 0)
		var lane := Vector2i(1, 0) if vert_pick else Vector2i(0, 1)
		var cut := PackedInt32Array()
		for side: int in 2:
			for k: int in c.z:
				var at := Vector2i(c.x, c.y) + lane * side + d * k
				var i := at.y * w + at.x
				ground[i] = def.role("rampNS") if vert_pick else def.role("rampEW")
				cliff[i] = 0
				solid[i] = 0
				cut.append(i)
		_extend_reach(solid, reached, w, h, cut)
	return reached


## Low spots no stairs could be cut out of become ponds when a ledge hop could land in them,
## so nowhere you can get into is without a way back (David, Dec 22).
static func _flood_pits(def: TerrainDef, ground: PackedByteArray, solid: PackedByteArray, tiers: PackedByteArray, reached: PackedByteArray, w: int, h: int) -> void:
	for i: int in w * h:
		if reached[i] == 0:
			continue
		var c := Vector2i(i % w, i / w)
		for d: Vector2i in N4:
			for k: int in range(1, GameWorld.LEDGE_MAX_SPAN + 2):
				var j := _index(c.x + d.x * k, c.y + d.y * k, w, h)
				if j < 0:
					break
				if solid[j] == 1:
					continue
				if reached[j] == 0 and tiers[j] < tiers[i]:
					var pit := _reach(solid, w, h, Vector2i(j % w, j / w))
					for p: int in w * h:
						if pit[p] == 1:
							ground[p] = def.role("deep")
							solid[p] = 1
				break


## Grows [param reached] after the cells [param opened] stopped being solid: floods on from
## those that touch reached ground (the same result as flooding again from the start).
static func _extend_reach(solid: PackedByteArray, reached: PackedByteArray, w: int, h: int, opened: PackedInt32Array) -> void:
	var queue := PackedInt32Array()
	for i: int in opened:
		for d: Vector2i in N4:
			var j := _index(i % w + d.x, i / w + d.y, w, h)
			if j >= 0 and reached[j] == 1 and reached[i] == 0:
				reached[i] = 1
				queue.append(i)
	var k := 0
	while k < queue.size():
		var i: int = queue[k]
		k += 1
		for d: Vector2i in N4:
			var j := _index(i % w + d.x, i / w + d.y, w, h)
			if j >= 0 and reached[j] == 0 and solid[j] == 0:
				reached[j] = 1
				queue.append(j)


## A cliff run starting at [param at] going along [param d]: land before it, at most
## [constant MAX_RAMP] cliff cells, land after it, one end reached and the other not.
## Returns the run's length, or 0.
static func _ramp_span(cliff: PackedByteArray, solid: PackedByteArray, water: PackedByteArray, reached: PackedByteArray, w: int, h: int, at: Vector2i, d: Vector2i) -> int:
	var before := _index(at.x - d.x, at.y - d.y, w, h)
	if before < 0 or solid[before] == 1 or water[before] == 1:
		return 0
	var length := 0
	while length <= MAX_RAMP:
		var i := _index(at.x + d.x * length, at.y + d.y * length, w, h)
		if i < 0:
			return 0
		if cliff[i] == 0:
			break
		if i / w < BORDER + 1 or i / w >= h - BORDER - 1 or i % w < BORDER or i % w >= w - BORDER:
			return 0
		length += 1
	if length == 0 or length > MAX_RAMP:
		return 0
	var after := _index(at.x + d.x * length, at.y + d.y * length, w, h)
	if after < 0 or solid[after] == 1 or water[after] == 1:
		return 0
	return length if reached[before] != reached[after] else 0


## Cells reachable on foot from [param start] (4-way, through anything not solid).
static func _reach(solid: PackedByteArray, w: int, h: int, start: Vector2i) -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(w * h)
	var s := start.y * w + start.x
	if solid[s] == 1:
		return reached
	reached[s] = 1
	var queue := PackedInt32Array([s])
	var k := 0
	while k < queue.size():
		var i: int = queue[k]
		k += 1
		for d: Vector2i in N4:
			var j := _index(i % w + d.x, i / w + d.y, w, h)
			if j >= 0 and reached[j] == 0 and solid[j] == 0:
				reached[j] = 1
				queue.append(j)
	return reached


## Hill pieces (TUNE "Hills: half-step pieces", David, Dec 20): within each level, open land
## whose smooth height is in the level's upper half is raised by a half step (1), the rest
## is not (0). Smoothed like the levels, so raised land comes in readable patches; the
## clearing at the cave door stays flat.
static func _half_steps(def: TerrainDef, heights: PackedFloat32Array, tiers: PackedByteArray, ground: PackedByteArray, w: int, h: int, clearing: Vector2) -> PackedByteArray:
	var n := w * h
	var rise := PackedByteArray()
	rise.resize(n)
	var open := PackedByteArray()
	open.resize(n)
	for i: int in n:
		if _hill_ground(def, ground[i]) and not _near(i, w, clearing, CLEARING + 1):
			open[i] = 1
			rise[i] = 1 if heights[i] - tiers[i] >= 0.5 else 0
	for _p: int in def.smooth_passes + 3:
		var next := rise.duplicate()
		for ty: int in h:
			for tx: int in w:
				var i := ty * w + tx
				if open[i] == 0:
					continue
				var up := 0
				var count := 0
				for d: Vector2i in N8:
					var j := _index(tx + d.x, ty + d.y, w, h)
					if j >= 0 and open[j] == 1 and tiers[j] == tiers[i]:
						count += 1
						up += rise[j]
				if count > 0 and up * 2 > count:
					next[i] = 1
				elif count > 0 and up * 2 < count:
					next[i] = 0
		rise = next
	# Tiny raised specks read as noise: flatten patches smaller than a few cells.
	var seen := PackedByteArray()
	seen.resize(n)
	for i: int in n:
		if rise[i] == 0 or seen[i] == 1:
			continue
		var patch: Array[int] = [i]
		seen[i] = 1
		var k := 0
		while k < patch.size():
			var c := patch[k]
			k += 1
			for d: Vector2i in N4:
				var j := _index(c % w + d.x, c / w + d.y, w, h)
				if j >= 0 and rise[j] == 1 and seen[j] == 0 and tiers[j] == tiers[i]:
					seen[j] = 1
					patch.append(j)
		if patch.size() < MIN_RISE:
			for c: int in patch:
				rise[c] = 0
	return rise


## Banks: unraised open land next to raised land on the same level, where the ground
## slopes up a half step (1 = a bank).
static func _banks(def: TerrainDef, rise: PackedByteArray, tiers: PackedByteArray, ground: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var banks := PackedByteArray()
	banks.resize(w * h)
	for ty: int in h:
		for tx: int in w:
			var i := ty * w + tx
			if rise[i] == 1 or not _hill_ground(def, ground[i]):
				continue
			for d: Vector2i in N8:
				var j := _index(tx + d.x, ty + d.y, w, h)
				if j >= 0 and rise[j] == 1 and tiers[j] == tiers[i]:
					banks[i] = 1
					break
	return banks


## Land that can rise a half step: walkable, not water, stairs or the door.
static func _hill_ground(def: TerrainDef, gi: int) -> bool:
	var g := def.grounds[gi]
	return g.walkable and not g.wade and not g.mire and g.layer >= 0


static func _index(tx: int, ty: int, w: int, h: int) -> int:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return -1
	return ty * w + tx


static func _near(i: int, w: int, center: Vector2, radius: float) -> bool:
	return Vector2(i % w, i / w).distance_to(center) <= radius
