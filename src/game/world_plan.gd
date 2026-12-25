class_name WorldPlan
extends RefCounted
## A whole world in rough form, made once per seed by [WorldPlanner]: height, water, zones
## and where the features are, one cell per [member cell_tiles] x [member cell_tiles] tiles
## (y up). The tiles you walk on are to be made from it piece by piece, so rivers and
## mountains run through the whole world.

## What a cell is.
enum { OCEAN, RIM, LAKE, MOUNTAIN, HILL, LOW }

const NO_ZONE := -1
## Goes up when plans are stored differently.
const FORMAT := 1


class Zone:
	extends RefCounted
	var name: String = ""
	## Index into [member WorldDef.lands].
	var land: int = 0
	## 1 = easiest.
	var difficulty: int = 1
	## Harder than its distance from the start says.
	var pocket: bool = false
	## Its size in cells.
	var cells: int = 0
	## A cell well inside it (away from its border).
	var center: Vector2i = Vector2i.ZERO
	## How far its center is from the start: 0 = there, 1 = the farthest place in the world.
	var distance: float = 0.0
	## Whose land it is ([member WorldDef.People.id]; "" = nobody's).
	var people: String = ""


## Where the heroes of one people start, and what follows from that.
class Origin:
	extends RefCounted
	## The beach they wash up on.
	var start: Vector2i = Vector2i.ZERO
	## Per zone: [member Zone.distance], [member Zone.difficulty] and [member Zone.pocket] for them.
	var distances: PackedFloat32Array = []
	var difficulties: PackedInt32Array = []
	var pockets: PackedByteArray = []


class Placed:
	extends RefCounted
	## [member WorldDef.Feature.id]
	var feature: String = ""
	var zone: int = 0
	var cell: Vector2i = Vector2i.ZERO
	## Of a town: whose it is, what it is called, and the level room it has (tiles).
	var people: String = ""
	var name: String = ""
	var site: Vector2i = Vector2i.ZERO


## Land kept for a set place ([WorldDef.SetPlace]).
class Reserved:
	extends RefCounted
	var place: String = ""
	## Whose heroes it is for ("" = everybody's).
	var people: String = ""
	## The level room (tiles of the world), which way inland is, and how far in from there the sea stays.
	var room: Rect2i = Rect2i()
	var inland: Vector2i = Vector2i.ZERO
	var shore: int = 0


var world_seed: int = 0
## Cells per side.
var size: int = 0
var cell_tiles: int = 16
var kind: PackedByteArray = []
## 0 to 1.
var height: PackedFloat32Array = []
## Index into [member zones], or [constant NO_ZONE] (ocean, the rim).
var zone: PackedInt32Array = []
## The cell each cell's water runs to (-1 = ocean), and how many cells drain through it.
var down: PackedInt32Array = []
var flow: PackedInt32Array = []
## A cell with at least this much [member flow] has a river.
var river_flow: int = 1
## The point each cell's river runs through, in cells.
var river_point: PackedVector2Array = []
var zones: Array[Zone] = []
var features: Array[Placed] = []
## Where a hero starts, by their people. In a world without territories: one, under "". Empty in
## worlds from before there were any.
var origins: Dictionary[String, Origin] = {}
## Set places. Worlds from before there were any have none.
var reserved: Array[Reserved] = []
## Roads, as the plan cells (indices) they run through, to the middle of a side of a town's site.
var roads: Array[PackedInt32Array] = []
## The beach the hero washes up on (see [method begin]).
var start: Vector2i = Vector2i.ZERO
## Whose hero that is ("" = everybody starts there).
var people: String = ""
## Which side of the closed borders each cell is on (see [PassPlanner]): rock stands between
## cells of different sides. Empty = no closed borders.
var side: PackedByteArray = []
## The ways through: the two cells (indices) each one joins.
var passes: Array[Vector2i] = []


## The hero is of [param race]: puts the start where theirs is, with the difficulties that go
## with it. Worlds from before there were territories have one start for everybody.
func begin(race: String) -> void:
	if origins.is_empty():
		return
	people = race if origins.has(race) else str(origins.keys()[0])
	var from: Origin = origins[people]
	start = from.start
	for z: int in zones.size():
		zones[z].distance = from.distances[z]
		zones[z].difficulty = from.difficulties[z]
		zones[z].pocket = from.pockets[z] == 1


