class_name PassPlanner
extends RefCounted
## Closes the borders between lands you only cross by a pass ([WorldDef.Borders], mountains
## today) and everything else, and picks where the passes through them are. It only reads the
## finished land and zones of a [WorldPlan] and adds [member WorldPlan.side] and
## [member WorldPlan.passes]; [LandMaker] then raises rock along those borders.

## What a spot costs when better ones are about: water to ford, other rock close by, steps up.
const WET := 40.0
const CROWDED := 25.0
const STEEP := 300.0


## One spot where a border could be crossed: from cell a to cell b beside it.
class Spot:
	extends RefCounted
	var a: int
	var b: int
	var cost: float
	var at: Vector2


## [param between] = plan cells from one pass to the next along a border; 0 = no closed
## borders at all.
static func run(plan: WorldPlan, def: WorldDef, between: float) -> void:
	if between <= 0.0 or def.borders.lands.is_empty():
		return
	plan.side = _sides(plan, def)
	# Every border between two zones on different sides: pair of zones -> spots.
	var borders: Dictionary = {}
	var all: Array[Spot] = []
	for i: int in plan.kind.size():
		var c := plan.cell_at(i)
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var to := c + step
			if to.x >= plan.size or to.y >= plan.size:
				continue
			var j := plan.index(to)
			if plan.side[i] == plan.side[j] or not plan.is_dry(i) or not plan.is_dry(j):
				continue
			var s := Spot.new()
			s.a = i
			s.b = j
			s.at = Vector2(c) + Vector2(step) / 2.0
			s.cost = _cost(plan, i, j)
			all.append(s)
			var key := Vector2i(mini(plan.zone[i], plan.zone[j]), maxi(plan.zone[i], plan.zone[j]))
			if not borders.has(key):
				var none: Array[Spot] = []
				borders[key] = none
			(borders[key] as Array[Spot]).append(s)
	if all.is_empty():
		plan.side = PackedByteArray()
		return
	for key: Vector2i in borders:
		_pick(plan, borders[key], between)
	_reach_everything(plan, all)


## Which side of the closed borders each cell is on (1 = the closed lands). Sea and rim cells
## go with the land nearest to them, so that rock runs on into the sea.
static func _sides(plan: WorldPlan, def: WorldDef) -> PackedByteArray:
	var side := PackedByteArray()
	side.resize(plan.kind.size())
	side.fill(255)
	var open := PackedInt32Array()
	for i: int in side.size():
		if plan.zone[i] >= 0:
			side[i] = 1 if def.borders.lands.has(def.lands[plan.zones[plan.zone[i]].land].id) else 0
			open.append(i)
	var k := 0
	while k < open.size():
		var c := plan.cell_at(open[k])
		for d: Vector2i in WorldPlanner.SIDES:
			var to := c + d
			if Rect2i(0, 0, plan.size, plan.size).has_point(to) and side[plan.index(to)] == 255:
				side[plan.index(to)] = side[open[k]]
				open.append(plan.index(to))
		k += 1
	return side


static func _cost(plan: WorldPlan, a: int, b: int) -> float:
	var cost := absf(plan.height[a] - plan.height[b]) * STEEP
	for i: int in [a, b]:
		if plan.has_river(i):
			cost += WET
		var c := plan.cell_at(i)
		for d: Vector2i in WorldPlanner.AROUND:
			var to := c + d
			if not Rect2i(0, 0, plan.size, plan.size).has_point(to) or not plan.is_dry(plan.index(to)):
				cost += WET / 8.0
		for d: Vector2i in WorldPlanner.SIDES:
			var to := plan.index((c + d).clamp(Vector2i.ZERO, Vector2i.ONE * (plan.size - 1)))
			if to != a and to != b and plan.side[to] != plan.side[i]:
				cost += CROWDED
	return cost


## Passes along one border: as many as its length asks for, spread out, at the best spots.
static func _pick(plan: WorldPlan, spots: Array[Spot], between: float) -> void:
	# Two zones that barely touch don't need their own.
	if spots.size() < between / 4.0:
		return
	var want := maxi(1, roundi(spots.size() / between))
	spots.sort_custom(_better)
	for s: Spot in spots:
		if want <= 0:
			break
		var clear := true
		for p: Vector2i in plan.passes:
			clear = clear and _middle(plan, p).distance_to(s.at) >= between * 0.5
		if clear:
			plan.passes.append(Vector2i(s.a, s.b))
			want -= 1


static func _better(x: Spot, y: Spot) -> bool:
	return x.cost < y.cost or (x.cost == y.cost and x.a < y.a) or (x.cost == y.cost and x.a == y.a and x.b < y.b)


static func _middle(plan: WorldPlan, p: Vector2i) -> Vector2:
	return (Vector2(plan.cell_at(p.x)) + Vector2(plan.cell_at(p.y))) / 2.0


## Adds passes until all dry land can be walked to from the start.
static func _reach_everything(plan: WorldPlan, all: Array[Spot]) -> void:
	all.sort_custom(_better)
	while true:
		var reached := plan.walkable_cells()
		var added := false
		for s: Spot in all:
			if reached[s.a] != reached[s.b]:
				plan.passes.append(Vector2i(s.a, s.b))
				added = true
				break
		if not added:
			return
