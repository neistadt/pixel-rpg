class_name Homestead
extends RefCounted
## The land of the first mission (David, Dec 23): a road from the way off the first beach to a home
## with somebody of the hero's own people, a signpost at its start, and the ruins it is about. Found once
## for a new world and stored with it, like the [Cove]; laid over the land in play by [method stamp].
## What the home looks like isn't stored, since that goes by the hero ([method kind_for]).

## Land looked at in all directions from where the road starts (tiles), and where that has no room.
const REACHES: Array[int] = [76, 112, 150]
## The room both places take: level dry land (tiles).
const YARD := Vector2i(28, 20)
## How long the road should be, and the shortest and longest it may be (steps).
const ROAD := 62.0
const SHORTEST := 40
const LONGEST := 150
## How far the ruins should be from the home (David, Dec 24: further, in the same zone), and at least from the home and
## the start of the road (tiles). Half a minute on foot, more around what is in the way.
const RUINS := 180.0
const RUINS_LEAST := 110.0
## Where the zone has no room that far off: as far as this, near the home.
const RUINS_NEAR := 62.0
const RUINS_NEAREST := 38.0
## So many places are tried, looking this far around each of them, and the way there may be this much longer than straight.
const TRIES := 10
const LOOKS := 34
const DETOUR := 2.2
## The signpost stands about this far along the road.
const SIGN_AT := 6
## Nothing fierce settles this close to the road, and to the middle of the home (tiles).
const QUIET_ROAD := 12.0
const QUIET_HOME := 26.0
## On the way to the ruins a slow animal waits every so many tiles, from this far off the home on.
const WAY_FROM := 26
const WAY_STEP := 24
## The hunter's camp ([HunterCamp]) lies about in the middle of that way: it is looked for so far around there (tiles),
## then further, and has this much open land all around it. Animals keep so far away from it.
const CAMP := Vector2i(13, 10)
const CAMP_LOOKS: Array[int] = [14, 30]
const CAMP_ROOM := 1
const QUIET_CAMP := 16.0
## Whoever follows the town road instead comes by the hunter and by a carter whose cart is frozen to the ground ([CartStop]):
## so far past where the way from here joins it, as a share of what is left of the road, and at least and at most (tiles).
const ROAD_CAMP: Array[float] = [0.3, 30.0, 80.0]
const ROAD_CART: Array[float] = [0.62, 62.0, 170.0]
## Not so close to the town, and tried so far on along the road, this far off it, and then further.
const BEFORE_TOWN := 56.0
const ROAD_TRIES: Array[float] = [0.0, 8.0, -8.0, 16.0, -16.0, 24.0, -24.0, 32.0, 40.0, 48.0]
const ROAD_LOOKS: Array[int] = [8, 13]
const CART := Vector2i(9, 6)
## Whoever walks by sees them on the screen: this many tiles across and up at most from the middle of the road.
const ROAD_SIGHT := Vector2(12.0, 6.0)
## The carter's ox ran into a grove off the road ([StrayOx]): so far from the cart (tiles), where the most trees are around it.
const OX_FAR: Array[int] = [30, 36, 25, 42]
const OX_TURNS := 12
const OX_LOOKS := 7
const OX_OFF_ROAD := 3
const OX_DETOUR := 2.2
const GROVE := Vector2i(13, 11)
const FORMAT := 2
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
## Race -> what their home is, unless everybody lives on a farm.
const KINDS: Dictionary = {"human": "farm", "elf": "grove", "orc": "camp"}

## Lower left tiles of the yard and of the ruins.
var yard: Vector2i = Vector2i.ZERO
var ruins: Vector2i = Vector2i.ZERO
## The middle of the road, from its start to the edge of the yard, and where the signpost stands
## (tiles of the world).
var road: Array[Vector2i] = []
var post: Vector2i = Vector2i.ZERO
## See [method along_the_way].
var stops: Array[Vector2i] = []
## Where the road to the first big town doesn't pass here by itself: the way from [member road] to it.
var branch: Array[Vector2i] = []
## See [method arrange].
var kind: String = ""
var props: Array[Scenery.Prop] = []
## The lower left tile of the hunter's camp (MAX: no room for one), and where they stand.
var camp: Vector2i = Vector2i.MAX
var hunter: Vector2i = Vector2i.ZERO
## The camp was looked for already.
var knows_camp: bool = false
## The same by the road to town: the lower left tiles of both, where the hunter and the carter stand, and the frozen cart (tiles it stands on).
var road_camp: Vector2i = Vector2i.MAX
var road_hunter: Vector2i = Vector2i.ZERO
var road_cart: Vector2i = Vector2i.MAX
var carter: Vector2i = Vector2i.ZERO
var cart: Rect2i = Rect2i()
var knows_road: bool = false
## The lower left tile of the grove with the ox (MAX: none), where the ox stands in it, and who is around it.
var ox_grove: Vector2i = Vector2i.MAX
var ox: Vector2i = Vector2i.ZERO
var ox_foes: Array[SceneryDef.Foe] = []
var knows_ox: bool = false
var house: HomeSite = null
## What still stands of the ruins, where the pet is.
var den: HomeSite = null
## Where the one who lives there stands, and all tiles of the road.
var person: Vector2i = Vector2i.ZERO
## From the end of the road to in front of them.
var path: Array[Vector2i] = []
var _arena: Vector2i = Vector2i.ZERO
var _paved: Dictionary[Vector2i, bool] = {}
var _patches: Dictionary[Vector2i, String] = {}


