class_name BotScout
extends RefCounted
## How a bot explores the land (David, Dec 23, after watching the first ones march in straight lines).
## Like a person with the minimap in the corner, it
## - goes to have a look at what is new to it: a kind of creature, a fort, a pond, a wood;
## - doesn't rush (David, Dec 23): it finds its feet first, and strolls on over fresh ground for a while wherever it
##   comes to something new or to another part of the land;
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
## This close it has seen all there is to see of one that stays (px).
const CLOSE_UP := 24.0
## Stops to look at the map about this often, for about this long (s).
const STOP_EVERY := 25.0
const STOP_TIME := 0.9

## A kind of ground is worth a look when there are this many cells of it on the screen.
const SIGHT_CELLS := 10
## Parts of the land are this big (tiles): in each it strolls around once.
const PART := 24
## Strolls this far (tiles), and stops this often (s) meanwhile.
const STROLL := 7
const STROLL_STOP := 3.5
## Looks at so many spots for the next bit of a stroll, doesn't always take the best, and gives up on getting
## there after this long (s).
const STROLL_TRIES := 12
const STROLL_WHIM := 0.6
const STROLL_LEG := 8.0
## Ground it walked over in the last so many seconds is nothing new.
const REMEMBERS := 180.0
## Takes this part of its curiosity for a new part of the land, and so many times of it to find its feet.
const PART_TIME := 0.7
const WAKE_TIME := 1.5

## "wander", "water", "look" or "stroll".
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
## Seconds it spends at something new ([member BotSkill.curious]).
var _curious: float
## Ground ids worth a look ([member BotSkill.sights]).
var _sights: PackedStringArray
## Those it has been to, and the one it is on its way to since when.
var _grounds: Dictionary = {}
var _sight: String = ""
var _sight_since: float = 0.0
## Parts of the land it has strolled around in.
var _parts: Dictionary = {}
## Strolls around until then; where to now (a tile of the world), and until when it tries to get there.
var _stroll_until: float = -1.0
var _stroll_to: Vector2i = Vector2i.MAX
var _steps_until: float = -1.0


func _init(rng: RandomNumberGenerator, plan: BotPlan, view: Vector2, curious: float = 0.0, sights: PackedStringArray = []) -> void:
	_rng = rng
	_plan = plan
	_view = view
	_curious = curious
	_sights = sights
	_heading = Vector2.from_angle(rng.randf() * TAU)


## Stands still for a moment, thinking about where to go?
func stops(w: GameWorld, doing: String) -> bool:
	if doing == "stroll" and _next_stop > w.time + STROLL_STOP * 1.4:
		_next_stop = w.time + STROLL_STOP * _rng.randf_range(0.4, 1.4)
	elif doing != "wander" and doing != "water" and doing != "stroll":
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
	# In deep water or mud it wants to get out.
	if _curious > 0.0 and not w.swim.active:
		path = _take_in(w, from)
		if not path.is_empty():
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
		if at.length() < CLOSE_UP:
			_close_ups[e.uid] = true
		if _close_ups.has(e.uid):
			continue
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
var _close_ups: Dictionary[int, bool] = {}


func _saw(e: Actors.Enemy) -> void:
	if not _seen_uids.has(e.uid):
		_seen_uids[e.uid] = true
		_looked[e.def.id] = int(_looked.get(e.def.id, 0)) + 1


# ------------------------------------------------------------------ taking it in

