class_name Overworld
extends RefCounted
## One world map holding every zone, so walking between them needs no loading and no swap
## (David, Dec 20). Today: the outdoors, with the dungeon set into a mountain along its
## north edge. The dungeon's way-out corridor runs straight down into the outdoors' cave
## mouth. Later zones (villages, castles, houses) are stamped in the same way.
##
## A new world starts on [method placeholder] (the dungeon alone, already at its place in
## the world, everything else solid rock) while [method merge] builds the full map in the
## background; the world then switches maps without anything moving.


## How many cells of the way in show through the cave mouth from outside.
const MOUTH := 2


## Where the parts go in the world, in cells (y up).
class Layout:
	extends RefCounted
	var size: Vector2i
	## Cell (0, 0) of the dungeon and of the outdoors in the world.
	var dungeon_at: Vector2i
	var outdoors_at: Vector2i
	## The outdoors' cave mouth row (in world cells): the dungeon's bottom wall (its row 0)
	## sits just past it, opened only where its way-out corridor meets the mouth.
	var door_row: int


## The world layout for a dungeon and outdoors of these sizes. The outdoors' cave mouth is
## at its top middle ([Terrain]); the dungeon's way out at its bottom middle.
static func layout(dungeon_size: Vector2i, outdoor_size: Vector2i) -> Layout:
	var l := Layout.new()
	var door_x := outdoor_size.x / 2
	var door_y := outdoor_size.y - 1 - Terrain.BORDER
	var ox := maxi(0, dungeon_size.x / 2 - door_x)
	l.outdoors_at = Vector2i(ox, 0)
	l.dungeon_at = Vector2i(ox + door_x - dungeon_size.x / 2, door_y + 1)
	l.door_row = door_y
	l.size = Vector2i(maxi(ox + outdoor_size.x, l.dungeon_at.x + dungeon_size.x), door_y + 1 + dungeon_size.y)
	return l


## The world while its outdoors is still being made: the dungeon at its place, the rest
## solid. The way out ends at a wall until [method merge]'s map replaces this one.
static func placeholder(dungeon: DungeonMap, l: Layout) -> DungeonMap:
	var w := l.size.x
	var solid := PackedByteArray()
	solid.resize(w * l.size.y)
	solid.fill(1)
	_stamp(dungeon, l, solid)
	var at := l.dungeon_at
	var map := DungeonMap.new(w, l.size.y, solid, dungeon.start_x + at.x, dungeon.start_y + at.y)
	_carry(dungeon, l, map)
	# The ground level is everything up to the top of the ground floor, as in the whole world.
	map.plan_rows = l.dungeon_at.y + dungeon.ground_rows()
	return map