static func kind_for(race: String, fits: bool) -> String:
	return str(KINDS.get(race, "farm")) if fits else "farm"


func yard_area() -> Rect2i:
	return Rect2i(yard, YARD)


func ruins_area() -> Rect2i:
	return Rect2i(ruins, YARD)


func camp_area() -> Rect2i:
	return Rect2i(camp, CAMP) if has_camp() else Rect2i()


func has_camp() -> bool:
	return camp != Vector2i.MAX


func has_road_camp() -> bool:
	return road_camp != Vector2i.MAX


func has_cart() -> bool:
	return road_cart != Vector2i.MAX


func has_ox() -> bool:
	return ox_grove != Vector2i.MAX and has_cart()


## The camps, the cart and the grove: wherever somebody waits for the hero on the way.
func places() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if has_camp():
		out.append(camp_area())
	if has_road_camp():
		out.append(Rect2i(road_camp, CAMP))
	if has_cart():
		out.append(Rect2i(road_cart, CART))
	if has_ox():
		out.append(Rect2i(ox_grove, GROVE))
	return out


## Nothing else may be built on [param area].
func reserves(area: Rect2i) -> bool:
	if area.intersects(yard_area().grow(3)) or area.intersects(ruins_area().grow(3)):
		return true
	if places().any(func(p: Rect2i) -> bool: return area.intersects(p.grow(3))):
		return true
	var wide := area.grow(3)
	return (road + branch).any(func(t: Vector2i) -> bool: return wide.has_point(t))


## The middle of the open ground in the ruins, in front of the den.
func arena() -> Vector2i:
	return _arena


## Too close to the road, the home or the ruins for anything that attacks on sight?
func is_quiet(tile: Vector2i) -> bool:
	if Vector2(tile).distance_to(yard_area().get_center()) < QUIET_HOME:
		return true
	if Vector2(tile).distance_to(ruins_area().get_center()) < QUIET_HOME:
		return true
	if places().any(func(p: Rect2i) -> bool: return Vector2(tile).distance_to(p.get_center()) < QUIET_CAMP):
		return true
	for i: int in range(0, road.size(), 4):
		if Vector2(tile).distance_to(road[i]) < QUIET_ROAD:
			return true
	return false


## Spots on the way from the home to the ruins. In worlds from before they were kept, and with the ruins
## close by, they are along the straight line.
func along_the_way() -> Array[Vector2i]:
	return _spots().filter(func(t: Vector2i) -> bool: return not has_camp() or Vector2(t).distance_to(camp_area().get_center()) >= QUIET_CAMP)


func _spots() -> Array[Vector2i]:
	if not stops.is_empty():
		return stops
	var from := Vector2(yard_area().get_center())
	var to := Vector2(ruins_area().get_center())
	var ahead := from.direction_to(to)
	var spots: Array[Vector2i] = []
	for at: int in range(WAY_FROM, int(from.distance_to(to)) - WAY_FROM, WAY_STEP):
		spots.append(Vector2i(from + ahead * at))
	return spots


func is_road(tile: Vector2i) -> bool:
	return _paved.has(tile)


# ------------------------------------------------------------------ finding a place

## The land around the start of the road, and the ways over it.
class Walk:
	extends RefCounted
	var land: DungeonSite.Around
	## Steps from the start (-1 = no way), and the cell before each one.
	var steps: PackedInt32Array = []
	var came: PackedInt32Array = []
	## How many cells to the right of each one, itself included, are as level, dry and open.
	var run: PackedInt32Array = []


## The home and its road for a world where the hero comes from [param from], or null if there is no
## room for them. The same land always gives the same one.
static func around(store: LandStore, from: Vector2i, cove: Cove) -> Homestead:
	for reach: int in REACHES:
		var home := _within(store, from, cove, reach)
		if home != null and (home._move_ruins_away(store) or home.ruins != Vector2i.MAX):
			return home
	return null


static func _within(store: LandStore, from: Vector2i, cove: Cove, reach: int) -> Homestead:
	var walk := Walk.new()
	walk.land = DungeonSite.Around.new(store, from - Vector2i.ONE * reach, reach * 2 + 1)
	if cove != null:
		var land := walk.land
		for i: int in land.open.size():
			if cove.at(land.corner + Vector2i(i % land.side, i / land.side)) != Cove.NOTHING:
				land.open[i] = 0
	_find_ways(walk, from - walk.land.corner)
	_measure(walk)
	var home := Homestead.new()
	var yards := _yards(walk)
	if not home._pick_yard(walk, yards):
		return null
	home._pick_near_ruins(walk, yards)
	home._lay_road(walk)
	home._lay_branch(walk, store.plan, cove)
	return home if home._place_post(walk) else null


