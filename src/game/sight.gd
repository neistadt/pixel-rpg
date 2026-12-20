class_name Sight
extends RefCounted
## What the hero can see: cells in a line of sight within a range, by symmetric
## shadowcasting (walls hide what is behind them; if A sees B, B sees A). Also remembers
## every cell ever seen in the current area, so the view can show it dimmed.
##
## Walls and rock block sight. Outdoors a cliff blocks it only from its own level or below:
## from high ground you look out over the drop. Water and other ground you can shoot over
## never block it.

## 1 per cell in sight now; 1 per cell seen at some point in this area.
var visible: PackedByteArray = PackedByteArray()
var seen: PackedByteArray = PackedByteArray()
## The cell and range the last [method look] used (-1 = not computed yet).
var from: Vector2i = Vector2i(-1, -1)
var radius: int = -1
var _map: DungeonMap = null
var _eye: int = -1


## Looks from [param cell] out to [param range_tiles] cells. Cheap to call every frame: it
## only recomputes when the cell, range or map changes. [param all] = no field of view
## (everything counts as visible). [param eye_tier] is the height level the eye is at
## (-1 = the cell's own; mid-hop down a ledge you still look from the top).
func look(map: DungeonMap, cell: Vector2i, range_tiles: int, all: bool = false, eye_tier: int = -1) -> void:
	var r := -2 if all else range_tiles
	if map == _map and cell == from and r == radius and eye_tier == _eye:
		return
	_eye = eye_tier
	var n := map.width * map.height
	if map != _map:
		seen = PackedByteArray()
		seen.resize(n)
	_map = map
	from = cell
	radius = r
	visible = PackedByteArray()
	visible.resize(n)
	if all:
		visible.fill(1)
		seen.fill(1)
		return
	_mark(cell.x, cell.y)
	var eye := eye_tier if eye_tier >= 0 else _tier(cell.x, cell.y)
	for q: int in 4:
		_scan(q, 1, -1.0, 1.0, eye)


## True if the cell is in sight (off the map = no).
func sees(tx: int, ty: int) -> bool:
	if _map == null or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return false
	return visible[ty * _map.width + tx] == 1


func was_seen(tx: int, ty: int) -> bool:
	if _map == null or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return false
	return seen[ty * _map.width + tx] == 1


## Forgets the area (a new map, or the same one made again).
func reset() -> void:
	_map = null
	from = Vector2i(-1, -1)
	radius = -1
	_eye = -1


## Does [param tx], [param ty] stop the eye of someone standing on tier [param eye]?
static func blocks(map: DungeonMap, tx: int, ty: int, eye: int) -> bool:
	if not map.blocks_flight(tx, ty):
		return false
	if map.tiers.is_empty() or tx < 0 or ty < 0 or tx >= map.width or ty >= map.height:
		return true
	# A cliff cell carries the lower level it stands on; you see over it from above.
	return int(map.tiers[ty * map.width + tx]) >= eye


func _tier(tx: int, ty: int) -> int:
	if _map.tiers.is_empty() or tx < 0 or ty < 0 or tx >= _map.width or ty >= _map.height:
		return 0
	return int(_map.tiers[ty * _map.width + tx])


## One row [param depth] of quadrant [param q] between two slopes (Albert Ford's symmetric
## shadowcasting). Rows deeper than the range are not scanned.
func _scan(q: int, depth: int, start: float, end: float, eye: int) -> void:
	if depth > radius:
		return
	var lo := floori(depth * start + 0.5)
	var hi := ceili(depth * end - 0.5)
	var prev_wall := -1
	for col: int in range(lo, hi + 1):
		var cell := _cell(q, depth, col)
		var wall := blocks(_map, cell.x, cell.y, eye)
		var in_range := col * col + depth * depth <= radius * radius + radius
		var symmetric := float(col) >= depth * start - 0.0001 and float(col) <= depth * end + 0.0001
		if in_range and (wall or symmetric):
			_mark(cell.x, cell.y)
		if prev_wall == 1 and not wall:
			start = (2.0 * col - 1.0) / (2.0 * depth)
		if prev_wall == 0 and wall:
			_scan(q, depth + 1, start, (2.0 * col - 1.0) / (2.0 * depth), eye)
		prev_wall = 1 if wall else 0
	if prev_wall == 0:
		_scan(q, depth + 1, start, end, eye)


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
	var i := ty * _map.width + tx
	visible[i] = 1
	seen[i] = 1
