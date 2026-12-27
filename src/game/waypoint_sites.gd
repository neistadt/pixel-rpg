class_name WaypointSites
extends RefCounted
## Where the waypoints of a larger world stand (David, Dec 24): one in the middle of every town, and one
## in every other zone, on level dry ground away from its border, roads and whatever else is planned.
## In the zone of the first ruins it stands near those. Where each could be is picked from the finished plan,
## so worlds from before have them too; the exact tile is found once the land there is made, and
## stored with the world, so that it never moves.

## Its round stone floor reaches this far (tiles) from the middle, and this much has to be open around it.
const FLOOR := 2
const ROOM := 3
## Where a road comes to its floor it goes around it on all sides, as far as this from its middle (David, Dec 26).
const AROUND := 5.2
## The exact spot is looked for this far (tiles) around the planned one.
const FAR := 16
## So many places are tried per zone, this far from each other (plan cells).
const TRIES := 5
const APART := 3
## Kept from other features and from roads (plan cells).
const FROM_FEATURES := 6
const FROM_ROADS := 2
## How far (plan cells) the pick strays from the middle of the zone.
const STRAY := 8.0
## How far from the middle of the first ruins (tiles), and which ways seen from there (0 = toward the home).
const FROM_RUINS := 28.0
const WAYS: Array[float] = [0.0, 40.0, -40.0, 80.0, -80.0, 120.0, -120.0, 180.0]
const NOWHERE := Vector2i.MAX
## The middle of a town's square, from the middle of its site.
const SQUARE := Vector2i(0, 3)


class Site:
	extends RefCounted
	## "zone:<number>" or "town:<plan cell x>,<y>".
	var id: String = ""
	## Its middle in the world, or [constant NOWHERE] as long as it wasn't found.
	var tile: Vector2i = NOWHERE
	## Where to look for it, best first; empty once that is settled.
	var tries: Array[Vector2i] = []

	func is_town() -> bool:
		return id.begins_with("town:")

	## Its floor, and what has to stay clear of trees so that it shows (tiles of the world).
	func ground() -> Rect2i:
		return Rect2i(tile - Vector2i.ONE * FLOOR, Vector2i.ONE * (FLOOR * 2 + 1))

	func clearing() -> Rect2i:
		return ground().grow(1).grow_individual(0, 2, 0, 0)

	## Where a traveler appears: in front of it.
	func arrival() -> Vector2i:
		return tile - Vector2i(0, FLOOR)


var all: Array[Site] = []


static func town_id(town: WorldPlan.Placed) -> String:
	return "town:%d,%d" % [town.cell.x, town.cell.y]


static func is_town(f: WorldPlan.Placed) -> bool:
	return f.feature == "town" or f.feature == "capital"


## What the waypoint [param id] is called: like its town or zone.
static func name_of(plan: WorldPlan, id: String) -> String:
	if id.begins_with("zone:"):
		var z := id.trim_prefix("zone:").to_int()
		return plan.zones[z].name if z < plan.zones.size() else ""
	for f: WorldPlan.Placed in plan.features:
		if is_town(f) and town_id(f) == id:
			return f.name
	return ""


## The waypoints of the world [param plan], whose first home is [param home] (null: none).
static func of(plan: WorldPlan, home: Homestead) -> WaypointSites:
	var sites := WaypointSites.new()
	var taken: Dictionary[int, bool] = {}
	for f: WorldPlan.Placed in plan.features:
		if is_town(f):
			var s := Site.new()
			s.id = town_id(f)
			s.tile = plan.tile_of(f.cell) + SQUARE
			sites.all.append(s)
			taken[f.zone] = true
	var ruins := WorldPlan.NO_ZONE
	if home != null:
		var middle := home.ruins_area().get_center()
		ruins = plan.zone_at(middle / plan.cell_tiles)
		if ruins != WorldPlan.NO_ZONE:
			var s := Site.new()
			s.id = "zone:%d" % ruins
			var way := Vector2(home.yard_area().get_center() - middle).normalized()
			for turn: float in WAYS:
				s.tries.append(middle + Vector2i((way.rotated(deg_to_rad(turn)) * FROM_RUINS).round()))
			sites.all.append(s)
			taken[ruins] = true
	var cells := _cells(plan)
	for z: int in plan.zones.size():
		if taken.has(z):
			continue
		var s := Site.new()
		s.id = "zone:%d" % z
		var list: Array = cells.get(z, [])
		list.sort()
		var chosen: Array[Vector2i] = []
		for item: Array in list:
			var cell := plan.cell_at(int(item[1]))
			if chosen.any(func(c: Vector2i) -> bool: return maxi(absi(c.x - cell.x), absi(c.y - cell.y)) < APART):
				continue
			chosen.append(cell)
			s.tries.append(plan.tile_of(cell))
			if chosen.size() >= TRIES:
				break
		sites.all.append(s)
	return sites