## All ways from [param from], the easiest first: around water and along no walls, and a little
## crooked.
static func _find_ways(walk: Walk, from: Vector2i) -> void:
	var land := walk.land
	var n := land.side * land.side
	walk.steps.resize(n)
	walk.steps.fill(-1)
	walk.came.resize(n)
	walk.came.fill(-1)
	var cost := PackedInt32Array()
	cost.resize(n)
	cost.fill(1 << 30)
	# One list per cost, since no step costs much.
	const LISTS := 32
	var open: Array[PackedInt32Array] = []
	for _i: int in LISTS:
		open.append(PackedInt32Array())
	var start := from.y * land.side + from.x
	cost[start] = 0
	walk.steps[start] = 0
	open[0].append(start)
	var now := 0
	var idle := 0
	while idle < LISTS:
		var list := open[now % LISTS]
		if list.is_empty():
			idle += 1
			now += 1
			continue
		idle = 0
		open[now % LISTS] = PackedInt32Array()
		for i: int in list:
			if cost[i] != now:
				continue
			var x := i % land.side
			var y := i / land.side
			if x < 2 or y < 2 or x > land.side - 3 or y > land.side - 3:
				continue
			for d: Vector2i in SIDES:
				var j := i + d.y * land.side + d.x
				if land.open[j] == 0 or land.hard[j] == 1:
					continue
				var by := 2 + absi(hash([land.corner, (x + d.x) / 5, (y + d.y) / 5])) % 4 + land.water[j] * 16
				for side: Vector2i in SIDES:
					by += 1 - land.open[j + side.y * land.side + side.x]
				if now + by < cost[j]:
					cost[j] = now + by
					walk.steps[j] = walk.steps[i] + 1
					walk.came[j] = i
					open[(now + by) % LISTS].append(j)


static func _measure(walk: Walk) -> void:
	var land := walk.land
	walk.run.resize(land.side * land.side)
	for i: int in range(land.side * land.side - 1, -1, -1):
		if walk.steps[i] < 0 or land.water[i] == 1:
			continue
		var next := i + 1
		var on := i % land.side < land.side - 1 and walk.run[next] > 0 and land.tier[next] == land.tier[i]
		walk.run[i] = 1 + (walk.run[next] if on else 0)


## Where a yard fits: lower left cells.
static func _yards(walk: Walk) -> Array[Vector2i]:
	var land := walk.land
	var out: Array[Vector2i] = []
	for y: int in range(1, land.side - YARD.y, 2):
		for x: int in range(1, land.side - YARD.x, 2):
			var fits := true
			for dy: int in YARD.y:
				var i := (y + dy) * land.side + x
				if walk.run[i] < YARD.x or land.tier[i] != land.tier[y * land.side + x]:
					fits = false
					break
			if fits:
				out.append(Vector2i(x, y))
	return out


## The cell of the yard at [param at] that is the shortest way from the start.
static func _nearest_edge(walk: Walk, at: Vector2i) -> Vector2i:
	var best := at
	var least := 1 << 30
	for x: int in range(2, YARD.x - 2):
		for y: int in [0, YARD.y - 1]:
			var c := at + Vector2i(x, y)
			var n := walk.steps[c.y * walk.land.side + c.x]
			if n < least:
				least = n
				best = c
	for y: int in range(2, YARD.y - 2):
		for x: int in [0, YARD.x - 1]:
			var c := at + Vector2i(x, y)
			var n := walk.steps[c.y * walk.land.side + c.x]
			if n < least:
				least = n
				best = c
	return best


func _pick_yard(walk: Walk, yards: Array[Vector2i]) -> bool:
	var best := INF
	for at: Vector2i in yards:
		var edge := _nearest_edge(walk, at)
		var n := walk.steps[edge.y * walk.land.side + edge.x]
		if n < SHORTEST or n > LONGEST:
			continue
		var cost := absf(n - ROAD)
		if cost < best:
			best = cost
			yard = at + walk.land.corner
	return best < INF


## MAX if there is no room for them near the home.
func _pick_near_ruins(walk: Walk, yards: Array[Vector2i]) -> void:
	var middle := Vector2.ONE * (walk.land.side / 2.0)
	var home := Vector2(yard - walk.land.corner)
	var best := INF
	ruins = Vector2i.MAX
	for at: Vector2i in yards:
		var far := Vector2(at).distance_to(home)
		if far < RUINS_NEAREST or (Vector2(at) + Vector2(YARD) / 2.0).distance_to(middle) < RUINS_NEAREST:
			continue
		var cost := absf(far - RUINS_NEAR)
		if cost < best:
			best = cost
			ruins = at + walk.land.corner


