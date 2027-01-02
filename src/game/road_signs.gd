class_name RoadSigns
extends RefCounted
## Signposts beside the roads (David, Dec 25). One stands wherever roads meet and says for each of them what one
## comes to first that way and which way it goes; more stand along the way and where one leaves the road for a dungeon or
## fort. Where they stand comes from the roads and the land beside them, so nothing is stored, and worlds from before
## have them too.

## So far apart along a road, and so far from the middle of the towns at its ends and from where roads meet (tiles).
const APART := 110.0
const FROM_TOWN := 56.0
const FROM_OTHER := 40.0
## The first one stands so far past where the way from the first neighbor's home comes in.
const FROM_HOME := 9.0
## Beside the road: this far from its middle, and tried this far on along it if there is no room.
const BESIDE: Array[int] = [3, -3, 4, -4]
const TRIES := 12
## Where roads meet: tried this far from there, all around, and at least so far from the middle of each.
const AROUND: Array[int] = [4, 5, 6, 7, 9, 11]
const OFF_ROAD := 2.6
## Which way the road goes, is where it is after so many tiles.
const AHEAD := 24.0


## One that is to stand beside a road, as far as the road goes.
class Planned:
	extends RefCounted
	## Where it could stand, best first, and what it says (a line for each way).
	var spots: Array[Vector2i] = []
	var title: String = ""
	## Roads it must not stand on.
	var roads: Array[PackedVector2Array] = []
	## Where those meet: it stands no higher or lower than that ([constant UNKNOWN]: anywhere).
	var level_with: Vector2i = UNKNOWN
	## Where it stands, once somebody looked ([constant NOWHERE]: no room).
	var tile: Vector2i = UNKNOWN


const UNKNOWN := Vector2i(-1000000, 0)
const NOWHERE := Vector2i(-1000000, 1)
## How far any of its spots is from the first (tiles).
const SPREAD := 30

var all: Array[Planned] = []


## Along [param roads] ([member LandMaker.traced], one for each of the plan's roads); [param bends]: see there.
static func of(plan: WorldPlan, roads: Array[PackedVector2Array], bends: Dictionary[int, Vector2], home: Homestead, names: PlaceNames) -> RoadSigns:
	var out := RoadSigns.new()
	var net := RoadNet.new(plan, names)
	var taken: Array[Vector2] = []
	for i: int in net.junctions():
		if bends.has(i):
			out.all.append(_where_roads_meet(plan, roads, net, i, bends[i]))
			taken.append(bends[i])
	for i: int in net.sights:
		if bends.has(i) and not taken.any(func(t: Vector2) -> bool: return t.distance_to(bends[i]) < FROM_OTHER / 2.0):
			var k := _road_through(plan, i)
			var at := _nearest(roads[k], bends[i])
			out.all.append(_beside(roads[k], at, "%s: %s" % [net.places[i], Mission.way_to(Vector2i(bends[i]), plan.tile_of(net.sights[i]))]))
			taken.append(bends[i])
	for k: int in roads.size():
		var road := roads[k]
		var cells := plan.roads[k]
		var long := _length(road)
		var at := FROM_TOWN
		if home != null and cells == plan.road_to(plan.first_town(plan.people)):
			at = _nearest(road, Vector2(home.branch[-1] if not home.branch.is_empty() else home.road[-1])) + FROM_HOME
		while at < long - FROM_TOWN:
			var here := _along(road, at)
			if taken.any(func(t: Vector2) -> bool: return t.distance_to(here) < FROM_OTHER):
				at += FROM_OTHER / 2.0
				continue
			# The stretch from one plan cell to the next it stands on.
			var c := 1
			for j: int in range(1, cells.size() - 1):
				if here.distance_squared_to(plan.tile_of(plan.cell_at(cells[j]))) < here.distance_squared_to(plan.tile_of(plan.cell_at(cells[c]))):
					c = j
			out.all.append(_beside(road, at, "\n".join([_words(net.ahead(cells[c], cells[c + 1]), here, _along(road, at + AHEAD)), _words(net.ahead(cells[c], cells[c - 1]), here, _along(road, at - AHEAD))])))
			at += APART
	return out


static func _beside(road: PackedVector2Array, at: float, title: String) -> Planned:
	var p := Planned.new()
	p.title = title
	for i: int in TRIES:
		var over := (_along(road, at + i + 1.0) - _along(road, at + i - 1.0)).normalized().orthogonal()
		for off: int in BESIDE:
			p.spots.append(Vector2i((_along(road, at + i) + over * off).floor()))
	return p