## Zone -> its dry cells as [how badly it suits, index].
static func _cells(plan: WorldPlan) -> Dictionary:
	var road: Dictionary[int, bool] = {}
	for r: PackedInt32Array in plan.roads:
		for i: int in r:
			for dy: int in range(1 - FROM_ROADS, FROM_ROADS):
				for dx: int in range(1 - FROM_ROADS, FROM_ROADS):
					road[i + dy * plan.size + dx] = true
	var busy: Dictionary[Vector2i, bool] = {}
	for f: WorldPlan.Placed in plan.features:
		for dy: int in range(1 - FROM_FEATURES, FROM_FEATURES):
			for dx: int in range(1 - FROM_FEATURES, FROM_FEATURES):
				busy[f.cell + Vector2i(dx, dy)] = true
	# Somewhere else in each zone, but not on its edge.
	var goals := PackedVector2Array()
	for z: int in plan.zones.size():
		var turn := float(absi(hash([plan.world_seed, z, "waypoint"])) % 360)
		var stray := minf(STRAY, sqrt(plan.zones[z].cells) / 5.0)
		goals.append(Vector2(plan.zones[z].center) + Vector2.from_angle(deg_to_rad(turn)) * stray)
	var out: Dictionary = {}
	for i: int in plan.kind.size():
		var z := plan.zone[i]
		if z == WorldPlan.NO_ZONE or plan.kind[i] <= WorldPlan.LAKE:
			continue
		var cell := plan.cell_at(i)
		var cost := Vector2(cell).distance_to(goals[z])
		if plan.has_river(i):
			cost += 10.0
		if plan.kind[i] == WorldPlan.MOUNTAIN:
			cost += 4.0
		if road.has(i):
			cost += 40.0
		if busy.has(cell):
			cost += 40.0
		for d: Vector2i in WorldPlanner.SIDES:
			if plan.zone_at(cell + d) != z or plan.kind[plan.index(cell + d)] <= WorldPlan.LAKE:
				cost += 8.0
		if not out.has(z):
			out[z] = []
		(out[z] as Array).append([cost, i])
	return out


## Those standing in or right beside [param area] (tiles of the world), each found by now. True in
## [param settled] if one was looked for: then this is worth storing.
func within(store: LandStore, area: Rect2i, settled: Array[bool]) -> Array[Site]:
	var out: Array[Site] = []
	var near := area.grow(FAR + ROOM)
	for s: Site in all:
		if s.tile == NOWHERE and s.tries.any(func(t: Vector2i) -> bool: return near.has_point(t)):
			_find(store, s)
			settled[0] = true
		if s.tile != NOWHERE and area.grow(ceili(AROUND)).has_point(s.tile):
			out.append(s)
	return out


static func _find(store: LandStore, s: Site) -> void:
	for planned: Vector2i in s.tries:
		s.tile = _spot(store, planned)
		if s.tile != NOWHERE:
			break
	s.tries.clear()