## Puts the ruins about as far off as [constant RUINS] in the zone of the home, if there is a place one can walk to.
func _move_ruins_away(store: LandStore) -> bool:
	var tried: Array[Vector2i] = []
	for middle: Vector2i in _far_places(store.plan):
		if tried.any(func(t: Vector2i) -> bool: return Vector2(t).distance_to(middle) < LOOKS):
			continue
		tried.append(middle)
		var at := _yard_near(store, middle, store.plan.zone_at(yard_area().get_center() / store.plan.cell_tiles))
		var way: Array[Vector2i] = []
		if at != Vector2i.MAX:
			way = way_on_foot(store, road[-1], at + YARD / 2, DETOUR)
		if not way.is_empty():
			ruins = at
			way = cut_corners(store, way)
			for i: int in range(WAY_FROM, way.size() - WAY_FROM, WAY_STEP):
				stops.append(way[i])
			return true
		if tried.size() >= TRIES:
			return false
	return false


## The middles of the plan's cells the ruins could be in, the best first: well inside the zone of the home, away from
## the beach and from whatever else is planned there.
func _far_places(plan: WorldPlan) -> Array[Vector2i]:
	var home := yard_area().get_center()
	var from := home / plan.cell_tiles
	var id := plan.zone_at(from)
	var most := ceili(RUINS * 1.4 / plan.cell_tiles)
	var walkable := plan.walkable_cells()
	var found: Array[Vector3i] = []
	for y: int in range(from.y - most, from.y + most + 1):
		for x: int in range(from.x - most, from.x + most + 1):
			var cell := Vector2i(x, y)
			var tile := plan.tile_of(cell)
			var far := Vector2(tile).distance_to(home)
			if far < RUINS_LEAST or far > RUINS * 1.4 or Vector2(tile).distance_to(road[0]) < RUINS_LEAST or not _is_inside(plan, walkable, cell, id):
				continue
			if plan.features.any(func(f: WorldPlan.Placed) -> bool: return Vector2(f.cell).distance_to(cell) * plan.cell_tiles < LOOKS * 2.0):
				continue
			found.append(Vector3i(roundi(absf(far - RUINS)), x, y))
	found.sort()
	var out: Array[Vector2i] = []
	for f: Vector3i in found:
		out.append(plan.tile_of(Vector2i(f.y, f.z)))
	return out


## Are [param cell] and those around it dry land of zone [param id]?
static func _is_inside(plan: WorldPlan, walkable: PackedByteArray, cell: Vector2i, id: int) -> bool:
	for d: Vector2i in Terrain.N8 + [Vector2i.ZERO]:
		if plan.zone_at(cell + d) != id or walkable[plan.index(cell + d)] == 0:
			return false
	return true


## The upper left tile of the level, dry room in zone [param id] nearest to [param middle], or MAX.
static func _yard_near(store: LandStore, middle: Vector2i, id: int) -> Vector2i:
	var walk := Walk.new()
	walk.land = DungeonSite.Around.new(store, middle - Vector2i.ONE * LOOKS, LOOKS * 2 + 1)
	var land := walk.land
	var start := Vector2i(-1, -1)
	for i: int in land.open.size():
		var c := Vector2i(i % land.side, i / land.side)
		if land.open[i] == 1 and land.water[i] == 0 and land.hard[i] == 0 and (start.x < 0 or c.distance_squared_to(Vector2i.ONE * LOOKS) < start.distance_squared_to(Vector2i.ONE * LOOKS)):
			start = c
	if start.x < 0:
		return Vector2i.MAX
	_find_ways(walk, start)
	_measure(walk)
	var best := Vector2i.MAX
	var least := INF
	for at: Vector2i in _yards(walk):
		var corners: Array[Vector2i] = [at, at + YARD, at + Vector2i(YARD.x, 0), at + Vector2i(0, YARD.y)]
		if corners.any(func(c: Vector2i) -> bool: return store.plan.zone_at((c + land.corner) / store.plan.cell_tiles) != id):
			continue
		var far := (Vector2(at) + Vector2(YARD) / 2.0).distance_to(Vector2.ONE * LOOKS)
		if far < least:
			least = far
			best = at + land.corner
	return best


## The tiles from [param from] to [param to] on foot, not swimming; empty if there is no way at most
## [param longer] times as long as straight. Looks only at the land along the way, since making land takes time.
static func way_on_foot(store: LandStore, from: Vector2i, to: Vector2i, longer: float) -> Array[Vector2i]:
	var straight := absi(to.x - from.x) + absi(to.y - from.y)
	var most := int(straight * longer)
	var steps: Dictionary[Vector2i, int] = {from: 0}
	var came: Dictionary[Vector2i, Vector2i] = {}
	var way: Array[Vector2i] = []
	# One list per guessed length; a guess never gets shorter along the way.
	var lists: Array[Array] = []
	lists.resize(most + 3)
	lists[straight].append(from)
	for guess: int in range(straight, most + 1):
		while not lists[guess].is_empty():
			var c: Vector2i = lists[guess].pop_back()
			var n := steps[c]
			if c == to:
				while c != from:
					way.append(c)
					c = came[c]
				way.append(from)
				way.reverse()
				return way
			if n + absi(to.x - c.x) + absi(to.y - c.y) != guess:
				continue
			for d: Vector2i in SIDES:
				var next := c + d
				if not _is_dry(store, next) or steps.get(next, 1 << 30) <= n + 1:
					continue
				steps[next] = n + 1
				came[next] = c
				var total := n + 1 + absi(to.x - next.x) + absi(to.y - next.y)
				if total <= most:
					lists[total].append(next)
	return way