## The whole world: [param outdoors] (from [Terrain]) with [param dungeon] set into rock
## above its cave mouth.
static func merge(dungeon: DungeonMap, outdoors: DungeonMap, l: Layout) -> DungeonMap:
	var w := l.size.x
	var h := l.size.y
	var n := w * h
	var solid := PackedByteArray()
	solid.resize(n)
	solid.fill(1)
	# Mountain rock wherever neither part reaches: the outdoors' own rim rock.
	var rock := outdoors.ground[0]
	var ground := PackedByteArray()
	ground.resize(n)
	ground.fill(rock)
	var tiers := PackedByteArray()
	tiers.resize(n)
	tiers.fill(Terrain.HIGH)
	var heights := PackedFloat32Array()
	heights.resize(n)
	var rise := PackedByteArray()
	rise.resize(n)
	var banks := PackedByteArray()
	banks.resize(n)
	var zone := PackedByteArray()
	zone.resize(n)
	zone.fill(DungeonMap.ZONE_OUTDOORS)
	# The outdoors up to its cave mouth (its rim rock above the mouth gives way to the
	# mountain the dungeon is in).
	var ow := outdoors.width
	var oa := l.outdoors_at
	for ty: int in range(0, l.door_row + 1):
		for tx: int in ow:
			var j := ty * ow + tx
			var i := (ty + oa.y) * w + tx + oa.x
			solid[i] = outdoors._solid[j]
			ground[i] = outdoors.ground[j]
			tiers[i] = outdoors.tiers[j]
			heights[i] = outdoors.heights[j]
			rise[i] = outdoors.rise[j]
			banks[i] = outdoors.banks[j]
	# The dungeon: its floor is level with the cave mouth, its rock is the mountain's.
	var mouth := l.door_row * ow + ow / 2
	var floor_ground := outdoors.ground[mouth]
	var floor_tier := outdoors.tiers[mouth]
	var floor_height := outdoors.heights[mouth]
	var dw := dungeon.width
	var da := l.dungeon_at
	for ty: int in dungeon.height:
		for tx: int in dw:
			var i := (ty + da.y) * w + tx + da.x
			zone[i] = dungeon.zone_at(tx, ty)
			if dungeon._solid[ty * dw + tx] == 0:
				solid[i] = 0
				ground[i] = floor_ground
				tiers[i] = floor_tier
				heights[i] = floor_height
			else:
				solid[i] = 1
				ground[i] = rock
				tiers[i] = Terrain.HIGH
	# Rock around and between the floors below: inside the mountain, part of no place.
	for ty: int in range(dungeon.ground_rows() + da.y, h):
		var floor_rect := dungeon.floors[dungeon.depth_at(ty - da.y)].rect
		for tx: int in w:
			if not floor_rect.has_point(Vector2i(tx, ty) - da):
				zone[ty * w + tx] = DungeonMap.ZONE_ROCK
	# The way-out corridor runs on through the bottom wall into the cave mouth.
	for x: int in _way_out(dungeon, l):
		var i := da.y * w + x
		solid[i] = 0
		ground[i] = floor_ground
		tiers[i] = floor_tier
		heights[i] = floor_height
	# From outside the mountain covers the dungeon, but for the first few cells of the way
	# in, seen dark through the cave mouth.
	var roof := PackedByteArray()
	roof.resize(n)
	var door_x := oa.x + ow / 2
	for i: int in n:
		if zone[i] == DungeonMap.ZONE_OUTDOORS:
			continue
		var open_mouth := solid[i] == 0 and i / w <= l.door_row + MOUTH and absi(i % w - door_x) <= 2
		roof[i] = 0 if open_mouth else 1
	var map := DungeonMap.new(w, h, solid, dungeon.start_x + da.x, dungeon.start_y + da.y)
	map.roof = roof
	map.outdoor = true
	map.grounds = outdoors.grounds
	map.terrain = outdoors.terrain
	map.ground = ground
	map.tiers = tiers
	map.heights = heights
	map.rise = rise
	map.banks = banks
	map.zone = zone
	map.arrival = outdoors.arrival + Vector2(oa) * GridPhysics.TILE
	_carry(dungeon, l, map)
	map.plan_rows = da.y + dungeon.ground_rows()
	if outdoors.terrain != null:
		_mountain(map, outdoors, l, floor_tier)
	# Enemies spawn on the outdoors' reachable cells and on the dungeon's floor.
	var cells := PackedInt32Array()
	for j: int in outdoors.floor_cells():
		var ty := j / ow
		if ty <= l.door_row:
			cells.append((ty + oa.y) * w + j % ow + oa.x)
	for j: int in dungeon.floor_cells():
		cells.append((j / dw + da.y) * w + j % dw + da.x)
	for x: int in _way_out(dungeon, l):
		cells.append(da.y * w + x)
	map.set_floor_cells(cells)
	return map


