class_name RoadNet
extends RefCounted
## The roads of a world as one net: which plan cells lead on to which, and what one comes to along them. For the
## signposts ([RoadSigns]).

## A dungeon or fort within so many plan cells of a road is something one comes to on it.
const BESIDE := 4

## Plan cell (index) -> the cells the roads go on to from there.
var links: Dictionary[int, PackedInt32Array] = {}
## Plan cell (index) -> what is there, or beside it.
var places: Dictionary[int, String] = {}
## The same for what is only beside the road -> its plan cell.
var sights: Dictionary[int, Vector2i] = {}
var _plan: WorldPlan


func _init(plan: WorldPlan, names: PlaceNames) -> void:
	_plan = plan
	var towns: Dictionary[int, bool] = {}
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO:
			towns[plan.index(f.cell)] = true
			places[plan.index(f.cell)] = f.name
	for road: PackedInt32Array in plan.roads:
		if road.is_empty():
			continue
		for k: int in range(1, road.size()):
			_link(road[k - 1], road[k])
			_link(road[k], road[k - 1])
	for road: PackedInt32Array in plan.roads:
		if not road.is_empty() and not places.has(road[0]) and links.get(road[0], PackedInt32Array()).size() == 1:
			places[road[0]] = "The shore"
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO or names.of(f.cell) == "":
			continue
		var best := -1
		for y: int in range(maxi(0, f.cell.y - BESIDE), mini(plan.size, f.cell.y + BESIDE + 1)):
			for x: int in range(maxi(0, f.cell.x - BESIDE), mini(plan.size, f.cell.x + BESIDE + 1)):
				var i := y * plan.size + x
				if links.has(i) and not places.has(i) and (best < 0 or plan.cell_at(i).distance_squared_to(f.cell) < plan.cell_at(best).distance_squared_to(f.cell)):
					best = i
		if best >= 0:
			places[best] = names.of(f.cell)
			sights[best] = f.cell


func _link(from: int, to: int) -> void:
	var on: PackedInt32Array = links.get(from, PackedInt32Array())
	if not on.has(to):
		on.append(to)
	links[from] = on


## Where three or more ways meet, outside the towns.
func junctions() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in links:
		if links[i].size() > 2 and (not places.has(i) or sights.has(i)):
			out.append(i)
	return out


## What one comes to first going from cell [param from] to [param to] beside it and on along the roads, or "".
func ahead(from: int, to: int) -> String:
	var seen: Dictionary[int, bool] = {from: true, to: true}
	var open := PackedInt32Array([to])
	var k := 0
	while k < open.size():
		if places.has(open[k]):
			return places[open[k]]
		for on: int in links[open[k]]:
			if not seen.has(on):
				seen[on] = true
				open.append(on)
		k += 1
	return ""
