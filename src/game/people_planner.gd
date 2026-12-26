class_name PeoplePlanner
extends RefCounted
## Gives each people of [member WorldDef.peoples] land of its own in a [WorldPlan]: zones in one
## piece, from a stretch of coast inland, with plenty that nobody owns in between. Then picks where
## their towns and capital are to stand, and lays roads: from the beach their heroes start on to
## the first town, from town to town within their land, from people to people, and to what lies in nobody's land. It has its own dice, so the land itself doesn't depend on it.

## How much each thing counts when they pick the next zone to claim.
const ROUND := 2.5
const TOWN_ROOM := 0.8
const TOO_CLOSE := 3.0
const CHANCE := 0.6
## All of them together never claim more than this.
const MOST := 0.65
## Tiles kept clear around a town's site: of water, borders and rivers, and level.
const CLEAR := 8
## What a road costs per cell: walking, more through a river, by how steep it is, and at random, so
## that it winds a little.
const STEP := 10
const FORD := 70
const CLIMB := 500.0
const WINDING := 9
## Within so many cells of a dungeon or fort it costs this much more.
const AROUND := 4
const DETOUR := 150
## So much more it costs a people's own road per cell to leave their land.
const ABROAD := 90
## So much more the roads from people to people, and those to what lies in nobody's land, cost per cell in anybody's.
const OWNED := 40
## Those end so many cells from there (a fort is large).
const SHORT_OF := 2
const SHORT_OF_FORT := 3
## Roads branch off at least so many cells from a town and from where a hero starts.
const BRANCH_FROM_TOWN := 7
const BRANCH_FROM_START := 16
## Shorter ones (cells) than that aren't worth laying.
const SHORTEST := 3

## A search for the easiest way ([method _way]) as far as it got.
class Search:
	extends RefCounted
	var came: PackedInt32Array = []
	var cost: PackedInt32Array = []
	var done: PackedByteArray = []
	var queue: WorldPlanner.CostQueue = WorldPlanner.CostQueue.new()


## People -> the zone their heroes start in.
var homes: Dictionary[String, int] = {}
var _plan: WorldPlan
var _def: WorldDef
var _share: float
var _dice: RandomNumberGenerator = RandomNumberGenerator.new()
## Zone -> { zone beside it -> how many cells long their border is }.
var _beside: Array[Dictionary] = []
## Zone -> the cells a town has room on.
var _rooms: Array[PackedInt32Array] = []
## Cells roads keep away from if they can, for all of the plan's features and so many of its roads.
var _crowded: PackedByteArray = []
var _crowded_roads: int = 0
## Cells in the room of a town.
var _built: PackedByteArray = []


func _init(plan: WorldPlan, def: WorldDef, share: float) -> void:
	_plan = plan
	_def = def
	_share = share
	_dice.seed = hash([plan.world_seed, "peoples"])


## Whoever owns land claims it. [param beaches]: per zone, where one can wash ashore.
func claim(beaches: Array[PackedInt32Array]) -> void:
	if _share <= 0.0 or _def.peoples.is_empty():
		return
	_find_borders()
	_find_rooms()
	_pick_homes(beaches)
	var goal := maxi(1, roundi(_share * _plan.zones.size()))
	var most := roundi(MOST * _plan.zones.size())
	var claimed := homes.size()
	var active: Array[String] = homes.keys()
	while not active.is_empty() and claimed < most:
		for id: String in active.duplicate():
			# Whoever has too few places for their towns goes on.
			if _size(id) >= goal and _towns_possible(id) >= _def.territories.towns.y + 1:
				active.erase(id)
				continue
			var next := _next_zone(id)
			if next < 0 or claimed >= most:
				active.erase(id)
				continue
			_plan.zones[next].people = id
			claimed += 1


func _find_borders() -> void:
	for z: int in _plan.zones.size():
		_beside.append({})
	for i: int in _plan.zone.size():
		var c := _plan.cell_at(i)
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var a := _plan.zone[i]
			var b := _plan.zone_at(c + d)
			if a >= 0 and b >= 0 and a != b:
				_beside[a][b] = int(_beside[a].get(b, 0)) + 1
				_beside[b][a] = int(_beside[b].get(a, 0)) + 1