## How [param world] looks from above, for drawing its ground: the mountain's ledges and
## rock faces ([member DungeonMap.cover_ground]) over everything north of the cave mouth,
## the dungeon included; with no cover, flat rock over every roofed dungeon cell (see
## [member DungeonMap.roof]), the cave mouth left open. Ground level only: the dungeon's
## lower floors aren't under the sky.
static func surface(world: DungeonMap) -> DungeonMap:
	var rows := world.ground_rows()
	var n := world.width * rows
	var solid := world._solid.slice(0, n)
	var ground := world.ground.slice(0, n)
	var tiers := world.tiers.slice(0, n)
	var rock := world.ground[0]
	var cover := not world.cover_ground.is_empty()
	for i: int in n:
		if cover and world.cover_ground[i] != DungeonMap.NO_COVER:
			solid[i] = 1
			ground[i] = world.cover_ground[i]
			tiers[i] = world.cover_tiers[i]
		elif world.roof[i] == 1:
			solid[i] = 1
			ground[i] = rock
			tiers[i] = Terrain.HIGH
	var m := DungeonMap.new(world.width, rows, solid, world.start_x, world.start_y)
	m.outdoor = true
	m.grounds = world.grounds
	m.ground = ground
	m.tiers = tiers
	m.heights = world.heights.slice(0, n)
	m.rise = world.rise.slice(0, n)
	m.banks = world.banks.slice(0, n)
	m.windowed = world.windowed
	m.origin = world.origin
	m.shore = world.shore
	m.terrain = world.terrain
	m.trees = world.trees
	m.crowns = world.crowns
	return m


## The mountain over the dungeon, as seen from outside ([member DungeonMap.cover_ground]):
## every cell north of the cave mouth's row. A rock face rises over the cave mouth, then
## ledges step up the mountain one level each, with rock faces between them; their edges
## wander a little from column to column, so they read as natural terraces. Shapes come
## from [member TerrainDef.mountain_ledges] and the other mountain settings.
static func _mountain(map: DungeonMap, outdoors: DungeonMap, l: Layout, floor_tier: int) -> void:
	var def := outdoors.terrain
	var w := map.width
	# Up to the top of the ground floor: the floors below it are never seen from outside.
	var h := map.ground_rows()
	var n := w * map.height
	var cover := PackedByteArray()
	cover.resize(n)
	cover.fill(DungeonMap.NO_COVER)
	var levels := PackedByteArray()
	levels.resize(n)
	levels.fill(Terrain.HIGH)
	var bands := def.mountain_ledges.size()
	if bands == 0:
		return
	# Each column's level by row above the mouth (0 = the face over the cave mouth).
	var top := h - 1 - l.door_row
	var step := def.mountain_face_rows + def.mountain_band_rows
	var lv := PackedInt32Array()
	lv.resize(w * (top + 1))
	# One base level for the whole mountain: at least as high as any land at its foot.
	var base := floor_tier
	for x: int in w:
		var below: int = map.tiers[l.door_row * w + x]
		if below != Terrain.HIGH:
			base = maxi(base, below)
	var edges := PackedInt32Array()
	edges.resize(bands)
	for x: int in w:
		# Where each ledge starts; every ledge keeps at least two rows of open top.
		var prev := -step
		for k: int in bands:
			# The face over the cave mouth keeps a level top; ledges above it wander.
			var e := def.mountain_foot_rows + 1 + k * step + (_wobble(x, k, def.mountain_wobble) if k > 0 else 0)
			e = maxi(e, prev + def.mountain_face_rows + 2)
			edges[k] = e
			prev = e
		for r: int in range(1, top + 1):
			var k := 0
			while k < bands and r >= edges[k]:
				k += 1
			lv[x * (top + 1) + r] = base + k
	# Natural rock (craggy, with dirt) everywhere but the fitted stone around the cave mouth.
	var stone := def.role("face")
	var face := def.role("crag")
	var rim := def.role("crag")
	var door_x := l.outdoors_at.x + outdoors.width / 2
	for r: int in range(1, top + 1):
		for x: int in w:
			var t := lv[x * (top + 1) + r]
			var k := t - lv[x * (top + 1) + 1]
			var i := (l.door_row + r) * w + x
			levels[i] = t
			var g := def.mountain_ledges[clampi(k - 1, 0, bands - 1)]
			if r <= def.mountain_foot_rows and k == 0:
				g = stone if x >= door_x - 1 - def.mountain_arch_rock and x <= door_x + def.mountain_arch_rock else face
			else:
				# Some stretches of face stand a row taller.
				var rows := def.mountain_face_rows + (1 if _hash01(x / 3, t + 31) > 0.6 else 0)
				for d: int in range(1, rows + 1):
					if r + d <= top and lv[x * (top + 1) + r + d] > t:
						g = face
				if g != face:
					for dx: int in [-1, 1]:
						for dy: int in [-1, 0, 1]:
							var xx := x + dx
							var rr := r + dy
							if xx >= 0 and xx < w and rr >= 1 and rr <= top and lv[xx * (top + 1) + rr] > t:
								g = rim
			cover[i] = g
	# The outdoors' own rock along the mountain's foot is the same natural rock.
	for x: int in w:
		var i := l.door_row * w + x
		var g: int = map.ground[i]
		if g == stone or g == def.role("top"):
			var near := x >= door_x - 1 - def.mountain_arch_rock and x <= door_x + def.mountain_arch_rock
			cover[i] = stone if near else face
			levels[i] = base
	map.cover_ground = cover
	map.cover_tiers = levels