## To a kind of ground worth a look that it hasn't been to, or strolling around where it is. Empty when it has seen
## enough of this place.
func _take_in(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var here := w.map.ground_at(from.x, from.y)
	var tile := from + w.map.origin
	if here != null and _sights.has(here.id) and not _grounds.has(here.id):
		_been_to(w, here.id)
	var part := Vector2i((Vector2(tile) / PART).floor())
	if not _parts.has(part):
		_stroll(w, WAKE_TIME if _parts.is_empty() else PART_TIME)
		_parts[part] = true
	if w.time < _stroll_until:
		var path := _some_steps(w, from)
		if not path.is_empty():
			aim = "stroll"
			return path
	var way_there := _to_a_sight(w, from)
	if not way_there.is_empty():
		aim = "look"
	return way_there


func _been_to(w: GameWorld, id: String) -> void:
	_stroll(w, 1.0)
	_grounds[id] = true
	_sight = ""


func _stroll(w: GameWorld, times: float) -> void:
	_stroll_until = maxf(_stroll_until, w.time + _curious * times * _rng.randf_range(0.5, 1.5))


## On to somewhere near that it hasn't walked over yet, about the way it was going. Once there is nothing like
## that, it has seen enough here (David, Dec 23: not back and forth over the same patch).
func _some_steps(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var origin := w.map.origin
	# First to where it was going.
	if _stroll_to != Vector2i.MAX and w.time < _steps_until and Vector2(_stroll_to - origin - from).length() > 1.5 and _can_stand(w, _stroll_to - origin):
		var on := BotGuide.search(w.map, from, _stroll_to - origin, 400)
		if not on.is_empty():
			return on
	var best := PackedVector2Array()
	var best_score := 0.0
	for _try: int in STROLL_TRIES:
		var c := from + Vector2i(_rng.randi_range(-STROLL, STROLL), _rng.randi_range(-STROLL, STROLL))
		if Vector2(c - from).length() < 3.0 or _plan.trod(c + origin, w.time, REMEMBERS) or not _can_stand(w, c):
			continue
		var path := BotGuide.search(w.map, from, c, 400)
		if path.is_empty() or path.size() > STROLL * 2:
			continue
		var score := 1.0 + _heading.dot(Vector2(c - from).normalized()) * 0.5 - _trodden(w, path) * 2.0 + _rng.randf() * STROLL_WHIM
		if score > best_score:
			best = path
			best_score = score
			_stroll_to = c + origin
	if best.is_empty():
		_stroll_until = -1.0
		_stroll_to = Vector2i.MAX
		return best
	_steps_until = w.time + STROLL_LEG
	_heading = (_heading * 0.5 + Vector2(_stroll_to - origin - from).normalized()).normalized()
	return best


## How much of [param path] leads over ground it just walked on, 0-1 (not counting where it is).
func _trodden(w: GameWorld, path: PackedVector2Array) -> float:
	var here := BotPlan.patch_of(BotGuide.cell_of(path[0]) + w.map.origin)
	var n := 0
	for p: Vector2 in path:
		var tile := BotGuide.cell_of(p) + w.map.origin
		n += int(BotPlan.patch_of(tile) != here and _plan.trod(tile, w.time, REMEMBERS))
	return float(n) / path.size()


static func _can_stand(w: GameWorld, c: Vector2i) -> bool:
	if w.chart.state_at(c.x, c.y) != WorldChart.SEEN or w.map.is_solid(c.x, c.y):
		return false
	var g := w.map.ground_at(c.x, c.y)
	return g != null and not g.wade and not g.mire and not BotGuide._in_fort(w.map, c) and not BotGuide._on_stairs(w.map, c)


## The way to the nearest kind of ground on the screen that it hasn't been to, or beside it if it
## can't be walked on.
func _to_a_sight(w: GameWorld, from: Vector2i) -> PackedVector2Array:
	var map := w.map
	var count: Dictionary[String, int] = {}
	var near: Dictionary[String, Vector2i] = {}
	var far := Vector2i((_view / T).floor())
	for y: int in range(maxi(0, from.y - far.y), mini(map.height, from.y + far.y + 1)):
		for x: int in range(maxi(0, from.x - far.x), mini(map.width, from.x + far.x + 1)):
			var c := Vector2i(x, y)
			var g := map.ground_at(x, y)
			if g == null or not _sights.has(g.id) or _grounds.has(g.id) or w.chart.state_at(x, y) != WorldChart.SEEN:
				continue
			count[g.id] = int(count.get(g.id, 0)) + 1
			if not near.has(g.id) or from.distance_squared_to(c) < from.distance_squared_to(near[g.id]):
				near[g.id] = c
	var best := ""
	for id: String in count:
		if count[id] >= SIGHT_CELLS and (best == "" or from.distance_squared_to(near[id]) < from.distance_squared_to(near[best])):
			best = id
	if best == "":
		return PackedVector2Array()
	if best != _sight:
		_sight = best
		_sight_since = w.time
	# It is there, or can't get any nearer.
	if from.distance_squared_to(near[best]) <= 4 or w.time - _sight_since > LOOK_TIME * 2.0:
		_been_to(w, best)
		return _some_steps(w, from)
	var to := near[best]
	if not _can_stand(w, to):
		var beside := Vector2i.MAX
		for d: Vector2i in SIDES + CORNERS:
			if _can_stand(w, to + d) and (beside == Vector2i.MAX or from.distance_squared_to(to + d) < from.distance_squared_to(beside)):
				beside = to + d
		to = beside
	var path := BotGuide.search(map, from, to, 3000) if to != Vector2i.MAX else PackedVector2Array()
	if path.is_empty():
		# No way there from here: that was it.
		_grounds[best] = true
	return path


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
	# Off the first beach the sea only carries it back.
	var cove := map.cove if not w.mud.crossed else null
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
				if cove != null and cove.at(c + map.origin) == Cove.SEA:
					continue
				if done.has(j) or (map.is_solid(c.x, c.y) and not branches) or map.zone_at(c.x, c.y) != DungeonMap.ZONE_OUTDOORS:
					continue
				if (stride > 1 and map.is_solid(at.x + d.x, at.y + d.y)) or (k >= 4 and not _corner_is_clear(map, at, c)):
					continue
				if k < 4 and (map.has_rail(at, at + d) or (stride > 1 and map.has_rail(at + d, c))):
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
	var one := Vector2i(a.x, b.y)
	var other := Vector2i(b.x, a.y)
	return not (map.is_solid(one.x, one.y) or map.is_solid(other.x, other.y) or map.has_rail(a, one) or map.has_rail(one, b) or map.has_rail(a, other) or map.has_rail(other, b))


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
