class_name Sight
extends RefCounted
## What the hero can see: cells in a line of sight within a range (symmetric shadowcasting,
## then a straight-line check that matches the view's per-pixel shadows). Also remembers
## every cell ever seen in the current area, so the view can show it dimmed.
##
## Walls and rock block sight. Outdoors only a tall cliff blocks it: one whose top is at
## least [member cliff_levels] levels above your eye (normal hills never hide anything; you
## always see down). Water and other ground you can shoot over never block it.

## Points of a cell (tile units from its corner) a line of sight may reach to see it.
const SPOTS: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1),
	Vector2(0.1, 0.9), Vector2(0.9, 0.9)]

## Farther than this many cells from the last look (a teleport) the hero isn't walking: look
## right away.
const CATCH_UP := 6

## 1 per cell in sight now; 1 per cell seen at some point in this area.
var visible: PackedByteArray = PackedByteArray()
var seen: PackedByteArray = PackedByteArray()
## The cell and range the last [method look] used (-1 = not computed yet).
var from: Vector2i = Vector2i(-1, -1)
var radius: int = -1
## Outdoors: how many levels a cliff must rise above the eye to hide what's behind it.
var cliff_levels: int = 3
## The height level the last [method look] saw from.
var eye: int = 0
var _map: DungeonMap = null
var _eye: int = -1
var _levels: int = -1
## The eye is outdoors on a one-world map: the mountain covers the dungeon, so its walls
## inside don't cast shadows over the mountain (see [member DungeonMap.roof]).
var _outside: bool = false
var _candidates: PackedInt32Array = PackedInt32Array()
var _saw_wall: bool = false
## True when nothing within range blocks sight (open country): everything in range is seen.
var open: bool = true
## Counts how often [method look] recomputed, so others can tell when something changed.
var looks: int = 0
## Per cell of the current map: 1 if it stops arrows (a wall or rock), and the highest
## level around it (outdoors), so [method blocks_at] is quick on big maps.
var _flight: PackedByteArray = PackedByteArray()
## Work out the next step's view on another thread: it shows up a frame or two later, and
## stepping into another cell costs the frame next to nothing. Off in tests.
var background: bool = false
## The cells seen for the first time since [method take_fresh]: one [method look] can bring
## in what the scout saw and look again itself, and none of it may get lost.
var fresh: PackedInt32Array = PackedInt32Array()
## Everything was marked seen because there was no field of view: [member fresh] says nothing.
var all_seen: bool = false
var _task: int = -1
## Looks in the background; its results are taken over in [method _collect].
var _scout: Sight = null
var _top: PackedByteArray = PackedByteArray()


## Looks from [param cell] out to [param range_tiles] cells. Cheap to call every frame: it
## only recomputes when the cell, range or map changes. [param all] = no field of view
## (everything counts as visible). [param eye_tier] is the height level the eye is at
## (-1 = the cell's own; mid-hop down a ledge you still look from the top).
func look(map: DungeonMap, cell: Vector2i, range_tiles: int, all: bool = false, eye_tier: int = -1) -> void:
	var r := -2 if all else range_tiles
	_collect(map)
	if map == _map and cell == from and r == radius and eye_tier == _eye and cliff_levels == _levels:
		return
	if background and map == _map and not all and radius >= 0 and maxi(absi(cell.x - from.x), absi(cell.y - from.y)) <= CATCH_UP:
		if _task < 0:
			_send_scout(cell, r, eye_tier)
		return
	_drop_scout()
	looks += 1
	_eye = eye_tier
	_levels = cliff_levels
	_outside = map.has_zones() and map.zone_at(cell.x, cell.y) == DungeonMap.ZONE_OUTDOORS
	var n := map.width * map.height
	if map != _map:
		seen = PackedByteArray()
		seen.resize(n)
		fresh = PackedInt32Array()
		_prepare(map)
	_map = map
	from = cell
	radius = r
	visible = PackedByteArray()
	visible.resize(n)
	if all:
		visible.fill(1)
		seen.fill(1)
		all_seen = true
		open = true
		return
	eye = eye_tier if eye_tier >= 0 else _tier(cell.x, cell.y)
	_candidates.clear()
	_mark(cell.x, cell.y)
	_saw_wall = false
	for q: int in 4:
		_scan(q, 1, -1.0, 1.0, eye)
	open = not _saw_wall
	if open:
		# Nothing in range blocks sight (open country): every candidate is in sight.
		for i: int in _candidates:
			_see(i)
		return
	# Keep only cells a straight line from the eye reaches (their center or a point just
	# inside a corner), the same test the view's per-pixel shadows use, so remembered cells
	# don't poke out of the shadows.
	var e := Vector2(cell) + Vector2(0.5, 0.5)
	for i: int in _candidates:
		var c := Vector2(i % map.width, i / map.width)
		for p: Vector2 in SPOTS:
			if _clear(e, c + p):
				_see(i)
				break