## How far (rows, about -2..[param amount]) the edge of mountain ledge [param k] wanders
## in column [param x]: smooth value noise, plus now and then a pointed spur of rock jutting
## out over the ledge below (two rows at its tip, tapering off to each side).
static func _wobble(x: int, k: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var jut := 0
	if _hash01(x / 6, k + 50) > 0.6:
		jut = -maxi(0, 2 - absi(posmod(x, 6) - 2))
	var span := 3.0
	var a := floorf(x / span)
	var f := x / span - a
	f = f * f * (3.0 - 2.0 * f)
	var v := lerpf(_hash01(int(a), k), _hash01(int(a) + 1, k), f)
	return clampi(roundi(v * amount), 0, amount) + jut


static func _hash01(a: int, b: int) -> float:
	var hsh := (a * 374761393 + b * 668265263) & 0x7fffffff
	hsh = ((hsh ^ (hsh >> 13)) * 1274126177) & 0x7fffffff
	return float((hsh >> 8) & 1023) / 1023.0


## The world columns where the dungeon's way-out corridor crosses its bottom wall.
static func _way_out(dungeon: DungeonMap, l: Layout) -> PackedInt32Array:
	var cx := l.dungeon_at.x + dungeon.width / 2
	return PackedInt32Array([cx - 1, cx])


## The dungeon's cells into [param solid] (its bottom wall stays closed until [method merge]).
static func _stamp(dungeon: DungeonMap, l: Layout, solid: PackedByteArray) -> void:
	var w := l.size.x
	for ty: int in dungeon.height:
		for tx: int in dungeon.width:
			solid[(ty + l.dungeon_at.y) * w + tx + l.dungeon_at.x] = dungeon._solid[ty * dungeon.width + tx]


## The dungeon's boss room, its door and the way in, moved to the world's cells.
static func _carry(dungeon: DungeonMap, l: Layout, map: DungeonMap) -> void:
	var at := l.dungeon_at
	if dungeon.has_boss_room():
		map.boss_room = Rect2i(dungeon.boss_room.position + at, dungeon.boss_room.size)
	for i: int in dungeon.door_cells:
		map.door_cells.append((i / dungeon.width + at.y) * map.width + i % dungeon.width + at.x)
	map.inside_arrival = dungeon.arrival + Vector2(at) * GridPhysics.TILE
	for f: DungeonMap.Floor in dungeon.floors:
		var moved := DungeonMap.Floor.new()
		moved.depth = f.depth
		moved.rect = Rect2i(f.rect.position + at, f.rect.size)
		moved.over = f.over + at
		moved.enemies = f.enemies
		moved.tough = f.tough
		map.floors.append(moved)
	for s: Stairwell in dungeon.stairs:
		map.stairs.append(s.moved(at))
