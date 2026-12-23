class_name BotScout
extends RefCounted
## How a bot explores the land (David, Dec 23, after watching the first ones march in straight lines).
## Like a person with the minimap in the corner, it
## - goes to have a look at what is new to it: a kind of creature, a fort;
## - follows a shore or river for a while rather than wading through;
## - fills in the dark places of the minimap that are near, a big one rather than a sliver, and
##   doesn't like to turn back;
## - sticks with where it is going until it has seen what is there, and stops now and then to look at the map.
## It only knows what the hero has seen.

const T := GridPhysics.TILE
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
const CORNERS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
## What a step costs: straight, across a corner, and more for wading. Everything below in tiles
## is times STEP.
const STEP := 5
const CORNER := 7
const WADE := 40
## Chopping through broken branches costs this much.
const CUT := STEP * 6
## How many tiles of walking these are worth at most: a place that is all dark around, water beside
## it, and lying straight ahead rather than behind.
const DARK_WORTH := 26.0
const WATER_WORTH := 16.0
const AHEAD_WORTH := 14.0
## Having gone to see a place counts for this many tiles around.
const SPENT := 6
## Places it has been near before are worth this much less.
const BEEN_WORTH := 14.0
## Looks for the dark this far around a place (tiles), on a grid this wide.
const DARK_REACH := 9
const DARK_GRID := 3
## Follows water for about this long, and then has seen enough of it for that long (s).
const WATER_TIME := 60.0
const WATER_REST := 90.0
## Doesn't change its mind before this (s).
const STICK := 14.0
## Has a look at this many of a kind, for this long at most (s), from this near (px).
const LOOKS := 2
const LOOK_TIME := 5.0
const LOOK_FROM := 70.0
## Stops to look at the map about this often, for about this long (s).
const STOP_EVERY := 25.0
const STOP_TIME := 0.9

## "wander", "water" or "look".
var aim: String = "wander"
## It has a sword: broken branches are only a delay.
var cuts: bool = false
var _rng: RandomNumberGenerator
var _plan: BotPlan
var _view: Vector2
## Where it is going (a tile of the world), and until when it sticks with that.
var _target: Vector2i = Vector2i.MAX
var _stick_until: float = 0.0
## Places it has gone to see (tiles / SPENT): what is still dark there can't be seen from there, like
## the back of a cliff.
var _spent: Dictionary = {}
## The way there (world px of the land, not of the map around the hero).
var _way: PackedVector2Array = []
var _heading: Vector2
var _water_since: float = -1.0
var _water_after: float = 0.0
## Creature kind -> how many of it had a look, what it is looking at (uid) and since when.
var _looked: Dictionary = {}
var _looking_at: int = 0
var _looking_since: float = 0.0
var _next_stop: float = 0.0
var _stop_until: float = -1.0


func _init(rng: RandomNumberGenerator, plan: BotPlan, view: Vector2) -> void:
	_rng = rng
	_plan = plan
	_view = view
	_heading = Vector2.from_angle(rng.randf() * TAU)


## Stands still for a moment, thinking about where to go?
func stops(w: GameWorld, doing: String) -> bool:
	if doing != "wander" and doing != "water":
		return false
	if _next_stop == 0.0 or w.time - _next_stop > STOP_EVERY:
		# After a fight or a dungeon it doesn't stop at once.
		_next_stop = w.time + STOP_EVERY * _rng.randf_range(0.4, 1.4)
	elif w.time >= _next_stop:
		_next_stop = w.time + STOP_EVERY * _rng.randf_range(0.4, 1.4)
		_stop_until = w.time + STOP_TIME * _rng.randf_range(0.5, 1.8)
	return w.time < _stop_until