## Hands over [member fresh].
func take_fresh() -> PackedInt32Array:
	var cells := fresh
	fresh = PackedInt32Array()
	return cells


func _send_scout(cell: Vector2i, range_tiles: int, eye_tier: int) -> void:
	var s := Sight.new()
	s._map = _map
	s._flight = _flight
	s._top = _top
	# Its own copy (arrays are shared when assigned): if the scout is called back, what it
	# saw must not count as seen already, or it would never get on the map.
	s.seen = seen.duplicate()
	s.cliff_levels = cliff_levels
	_scout = s
	var map := _map
	_task = WorkerThreadPool.add_task(func() -> void: s.look(map, cell, range_tiles, false, eye_tier), true, "look around")


## Takes over what the scout saw, if it is back and still about [param map].
func _collect(map: DungeonMap) -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	var s := _scout
	_drop_scout()
	if s._map != map or map != _map:
		return
	looks += 1
	visible = s.visible
	seen = s.seen
	fresh.append_array(s.fresh)
	from = s.from
	radius = s.radius
	eye = s.eye
	open = s.open
	_eye = s._eye
	_levels = s._levels
	_outside = s._outside


## Waits for the scout, and forgets what it saw.
func _drop_scout() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_scout = null


## Does the cell block the eye of the last [method look] (same rule as [method blocks])?
## [param outside]: seen from outdoors, where a mountain covers the dungeon in it.
func blocks_at(tx: int, ty: int, outside: bool = _outside) -> bool:
	if tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return true
	var i := ty * _map.width + tx
	if _flight[i] == 0:
		return _map.door_locked and _map.door_cells.has(i)
	if _top.is_empty():
		return true
	# Inside the mountain only the dungeon's walls block; the rock behind them is mountain.
	if _map.has_zones() and _map.zone[i] != DungeonMap.ZONE_OUTDOORS:
		return _top[i] == 254 and not (outside and _map.roof[i] == 1)
	# The rock rim around the outdoors is the edge of the world: nothing to hide behind it.
	if int(_map.tiers[i]) == Terrain.HIGH:
		return false
	return int(_top[i]) - eye >= cliff_levels


func _prepare(map: DungeonMap) -> void:
	# Maps made in the background come prepared.
	if map.sight_flight.is_empty():
		prepare(map)
	_flight = map.sight_flight
	_top = map.sight_top


