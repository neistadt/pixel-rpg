class_name WorldPlan
extends RefCounted
## A whole world in rough form, made once per seed by [WorldPlanner]: height, water, zones
## and where the features are, one cell per [member cell_tiles] x [member cell_tiles] tiles
## (y up). The tiles you walk on are to be made from it piece by piece, so rivers and
## mountains run through the whole world.

## What a cell is.
enum { OCEAN, RIM, LAKE, MOUNTAIN, HILL, LOW }

const NO_ZONE := -1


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


class Placed:
	extends RefCounted
	## [member WorldDef.Feature.id]
	var feature: String = ""
	var zone: int = 0
	var cell: Vector2i = Vector2i.ZERO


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
## The beach the hero washes up on.
var start: Vector2i = Vector2i.ZERO


func index(cell: Vector2i) -> int:
	return cell.y * size + cell.x


func cell_at(i: int) -> Vector2i:
	return Vector2i(i % size, i / size)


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


## Roughly how many tiles across a zone is.
func zone_width_tiles(id: int) -> int:
	return roundi(sqrt(zones[id].cells) * cell_tiles)


func start_zone() -> int:
	return zone_at(start)