## The way (middles of cells) to where it wants to go from [param from].
func way(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var path := _to_something_new(w, from)
	if not path.is_empty():
		aim = "look"
		return path
	return _to_the_dark(w, from)


# ------------------------------------------------------------------ something new

func _to_something_new(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var here := Vector2(w.player.x, w.player.y)
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in w.enemies:
		var at := Vector2(e.x, e.y) - here
		if e.hp <= 0 or e.attached() or absf(at.x) > _view.x or absf(at.y) > _view.y or not w.in_sight(e.x, e.y) or Wildlife.is_hidden(e):
			continue
		if at.length() < LOOK_FROM:
			_saw(e)
		# Not into danger when it is badly hurt.
		if int(_looked.get(e.def.id, 0)) >= LOOKS or (w.player.hp * 2 <= w.player.max_hp and not Wildlife.harmless(e)):
			continue
		if at.length() < best_d:
			best = e
			best_d = at.length()
	if best != null:
		if _looking_at != best.uid:
			_looking_at = best.uid
			_looking_since = w.time
		elif w.time - _looking_since > LOOK_TIME:
			_saw(best)
			return PackedVector2Array()
		return BotGuide.search(w.map, from, BotGuide.cell_of(Vector2(best.x, best.y)), 3000)
	for s: Stairwell in w.map.stairs:
		if not s.site is FortSite or _looked.has(s.site.cell):
			continue
		var front := s.site.front() - w.map.origin
		if w.chart.state_at(front.x, front.y) != WorldChart.SEEN:
			continue
		var path := BotGuide.search(w.map, from, front, 12000) if Vector2(front - from).length() > 5.0 else PackedVector2Array()
		if path.is_empty():
			_looked[s.site.cell] = 1
			continue
		return path
	return PackedVector2Array()


var _seen_uids: Dictionary = {}


func _saw(e: Actors.Enemy) -> void:
	if not _seen_uids.has(e.uid):
		_seen_uids[e.uid] = true
		_looked[e.def.id] = int(_looked.get(e.def.id, 0)) + 1


# ------------------------------------------------------------------ the dark

func _to_the_dark(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	if w.chart.state.size() != w.map.width * w.map.height:
		return PackedVector2Array()
	_time_water(w)
	var off := Vector2(w.map.origin) * T
	if _target != Vector2i.MAX and Vector2(from + w.map.origin).distance_to(_target) < 3.0:
		_spent[_target / SPENT] = true
	elif _still_going(w):
		var here := Vector2(w.player.x, w.player.y) + off
		for p: Vector2 in _way:
			if here.distance_to(p) < 3.0 * T:
				return _moved(_way, -off)
	# Every other cell is much quicker; every one, if that finds no way through.
	var path := _find(w, from, 2)
	if path.is_empty():
		path = _find(w, from, 1)
	_way = _moved(path, off)
	return path


## Is it on its way to a place that is still dark?
func _still_going(w: GameWorld) -> bool:
	var t := _target - w.map.origin
	return _target != Vector2i.MAX and w.time < _stick_until and Rect2i(1, 1, w.map.width - 2, w.map.height - 2).has_point(t) \
		and _darkness(w.chart.state, w.map.width, w.map.height, t) > 0.12


static func _moved(path: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in path:
		out.append(p + by)
	return out


## Looks for the best place from [param from], over every [param stride]th cell. Empty if there is
## none, or only right here.
func _find(w: GameWorld, from: Vector2i, stride: int) -> PackedVector2Array:
	var map := w.map
	var width := map.width
	var state := w.chart.state
	var water_worth := WATER_WORTH if w.time >= _water_after else 0.0
	var start := from.y * width + from.x
	var came: Dictionary = {start: -1}
	var cost: Dictionary = {start: 0}
	var done: Dictionary = {}
	# One list of cells per cost: the cheapest first.
	var lists: Dictionary = {0: PackedInt32Array([start])}
	var at_cost := 0
	var last := 0
	var best := -1
	var best_score := INF
	var most := (DARK_WORTH + water_worth) * STEP
	while at_cost <= last:
		if not lists.has(at_cost):
			at_cost += 1
			continue
		if at_cost - most > best_score:
			break
		var list: PackedInt32Array = lists[at_cost]
		lists.erase(at_cost)
		for i: int in list:
			if done.has(i):
				continue
			done[i] = true
			var at := Vector2i(i % width, i / width)
			var edge := false
			for k: int in 8:
				var d := SIDES[k] if k < 4 else CORNERS[k - 4]
				var c := at + d * stride
				if c.x < 0 or c.y < 0 or c.x >= width or c.y >= map.height:
					continue
				var j := c.y * width + c.x
				if state[j] != WorldChart.SEEN:
					edge = true
					continue
				var branches := cuts and map.branches_at(c.x, c.y)
				if done.has(j) or (map.is_solid(c.x, c.y) and not branches) or map.zone_at(c.x, c.y) != DungeonMap.ZONE_OUTDOORS:
					continue
				if (stride > 1 and map.is_solid(at.x + d.x, at.y + d.y)) or (k >= 4 and not _corner_is_clear(map, at, c)):
					continue
				var g := map.ground_at(c.x, c.y)
				var n := at_cost + ((STEP if k < 4 else CORNER) + (WADE if g != null and (g.wade or g.mire) else 0) + (CUT if branches else 0)) * stride
				if n >= int(cost.get(j, 1 << 30)) or BotGuide._in_fort(map, c) or BotGuide._on_stairs(map, c):
					continue
				cost[j] = n
				came[j] = i
				last = maxi(last, n)
				if not lists.has(n):
					lists[n] = PackedInt32Array()
				lists[n].append(j)
			# Every third is enough: their neighbors are as good.
			if edge and at_cost > STEP * 2 and (stride > 1 or (at.x + at.y) % 3 == 0):
				var score := at_cost - STEP * _worth(w, state, from, at, water_worth)
				if score < best_score:
					best_score = score
					best = i
	if best < 0 and stride > 1:
		return PackedVector2Array()
	if best < 0:
		# Nothing dark that it can walk to: any place, to come by something new.
		var known: Array = done.keys()
		best = int(known[_rng.randi_range(0, known.size() - 1)])
	var to := Vector2i(best % width, best / width)
	_target = to + map.origin
	_stick_until = w.time + STICK
	aim = "water" if water_worth > 0.0 and _by_water(map, to) else "wander"
	_heading = (_heading * 0.5 + Vector2(to - from).normalized()).normalized()
	return BotGuide._walk_back(width, came, best)


## Nothing solid beside the way across from [param a] to [param b]?
static func _corner_is_clear(map: DungeonMap, a: Vector2i, b: Vector2i) -> bool:
	return not (map.is_solid(a.x, b.y) or map.is_solid(b.x, a.y))


## What going to [param at] is worth, in tiles of walking.
func _worth(w: GameWorld, state: PackedByteArray, from: Vector2i, at: Vector2i, water_worth: float) -> float:
	var worth := DARK_WORTH * _darkness(state, w.map.width, w.map.height, at)
	worth -= AHEAD_WORTH * 0.5 * (1.0 - Vector2(at - from).normalized().dot(_heading))
	if water_worth > 0.0 and _by_water(w.map, at):
		worth += water_worth
	if _spent.has((at + w.map.origin) / SPENT):
		return -DARK_WORTH * 2.0
	if _plan.was_near(at + w.map.origin):
		worth -= BEEN_WORTH
	return worth + _rng.randf() * 3.0


## How much around [param at] is unknown, 0-1.
static func _darkness(state: PackedByteArray, width: int, height: int, at: Vector2i) -> float:
	var dark := 0
	var all := 0
	for y: int in range(at.y - DARK_REACH, at.y + DARK_REACH + 1, DARK_GRID):
		for x: int in range(at.x - DARK_REACH, at.x + DARK_REACH + 1, DARK_GRID):
			all += 1
			if x >= 0 and y >= 0 and x < width and y < height and state[y * width + x] != WorldChart.SEEN:
				dark += 1
	return float(dark) / all


## Is there water beside [param at] to walk along?
static func _by_water(map: DungeonMap, at: Vector2i) -> bool:
	for d: Vector2i in SIDES + CORNERS:
		for far: int in [2, 4]:
			if map.is_swim(at.x + d.x * far, at.y + d.y * far):
				return true
	return false


## Follows water only for a while at a time.
func _time_water(w: GameWorld) -> void:
	if aim != "water":
		_water_since = -1.0
	elif _water_since < 0.0:
		_water_since = w.time
	elif w.time - _water_since > WATER_TIME:
		_water_since = -1.0
		_water_after = w.time + WATER_REST
		_stick_until = 0.0
