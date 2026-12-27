class_name WorldChart
extends RefCounted
## What the hero has discovered of the current world, for the minimap and the world map:
## cells seen, zones entered and bosses met. Fed from [Sight] as the hero moves
## ([method GameWorld.update_sight]); drawing is the view's job ([MapView]).
##
## The mountain hides the dungeon from outside, and it stays off the map (David, Dec 22:
## it read as rooms seen through the wall): from outdoors, the mountain and the dungeon
## under it add nothing; the dungeon shows once seen from inside.

const UNKNOWN := 0
const SEEN := 2


## A boss the hero has come across.
class BossMark:
	extends RefCounted
	var uid: int = 0
	## Where it was last seen (world cells).
	var cell: Vector2i = Vector2i.ZERO
	var beaten: bool = false


## [constant UNKNOWN] or [constant SEEN] per cell.
var state: PackedByteArray = PackedByteArray()
## Every cell discovered, in order, so the view only paints what is new.
var found: PackedInt32Array = PackedInt32Array()
## How far down [member found] the map view has painted, and the larger world's atlas noted.
var painted: int = 0
var noted: int = 0
## Counts resets, so the view knows to start over.
var resets: int = 0
## Counts moves to another part of a larger world ([method move_window]) and how far the last
## one went, so the view can move its picture along.
var moves: int = 0
var moved_by: Vector2i = Vector2i.ZERO
var bosses: Array[BossMark] = []
## Zones entered, and the box around what has been seen of each zone (zone -> Rect2i).
var entered: Dictionary = {}
var areas: Dictionary = {}
var _size: Vector2i = Vector2i.ZERO
var _looks: int = -1


## Forgets everything (a new world).
func reset() -> void:
	state = PackedByteArray()
	found = PackedInt32Array()
	painted = 0
	noted = 0
	resets += 1
	bosses.clear()
	entered.clear()
	areas.clear()
	_size = Vector2i.ZERO
	_looks = -1


## The map is [param map], of which the hero had seen [member DungeonMap.seen] before.
func recall(map: DungeonMap) -> void:
	reset()
	_size = Vector2i(map.width, map.height)
	state = map.seen.duplicate()
	for i: int in state.size():
		if state[i] != SEEN:
			continue
		found.append(i)
		var z := map.zone_at(i % map.width, i / map.width)
		var cell := Rect2i(i % map.width, i / map.width, 1, 1)
		areas[z] = (areas[z] as Rect2i).merge(cell) if areas.has(z) else cell
		entered[z] = true


## The map is now [param map], a window on the same land [param by] cells further on (see
## [LandWindow]). Known land stays known, and land seen on an earlier visit comes back.
func move_window(map: DungeonMap, by: Vector2i) -> void:
	var full := LandWindow.CELLS * LandWindow.CELLS
	if state.size() != full:
		reset()
		state.resize(full)
	_size = Vector2i(map.width, map.height)
	var known := map.seen.duplicate()
	var shared := LandWindow.shared(by)
	# What was found but not taken yet comes along, or it would be missing from the map.
	var waiting := found.slice(mini(painted, noted))
	found = PackedInt32Array()
	painted = 0
	noted = 0
	for i: int in waiting:
		var at := Vector2i(i % LandWindow.CELLS, i / LandWindow.CELLS) - by
		if shared.has_point(at):
			found.append(at.y * LandWindow.CELLS + at.x)
	for y: int in LandWindow.CELLS:
		var row := y * LandWindow.CELLS
		var inside := y >= shared.position.y and y < shared.end.y
		var x := 0
		while x < LandWindow.CELLS:
			if inside and x == shared.position.x:
				x = shared.end.x
				continue
			if known[row + x] != 0:
				known[row + x] = SEEN
				found.append(row + x)
			x += 1
	state = LandWindow.moved(state, known, by)
	for z: int in areas:
		var area: Rect2i = areas[z]
		area.position -= by
		areas[z] = area
	for m: BossMark in bosses:
		m.cell -= by
	moves += 1
	moved_by = by
	_looks = -1


## Adds what [param sight] shows now. [param range_tiles] limits it when field of view is
## off (everything counts as in sight then, which must not reveal the whole map).
func update(map: DungeonMap, sight: Sight, range_tiles: int, enemies: Array[Actors.Enemy]) -> void:
	if Vector2i(map.width, map.height) != _size:
		reset()
		_size = Vector2i(map.width, map.height)
		state.resize(map.width * map.height)
	var from := sight.from
	entered[map.zone_at(from.x, from.y)] = true
	if sight.looks != _looks:
		_looks = sight.looks
		_discover(map, sight, range_tiles)
	for e: Actors.Enemy in enemies:
		if e.def.boss and e.hp > 0:
			var cell := _cell_of(e)
			if _in_view(map, sight, range_tiles, cell):
				_mark(e).cell = cell