## Works out which cells of [param map] can block sight ([member DungeonMap.sight_flight] and
## [member DungeonMap.sight_top]). Takes a moment on a big map, so do it in the background if
## you can.
static func prepare(map: DungeonMap) -> void:
	var w := map.width
	var h := map.height
	var flight := PackedByteArray()
	flight.resize(w * h)
	var top_of := PackedByteArray()
	var rocks := PackedInt32Array()
	var outdoor := not map.tiers.is_empty()
	if outdoor:
		top_of.resize(w * h)
	var zoned := outdoor and map.has_zones()
	var forts := not map.forts.is_empty()
	for ty: int in h:
		for tx: int in w:
			var i := ty * w + tx
			if zoned:
				if map.zone[i] != DungeonMap.ZONE_OUTDOORS:
					# The dungeon: all rock blocks; the floor marks the walls around it.
					if map._solid[i] == 1 and map.blocks_flight(tx, ty) and not (forts and _is_face(map, tx, ty)) and not is_narrow(map, tx, ty):
						flight[i] = 1
					else:
						_mark_walls(map, tx, ty, top_of)
					continue
				if map._solid[i] == 0 and (
						(i + w < map.zone.size() and map.zone[i + w] != DungeonMap.ZONE_OUTDOORS)
						or (tx > 0 and map.zone[i - 1] != DungeonMap.ZONE_OUTDOORS)
						or (tx < w - 1 and map.zone[i + 1] != DungeonMap.ZONE_OUTDOORS)):
					# In a doorway.
					_mark_walls(map, tx, ty, top_of)
			# Without the boss door: blocks_at checks it, since it opens and closes.
			var g := map.ground_at(tx, ty)
			flight[i] = 1 if map._solid[i] == 1 and (g == null or g.blocks_shots) else 0
			if outdoor and flight[i] == 1:
				var top := int(map.tiers[i])
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var x := tx + dx
						var y := ty + dy
						if x >= 0 and y >= 0 and x < w and y < h:
							var t := int(map.tiers[y * w + x])
							if t != Terrain.HIGH:
								top = maxi(top, t)
				top_of[i] = mini(top, 254)
				if int(map.tiers[i]) != Terrain.HIGH:
					rocks.append(i)
	if outdoor and (not zoned or map.windowed):
		# What blocks, as the view's shadows take it (rows from the top), for every height.
		var blocks: Array[PackedByteArray] = []
		for i: int in rocks:
			while blocks.size() <= top_of[i] and blocks.size() < 32:
				var none := PackedByteArray()
				none.resize(w * h)
				blocks.append(none)
		for least: int in blocks.size():
			var bytes := blocks[least]
			blocks[least] = PackedByteArray()
			for i: int in rocks:
				if top_of[i] >= least:
					bytes[(h - 1 - i / w) * w + i % w] = 240
			blocks[least] = bytes
		map.sight_blocks = blocks
	map.sight_flight = flight
	map.sight_top = top_of
	map.sight_rocks = rocks


## The same for [param map], a storey over [param land] that differs from it only in [param area]:
## up there nothing outside stands in the way but what is taller still.
static func prepare_storey(map: DungeonMap, land: DungeonMap, area: Rect2i) -> void:
	var flight := land.sight_flight.duplicate()
	var top_of := land.sight_top.duplicate()
	var w := map.width
	for ty: int in range(area.position.y, area.end.y):
		for tx: int in range(area.position.x, area.end.x):
			var i := ty * w + tx
			top_of[i] = 0
			flight[i] = 1 if map.zone[i] != DungeonMap.ZONE_OUTDOORS and map.blocks_flight(tx, ty) and not _is_face(map, tx, ty) and not is_narrow(map, tx, ty) else 0
	for ty: int in range(area.position.y, area.end.y):
		for tx: int in range(area.position.x, area.end.x):
			if flight[ty * w + tx] == 0:
				_mark_walls(map, tx, ty, top_of)
	map.sight_flight = flight
	map.sight_top = top_of
	map.sight_blocks = land.sight_blocks
	map.sight_rocks = land.sight_rocks


## A pillar or a lone rock, one or two cells big: you look around it (David, Dec 23).
static func is_narrow(map: DungeonMap, tx: int, ty: int) -> bool:
	var at := Vector2i(tx, ty)
	var next := _blocking_beside(map, at)
	return next.is_empty() or (next.size() == 1 and _blocking_beside(map, next[0]).size() == 1)