## The room of the town [param town] in tiles of the world.
func site_of(town: Placed) -> Rect2i:
	return Rect2i(tile_of(town.cell) - town.site / 2, town.site)


## Where the set place [param id] is for heroes of [param race], or null.
func place_of(id: String, race: String) -> Reserved:
	for r: Reserved in reserved:
		if r.place == id and r.people == race:
			return r
	return null


## Does any people own land here? Not in worlds from before that.
func has_owners() -> bool:
	return zones.any(func(z: Zone) -> bool: return z.people != "")


## The town a hero of [param race] comes to first (the one with the road), or null.
func first_town(race: String) -> Placed:
	for f: Placed in features:
		if f.feature == "town" and f.people == race:
			return f
	return null


## The plan cells of the road from the start to [param town], or none.
func road_to(town: Placed) -> PackedInt32Array:
	if town != null:
		for r: PackedInt32Array in roads:
			if r[-1] == index(town.cell):
				return r
	return PackedInt32Array()


## For storage: the plan stays the same for a world even when later versions plan differently.
func to_bytes(def: WorldDef) -> PackedByteArray:
	var zone_list: Array = []
	for z: Zone in zones:
		zone_list.append([z.name, def.lands[z.land].id, z.difficulty, z.pocket, z.cells, z.center, z.distance, z.people])
	var feature_list: Array = []
	for f: Placed in features:
		feature_list.append([f.feature, f.zone, f.cell, f.people, f.name, f.site])
	var starts: Array = []
	for id: String in origins:
		var o: Origin = origins[id]
		starts.append([id, o.start, o.distances, o.difficulties, o.pockets])
	var places: Array = []
	for r: Reserved in reserved:
		places.append([r.place, r.people, r.room, r.inland, r.shore])
	var raw := var_to_bytes([world_seed, size, cell_tiles, kind, height, zone, down, flow, river_flow, river_point, start, zone_list, feature_list, side, passes, starts, roads, places])
	return var_to_bytes([FORMAT, raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD)])