## Where a town would have level, dry room: far enough from water, mountains and zone borders.
func _find_rooms() -> void:
	var n := _plan.size
	for z: int in _plan.zones.size():
		_rooms.append(PackedInt32Array())
	# Cells to the nearest one that is in the way, in two sweeps.
	var far := PackedInt32Array()
	far.resize(n * n)
	for i: int in n * n:
		var z := _plan.zone[i]
		var x := i % n
		var free := z >= 0 and x > 0 and x < n - 1 and i >= n and i < n * n - n and _plan.kind[i] >= WorldPlan.HILL and not _plan.has_river(i)
		far[i] = n if free and _plan.zone[i - 1] == z and _plan.zone[i + 1] == z and _plan.zone[i - n] == z and _plan.zone[i + n] == z else 0
	for i: int in n * n:
		if far[i] > 0:
			far[i] = mini(far[i], 1 + mini(mini(far[i - 1], far[i - n]), mini(far[i - n - 1], far[i - n + 1])))
	var half := ceili((maxi(_def.territories.site.x, _def.territories.site.y) / 2.0 + CLEAR) / _plan.cell_tiles)
	for i: int in range(n * n - 1, -1, -1):
		if far[i] == 0:
			continue
		far[i] = mini(far[i], 1 + mini(mini(far[i + 1], far[i + n]), mini(far[i + n + 1], far[i + n - 1])))
		if far[i] > half:
			_rooms[_plan.zone[i]].append(i)


## Could a town stand in zone [param z]?
func _is_for_towns(z: int) -> bool:
	return not _rooms[z].is_empty() and _def.territories.town_lands.has(_def.lands[_plan.zones[z].land].id)


## Everybody starts on the coast, as far apart as can be: the best of some tries.
func _pick_homes(beaches: Array[PackedInt32Array]) -> void:
	var coast: Array[int] = []
	var other: Array[int] = []
	for z: int in _plan.zones.size():
		if beaches[z].size() >= 3 and _plan.zones[z].land == _def.land_index(_def.start_land):
			coast.append(z)
		elif not beaches[z].is_empty():
			other.append(z)
	if coast.size() < _def.peoples.size():
		coast.append_array(other)
	var best: Array[int] = []
	var best_apart := -1.0
	for attempt: int in 40:
		WorldPlanner._shuffle(coast, _dice)
		var picked := coast.slice(0, _def.peoples.size())
		var apart := INF
		for a: int in picked.size():
			for b: int in a:
				apart = minf(apart, Vector2(_plan.zones[picked[a]].center).distance_to(_plan.zones[picked[b]].center))
		if apart > best_apart:
			best_apart = apart
			best = picked
	for k: int in _def.peoples.size():
		# With too little coast somebody has no land, but still a start.
		homes[_def.peoples[k].id] = best[k] if k < best.size() else WorldPlan.NO_ZONE
		if k < best.size():
			_plan.zones[best[k]].people = _def.peoples[k].id


func _size(id: String) -> int:
	return _plan.zones.filter(func(z: WorldPlan.Zone) -> bool: return z.people == id).size()


func _towns_possible(id: String) -> int:
	var count := 0
	for z: int in _plan.zones.size():
		if _plan.zones[z].people == id and z != homes[id] and _is_for_towns(z):
			count += 1
	return count


## The free zone beside the land of [param id] that suits them best, or -1.
func _next_zone(id: String) -> int:
	var likes := _def.people(id).likes
	var best := -1
	var best_worth := -INF
	for z: int in _plan.zones.size():
		if _plan.zones[z].people != "":
			continue
		var mine := 0
		var all := 0
		var close := false
		for other: int in _beside[z]:
			all += int(_beside[z][other])
			if _plan.zones[other].people == id:
				mine += int(_beside[z][other])
			elif _plan.zones[other].people != "":
				close = true
		if mine == 0:
			continue
		# In a lump rather than a string, and not right beside the others.
		var worth := ROUND * mine / all + float(likes.get(_def.lands[_plan.zones[z].land].id, 0.0)) + _dice.randf() * CHANCE
		worth += TOWN_ROOM if _is_for_towns(z) else 0.0
		worth -= TOO_CLOSE if close else 0.0
		if worth > best_worth:
			best_worth = worth
			best = z
	return best


