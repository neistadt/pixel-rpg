class_name BotGuide
extends RefCounted
## Where a bot walks when nobody bothers it: it is washed ashore, knows nothing of the land, and
## explores until it sees a way into a dungeon ([BotScout] says where to outdoors); there it looks for the stairs down, and on the
## deepest floor for the boss's door. What is too hard for now it leaves be ([BotPlan]). It only knows what the hero has seen ([WorldChart]), like
## someone looking at the screen and the map.

## This far off its way (tiles) the bot looks for a new one.
const STRAYED := 20
## How far ahead (tiles) it looks along a road that it follows.
const AHEAD := 14.0
## This near (tiles) it is back on it.
const ON_ROAD := 4
const T := GridPhysics.TILE
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
## Unknown rooms straight ahead are better than behind by this many tiles.
const KEEP_GOING := 8.0
## Grinds on this much ground around it (cells).
const GRIND_CELLS := 1500
## Gives up on getting to a place to grind at after this long (s).
const GRIND_LEG := 15.0
## Plans again after this long (s).
const REPLAN := 2.5
## Standing still for this long while walking (s) is being stuck.
const STUCK := 1.2

## What it is after now, for the log: "wander" (new land), "water" (follows it), "look" (at something new), "stroll" (around a place that is new), "entrance", "explore", "stairs", "boss", "leave" (a
## dungeon), "return" (to one it knows, the way it came), "grind".
var aim: String = ""
var _rng: RandomNumberGenerator
var _plan_of: BotPlan
var _scout: BotScout
var _path: PackedVector2Array = []
var _path_map: DungeonMap = null
var _replan_at: float = 0.0
var _heading: Vector2 = Vector2.ZERO
var _was: Vector2 = Vector2.ZERO
var _still_since: float = 0.0
var _nudge_until: float = 0.0
var _nudge: Vector2 = Vector2.ZERO
## Where it goes to grind next (a tile of the world), and until when it tries to get there.
var _grind_to: Vector2i = Vector2i.MAX
var _grind_until: float = -1.0
## It says "not now" to the first mission and walks down the road to town; and it has been there.
var passes: bool = false
var _was_in_town: bool = false
var _view: Vector2
## Whose words it read at the edge of the screen: "hunter", "carter", or "".
var _called_by: String = ""
## It knows that there is somebody to visit.
var _saw_sign: bool = false
## The way to a far mark (world tiles), and when it may look for one again (looking takes time).
var _way: Array[Vector2i] = []
var _way_again: float = 0.0
## Where it gets back onto a road that it follows (a tile of the world; MAX = it is on it).
var _back_to: Vector2i = Vector2i.MAX


## [param view]: how far it sees from the hero, across and up (px); [param curious], [param sights]: see [BotSkill].
func _init(rng: RandomNumberGenerator, plan: BotPlan, view: Vector2, curious: float = 0.0, sights: PackedStringArray = []) -> void:
	_plan_of = plan
	_view = view
	_scout = BotScout.new(rng, plan, view, curious, sights)
	_rng = rng
	_heading = Vector2.from_angle(rng.randf() * TAU)


## It has a sword to clear broken branches with.
func can_cut() -> void:
	_scout.cuts = true


## Forget the way (after a fight, a fall, a jump).
func lose_way() -> void:
	_path = PackedVector2Array()
	_replan_at = 0.0


## The way to walk now (a direction, or zero).
func way(w: GameWorld) -> Vector2:
	var at := Vector2(w.player.x, w.player.y)
	if w.time < _nudge_until:
		return _nudge
	if at.distance_to(_was) > 6.0:
		_was = at
		_still_since = w.time
	elif w.time - _still_since > STUCK:
		_still_since = w.time
		_nudge_until = w.time + 0.35
		_nudge = Vector2.from_angle(_rng.randf() * TAU)
		lose_way()
		return _nudge
	if w.map != _path_map or w.time >= _replan_at or _path.is_empty() or at.distance_to(_path[-1]) < T * 0.7:
		_plan(w)
	if not w.swim.active and _scout.stops(w, aim):
		_still_since = w.time
		return Vector2.ZERO
	return path_way(w.map, at, _path)


