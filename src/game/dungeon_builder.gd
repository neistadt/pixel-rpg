class_name DungeonBuilder
extends RefCounted
## Builds a dungeon with several floors as one map: the ground floor at the bottom of the
## grid, with the way out, and each floor below it as its own block of rows farther up
## ([member DungeonMap.floors]), so all floors exist at once and changing floors loads
## nothing. [Stairwell]s join each floor to the next; the boss waits on the deepest one.

## Rows of rock between two floors: more than any blast or shove reaches.
const GAP := 14
## The smallest basement that holds the boss arena, a cave and stairs.
const MIN_BASEMENT := 56
## Stairs keep this far from the middle columns (start, way out, boss corridor)...
const MIDDLE := 4
## ...and at least this far from each other.
const APART := 3
const TRIES := 60
## Under a larger world: how wide a floor with the full number of enemies would be.
const FULL_SIZE := 96


## A dungeon [param size] cells wide with [param floors] floors, made from
## [param seed_value]. [param most_stairs] caps the stairs down per floor.
static func build(def: DungeonDef, size: int, floors: int, most_stairs: int, seed_value: int) -> DungeonMap:
	if floors <= 1:
		return DungeonMap.generate(size, size, seed_value, 0.35, true, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 31337
	var sizes: Array[int] = [size]
	for _k: int in range(1, floors):
		sizes.append(mini(size, def.basement_size))
	return _stack(def, sizes, _place_stairs(sizes, def.stairs, most_stairs, rng), seed_value, true, size)


## The [param floors] floors under a dungeon's entrance in a larger world (see
## [DungeonSite]). The entrance is in the land, so the ground floor is left solid; the first
## stairs come down from it.
static func build_below(def: DungeonDef, floors: int, most_stairs: int, seed_value: int) -> DungeonMap:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 31337
	var sizes: Array[int] = []
	for _k: int in floors + 1:
		sizes.append(def.basement_size)
	return _stack(def, sizes, _place_stairs(sizes, def.stairs, most_stairs, rng, true), seed_value, false, FULL_SIZE)


## All floors, [param sizes] cells wide, joined by the stairs in [param plan], as one map. A floor
## [param full_size] cells wide holds the full number of enemies.
static func _stack(def: DungeonDef, sizes: Array[int], plan: Array[Stairwell], seed_value: int, ground_floor: bool, full_size: int) -> DungeonMap:
	var size := sizes[0]
	var floors := sizes.size()
	var height := size
	for k: int in range(1, floors):
		height += GAP + sizes[k]
	var solid := PackedByteArray()
	solid.resize(size * height)
	solid.fill(1)
	var out := DungeonMap.new(size, height, solid, size / 2, size / 2)
	var y := 0
	for k: int in floors:
		var n := sizes[k]
		var over := _over(size, n)
		if k == 0 and not ground_floor:
			var none := DungeonMap.Floor.new()
			none.rect = Rect2i(0, 0, n, n)
			none.enemies = 0.0
			out.floors.append(none)
			y += n + GAP
			continue
		# This floor's stairs, on its own grid.
		var taken: Array[Rect2i] = []
		for s: Stairwell in plan:
			if s.depth == k or s.depth == k - 1:
				taken.append(Rect2i(s.upper - over, Stairwell.SIZE))
		var part := DungeonMap.generate(n, n, seed_value + k * 104729, 0.35, k == floors - 1, k == 0, taken)
		for s: Stairwell in plan:
			if s.depth == k or s.depth == k - 1:
				_add_stairs(part, s.moved(-over), s.depth == k - 1, taken)
		var f := DungeonMap.Floor.new()
		f.depth = k
		f.rect = Rect2i(over.x, y, n, n)
		f.over = over
		f.enemies = float(n * n) / (full_size * full_size) * (1.0 + def.enemies_per_floor * k)
		f.tough = def.tough_per_floor * k
		out.floors.append(f)
		_stamp(part, f.rect.position, out)
		y += n + GAP
	out.plan_rows = size
	# Until now both copies sat at their place on the ground floor's plan.
	for s: Stairwell in plan:
		s.upper += out.floors[s.depth].rect.position - out.floors[s.depth].over
		s.lower += out.floors[s.depth + 1].rect.position - out.floors[s.depth + 1].over
		out.stairs.append(s)
	return out


## Where a floor of [param n] cells sits over (under) the ground floor's plan: in its middle.
static func _over(size: int, n: int) -> Vector2i:
	return Vector2i((size - n) / 2, (size - n) / 2)


## Picks where the stairs between each pair of floors go, in cells of the ground floor's plan:
## inside both floors, clear of the middle and the boss room, far from the other stairs of
## those floors so there is something to explore between them.
## [param one_in]: only one way down from the ground level.
static func _place_stairs(sizes: Array[int], count: Vector2i, most: int, rng: RandomNumberGenerator, one_in: bool = false) -> Array[Stairwell]:
	var placed: Array[Stairwell] = []
	var middle := sizes[0] / 2
	for k: int in sizes.size() - 1:
		# The lower floor is never the bigger one, so fitting it fits both. Three cells of room at
		# each end for the way to the openings.
		var n := sizes[k + 1]
		var area := Rect2i(_over(sizes[0], n), Vector2i(n, n)).grow(-4)
		if k + 1 == sizes.size() - 1:
			area.size.y -= DungeonMap.BOSS_BAND
		var want := 1 if one_in and k == 0 else rng.randi_range(mini(count.x, most), mini(count.y, most))
		for number: int in maxi(1, want):
			var best: Stairwell = null
			var best_room := -1.0
			for _try: int in TRIES:
				var s := Stairwell.new()
				s.depth = k
				s.flip = rng.randf() < 0.5
				s.upper = area.position + Vector2i(rng.randi_range(0, area.size.x - Stairwell.SIZE.x), rng.randi_range(0, area.size.y - Stairwell.SIZE.y))
				s.lower = s.upper
				if s.upper.x < middle + MIDDLE and s.upper.x + Stairwell.SIZE.x > middle - MIDDLE:
					continue
				var room := 1000.0
				for other: Stairwell in placed:
					if other.depth < k - 1:
						continue
					if Rect2i(other.upper, Stairwell.SIZE).grow(APART).intersects(Rect2i(s.upper, Stairwell.SIZE)):
						room = -1.0
						break
					room = minf(room, Vector2(other.upper - s.upper).length())
				if room > best_room:
					best_room = room
					best = s
			if best != null:
				placed.append(best)
	return placed


## Builds one copy of a stairwell into its floor's own map and digs a way from its opening
## to the nearest open floor.
static func _add_stairs(part: DungeonMap, s: Stairwell, on_lower: bool, taken: Array[Rect2i]) -> void:
	var corner := s.rect(on_lower).position
	for at: Vector2i in Stairwell.steps(s.flip):
		part.dig(corner.x + at.x, corner.y + at.y)
	var door := s.opening(on_lower)
	dig_way(part, door[0] + (Vector2i(0, -2) if on_lower else Vector2i(0, 1)), taken)
	for cell: Vector2i in door:
		part.dig(cell.x, cell.y)


## Digs from [param start] to the nearest open floor of [param part], through nothing that is
## [param taken]. Diggers are two cells wide and tall, named by their lower left cell.
static func dig_way(part: DungeonMap, start: Vector2i, taken: Array[Rect2i]) -> void:
	var w := part.width
	var came: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	var end := start
	while head < queue.size():
		var c := queue[head]
		head += 1
		if _digger(c, func(cell: Vector2i) -> bool: return not part.is_solid(cell.x, cell.y)):
			end = c
			break
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := c + d
			if came.has(next) or next.x < 1 or next.y < 1 or next.x + 2 >= w or next.y + 2 >= part.height:
				continue
			if _digger(next, func(cell: Vector2i) -> bool: return _reserved(part, taken, cell)):
				continue
			came[next] = c
			queue.append(next)
	while true:
		for dy: int in 2:
			for dx: int in 2:
				part.dig(end.x + dx, end.y + dy)
		if end == start:
			break
		end = came[end]


## True if [param test] holds for any of the digger's four cells.
static func _digger(at: Vector2i, test: Callable) -> bool:
	for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		if test.call(at + d):
			return true
	return false


## Stairwells and the boss room (with its walls) can't be dug through.
static func _reserved(part: DungeonMap, taken: Array[Rect2i], cell: Vector2i) -> bool:
	for r: Rect2i in taken:
		if r.has_point(cell):
			return true
	return part.has_boss_room() and part.boss_room.grow(1).has_point(cell)


## Copies a floor made on its own grid to [param at] on the whole dungeon's map.
static func _stamp(part: DungeonMap, at: Vector2i, out: DungeonMap) -> void:
	for ty: int in part.height:
		for tx: int in part.width:
			out._solid[(ty + at.y) * out.width + tx + at.x] = part._solid[ty * part.width + tx]
	if part.has_boss_room():
		out.boss_room = Rect2i(part.boss_room.position + at, part.boss_room.size)
	for i: int in part.door_cells:
		out.door_cells.append((i / part.width + at.y) * out.width + i % part.width + at.x)
	for i: int in part.exit_cells:
		out.exit_cells.append((i / part.width + at.y) * out.width + i % part.width + at.x)
	if part.arrival != Vector2.ZERO:
		out.arrival = part.arrival + Vector2(at) * GridPhysics.TILE