# ------------------------------------------------------------------ towns

## The first town at the right distance from the beach, the capital in the farthest part of the
## land, the others spread out between. [param walks]: people -> steps from their start to each cell. [param kept]: 1 for
## each cell no town may reach into.
func place_towns(walks: Dictionary[String, PackedInt32Array], kept: PackedByteArray) -> void:
	_keep_off(kept)
	var names: Dictionary = {}
	for id: String in homes:
		var walk := walks[id]
		var free: Array[int] = []
		for z: int in _plan.zones.size():
			if _plan.zones[z].people == id and z != homes[id] and _is_for_towns(z):
				free.append(z)
		var want := _dice.randi_range(_def.territories.towns.x, _def.territories.towns.y)
		var first := _pick_first(free, walk)
		if first < 0:
			continue
		_found("town", id, first, names)
		free.erase(_plan.zone[first])
		var spots: Array[int] = [first]
		if not free.is_empty():
			free.sort_custom(func(a: int, b: int) -> bool: return walk[_plan.index(_plan.zones[a].center)] > walk[_plan.index(_plan.zones[b].center)])
			var capital := _pick_spot(_rooms[free[0]])
			_found("capital", id, capital, names)
			spots.append(capital)
			free.remove_at(0)
		while spots.size() < want + 1 and not free.is_empty():
			var best := free[0]
			var best_apart := -1.0
			for z: int in free:
				var apart := INF
				for i: int in spots:
					apart = minf(apart, Vector2(_plan.zones[z].center).distance_to(_plan.cell_at(i)))
				if apart > best_apart:
					best_apart = apart
					best = z
			var spot := _pick_spot(_rooms[best])
			_found("town", id, spot, names)
			spots.append(spot)
			free.erase(best)


func _keep_off(kept: PackedByteArray) -> void:
	var half := ceili((maxi(_def.territories.site.x, _def.territories.site.y) / 2.0 + CLEAR) / _plan.cell_tiles)
	var near: Dictionary[int, bool] = {}
	for i: int in kept.size():
		if kept[i] == 1:
			var c := _plan.cell_at(i)
			for y: int in range(maxi(0, c.y - half), mini(_plan.size, c.y + half + 1)):
				for x: int in range(maxi(0, c.x - half), mini(_plan.size, c.x + half + 1)):
					near[y * _plan.size + x] = true
	for z: int in _rooms.size():
		var free := PackedInt32Array()
		for room: int in _rooms[z]:
			if not near.has(room):
				free.append(room)
		_rooms[z] = free


## A cell in one of [param zones] that is as far on foot as the first town should be, or -1.
func _pick_first(zones: Array[int], walk: PackedInt32Array) -> int:
	var span := _def.territories.first_town / _plan.cell_tiles
	var best := PackedInt32Array()
	var least := INF
	for z: int in zones:
		for i: int in _rooms[z]:
			var off := maxf(0.0, maxf(span.x - walk[i], walk[i] - span.y))
			if off < least:
				least = off
				best.clear()
			if off == least:
				best.append(i)
	return _pick_spot(best) if not best.is_empty() else -1


## Of a few of [param cells] at random, the one on the most level land.
func _pick_spot(cells: PackedInt32Array) -> int:
	var best := -1
	var least := INF
	for attempt: int in 8:
		var i := cells[_dice.randi_range(0, cells.size() - 1)]
		var steep := 0.0
		for d: Vector2i in WorldPlanner.AROUND:
			steep += absf(_plan.height[_plan.index(_plan.cell_at(i) + d * 2)] - _plan.height[i])
		if steep < least:
			least = steep
			best = i
	return best