## Null if [param bytes] isn't a stored plan.
static func from_bytes(bytes: PackedByteArray, def: WorldDef) -> WorldPlan:
	if bytes.size() < 8:
		return null
	var outer: Variant = bytes_to_var(bytes)
	if not outer is Array or (outer as Array).size() != 3 or int((outer as Array)[0]) != FORMAT:
		return null
	var packed: Array = outer
	var raw := (packed[2] as PackedByteArray).decompress(int(packed[1]), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != int(packed[1]):
		return null
	var d: Array = bytes_to_var(raw)
	var p := WorldPlan.new()
	p.world_seed = int(d[0])
	p.size = int(d[1])
	p.cell_tiles = int(d[2])
	p.kind = d[3]
	p.height = d[4]
	p.zone = d[5]
	p.down = d[6]
	p.flow = d[7]
	p.river_flow = int(d[8])
	p.river_point = d[9]
	p.start = d[10]
	for item: Array in d[11]:
		var z := Zone.new()
		z.name = str(item[0])
		z.land = maxi(0, def.land_index(str(item[1])))
		z.difficulty = int(item[2])
		z.pocket = bool(item[3])
		z.cells = int(item[4])
		z.center = item[5]
		z.distance = float(item[6])
		z.people = str(item[7]) if item.size() > 7 else ""
		p.zones.append(z)
	for item: Array in d[12]:
		var f := Placed.new()
		f.feature = str(item[0])
		f.zone = int(item[1])
		f.cell = item[2]
		if item.size() > 3:
			f.people = str(item[3])
			f.name = str(item[4])
			f.site = item[5]
		p.features.append(f)
	# Worlds from before there were closed borders have none.
	if d.size() > 14:
		p.side = d[13]
		p.passes.assign(d[14])
	# Nor territories.
	if d.size() > 16:
		for item: Array in d[15]:
			var o := Origin.new()
			o.start = item[1]
			o.distances = item[2]
			o.difficulties = item[3]
			o.pockets = item[4]
			p.origins[str(item[0])] = o
		p.roads.assign(d[16])
		p.begin("")
	if d.size() > 17:
		for item: Array in d[17]:
			var r := Reserved.new()
			r.place = str(item[0])
			r.people = str(item[1])
			r.room = item[2]
			r.inland = item[3]
			r.shore = int(item[4])
			p.reserved.append(r)
	return p


## Forgets the lie of the land outside [param area] (cells): what is left is small enough to send along with a bug
## report, and land inside it is made as before. Zones, coasts and features stay everywhere.
func keep_only(area: Rect2i) -> void:
	for i: int in kind.size():
		if not area.has_point(cell_at(i)):
			height[i] = 0.0
			down[i] = -1
			flow[i] = 0
			river_point[i] = Vector2.ZERO


## The tile in the middle of plan cell [param cell].
func tile_of(cell: Vector2i) -> Vector2i:
	return cell * cell_tiles + Vector2i.ONE * (cell_tiles / 2)


## The tile in the middle of pass [param p] (one of [member passes]).
func pass_tile(p: Vector2i) -> Vector2i:
	return (tile_of(cell_at(p.x)) + tile_of(cell_at(p.y))) / 2


func index(cell: Vector2i) -> int:
	return cell.y * size + cell.x


func cell_at(i: int) -> Vector2i:
	return Vector2i(i % size, i / size)


## Land in a zone that isn't a lake.
func is_dry(i: int) -> bool:
	return zone[i] != NO_ZONE and kind[i] > LAKE


## Can you walk from cell [param i] to cell [param j] beside it, both dry?
func is_open(i: int, j: int) -> bool:
	return side.is_empty() or side[i] == side[j] or passes.has(Vector2i(i, j)) or passes.has(Vector2i(j, i))


## The dry cells that can be walked to from the start (1 = yes).
func walkable_cells() -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(kind.size())
	var open := PackedInt32Array([index(start)])
	reached[open[0]] = 1
	var k := 0
	while k < open.size():
		var i := open[k]
		k += 1
		for d: Vector2i in WorldPlanner.SIDES:
			var c := cell_at(i) + d
			if not Rect2i(0, 0, size, size).has_point(c):
				continue
			var j := index(c)
			if reached[j] == 0 and is_dry(j) and is_open(i, j):
				reached[j] = 1
				open.append(j)
	return reached


func has_river(i: int) -> bool:
	return flow[i] >= river_flow and kind[i] >= MOUNTAIN


## The course of the river through cell [param i], from halfway to each river or lake cell
## above it to halfway to the one below: curves of 3 points (start, bend, end) in cells that
## join smoothly from cell to cell. Empty where there is no river.
func river_curves(i: int) -> PackedVector2Array:
	var curves := PackedVector2Array()
	if not has_river(i):
		return curves
	var here := river_point[i]
	var to := down[i]
	var out := (here + river_point[to]) / 2.0
	var c := cell_at(i)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var from := c + Vector2i(dx, dy)
			if not Rect2i(0, 0, size, size).has_point(from):
				continue
			var j := index(from)
			if down[j] != i or flow[j] < river_flow or kind[j] < LAKE:
				continue
			# Out of a lake it starts inside the lake.
			var start_at := river_point[j] if kind[j] == LAKE else (river_point[j] + here) / 2.0
			curves.append_array([start_at, here, out])
	if curves.is_empty():
		curves.append_array([here, (here + out) / 2.0, out])
	if not has_river(to):
		# Into a lake or the ocean.
		curves.append_array([out, (out + river_point[to]) / 2.0, river_point[to]])
	return curves


## The zone at [param cell]; [constant NO_ZONE] outside the world too.
func zone_at(cell: Vector2i) -> int:
	if not Rect2i(0, 0, size, size).has_point(cell):
		return NO_ZONE
	return zone[index(cell)]


## Is that cell the rim around the world, or past it?
func is_rim(cell: Vector2i) -> bool:
	return not Rect2i(0, 0, size, size).has_point(cell) or kind[index(cell)] == RIM


## Roughly how many tiles across a zone is.
func zone_width_tiles(id: int) -> int:
	return roundi(sqrt(zones[id].cells) * cell_tiles)


func start_zone() -> int:
	return zone_at(start)