static func _is_dry(store: LandStore, tile: Vector2i) -> bool:
	const S := LandChunk.SIZE
	var chunk := store.chunk(LandChunk.of_tile(tile))
	var i := posmod(tile.y, S) * S + posmod(tile.x, S)
	var ground := store.terrain.grounds[chunk.ground[i]]
	return chunk.solid[i] == 0 and not ground.swim and not ground.mire


## [param way] as somebody walks it: straight on wherever nothing is in between.
static func cut_corners(store: LandStore, way: Array[Vector2i]) -> Array[Vector2i]:
	const STEP := 8
	var out := way
	for _pass: int in 4:
		var before := _length(out)
		var i := 0
		while i < out.size() - STEP:
			var j := out.size() - 1
			while j >= i + STEP:
				# Only where it saves something.
				if _length(out.slice(i, j + 1)) > Vector2(out[i]).distance_to(out[j]) + 1.0 and _is_open_line(store, out[i], out[j]):
					var shorter := out.slice(0, i + 1)
					shorter.append_array(_line(out[i], out[j]))
					shorter.append_array(out.slice(j + 1))
					out = shorter
					break
				j -= STEP
			i += STEP
		if _length(out) > before - 1.0:
			break
	return out


static func _length(way: Array[Vector2i]) -> float:
	var sum := 0.0
	for i: int in way.size() - 1:
		sum += Vector2(way[i]).distance_to(way[i + 1])
	return sum


## The tiles from [param from] to [param to] in a straight line, without the first.
static func _line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := maxi(absi(to.x - from.x), absi(to.y - from.y))
	for i: int in range(1, n + 1):
		out.append(Vector2i(Vector2(from).lerp(to, float(i) / n).round()))
	return out


## Nothing in between but a tree here and there, which one steps around.
static func _is_open_line(store: LandStore, from: Vector2i, to: Vector2i) -> bool:
	const TREE := 2
	var blocked := 0
	for t: Vector2i in _line(from, to):
		blocked = 0 if _is_dry(store, t) else blocked + 1
		if blocked > TREE:
			return false
	return true


## Finds room for the hunter's camp near the middle of the way to the ruins, clear of everything else there is. Worlds
## from before it was built get one, too.
func find_camp(store: LandStore) -> void:
	knows_camp = true
	var spots: Array[Vector2i] = _spots().duplicate()
	var middle := spots[spots.size() / 2] if not spots.is_empty() else (yard_area().get_center() + ruins_area().get_center()) / 2
	for reach: int in CAMP_LOOKS:
		camp = _room_near(store, middle, reach, CAMP, 4)
		if has_camp():
			return
	# No room there: anywhere else on the way, as near to its middle as possible.
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(middle) < b.distance_squared_to(middle))
	for spot: Vector2i in spots:
		camp = _room_near(store, spot, CAMP_LOOKS[-1], CAMP, 4) if spot != middle else Vector2i.MAX
		if has_camp():
			return


## Finds room for the hunter and the frozen cart beside [param great], the road to the first big town. Worlds from before
## they were there get them, too.
func find_road_stops(store: LandStore, great: PackedVector2Array) -> void:
	knows_road = true
	if great.size() < 2:
		return
	# From the signpost, or from the neighbor's home, which may lie farther along: most leave from there.
	var from := maxf(RoadSigns._nearest(great, Vector2(branch[-1] if not branch.is_empty() else road[-1])), RoadSigns._nearest(great, Vector2(yard_area().get_center())))
	var left := RoadSigns._length(great) - BEFORE_TOWN - from
	road_camp = _beside(store, great, from, left, ROAD_CAMP, CAMP, store.scenery.scenes["hunter_camp"].hero)
	road_cart = _beside(store, great, from, left, ROAD_CART, CART, store.scenery.scenes["frozen_cart"].hero)