func _found(feature: String, id: String, cell: int, names: Dictionary) -> void:
	var words := _def.people(id).town_names
	var p := WorldPlan.Placed.new()
	p.feature = feature
	p.cell = _plan.cell_at(cell)
	p.zone = _plan.zone[cell]
	p.people = id
	p.site = _def.territories.site
	for attempt: int in 40:
		p.name = words.first[_dice.randi_range(0, words.first.size() - 1)] + words.second[_dice.randi_range(0, words.second.size() - 1)]
		if not names.has(p.name):
			break
	names[p.name] = true
	_plan.features.append(p)


# ------------------------------------------------------------------ roads

## From each people's beach to their first town, from town to town ([method join_towns]), and through nobody's land
## (David, Dec 26). Needs the passes.
func lay_roads() -> void:
	for id: String in homes:
		var town := _plan.first_town(id)
		if town == null:
			continue
		var road := _way(PackedInt32Array([_plan.index((_plan.origins[id] as WorldPlan.Origin).start)]), _ends_at([town]), id)
		if not road.is_empty():
			_plan.roads.append(road)
	for p: WorldDef.People in _def.peoples:
		_join(_towns().filter(func(f: WorldPlan.Placed) -> bool: return f.people == p.id), p.id)
	_join_peoples()
	join_towns()
	_lead_out()


func _towns() -> Array:
	return _plan.features.filter(func(f: WorldPlan.Placed) -> bool: return f.site != Vector2i.ZERO)


## A road from each people to each other one, through nobody's land as far as can be.
func _join_peoples() -> void:
	for a: int in _def.peoples.size():
		for b: int in a:
			var mine := _towns().filter(func(f: WorldPlan.Placed) -> bool: return f.people == _def.peoples[a].id)
			var theirs := _towns().filter(func(f: WorldPlan.Placed) -> bool: return f.people == _def.peoples[b].id)
			if mine.is_empty() or theirs.is_empty():
				continue
			var from := PackedInt32Array()
			for i: int in _reach(_plan.index((mine[0] as WorldPlan.Placed).cell), RoadNet.links_of(_plan.roads), _def.peoples[a].id):
				if _may_branch(i):
					from.append(i)
			var road := _way(from, _ends_at(theirs), "", true)
			if road.size() > SHORTEST:
				_plan.roads.append(road)


## Old roads that branch off to forts and dungeons in nobody's land ([member WorldDef.Territories.roads_to]), the
## nearest first.
func _lead_out() -> void:
	var ends: Dictionary[int, int] = {}
	# End -> the place it is by.
	var by: Dictionary[int, int] = {}
	for k: int in _plan.features.size():
		var f := _plan.features[k]
		if f.site != Vector2i.ZERO or _plan.owner_at(_plan.index(f.cell)) != "" or _dice.randf() >= _def.territories.roads_to.get(f.feature, 0.0):
			continue
		var off := SHORT_OF_FORT if f.feature == "fort" else SHORT_OF
		for y: int in range(-off, off + 1):
			for x: int in range(-off, off + 1):
				var c := f.cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == off and Rect2i(0, 0, _plan.size, _plan.size).has_point(c) and _plan.is_dry(_plan.index(c)):
					ends[_plan.index(c)] = -1
					by[_plan.index(c)] = k
	var from := PackedInt32Array()
	var on: Dictionary[int, bool] = {}
	for road: PackedInt32Array in _plan.roads:
		for i: int in road:
			if not on.has(i) and _may_branch(i):
				from.append(i)
			on[i] = true
	var search := Search.new()
	while not ends.is_empty():
		var road := _way(from, ends, "", true, search)
		if road.is_empty():
			return
		from = PackedInt32Array()
		var there := by[road[-1]]
		if road.size() > SHORTEST:
			_plan.roads.append(road)
			for i: int in road.slice(1):
				if _may_branch(i):
					from.append(i)
		for i: int in ends.keys():
			if by[i] == there:
				ends.erase(i)