## The tile nearest to [param planned] with level, dry, open ground all around, or [constant NOWHERE].
static func _spot(store: LandStore, planned: Vector2i) -> Vector2i:
	const S := LandChunk.SIZE
	var side := (FAR + ROOM) * 2 + 1
	var corner := planned - Vector2i.ONE * (FAR + ROOM)
	# Per tile: -1 = rock, -2 = wet or mud, else twice its level and whether it is raised.
	var land := PackedInt32Array()
	land.resize(side * side)
	for y: int in side:
		for x: int in side:
			var t := corner + Vector2i(x, y)
			var c := store.chunk(LandChunk.of_tile(t))
			var j := posmod(t.y, S) * S + posmod(t.x, S)
			var g := store.terrain.grounds[c.ground[j]]
			land[y * side + x] = -1 if c.solid[j] == 1 else -2 if not g.walkable or g.wade or g.swim or g.mire else c.tiers[j] * 2 + c.rise[j]
	var options: Array[Vector3i] = []
	for y: int in range(ROOM, side - ROOM):
		for x: int in range(ROOM, side - ROOM):
			var uneven := _uneven(land, side, x, y)
			if uneven >= 0:
				options.append(Vector3i(uneven * 2 + roundi(Vector2(x - side / 2, y - side / 2).length()), x, y))
	options.sort()
	var cove := store.start_cove()
	var home := store.start_home()
	for o: Vector3i in options:
		var at := corner + Vector2i(o.y, o.z)
		var room := Rect2i(at - Vector2i.ONE * ROOM, Vector2i.ONE * (ROOM * 2 + 1))
		if cove != null and cove.area().grow(4).intersects(room):
			continue
		if home != null and home.reserves(room):
			continue
		if store.dungeons_in(room.grow(6)).is_empty():
			return at
	return NOWHERE


## How many tiles of the floor around (x, y) are raised differently from its middle; -1 = it can't stand there.
static func _uneven(land: PackedInt32Array, side: int, x: int, y: int) -> int:
	var here := land[y * side + x]
	if here < 0:
		return -1
	var uneven := 0
	for dy: int in range(-ROOM, ROOM + 1):
		for dx: int in range(-ROOM, ROOM + 1):
			var there := land[(y + dy) * side + x + dx]
			if there == -1:
				return -1
			if maxi(absi(dx), absi(dy)) <= FLOOR:
				if there < 0 or there / 2 != here / 2:
					return -1
				uneven += int(there != here)
	return uneven


## Puts [param s] into a window on the land. [param growing]: see [method Cove.stamp].
static func stamp(s: Site, window: DungeonMap, growing: PackedByteArray, store: LandStore) -> void:
	window.waypoints.append(s)
	if not s.is_town() and store.has_road_by(s.tile, FLOOR):
		_lead_around(s, window, growing, store.road_wear())
	var dirt := window.terrain.ground_index("dirt")
	var middle := s.tile - window.origin
	var room := Rect2i(0, 0, window.width, window.height)
	var level := window.rise[middle.y * window.width + middle.x] if room.has_point(middle) else 0
	for dy: int in range(-FLOOR, FLOOR + 1):
		for dx: int in range(-FLOOR, FLOOR + 1):
			var c := middle + Vector2i(dx, dy)
			if not room.has_point(c):
				continue
			var i := c.y * window.width + c.x
			growing[i] = 0
			# A town paves its own square.
			if s.is_town():
				continue
			window.rise[i] = level
			# Only where the round floor covers it.
			if absi(dy) + int(absi(dx) == FLOOR) < FLOOR:
				window.ground[i] = dirt
	if room.has_point(middle):
		window._solid[middle.y * window.width + middle.x] = 1


## Lays the road in a ring around its floor, wherever there is room for it.
static func _lead_around(s: Site, window: DungeonMap, growing: PackedByteArray, wear: RoadWear) -> void:
	var far := ceili(AROUND)
	for dy: int in range(-far, far + 1):
		for dx: int in range(-far, far + 1):
			var tile := s.tile + Vector2i(dx, dy)
			var c := tile - window.origin
			if Vector2(dx, dy).length() > AROUND or c.x < 0 or c.y < 0 or c.x >= window.width or c.y >= window.height:
				continue
			var i := c.y * window.width + c.x
			var road := window.terrain.ground_index(wear.ground_at(tile))
			if road >= 0 and window._solid[i] == 0 and LandMaker.can_pave(window.grounds[window.ground[i]]):
				window.ground[i] = road
				growing[i] = 0


# ------------------------------------------------------------------ storage

func to_bytes() -> PackedByteArray:
	var list: Array = []
	for s: Site in all:
		list.append([s.id, s.tile, s.tries])
	return var_to_bytes(list)


## Null if [param bytes] isn't one.
static func from_bytes(bytes: PackedByteArray) -> WaypointSites:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Array:
		return null
	var sites := WaypointSites.new()
	for item: Array in stored:
		var s := Site.new()
		s.id = str(item[0])
		s.tile = item[1]
		s.tries.assign(item[2])
		sites.all.append(s)
	return sites