static func _blocking_beside(map: DungeonMap, at: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if map.blocks_flight(at.x + d.x, at.y + d.y):
			out.append(at + d)
	return out


## A fort's north walls are two cells thick, and you see both rows of their face: the lower one
## doesn't block, where nothing but wall lies behind it.
static func _is_face(map: DungeonMap, tx: int, ty: int) -> bool:
	if map.blocks_flight(tx, ty - 1) or not map.blocks_flight(tx, ty + 1) or map.zone_at(tx, ty + 1) == DungeonMap.ZONE_OUTDOORS:
		return false
	for side: int in [-1, 1]:
		if not map.blocks_flight(tx + side, ty + 1) and map.blocks_flight(tx + side, ty):
			return false
	return map.halls.any(func(hall: Rect2i) -> bool: return hall.has_point(Vector2i(tx, ty))) and (map.fort != null or map.forts.any(func(f: FortSite) -> bool: return f.holds(Vector2i(tx, ty) + map.origin)))


## The dungeon's walls: rock with floor next to it (the rock deeper in is just mountain).
static func _mark_walls(map: DungeonMap, tx: int, ty: int, top_of: PackedByteArray) -> void:
	# A fort's windows and furniture can be looked past.
	var see_through := map.fort != null or not map.forts.is_empty()
	for y: int in range(maxi(0, ty - 1), mini(map.height, ty + 2)):
		for x: int in range(maxi(0, tx - 1), mini(map.width, tx + 2)):
			var n := y * map.width + x
			if map._solid[n] == 1 and map.zone[n] != DungeonMap.ZONE_OUTDOORS and (not see_through or (map.blocks_flight(x, y) and not _is_face(map, x, y))) and not is_narrow(map, x, y):
				top_of[n] = 254


## Moves to [param map], a bigger version of the current one (the outdoors joined in, see
## [method GameWorld.join]) with the same cells where they overlap: what was seen stays seen.
func switch_map(map: DungeonMap) -> void:
	if _map == null or map.width != _map.width or map.height != _map.height:
		reset()
		return
	_drop_scout()
	_map = map
	_prepare(map)
	from = Vector2i(-1, -1)


## Moves to [param map], of which the hero had seen [member DungeonMap.seen] before.
func recall(map: DungeonMap) -> void:
	reset()
	_map = map
	seen = map.seen.duplicate()
	_prepare(map)


## Moves to [param map], a window on the same land [param by] cells further on (see
## [LandWindow]).
func move_window(map: DungeonMap, by: Vector2i) -> void:
	_drop_scout()
	var along := _map != null and seen.size() == map.seen.size() and visible.size() == seen.size()
	seen = LandWindow.moved(seen, map.seen, by) if along else map.seen.duplicate()
	all_seen = all_seen and along
	_map = map
	_prepare(map)
	if along and from.x >= 0 and maxi(absi(by.x), absi(by.y)) < LandWindow.CELLS:
		# The same land in sight, at its new place.
		var none := PackedByteArray()
		none.resize(visible.size())
		visible = LandWindow.moved(visible, none, by)
		from -= by
		fresh = PackedInt32Array()
		looks += 1
	else:
		from = Vector2i(-1, -1)


func _see(i: int) -> void:
	visible[i] = 1
	if seen[i] == 0:
		seen[i] = 1
		fresh.append(i)


## True if the cell is in sight (off the map = no).
func sees(tx: int, ty: int) -> bool:
	if _map == null or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return false
	return visible[ty * _map.width + tx] == 1


func was_seen(tx: int, ty: int) -> bool:
	if _map == null or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return false
	return seen[ty * _map.width + tx] != 0


## Forgets the area (a new map, or the same one made again).
func reset() -> void:
	fresh = PackedInt32Array()
	all_seen = false
	_drop_scout()
	_map = null
	from = Vector2i(-1, -1)
	radius = -1
	_eye = -1
	_levels = -1


## Does [param tx], [param ty] stop the eye of someone standing on tier [param eye_at]?
## Outdoors a cliff cell carries the lower level at its foot; its top is the highest
## neighbor. It blocks only when that top is [param levels] or more above the eye.
static func blocks(map: DungeonMap, tx: int, ty: int, eye_at: int, levels: int = 1) -> bool:
	if not map.blocks_flight(tx, ty):
		return false
	if map.tiers.is_empty() or tx < 0 or ty < 0 or tx >= map.width or ty >= map.height:
		return true
	if map.zone_at(tx, ty) != DungeonMap.ZONE_OUTDOORS:
		return map.touches_floor(tx, ty) and not is_narrow(map, tx, ty)
	var own := int(map.tiers[ty * map.width + tx])
	if own == Terrain.HIGH:
		return false
	var top := own
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var x := tx + dx
			var y := ty + dy
			if x >= 0 and y >= 0 and x < map.width and y < map.height:
				var t := int(map.tiers[y * map.width + x])
				if t != Terrain.HIGH:
					top = maxi(top, t)
	return top - eye_at >= levels


func _tier(tx: int, ty: int) -> int:
	if _map.tiers.is_empty() or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return 0
	return int(_map.tiers[ty * _map.width + tx])


## One row [param depth] of quadrant [param q] between two slopes (Albert Ford's symmetric
## shadowcasting). Rows deeper than the range are not scanned.
func _scan(q: int, depth: int, start: float, end: float, eye_at: int) -> void:
	if depth > radius:
		return
	var lo := floori(depth * start + 0.5)
	var hi := ceili(depth * end - 0.5)
	var prev_wall := -1
	for col: int in range(lo, hi + 1):
		var cell := _cell(q, depth, col)
		var wall := blocks_at(cell.x, cell.y)
		if wall and in_range_box(cell):
			_saw_wall = true
		var in_range := col * col + depth * depth <= radius * radius + radius
		var symmetric := float(col) >= depth * start - 0.0001 and float(col) <= depth * end + 0.0001
		if in_range and (wall or symmetric):
			_mark(cell.x, cell.y)
		if prev_wall == 1 and not wall:
			start = (2.0 * col - 1.0) / (2.0 * depth)
		if prev_wall == 0 and wall:
			_scan(q, depth + 1, start, (2.0 * col - 1.0) / (2.0 * depth), eye_at)
		prev_wall = 1 if wall else 0
	if prev_wall == 0:
		_scan(q, depth + 1, start, end, eye_at)


## Off-map cells block too, but only walls inside the map make the line check worth it.
func in_range_box(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _map.width and cell.y < _map.height


## Quadrants 0..3: up, down, right, left (y grows up the map; the direction doesn't matter).
func _cell(q: int, depth: int, col: int) -> Vector2i:
	match q:
		0:
			return Vector2i(from.x + col, from.y + depth)
		1:
			return Vector2i(from.x + col, from.y - depth)
		2:
			return Vector2i(from.x + depth, from.y + col)
		_:
			return Vector2i(from.x - depth, from.y + col)


func _mark(tx: int, ty: int) -> void:
	if tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return
	_candidates.append(ty * _map.width + tx)


## True if nothing blocks a straight line from [param a] to [param b] (tile units); the
## cells it starts and ends in don't count.
func _clear(a: Vector2, b: Vector2) -> bool:
	var c := Vector2i(floori(a.x), floori(a.y))
	var end := Vector2i(floori(b.x), floori(b.y))
	var d := b - a
	var dir := Vector2i(1 if d.x > 0.0 else -1, 1 if d.y > 0.0 else -1)
	var inv := Vector2(1.0 / absf(d.x) if absf(d.x) > 1e-5 else 1e9, 1.0 / absf(d.y) if absf(d.y) > 1e-5 else 1e9)
	var next := Vector2(
		((c.x + 1.0 - a.x) if d.x > 0.0 else (a.x - c.x)) * inv.x,
		((c.y + 1.0 - a.y) if d.y > 0.0 else (a.y - c.y)) * inv.y)
	while c != end:
		if absf(next.x - next.y) < 1e-6:
			# Exactly through a corner: squeezes past unless both side cells block (the same
			# either way round, so sight stays symmetric).
			var sx := Vector2i(c.x + dir.x, c.y)
			var sy := Vector2i(c.x, c.y + dir.y)
			if sx != end and sy != end and blocks_at(sx.x, sx.y) and blocks_at(sy.x, sy.y):
				return false
			c += dir
			next += inv
		elif next.x < next.y:
			c.x += dir.x
			next.x += inv.x
		else:
			c.y += dir.y
			next.y += inv.y
		if c == end:
			return true
		if blocks_at(c.x, c.y):
			return false
	return true