## Joins every town to the others by road (David, Dec 25): first those of each people with one another, on roads that
## never touch another people's land (David, Dec 26), then the peoples. What is joined already stays as it is.
## True if there are new roads.
func join_towns() -> bool:
	var before := _plan.roads.size()
	var towns := _towns()
	for p: WorldDef.People in _def.peoples:
		_join(towns.filter(func(f: WorldPlan.Placed) -> bool: return f.people == p.id), p.id)
	_join(towns, "")
	return _plan.roads.size() > before


## Joins [param towns] one after the other: whichever is easiest to get to from the roads there are, so that new
## ones branch off from them. [param id]: only by ways that keep out of the land of all other peoples ("" = any).
func _join(towns: Array, id: String) -> void:
	if towns.is_empty():
		return
	var links := RoadNet.links_of(_plan.roads)
	while true:
		var net := _reach(_plan.index((towns[0] as WorldPlan.Placed).cell), links, id)
		var joined := towns.filter(func(f: WorldPlan.Placed) -> bool: return net.has(_plan.index(f.cell)))
		var left := towns.filter(func(f: WorldPlan.Placed) -> bool: return not net.has(_plan.index(f.cell)))
		if left.is_empty():
			return
		var from := PackedInt32Array()
		for f: WorldPlan.Placed in joined:
			from.append_array(_free_sides(f))
		for i: int in net:
			if _may_branch(i):
				from.append(i)
		var road := _way(from, _ends_at(left), id)
		if road.is_empty():
			return
		for f: WorldPlan.Placed in joined:
			if _sides_of(f).has(road[0]):
				road.insert(0, _plan.index(f.cell))
				break
		_plan.roads.append(road)
		RoadNet.link(road, links)


## Every cell the roads ([param links]) lead to from cell [param from], as in [method _join].
func _reach(from: int, links: Dictionary[int, PackedInt32Array], id: String) -> Dictionary[int, bool]:
	var net: Dictionary[int, bool] = {from: true}
	var open := PackedInt32Array([from])
	while not open.is_empty():
		var i := open[-1]
		open.remove_at(open.size() - 1)
		for j: int in links.get(i, PackedInt32Array()):
			if not net.has(j) and not _is_foreign(j, id):
				net[j] = true
				open.append(j)
	return net


## Where a road to one of [param towns] can end: straight out from the middle of a side -> the town's own cell.
func _ends_at(towns: Array) -> Dictionary[int, int]:
	var ends: Dictionary[int, int] = {}
	for town: WorldPlan.Placed in towns:
		for i: int in _free_sides(town):
			ends[i] = _plan.index(town.cell)
	return ends


## Does cell [param i] belong to another people than [param id]?
func _is_foreign(i: int, id: String) -> bool:
	return id != "" and _plan.owner_at(i) != "" and _plan.owner_at(i) != id


## May a road branch off from the one in cell [param i]? Not close to a town or to where somebody starts.
func _may_branch(i: int) -> bool:
	var c := _plan.cell_at(i)
	for f: WorldPlan.Placed in _plan.features:
		var off := (f.cell - c).abs()
		if f.site != Vector2i.ZERO and maxi(off.x, off.y) < BRANCH_FROM_TOWN:
			return false
	return not _by_a_start(c)


func _by_a_start(c: Vector2i) -> bool:
	for id: String in _plan.origins:
		if (_plan.origins[id] as WorldPlan.Origin).start.distance_to(c) < BRANCH_FROM_START:
			return true
	return false


## The sides of [param town] no road comes in at yet (all of them, if there is one at each).
func _free_sides(town: WorldPlan.Placed) -> PackedInt32Array:
	var free := PackedInt32Array()
	for i: int in _sides_of(town):
		if not _plan.roads.any(func(r: PackedInt32Array) -> bool: return r.has(i)):
			free.append(i)
	return free if not free.is_empty() else _sides_of(town)


## The cells straight out from the middle of each side of [param town].
func _sides_of(town: WorldPlan.Placed) -> PackedInt32Array:
	var half := _half(town)
	return PackedInt32Array(WorldPlanner.SIDES.map(func(d: Vector2i) -> int: return _plan.index(town.cell + d * half)))