## Where the carter's ox is: in a clearing off the road, among trees if there are any, and not too long a walk from the cart.
func find_ox(store: LandStore) -> void:
	knows_ox = true
	if not has_cart():
		return
	var from: Vector2i = road_cart + (store.scenery.scenes["frozen_cart"] as SceneryDef.Scene).hero
	var options: Array[Vector3i] = []
	for k: int in OX_FAR.size():
		for turn: int in OX_TURNS:
			var spot := from + Vector2i((Vector2.RIGHT.rotated(TAU * turn / OX_TURNS) * OX_FAR[k]).round())
			if not store.has_road_by(spot, OX_LOOKS):
				options.append(Vector3i(k * 4 - _trees_near(store, spot), spot.x, spot.y))
	options.sort()
	for o: Vector3i in options:
		var found := _room_near(store, Vector2i(o.y, o.z), OX_LOOKS, GROVE, OX_OFF_ROAD)
		if found != Vector2i.MAX and not way_on_foot(store, from + Vector2i(0, -2), found + GROVE / 2, OX_DETOUR).is_empty():
			ox_grove = found
			return


static func _trees_near(store: LandStore, tile: Vector2i) -> int:
	const S := LandChunk.SIZE
	var n := 0
	for y: int in range(-9, 10):
		for x: int in range(-9, 10):
			var t := tile + Vector2i(x, y)
			n += 1 if store.chunk(LandChunk.of_tile(t)).trees[posmod(t.y, S) * S + posmod(t.x, S)] != 0 else 0
	return n


func _beside(store: LandStore, great: PackedVector2Array, from: float, left: float, far: Array[float], size: Vector2i, who: Vector2i) -> Vector2i:
	var hidden := Vector2i.MAX
	for reach: int in ROAD_LOOKS:
		for on: float in ROAD_TRIES:
			var at := clampf(left * far[0], far[1], far[2]) + on
			if at > left:
				continue
			var found := _room_near(store, Vector2i(RoadSigns._along(great, from + at)), reach, size, 1, who, 2)
			if found == Vector2i.MAX:
				continue
			if sees_from(great, from + at, found + who):
				return found
			if hidden == Vector2i.MAX:
				hidden = found
	return hidden


## Does [param who] come into view (see [constant ROAD_SIGHT]) somewhere near [param along] the road?
static func sees_from(great: PackedVector2Array, along: float, who: Vector2i) -> bool:
	for k: int in range(-20, 21):
		var off := (RoadSigns._along(great, along + k) - Vector2(who)).abs()
		if off.x <= ROAD_SIGHT.x and off.y <= ROAD_SIGHT.y:
			return true
	return false


## The lower left tile of [param size] free tiles as near to [param middle] as possible, with no road so close to them, or MAX.
## If [param who] is given, that tile of them is to be near, and up and down counts so many times.
func _room_near(store: LandStore, middle: Vector2i, reach: int, size: Vector2i, off_road: int, who: Vector2i = size / 2, up: int = 1) -> Vector2i:
	var room := size + Vector2i.ONE * CAMP_ROOM * 2
	var land := DungeonSite.Around.new(store, middle - Vector2i.ONE * reach - room / 2, reach * 2 + room.x)
	var options: Array[Vector3i] = []
	for y: int in land.side - room.y:
		for x: int in land.side - room.x:
			var off := Vector2i(x, y) + who - size / 2 - Vector2i.ONE * reach
			options.append(Vector3i(Vector2i(off.x, off.y * up).length_squared(), x, y))
	options.sort()
	var cove := store.start_cove()
	for o: Vector3i in options:
		if not _is_level(land, Vector2i(o.y, o.z), room):
			continue
		var at := land.corner + Vector2i(o.y, o.z) + Vector2i.ONE * CAMP_ROOM
		var area := Rect2i(at, size).grow(off_road)
		if reserves(area) or (cove != null and cove.area().intersects(area)):
			continue
		if not store.towns_in(area).is_empty() or not store.dungeons_in(area).is_empty() or not store.waypoints_in(area).is_empty() or _has_road(store, area):
			continue
		if not way_on_foot(store, middle, at + size / 2, 3.0).is_empty() or middle == at + size / 2:
			return at
	return Vector2i.MAX


static func _has_road(store: LandStore, area: Rect2i) -> bool:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if store.has_road_by(Vector2i(x, y), 0.0):
				return true
	return false


static func _is_level(land: DungeonSite.Around, at: Vector2i, room: Vector2i) -> bool:
	var tier := land.tier[at.y * land.side + at.x]
	for y: int in room.y:
		for x: int in room.x:
			var i := (at.y + y) * land.side + at.x + x
			if land.open[i] == 0 or land.water[i] == 1 or land.hard[i] == 1 or land.tier[i] != tier:
				return false
	return true


func _lay_road(walk: Walk) -> void:
	var land := walk.land
	var end := _nearest_edge(walk, yard - land.corner)
	var way: Array[Vector2i] = []
	var i := end.y * land.side + end.x
	while i >= 0:
		way.append(Vector2i(i % land.side, i / land.side) + land.corner)
		i = walk.came[i]
	way.reverse()
	for tile: Vector2i in way:
		road.append(tile)
		if yard_area().has_point(tile):
			break


