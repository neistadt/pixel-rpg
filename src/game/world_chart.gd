class_name WorldChart
extends RefCounted
## What the hero has discovered of the current world, for the minimap and the world map:
## cells seen, zones entered and bosses met. Fed from [Sight] as the hero moves
## ([method GameWorld.update_sight]); drawing is the view's job ([MapView]).
##
## The mountain hides the dungeon from outside, so dungeon cells in sight from outdoors are
## only [constant COVERED] (mountain) until the hero sees them from inside.

const UNKNOWN := 0
const COVERED := 1
const SEEN := 2


## A boss the hero has come across.
class BossMark:
	extends RefCounted
	var uid: int = 0
	## Where it was last seen (world cells).
	var cell: Vector2i = Vector2i.ZERO
	var beaten: bool = false


## [constant UNKNOWN], [constant COVERED] or [constant SEEN] per cell.
var state: PackedByteArray = PackedByteArray()
## Every cell discovered, in order (again when a covered one is seen from inside), so the
## view only paints what is new.
var found: PackedInt32Array = PackedInt32Array()
## Counts resets, so the view knows to start over.
var resets: int = 0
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
	resets += 1
	bosses.clear()
	entered.clear()
	areas.clear()
	_size = Vector2i.ZERO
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
	for ty: int in range(maxi(0, from.y - range_tiles), mini(map.height, from.y + range_tiles + 1)):
		var dy2 := (ty - from.y) * (ty - from.y)
		for tx: int in range(maxi(0, from.x - range_tiles), mini(w, from.x + range_tiles + 1)):
			var i := ty * w + tx
			if visible[i] == 0 or state[i] == SEEN or (tx - from.x) * (tx - from.x) + dy2 > reach:
				continue
			var z := map.zone[i] if zones else map.zone_at(tx, ty)
			if outside and z == DungeonMap.ZONE_DUNGEON and map.roof[i] == 1:
				if state[i] == UNKNOWN:
					state[i] = COVERED
					found.append(i)
				continue
			# With field of view off, solid rock deep behind walls is still nothing to see.
			if z == DungeonMap.ZONE_DUNGEON and map._solid[i] == 1 and not map.touches_floor(tx, ty):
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