func _half(town: WorldPlan.Placed) -> Vector2i:
	return Vector2i((Vector2(town.site) / 2.0 / _plan.cell_tiles).ceil())


## Brings [member _crowded] and [member _built] up to date.
func _mark_crowded() -> void:
	var n := _plan.size
	if _crowded.is_empty():
		_crowded.resize(n * n)
		_built.resize(n * n)
		for f: WorldPlan.Placed in _plan.features:
			if f.site != Vector2i.ZERO:
				var half := _half(f)
				for y: int in range(-half.y, half.y + 1):
					for x: int in range(-half.x, half.x + 1):
						_built[_plan.index(f.cell + Vector2i(x, y))] = 1
				continue
			_crowd(f.cell)
	# Not along a road there is already (close to a town, where none branches off), nor past somebody's first home.
	for road: PackedInt32Array in _plan.roads.slice(_crowded_roads):
		for i: int in road:
			_crowded[i] = 1
			if _by_a_start(_plan.cell_at(i)):
				_crowd(_plan.cell_at(i))
	_crowded_roads = _plan.roads.size()


func _crowd(c: Vector2i) -> void:
	for y: int in range(maxi(0, c.y - AROUND), mini(_plan.size, c.y + AROUND + 1)):
		for x: int in range(maxi(0, c.x - AROUND), mini(_plan.size, c.x + AROUND + 1)):
			_crowded[y * _plan.size + x] = 1


## The easiest way from one of [param from] to one of [param goals], and on to the cell that stands for (-1: none);
## empty if there is none. [param id]: for that people alone, so it goes around the land of all others, and through
## nobody's only if there is hardly another way ("" = for everybody). [param wild]: rather through nobody's.
## [param search]: goes on with that one, where [param from] are the cells that are new.
func _way(from: PackedInt32Array, goals: Dictionary[int, int], id: String, wild: bool = false, search: Search = null) -> PackedInt32Array:
	var n := _plan.size
	var ends: Dictionary[int, bool] = {}
	for i: int in goals:
		ends[i] = true
	for i: int in from:
		ends[i] = true
	var s := search if search != null else Search.new()
	if s.cost.is_empty():
		s.came.resize(n * n)
		s.cost.resize(n * n)
		s.cost.fill(1 << 30)
		s.done.resize(n * n)
	_mark_crowded()
	for i: int in from:
		s.cost[i] = 0
		s.came[i] = -1
		s.done[i] = 0
		s.queue.push(0, i)
	while true:
		var i := s.queue.pop()
		if i < 0:
			return PackedInt32Array()
		if s.done[i] == 1:
			continue
		if goals.has(i):
			# To go on from there.
			s.queue.push(s.cost[i], i)
			var road := PackedInt32Array([goals[i]] if goals[i] >= 0 else [])
			while i >= 0:
				road.append(i)
				i = s.came[i]
			road.reverse()
			return road
		s.done[i] = 1
		for d: Vector2i in WorldPlanner.SIDES:
			var c := _plan.cell_at(i) + d
			if c.x < 0 or c.y < 0 or c.x >= n or c.y >= n:
				continue
			var j := _plan.index(c)
			if (s.done[j] == 1 and s.cost[j] <= s.cost[i] + STEP) or not _plan.is_dry(j) or not _plan.is_open(i, j) or (_built[j] == 1 and not ends.has(j)) or _is_foreign(j, id):
				continue
			var by := (ABROAD if id != "" and _plan.owner_at(j) == "" else OWNED if wild and _plan.owner_at(j) != "" else 0) + STEP + absi(hash([_plan.world_seed, j])) % WINDING + int(absf(_plan.height[j] - _plan.height[i]) * CLIMB) + (FORD if _plan.has_river(j) else 0) + _crowded[j] * DETOUR
			if s.cost[i] + by < s.cost[j]:
				s.cost[j] = s.cost[i] + by
				s.came[j] = i
				s.done[j] = 0
				s.queue.push(s.cost[j], j)
	return PackedInt32Array()