## A boss fell: its mark changes (and appears, if it was somehow never seen).
func boss_beaten(e: Actors.Enemy) -> void:
	var m := _mark(e)
	m.cell = _cell_of(e)
	m.beaten = true


## [param fresh] took the place of [param old]: the mark, if it was met, is now that one's, back at its spot.
func boss_starts_over(old: Actors.Enemy, fresh: Actors.Enemy) -> void:
	for m: BossMark in bosses:
		if m.uid == old.uid:
			m.uid = fresh.uid
			m.cell = _cell_of(fresh)


## A boss beaten before the game was closed fell at [param cell].
func recall_beaten(cell: Vector2i) -> void:
	var m := BossMark.new()
	m.uid = -1
	m.cell = cell
	m.beaten = true
	bosses.append(m)


## Drops the marks of living bosses (the dev "Clear enemies" removed them).
func forget_living_bosses() -> void:
	bosses.assign(bosses.filter(func(m: BossMark) -> bool: return m.beaten))


func state_at(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= _size.x or ty >= _size.y:
		return UNKNOWN
	return state[ty * _size.x + tx]


## Where a zone's name goes (cells, y up): [param gap] cells above what has been seen of
## it, or below when that is another zone or off the map, or else in the middle.
func label_spot(map: DungeonMap, zone: int, gap: float) -> Vector2:
	var area: Rect2i = areas.get(zone, Rect2i())
	var middle := Vector2(area.position) + Vector2(area.size) / 2.0
	for y: float in [area.end.y + gap, area.position.y - gap]:
		if y >= 0.0 and y < map.height and map.zone_at(floori(middle.x), floori(y)) == zone:
			return Vector2(middle.x, y)
	return middle


func _discover(map: DungeonMap, sight: Sight, range_tiles: int) -> void:
	var w := map.width
	var from := sight.from
	var visible := sight.visible
	var zones := map.has_zones()
	var outside := zones and map.zone_at(from.x, from.y) == DungeonMap.ZONE_OUTDOORS
	var reach := range_tiles * range_tiles + range_tiles
	var fresh := sight.take_fresh()
	if map.windowed and sight.radius >= 0 and not sight.all_seen:
		# Open land: exactly what was seen for the first time.
		var area: Rect2i = areas.get(DungeonMap.ZONE_OUTDOORS, Rect2i(from, Vector2i.ONE))
		for i: int in fresh:
			if state[i] != SEEN:
				state[i] = SEEN
				found.append(i)
				area = area.merge(Rect2i(i % w, i / w, 1, 1))
		areas[DungeonMap.ZONE_OUTDOORS] = area
		return
	for ty: int in range(maxi(0, from.y - range_tiles), mini(map.height, from.y + range_tiles + 1)):
		var dy2 := (ty - from.y) * (ty - from.y)
		for tx: int in range(maxi(0, from.x - range_tiles), mini(w, from.x + range_tiles + 1)):
			var i := ty * w + tx
			if visible[i] == 0 or state[i] == SEEN or (tx - from.x) * (tx - from.x) + dy2 > reach:
				continue
			var z := map.zone[i] if zones else map.zone_at(tx, ty)
			if outside and (map.roof[i] == 1 or (not map.cover_ground.is_empty() and map.cover_ground[i] != DungeonMap.NO_COVER and map._solid[i] == 1)):
				continue
			# With field of view off, solid rock deep behind walls is still nothing to see.
			if z != DungeonMap.ZONE_OUTDOORS and map._solid[i] == 1 and not map.touches_floor(tx, ty):
				continue
			state[i] = SEEN
			found.append(i)
			var cell := Rect2i(tx, ty, 1, 1)
			areas[z] = (areas[z] as Rect2i).merge(cell) if areas.has(z) else cell


func _in_view(map: DungeonMap, sight: Sight, range_tiles: int, cell: Vector2i) -> bool:
	if not sight.sees(cell.x, cell.y) or state_at(cell.x, cell.y) != SEEN:
		return false
	# From outside, the mountain hides whoever is in the dungeon.
	var from := sight.from
	if map.has_zones() and map.zone_at(from.x, from.y) != map.zone_at(cell.x, cell.y):
		return false
	return (cell - from).length_squared() <= range_tiles * range_tiles + range_tiles


func _mark(e: Actors.Enemy) -> BossMark:
	for m: BossMark in bosses:
		if m.uid == e.uid:
			return m
	var m := BossMark.new()
	m.uid = e.uid
	bosses.append(m)
	return m


static func _cell_of(e: Actors.Enemy) -> Vector2i:
	return Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE))