## Joins the road to the first big town, at its nearest point outside the cove.
func _lay_branch(walk: Walk, plan: WorldPlan, cove: Cove) -> void:
	var land := walk.land
	var great := plan.road_to(plan.first_town(plan.people))
	var best := -1
	for k: int in great.size() - 1:
		var from := plan.tile_of(plan.cell_at(great[k]))
		var to := plan.tile_of(plan.cell_at(great[k + 1]))
		for t: Vector2i in Geometry2D.bresenham_line(from, to):
			var c := t - land.corner
			if c.x < 0 or c.y < 0 or c.x >= land.side or c.y >= land.side or (cove != null and cove.area().grow(4).has_point(t)):
				continue
			var i := c.y * land.side + c.x
			if walk.steps[i] >= 0 and (best < 0 or walk.steps[i] < walk.steps[best]):
				best = i
	var there: Dictionary[Vector2i, bool] = {}
	for t: Vector2i in road:
		there[t] = true
	while best >= 0:
		var tile := Vector2i(best % land.side, best / land.side) + land.corner
		if there.has(tile):
			break
		if not yard_area().has_point(tile):
			branch.append(tile)
		best = walk.came[best]


## The signpost stands beside the road where there is room to walk all around it.
func _place_post(walk: Walk) -> bool:
	var land := walk.land
	for k: int in mini(road.size(), SIGN_AT * 4):
		var at := road[mini(SIGN_AT + k, road.size() - 1)]
		for d: Vector2i in [Vector2i(-2, 0), Vector2i(3, 0), Vector2i(0, 3), Vector2i(0, -2)]:
			var c := at + d - land.corner
			var level := land.tier[(at.y - land.corner.y) * land.side + at.x - land.corner.x]
			var free := true
			for n: Vector2i in Terrain.N8 + [Vector2i.ZERO]:
				var j := (c.y + n.y) * land.side + c.x + n.x
				free = free and land.open[j] == 1 and land.water[j] == 0 and land.hard[j] == 0 and land.tier[j] == level
			if free and not _is_beside_road(at + d):
				post = at + d
				return true
	return false


## On the road itself (two tiles wide) or right where it goes on.
func _is_beside_road(tile: Vector2i) -> bool:
	for t: Vector2i in road + branch:
		if Rect2i(t, Vector2i(2, 2)).has_point(tile):
			return true
	return false


# ------------------------------------------------------------------ in play

## Builds up the home as [param to_kind], with what [param scenery] has for it. Do it before the land is used.
func arrange(to_kind: String, scenery: SceneryDef, homes: HomeDef) -> void:
	if kind == to_kind:
		return
	kind = to_kind
	props.clear()
	_patches.clear()
	_paved.clear()
	var scene: SceneryDef.Scene = scenery.scenes["home_" + kind]
	person = yard + scene.hero
	# Everybody has their own way to live in it.
	var layouts: Array[HomeDef.Layout] = homes.kinds[kind]
	house = HomeSite.build(layouts[absi(hash([yard, kind, "rooms"])) % layouts.size()], yard + scene.house)
	house.kind = kind
	var dens: Array[HomeDef.Layout] = homes.kinds["den"]
	den = HomeSite.build(dens[absi(hash([ruins, "den"])) % dens.size()], ruins + (scenery.scenes["ruins"] as SceneryDef.Scene).house)
	den.kind = "den"
	_arena = ruins + (scenery.scenes["ruins"] as SceneryDef.Scene).hero
	_furnish(yard, scene)
	_furnish(ruins, scenery.scenes["ruins"])
	if has_camp():
		var place: SceneryDef.Scene = scenery.scenes["hunter_camp"]
		hunter = camp + place.hero
		_furnish(camp, place)
	if has_road_camp():
		var place: SceneryDef.Scene = scenery.scenes["hunter_camp"]
		road_hunter = road_camp + place.hero
		_furnish(road_camp, place)
	if has_cart():
		var place: SceneryDef.Scene = scenery.scenes["frozen_cart"]
		carter = road_cart + place.hero
		cart = Rect2i(road_cart + Vector2i(place.items[0].at), place.items[0].prop.size)
		_furnish(road_cart, place)
	if has_ox():
		var place: SceneryDef.Scene = scenery.scenes["ox_grove"]
		ox = ox_grove + place.hero
		ox_foes = place.foes
		_furnish(ox_grove, place)
	var board := Scenery.Prop.new()
	board.def = scenery.by_id("signpost")
	board.at = Vector2(post)
	props.append(board)
	path = _path_in_yard()
	path.reverse()
	var all := road + branch + path
	for t: Vector2i in all:
		for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(0, 1), Vector2i.ONE]:
			_paved[t + d] = true


func _furnish(at: Vector2i, scene: SceneryDef.Scene) -> void:
	for item: SceneryDef.Item in scene.items:
		var p := Scenery.Prop.new()
		p.def = item.prop
		p.at = Vector2(at) + item.at
		props.append(p)
	for patch: SceneryDef.Patch in scene.patches:
		for y: int in scene.size.y:
			for x: int in scene.size.x:
				var off := (Vector2(x + 0.5, y + 0.5) - patch.at) / patch.reach
				var ragged := absi(hash([at, x / 2, y / 2])) % 4 * 0.06
				if (maxf(absf(off.x), absf(off.y)) < 1.0) if patch.square else (off.length() < 1.0 - ragged):
					_patches[at + Vector2i(x, y)] = patch.ground