## Along [param path] from [param at]: toward the farthest point of it that can be walked to in a
## straight line.
static func path_way(map: DungeonMap, at: Vector2, path: PackedVector2Array) -> Vector2:
	if path.is_empty():
		return Vector2.ZERO
	var near := 0
	for i: int in path.size():
		if at.distance_squared_to(path[i]) < at.distance_squared_to(path[near]):
			near = i
	var to := path[mini(near + 1, path.size() - 1)]
	for i: int in range(near + 2, mini(near + 10, path.size())):
		if not clear(map, at, path[i]):
			break
		to = path[i]
	return (to - at).normalized() if at.distance_to(to) > 2.0 else Vector2.ZERO


## Can the hero walk from [param a] to [param b] in a straight line?
static func clear(map: DungeonMap, a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 6.0))
	for i: int in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		# A little less than the hero, who may be standing against a wall.
		if GridPhysics.overlaps(map, p.x, p.y, 4.9, 4.9):
			return false
	return true


static func cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / T), floori(at.y / T))


static func middle(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * T


# ------------------------------------------------------------------ where to

func _plan(w: GameWorld) -> void:
	_path_map = w.map
	_replan_at = w.time + REPLAN
	var from := cell_of(Vector2(w.player.x, w.player.y))
	var to := _goal(w, from)
	if to != Vector2i(-1, -1):
		_path = search(w.map, from, to)
		if not _path.is_empty():
			return
	var outside := w.hero_zone() == DungeonMap.ZONE_OUTDOORS
	if outside and _plan_of.doing(w) == BotPlan.GRIND:
		aim = "grind"
		_path = _around(w, from)
		return
	if outside:
		_path = _scout.way(w, from)
		aim = _scout.aim
		return
	aim = "explore"
	_path = _to_unknown(w, from)
	if _path.size() > 1:
		var ahead := (_path[-1] - _path[0]).normalized()
		_heading = (_heading + ahead * 0.5).normalized()


## The cell to go to for something it knows about, or (-1, -1).
func _goal(w: GameWorld, from: Vector2i) -> Vector2i:
	var map := w.map
	var level := w.leveling.level
	var up := _plan_of.leaves(w)
	for s: Stairwell in map.stairs:
		var below := w.below != null
		if s.site != null:
			# One copy is up here and one down there.
			if s.rect(below).has_point(from):
				aim = "stairs"
				if below:
					return _top(s, true) if up else cell_of(s.outside(true))
				return cell_of(s.outside(false)) if _plan_of.avoids(s.site.cell, level) else _foot(s)
			continue
		if s.rect(false).has_point(from):
			aim = "stairs"
			return _foot(s) if _plan_of.goes_down(w, s.depth) else cell_of(s.outside(false))
		if s.rect(true).has_point(from):
			aim = "stairs"
			return _top(s, true) if up else cell_of(s.outside(true))
	if w.hero_zone() == DungeonMap.ZONE_OUTDOORS:
		return _entrance(w, from)
	if w.below == null and map.home != null and map.home.house.holds(from + map.origin):
		# Woke up there: to the neighbor if they have news, or out by the door.
		aim = "door"
		return cell_of(w.mission.person_at(w)) if w.mission.has_news(w) and not (passes and w.mission.quest.stage == "asked") else map.home.house.doorstep().position - map.origin
	var depth := w.hero_depth()
	if up:
		for s: Stairwell in map.stairs:
			if s.depth == depth - 1 and w.chart.state_at(s.opening(true)[0].x, s.opening(true)[0].y) == WorldChart.SEEN:
				aim = "leave"
				return _top(s, true)
		return Vector2i(-1, -1)
	var boss_later := _plan_of.too_hard(BotPlan.BOSS, level)
	if w.below != null and boss_later and not _plan_of.saw_all(w.below.cell, depth):
		return Vector2i(-1, -1)
	for s: Stairwell in map.stairs:
		if s.site != null and (w.below != null or not s.site.is_inside(from + map.origin)):
			continue
		if s.site == null and s.depth != depth:
			continue
		if s.site != null and _plan_of.avoids(s.site.cell, level):
			aim = "leave"
			return s.site.front_of(s.site.mouths()[0]) - map.origin
		for c: Vector2i in s.opening(false):
			if w.chart.state_at(c.x, c.y) == WorldChart.SEEN:
				aim = "stairs"
				return _foot(s)
	if map.has_boss_room() and w.boss_alive() and not boss_later and depth == map.depth_at(map.boss_room.position.y):
		for i: int in map.door_cells:
			if w.chart.state_at(i % map.width, i / map.width) == WorldChart.SEEN:
				aim = "boss"
				return map.boss_room.get_center() - Vector2i(0, 3)
	return Vector2i(-1, -1)


## Outdoors: after the child once it has seen the sign, to whoever lives there, and to the mark they
## put on the map; or (-1, -1).
func _errand(w: GameWorld) -> Vector2i:
	var called := _who_calls(w)
	if called.x >= 0:
		return called
	# The carter's ox comes first: it is right there.
	var errand := w.mission.errand.place(w, w.mission.errand.goal(w)) if w.mission.errand.goal(w) != "" else null
	if errand != null and w.map.home != null:
		var spot := errand.tile + Vector2i(0, -1)
		var close := Rect2i(Vector2i.ZERO, Vector2i(w.map.width, w.map.height)).grow(-6).has_point(spot - w.map.origin)
		return spot - w.map.origin if close else _along(w, spot)
	if passes and w.mission.quest.stage == "asked":
		_was_in_town = _was_in_town or w.townsfolk.town() != null
		return Vector2i(-1, -1) if _was_in_town or w.land == null else _down_the_road(w)
	if w.mission.trip.goal(w) == "town":
		return _down_the_road(w)
	var home := w.map.home
	if home == null or w.mission.story.is_empty() or w.mission.quest.is_over():
		return Vector2i(-1, -1)
	var origin := w.map.origin
	var room := Rect2i(Vector2i.ZERO, Vector2i(w.map.width, w.map.height)).grow(-6)
	var camp := w.mission.hunter.tile(home)
	if w.mission.goal(w) == "hunter" and camp != Vector2i.MAX:
		var fire := camp + Vector2i(0, -2) - origin
		return fire if room.has_point(fire) else _along(w, camp + Vector2i(0, -2))
	if w.mission.goal(w) == "ruins":
		var r := w.mission.rescue
		var there := (home.arena() if r.step == Rescue.Step.GUARDED else r.chest + Vector2i(0, -1) if r.step == Rescue.Step.BEATEN else home.den.doorstep().position) - origin
		return there if room.has_point(there) and not w.map.is_solid(there.x, there.y) else _along(w, there + origin)
	_saw_sign = _saw_sign or w.chart.state_at(home.post.x - origin.x, home.post.y - origin.y) == WorldChart.SEEN
	if not _saw_sign:
		return Vector2i(-1, -1)
	var kid := w.mission.child
	if kid.step != MissionChild.Step.HOME:
		# After the child.
		var at := cell_of(w.mission.child_at(w))
		return at if room.has_point(at) and not w.map.is_solid(at.x, at.y) else Vector2i(-1, -1)
	if w.mission.recovery.nursing:
		# Still in the house, with the neighbor by the bed.
		var by := cell_of(w.mission.person_at(w))
		return by if room.has_point(by) else Vector2i(-1, -1)
	var beside := home.person + Vector2i(0, -2) - origin
	if room.has_point(beside):
		return beside
	for i: int in range(home.road.size() - 1, -1, -1):
		if room.has_point(home.road[i] - origin):
			return home.road[i] - origin
	return _along(w, home.person + Vector2i(0, -2))


## To the hunter or the carter, if they are in view or called, and have something to say; or (-1, -1).
func _who_calls(w: GameWorld) -> Vector2i:
	var m := w.mission
	if m.child.step == MissionChild.Step.LEADING:
		# The child would only call it back.
		return Vector2i(-1, -1)
	for who: String in ["hunter", "carter"]:
		var at := m.hunter.at(w) if who == "hunter" else m.cart.at(w)
		var off := (at - Vector2(w.player.x, w.player.y)).abs()
		if m.bark_left > 0.0 and m.barker == who:
			_called_by = who
		if at == Vector2.INF or not (m.has_news_from(w, who) or who == "carter" and m.carter_offers(w)) or off.length() > STRAYED * T or _called_by != who and (off.x > _view.x or off.y > _view.y):
			_called_by = "" if _called_by == who else _called_by
			continue
		var beside := cell_of(at) + Vector2i(0, -1)
		if not w.map.is_solid(beside.x, beside.y):
			return beside
	return Vector2i(-1, -1)


## A bit farther along the road to the first big town, or back onto it if it strayed. It doesn't cut the corners: what
## stands beside the road is there to be met.
func _down_the_road(w: GameWorld) -> Vector2i:
	var plan := w.land.atlas.plan
	var town := plan.first_town(plan.people)
	var from := cell_of(Vector2(w.player.x, w.player.y)) + w.map.origin
	# Where it really lies.
	var nth := plan.roads.find(plan.road_to(town))
	if town == null or nth < 0:
		return Vector2i(-1, -1)
	var road := w.land.store.roads()[nth].duplicate()
	# It starts on the beach, but the way off the beach is another one.
	var cove := w.land.store.start_cove()
	while cove != null and road.size() > 2 and cove.at(Vector2i(road[0])) != Cove.NOTHING:
		road.remove_at(0)
	road.append(Vector2(plan.site_of(town).get_center()))
	var at := RoadSigns._nearest(road, Vector2(from))
	var on := Vector2i(RoadSigns._along(road, at))
	if _back_to == Vector2i.MAX and on.distance_squared_to(from) > STRAYED * STRAYED:
		_back_to = on
	if _back_to != Vector2i.MAX and mini(_back_to.distance_squared_to(from), on.distance_squared_to(from)) > ON_ROAD * ON_ROAD:
		return _along(w, _back_to)
	_back_to = Vector2i.MAX
	var ahead := Vector2i(RoadSigns._along(road, at + AHEAD))
	var room := Rect2i(Vector2i.ZERO, Vector2i(w.map.width, w.map.height)).grow(-6)
	return LandStream.standing_spot(w.map, ahead) if room.has_point(ahead - w.map.origin) else _along(w, ahead)


## The farthest cell still on the map of the way to world tile [param to], or (-1, -1). A player sees the
## mark and finds the way around what is between; the bot looks it up.
func _along(w: GameWorld, to: Vector2i) -> Vector2i:
	var from := cell_of(Vector2(w.player.x, w.player.y)) + w.map.origin
	var near := func(t: Vector2i) -> bool: return t.distance_squared_to(from) < STRAYED * STRAYED
	if _way.is_empty() or _way[-1] != to or not _way.any(near):
		if w.time < _way_again:
			return _toward(w, from - w.map.origin, to - w.map.origin)
		_way_again = w.time + 10.0
		_way = Homestead.way_on_foot(w.land.store, from, to, 3.0)
	var room := Rect2i(Vector2i.ZERO, Vector2i(w.map.width, w.map.height)).grow(-6)
	for i: int in range(_way.size() - 1, -1, -1):
		var c := _way[i] - w.map.origin
		if room.has_point(c) and not w.map.is_solid(c.x, c.y):
			return c
	return _toward(w, from - w.map.origin, to - w.map.origin)


## Outdoors: into the nearest dungeon it has seen that isn't too hard, or (-1, -1).
func _entrance(w: GameWorld, from: Vector2i) -> Vector2i:
	var map := w.map
	var level := w.leveling.level
	if _plan_of.doing(w) == BotPlan.GRIND:
		return Vector2i(-1, -1)
	var errand := _errand(w)
	if errand.x >= 0:
		aim = "mission"
		return errand
	var best := Vector2i(-1, -1)
	for s: Stairwell in map.stairs:
		if s.site is FortSite:
			continue
		for mouth: DungeonSite.Mouth in s.site.mouths():
			var door := s.site.corner + mouth.door - map.origin
			if w.chart.state_at(door.x, door.y) != WorldChart.SEEN:
				continue
			_plan_of.known[s.site.cell] = s.site.corner + mouth.door
			if not _plan_of.avoids(s.site.cell, level) and (best.x < 0 or from.distance_squared_to(door) < from.distance_squared_to(best)):
				best = s.site.corner + mouth.cells(2)[0] - map.origin
				aim = "entrance"
	if best.x >= 0:
		return best
	# Back to one it remembers from before, however far.
	var tile := from + map.origin
	var back := Vector2i.MAX
	for cell: Vector2i in _plan_of.known:
		var door: Vector2i = _plan_of.known[cell]
		if not _plan_of.avoids(cell, level) and (back == Vector2i.MAX or Vector2(tile).distance_to(door) < Vector2(tile).distance_to(back)):
			back = door
	if back == Vector2i.MAX:
		return best
	aim = "return"
	# The way it came, a few places ahead.
	var way := _plan_of.way_back(tile, back)
	return way[2] - map.origin if way.size() > 2 else _toward(w, from, back - map.origin)


## The last step of the upper copy: on the way there the hero passes on to the lower one.
static func _foot(s: Stairwell) -> Vector2i:
	var steps := Stairwell.steps(s.flip)
	for c: Vector2i in steps:
		if int(steps[c]) == Stairwell.FLIGHT * 2 + 1:
			return s.upper + c
	return s.upper


## The first step of a copy: on the way there from below the hero passes on to the upper one.
static func _top(s: Stairwell, on_lower: bool) -> Vector2i:
	var steps := Stairwell.steps(s.flip)
	for c: Vector2i in steps:
		if int(steps[c]) == 1:
			return s.rect(on_lower).position + c
	return s.rect(on_lower).position


# ------------------------------------------------------------------ finding a way

## The cells (their middles) from [param from] to [param to] over any open ground; empty = no way.
static func search(map: DungeonMap, from: Vector2i, to: Vector2i, most: int = 60000) -> PackedVector2Array:
	var w := map.width
	var goal := to.y * w + to.x
	var start := from.y * w + from.x
	var came: Dictionary = {start: -1}
	var queue := PackedInt32Array([start])
	var k := 0
	while k < queue.size() and k < most:
		var i := queue[k]
		k += 1
		if i == goal:
			return _walk_back(w, came, i)
		for d: Vector2i in SIDES:
			var c := Vector2i(i % w + d.x, i / w + d.y)
			var j := c.y * w + c.x
			# Out of a house or fort, but never into one.
			if not came.has(j) and not map.is_solid(c.x, c.y) and not map.has_rail(c - d, c) and (not _in_fort(map, c) or _in_fort(map, Vector2i(i % w, i / w))):
				came[j] = i
				queue.append(j)
	return PackedVector2Array()


static func _walk_back(w: int, came: Dictionary, last: int) -> PackedVector2Array:
	var path := PackedVector2Array()
	var i := last
	while i >= 0:
		path.append(middle(Vector2i(i % w, i / w)))
		i = int(came[i])
	path.reverse()
	return path


## Inside: to the edge of what it knows, rather ahead than back, and to nowhere special if it knows it all.
func _to_unknown(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var map := w.map
	var width := map.width
	var state := w.chart.state
	if state.size() != width * map.height:
		return PackedVector2Array()
	var boss_later := _plan_of.too_hard(BotPlan.BOSS, w.leveling.level)
	var start := from.y * width + from.x
	var came: Dictionary = {start: -1}
	var far: Dictionary = {start: 0}
	var queue := PackedInt32Array([start])
	var best := -1
	var best_cost := INF
	var k := 0
	while k < queue.size():
		var i := queue[k]
		k += 1
		var steps := int(far[i])
		if steps > best_cost:
			break
		var at := Vector2i(i % width, i / width)
		var edge := false
		for d: Vector2i in SIDES:
			var c := at + d
			if c.x < 0 or c.y < 0 or c.x >= width or c.y >= map.height:
				continue
			var j := c.y * width + c.x
			if boss_later and (map.in_boss_room(c.x, c.y) or map.door_cells.has(j)):
				continue
			if state[j] != WorldChart.SEEN:
				edge = true
				continue
			if came.has(j) or map.is_solid(c.x, c.y) or map.zone_at(c.x, c.y) == DungeonMap.ZONE_OUTDOORS:
				continue
			if _in_fort(map, c) or _on_stairs(map, c):
				continue
			came[j] = i
			far[j] = steps + 1
			queue.append(j)
		if edge and steps > 1:
			var dir := (Vector2(at) - Vector2(from)).normalized()
			var cost := steps + KEEP_GOING * (1.0 - dir.dot(_heading)) + _rng.randf() * 6.0
			if cost < best_cost:
				best_cost = cost
				best = i
	if best < 0:
		_plan_of.nothing_new(w)
		# Everything here is known: any place, to come by something new.
		best = queue[_rng.randi_range(0, queue.size() - 1)]
		_heading = Vector2.from_angle(_rng.randf() * TAU)
	return _walk_back(width, came, best)


## Cells outdoors it knows and can walk to, the nearest first: cell -> the one before it.
func _known_ground(w: GameWorld, from: Vector2i, most: int) -> Dictionary:
	var map := w.map
	var width := map.width
	var start := from.y * width + from.x
	var came: Dictionary = {start: -1}
	var queue := PackedInt32Array([start])
	var k := 0
	while k < queue.size() and queue.size() < most:
		var i := queue[k]
		k += 1
		for d: Vector2i in SIDES:
			var c := Vector2i(i % width, i / width) + d
			var j := c.y * width + c.x
			if came.has(j) or map.is_solid(c.x, c.y) or w.chart.state_at(c.x, c.y) != WorldChart.SEEN or map.zone_at(c.x, c.y) != DungeonMap.ZONE_OUTDOORS:
				continue
			if _in_fort(map, c) or map.has_rail(c - d, c):
				continue
			came[j] = i
			queue.append(j)
	return came


## To some place nearby that it knows: whoever has come there since is easy prey.
func _around(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var came := _known_ground(w, from, GRIND_CELLS)
	var width := w.map.width
	# First to where it was going, rather than turning around at every plan.
	var on := _grind_to - w.map.origin
	if _grind_to != Vector2i.MAX and w.time < _grind_until and Vector2(on - from).length() > 1.5 and came.has(on.y * width + on.x):
		return _walk_back(width, came, on.y * width + on.x)
	var cells: Array = came.keys()
	var to := from
	for _try: int in 12:
		# Rather farther off: the ones listed last.
		var i := int(cells[_rng.randi_range(cells.size() / 2, cells.size() - 1)])
		to = Vector2i(i % width, i / width)
		if not _plan_of.trod(to + w.map.origin, w.time, BotTracks.SOON):
			break
	_grind_to = to + w.map.origin
	_grind_until = w.time + GRIND_LEG
	return _walk_back(width, came, to.y * width + to.x)


## The cell it knows nearest to [param to], which may be off the map around the hero; (-1, -1) if
## it is there already.
func _toward(w: GameWorld, from: Vector2i, to: Vector2i) -> Vector2i:
	var best := from
	for i: int in _known_ground(w, from, 60000):
		var c := Vector2i(i % w.map.width, i / w.map.width)
		if c.distance_squared_to(to) < best.distance_squared_to(to):
			best = c
	return best if best != from else Vector2i(-1, -1)


static func _in_fort(map: DungeonMap, c: Vector2i) -> bool:
	for f: FortSite in map.forts:
		if f.area().has_point(c + map.origin):
			return true
	return false


static func _on_stairs(map: DungeonMap, c: Vector2i) -> bool:
	return map.stairwell_at(c.x, c.y).has_area()
