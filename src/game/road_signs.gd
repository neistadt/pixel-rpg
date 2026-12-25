class_name RoadSigns
extends RefCounted
## Signposts beside the roads from town to town (David, Dec 25): each names the town the road leads to and
## which way it goes from there. Where they stand comes from the roads and the land beside them, so nothing is stored,
## and worlds from before have them too.

## So far apart along a road, and so far from the middle of the towns at its ends (tiles).
const APART := 110.0
const FROM_TOWN := 56.0
## The first one stands so far past where the way from the first neighbor's home comes in.
const FROM_HOME := 9.0
## Beside the road: this far from its middle, and tried this far on along it if there is no room.
const BESIDE: Array[int] = [3, -3, 4, -4]
const TRIES := 12
## Which way the road goes, is where it is after so many tiles.
const AHEAD := 24.0


## One that is to stand beside a road, as far as the road goes.
class Planned:
	extends RefCounted
	## Along the road, and what it says.
	var spots: PackedVector2Array = []
	var ways: PackedVector2Array = []
	var title: String = ""
	var below: String = ""
	## Where it stands, once somebody looked ([constant NOWHERE]: no room).
	var tile: Vector2i = UNKNOWN


const UNKNOWN := Vector2i(-1000000, 0)
const NOWHERE := Vector2i(-1000000, 1)

var all: Array[Planned] = []


## Along [param roads] ([member LandMaker.traced], one for each of the plan's roads).
static func of(plan: WorldPlan, roads: Array[PackedVector2Array], home: Homestead) -> RoadSigns:
	var out := RoadSigns.new()
	var names: Dictionary[int, String] = {}
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO:
			names[plan.index(f.cell)] = f.name
	for k: int in roads.size():
		var road := roads[k]
		var from: String = names.get(plan.roads[k][0], "")
		var to: String = names.get(plan.roads[k][-1], "")
		var long := _length(road)
		var at := FROM_TOWN
		if from == "" and home != null and plan.roads[k] == plan.road_to(plan.first_town(plan.people)):
			at = _nearest(road, home.branch[-1] if not home.branch.is_empty() else home.road[-1]) + FROM_HOME
		while at < long - FROM_TOWN:
			var p := Planned.new()
			for i: int in TRIES:
				p.spots.append(_along(road, at + i))
				p.ways.append((_along(road, at + i + 1.0) - _along(road, at + i - 1.0)).normalized())
			p.title = _words(to, _along(road, at), _along(road, at + AHEAD))
			p.below = _words(from if from != "" else "The shore", _along(road, at), _along(road, at - AHEAD))
			out.all.append(p)
			at += APART
	return out


static func _words(town: String, here: Vector2, there: Vector2) -> String:
	return "%s: %s" % [town, Mission.way_to(Vector2i(here), Vector2i(there))]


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
static func _nearest(road: PackedVector2Array, tile: Vector2i) -> float:
	var best := INF
	var out := 0.0
	var sum := 0.0
	for k: int in range(1, road.size()):
		var on := Geometry2D.get_closest_point_to_segment(Vector2(tile), road[k - 1], road[k])
		if on.distance_to(tile) < best:
			best = on.distance_to(tile)
			out = sum + road[k - 1].distance_to(on)
		sum += road[k - 1].distance_to(road[k])
	return out


## Those that stand in [param area] (tiles).
func within(store: LandStore, area: Rect2i) -> Array[TownSite.Sign]:
	var out: Array[TownSite.Sign] = []
	for p: Planned in all:
		if not area.grow(TRIES + 6).has_point(Vector2i(p.spots[0])):
			continue
		if p.tile == UNKNOWN:
			p.tile = _find_room(store, p)
		if area.has_point(p.tile):
			var s := TownSite.Sign.new()
			s.at = p.tile
			s.title = p.title
			s.below = p.below
			out.append(s)
	return out


static func _find_room(store: LandStore, p: Planned) -> Vector2i:
	var home := store.start_home()
	var cove := store.start_cove()
	for i: int in p.spots.size():
		for off: int in BESIDE:
			var tile := Vector2i((p.spots[i] + p.ways[i].orthogonal() * off).floor())
			var room := Rect2i(tile - Vector2i.ONE, Vector2i.ONE * 3)
			if home != null and (home.yard_area().grow(2).intersects(room) or home.ruins_area().grow(2).intersects(room) or home.is_road(tile) or home.post.distance_to(tile) < 8.0):
				continue
			if cove != null and cove.at(tile) != Cove.NOTHING:
				continue
			if _is_free(store, room):
				return tile
	return NOWHERE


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