## From the end of the road to in front of whoever lives there, around what stands about.
func _path_in_yard() -> Array[Vector2i]:
	var blocked: Dictionary[Vector2i, bool] = {person: true}
	for c: Vector2i in FortPlan._of(house.area().grow_individual(1, 1, 0, 0)):
		blocked[c] = true
	for p: Scenery.Prop in props:
		for c: Vector2i in p.cells():
			for d: Vector2i in [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
				blocked[c + d] = true
	var goal := person + Vector2i(0, -2)
	var came: Dictionary[Vector2i, Vector2i] = {road[-1]: road[-1]}
	var queue: Array[Vector2i] = [road[-1]]
	var k := 0
	while k < queue.size() and not came.has(goal):
		for d: Vector2i in SIDES:
			var c := queue[k] + d
			if yard_area().has_point(c) and not came.has(c) and not blocked.has(c):
				came[c] = queue[k]
				queue.append(c)
		k += 1
	var out: Array[Vector2i] = []
	var at := goal if came.has(goal) else road[-1]
	while at != road[-1]:
		out.append(at)
		at = came[at]
	return out


## Puts it into a window on the land. [param growing]: see [method Cove.stamp].
func stamp(window: DungeonMap, growing: PackedByteArray) -> void:
	var room := Rect2i(window.origin, Vector2i(window.width, window.height))
	var def := window.terrain
	for area: Rect2i in [yard_area(), ruins_area()] + places():
		if not area.intersects(room):
			continue
		for y: int in area.size.y:
			for x: int in area.size.x:
				var tile := area.position + Vector2i(x, y)
				if not room.has_point(tile):
					continue
				var c := tile - window.origin
				var i := c.y * window.width + c.x
				window.rise[i] = 0
				growing[i] = 0
				if _patches.has(tile):
					window.ground[i] = def.ground_index(_patches[tile])
	house.stamp(window)
	den.stamp(window)
	var trail := def.ground_index("road")
	for t: Vector2i in _paved:
		if not room.has_point(t):
			continue
		var c := t - window.origin
		var i := c.y * window.width + c.x
		var g := def.grounds[window.ground[i]]
		if window._solid[i] == 1 or house.holds(t) or g.wade or g.id.begins_with("ramp"):
			continue
		window.ground[i] = trail
		# Nothing on it or hanging over it.
		for dy: int in range(-2, 2):
			for dx: int in range(-1, 2):
				if room.has_point(t + Vector2i(dx, dy)):
					growing[i + dy * window.width + dx] = 0
	for d: Vector2i in Terrain.N8 + [Vector2i.ZERO, Vector2i(0, -2), Vector2i(1, -2), Vector2i(-1, -2)]:
		if room.has_point(post + d):
			growing[(post.y + d.y - window.origin.y) * window.width + post.x + d.x - window.origin.x] = 0


# ------------------------------------------------------------------ storage

func to_bytes() -> PackedByteArray:
	return var_to_bytes([FORMAT, yard, ruins, _packed(road), post, _packed(branch), _packed(stops), camp if knows_camp else null, [road_camp, road_cart] if knows_road else null, ox_grove if knows_ox else null])


static func _packed(tiles: Array[Vector2i]) -> PackedVector2Array:
	return PackedVector2Array(tiles.map(func(t: Vector2i) -> Vector2: return Vector2(t)))


## Null if [param bytes] isn't one.
static func from_bytes(bytes: PackedByteArray) -> Homestead:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Array or (stored as Array).size() < 5 or int((stored as Array)[0]) != FORMAT:
		return null
	var d: Array = stored
	var h := Homestead.new()
	h.yard = d[1]
	h.ruins = d[2]
	for t: Vector2 in d[3] as PackedVector2Array:
		h.road.append(Vector2i(t))
	h.post = d[4]
	# Homes from before there were towns have none.
	if d.size() > 5:
		for t: Vector2 in d[5] as PackedVector2Array:
			h.branch.append(Vector2i(t))
	# Nor do those from before the slow animals have stops.
	if d.size() > 6:
		for t: Vector2 in d[6] as PackedVector2Array:
			h.stops.append(Vector2i(t))
	# Nor do those from before there was a hunter know where the camp is.
	if d.size() > 7 and d[7] is Vector2i:
		h.camp = d[7]
		h.knows_camp = true
	if d.size() > 8 and d[8] is Array:
		h.road_camp = d[8][0]
		h.road_cart = d[8][1]
		h.knows_road = true
	if d.size() > 9 and d[9] is Vector2i:
		h.ox_grove = d[9]
		h.knows_ox = true
	return h if not h.road.is_empty() else null