## The signpost at [param here], where roads meet in plan cell [param i].
static func _where_roads_meet(plan: WorldPlan, roads: Array[PackedVector2Array], net: RoadNet, i: int, here: Vector2) -> Planned:
	var p := Planned.new()
	p.level_with = Vector2i(here.floor())
	var lines := PackedStringArray()
	if net.sights.has(i):
		lines.append(_words(net.places[i], here, plan.tile_of(net.sights[i])))
	for to: int in net.links[i]:
		for k: int in roads.size():
			var c := plan.roads[k].find(i)
			var on := plan.roads[k].find(to)
			if c < 0 or on < 0 or absi(c - on) != 1:
				continue
			if not p.roads.has(roads[k]):
				p.roads.append(roads[k])
			lines.append(_words(net.ahead(i, to), here, _along(roads[k], _nearest(roads[k], here) + AHEAD * (on - c))))
			break
	p.title = "\n".join(lines)
	for far: int in AROUND:
		for turn: int in 16:
			p.spots.append(Vector2i((here + Vector2.from_angle(turn * TAU / 16.0) * far).floor()))
	return p


static func _road_through(plan: WorldPlan, i: int) -> int:
	for k: int in plan.roads.size():
		if plan.roads[k].has(i):
			return k
	return -1


static func _words(place: String, here: Vector2, there: Vector2) -> String:
	return "%s: %s" % [place, Mission.way_to(Vector2i(here), Vector2i(there))]


static func _length(road: PackedVector2Array) -> float:
	var sum := 0.0
	for k: int in range(1, road.size()):
		sum += road[k - 1].distance_to(road[k])
	return sum


## The point so many tiles along [param road].
static func _along(road: PackedVector2Array, far: float) -> Vector2:
	for k: int in range(1, road.size()):
		var piece := road[k - 1].distance_to(road[k])
		if far <= piece and piece > 0.0:
			return road[k - 1].lerp(road[k], maxf(far, 0.0) / piece)
		far -= piece
	return road[-1]


## How far along [param road] it comes nearest to [param tile].
static func _nearest(road: PackedVector2Array, tile: Vector2) -> float:
	var best := INF
	var out := 0.0
	var sum := 0.0
	for k: int in range(1, road.size()):
		var on := Geometry2D.get_closest_point_to_segment(tile, road[k - 1], road[k])
		if on.distance_to(tile) < best:
			best = on.distance_to(tile)
			out = sum + road[k - 1].distance_to(on)
		sum += road[k - 1].distance_to(road[k])
	return out


## Those that stand in [param area] (tiles).
func within(store: LandStore, area: Rect2i) -> Array[TownSite.Sign]:
	var out: Array[TownSite.Sign] = []
	for p: Planned in all:
		if not area.grow(SPREAD).has_point(p.spots[0]):
			continue
		if p.tile == UNKNOWN:
			p.tile = _find_room(store, p)
		if area.has_point(p.tile):
			var s := TownSite.Sign.new()
			s.at = p.tile
			s.title = p.title
			out.append(s)
	return out


static func _find_room(store: LandStore, p: Planned) -> Vector2i:
	var home := store.start_home()
	var cove := store.start_cove()
	var level := _tier(store, p.level_with) if p.level_with != UNKNOWN else -1
	for tile: Vector2i in p.spots:
		var room := Rect2i(tile - Vector2i.ONE, Vector2i.ONE * 3)
		if home != null and (home.yard_area().grow(2).intersects(room) or home.ruins_area().grow(2).intersects(room) or home.places().any(func(one: Rect2i) -> bool: return one.grow(2).intersects(room)) or home.is_road(tile) or home.post.distance_to(tile) < 8.0):
			continue
		if cove != null and cove.at(tile) != Cove.NOTHING:
			continue
		var middle := Vector2(tile) + Vector2(0.5, 0.5)
		if p.roads.any(func(r: PackedVector2Array) -> bool: return _along(r, _nearest(r, middle)).distance_to(middle) < OFF_ROAD):
			continue
		if (level < 0 or _tier(store, tile) == level) and _is_free(store, room):
			return tile
	return NOWHERE


static func _tier(store: LandStore, tile: Vector2i) -> int:
	return store.chunk(LandChunk.of_tile(tile)).tiers[posmod(tile.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(tile.x, LandChunk.SIZE)]


## Level, dry and open all around?
static func _is_free(store: LandStore, room: Rect2i) -> bool:
	for y: int in range(room.position.y, room.end.y):
		for x: int in range(room.position.x, room.end.x):
			var c := store.chunk(LandChunk.of_tile(Vector2i(x, y)))
			var i := posmod(y, LandChunk.SIZE) * LandChunk.SIZE + posmod(x, LandChunk.SIZE)
			if c.solid[i] == 1 or c.rise[i] != 0 or not LandMaker.can_pave(store.terrain.grounds[c.ground[i]]):
				return false
	return true


## Puts [param s] up in the window [param map].
static func stamp(s: TownSite.Sign, post: SceneryDef.PropDef, map: DungeonMap, trees: PackedByteArray) -> void:
	var p := Scenery.Prop.new()
	p.def = post
	p.at = Vector2(s.at)
	map.props.append(p)
	map.road_signs.append(s)
	for dy: int in range(-2, 2):
		for dx: int in range(-1, 2):
			var c := s.at - map.origin + Vector2i(dx, dy)
			if c.x >= 0 and c.y >= 0 and c.x < map.width and c.y < map.height:
				trees[c.y * map.width + c.x] = 0
