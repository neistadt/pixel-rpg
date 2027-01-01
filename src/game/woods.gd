class_name Woods
extends RefCounted
## Trees in a larger world: puts the ones a chunk has ([member LandChunk.trees]) on the map
## around the hero, and knows when the hero is among them.
##
## A tree stands on one tile, and only where all eight tiles around it are open. Those stay a
## ring you can walk, so no tree can ever close off a way, whatever grows, is dug or is built next to it.
##
## Broken branches are among them (David, Dec 23). They stop everybody, and only a blade clears them away:
## no fist, no arrow. Now and then some lie across a way, with another way around ([LandMaker]).

const AROUND: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
## The hero is among trees when this share of the tiles this near is under crowns, and out again
## when it is below the second.
const NEAR := 4
const IN := 0.3
const OUT := 0.12
## Branches struck in vain or not yet through shake this long, and splinters fly this long (s).
const SHAKE_TIME := 0.25
const SPLINTER_TIME := 0.5
## A dash hits the same branches again only after this long (s).
const DASH_AGAIN := 0.3
## How far beside the hero a dash still catches branches (px).
const DASH_PAD := 4.0

## Is the hero among trees, and since when?
var inside: bool = false
var _since: float = 0.0
var _cell: Vector2i = Vector2i(-1, -1)
var _map: DungeonMap = null
## Tile of the world -> how long its branches still shake (s).
var shaking: Dictionary = {}
## Splinters flying: middle of the tile (world px) and how long ago.
var splinters: Array[Vector3] = []
## Tile of the world -> blows its branches have taken, and when a dash last hit them.
var _blows: Dictionary = {}
var _dashed: Dictionary = {}


## Puts [param trees] (0 = none, else 1 + index into [member TerrainDef.trees], per cell) on
## [param map], but for those in the way of something built there ([param clear], world tiles).
## Branches across a way are left out of a whole chunk with something built in it: that may
## stand in the way around.
static func lay(map: DungeonMap, trees: PackedByteArray, clear: Array[Rect2i]) -> void:
	var w := map.width
	map.trees.resize(w * map.height)
	map.crowns.resize(w * map.height)
	var busy: Dictionary = {}
	for area: Rect2i in clear:
		var last := LandChunk.of_tile(area.end - Vector2i.ONE)
		var first := LandChunk.of_tile(area.position)
		for cy: int in range(first.y, last.y + 1):
			for cx: int in range(first.x, last.x + 1):
				busy[Vector2i(cx, cy)] = true
	for y: int in range(1, map.height - 1):
		for x: int in range(1, w - 1):
			var i := y * w + x
			if trees[i] == 0 or trees[i] & LandChunk.CUT != 0 or map._solid[i] == 1:
				continue
			var tile := Vector2i(x, y) + map.origin
			if busy.has(LandChunk.of_tile(tile)) if map.terrain.trees[trees[i] - 1].across else not _has_room(map, i, w):
				continue
			var built := false
			for area: Rect2i in clear:
				built = built or area.has_point(tile)
			if built:
				continue
			map._solid[i] = 1
			map.trees[i] = trees[i]
			if map.terrain.trees[trees[i] - 1].tall:
				# The crown reaches a tile to either side and up.
				for cy: int in range(y, mini(y + 3, map.height)):
					for cx: int in range(x - 1, x + 2):
						map.crowns[cy * w + cx] = 1


static func _has_room(map: DungeonMap, i: int, w: int) -> bool:
	for d: Vector2i in AROUND:
		if map._solid[i + d.y * w + d.x] == 1:
			return false
	return true


## A swing at whatever lies within [param reach] and the arc around [param dir]. True if it hit
## branches. With a blade every hit counts [param blows], and enough of them clear the tile;
## anything else only shakes them.
func strike(w: GameWorld, dir: Vector2, arc: float, reach: float, blows: int) -> bool:
	const T := GridPhysics.TILE
	var map := w.map
	if map.trees.is_empty():
		return false
	var at := Vector2(w.player.x, w.player.y)
	var hit := false
	for y: int in range(floori((at.y - reach) / T), floori((at.y + reach) / T) + 1):
		for x: int in range(floori((at.x - reach) / T), floori((at.x + reach) / T) + 1):
			if not map.branches_at(x, y):
				continue
			if not reaches(at, Vector2i(x, y), dir, arc, reach):
				continue
			_hit(w, Vector2i(x, y), blows)
			hit = true
	return hit


## Does a swing from [param at] (px) catch the tile [param cell]?
static func reaches(at: Vector2, cell: Vector2i, dir: Vector2, arc: float, reach: float) -> bool:
	const T := GridPhysics.TILE
	var near := at.clamp(Vector2(cell) * T, Vector2(cell + Vector2i.ONE) * T)
	var to := (Vector2(cell) + Vector2(0.5, 0.5)) * T - at
	return at.distance_to(near) <= reach and (arc >= 360.0 or Movement.in_arc(dir, to, arc) or Movement.in_arc(dir, near - at, arc))


## A dash attack through whatever it runs into. True if that was branches.
func dash(w: GameWorld, blows: int) -> bool:
	const T := GridPhysics.TILE
	var reach := w.player.radius + DASH_PAD
	var hit := false
	for y: int in range(floori((w.player.y - reach) / T), floori((w.player.y + reach) / T) + 1):
		for x: int in range(floori((w.player.x - reach) / T), floori((w.player.x + reach) / T) + 1):
			var tile := Vector2i(x, y) + w.map.origin
			if not w.map.branches_at(x, y) or w.time - float(_dashed.get(tile, -INF)) < DASH_AGAIN:
				continue
			_dashed[tile] = w.time
			_hit(w, Vector2i(x, y), blows)
			hit = true
	return hit


## An arrow, a shot or a fist ([param what]) on the branches in [param cell] does nothing to them.
func shrug_off(w: GameWorld, cell: Vector2i, what: String) -> void:
	if not w.map.branches_at(cell.x, cell.y):
		return
	shaking[cell + w.map.origin] = SHAKE_TIME
	w.sound("rustle")
	w.note("branches", what)


## A spell bursts on the branches in [param cell].
func burn(w: GameWorld, cell: Vector2i) -> void:
	_hit(w, cell, 1)


func _hit(w: GameWorld, cell: Vector2i, blows: int) -> void:
	if w.weapon.unarmed or w.weapon.ranged:
		shrug_off(w, cell, "punch")
		return
	var tile := cell + w.map.origin
	var taken := int(_blows.get(tile, 0)) + blows
	splinters.append(Vector3((cell.x + 0.5) * GridPhysics.TILE, (cell.y + 0.5) * GridPhysics.TILE, 0.0))
	if taken < w.tuning().branch_blows:
		_blows[tile] = taken
		shaking[tile] = SHAKE_TIME
		w.sound("chop")
		w.note("branches", "chopped")
		return
	_blows.erase(tile)
	shaking.erase(tile)
	w.note("branches", "across cleared" if w.map.terrain.trees[w.map.tree_at(cell.x, cell.y) - 1].across else "cleared")
	w.map.uproot(tile)
	if w.land != null:
		w.land.uproot(tile)
	w.sound("crack")


## The hero's map moved by [param by] (px).
func shift(by: Vector2) -> void:
	for i: int in splinters.size():
		splinters[i] += Vector3(by.x, by.y, 0.0)


func _age(dt: float) -> void:
	for tile: Vector2i in shaking.keys():
		shaking[tile] = float(shaking[tile]) - dt
		if shaking[tile] <= 0.0:
			shaking.erase(tile)
	for i: int in range(splinters.size() - 1, -1, -1):
		splinters[i].z += dt
		if splinters[i].z >= SPLINTER_TIME:
			splinters.remove_at(i)


## Each step: notes when the hero comes among trees and when they leave them again.
func update(w: GameWorld, dt: float = 0.0) -> void:
	_age(dt)
	var cell := Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE))
	if cell == _cell and w.map == _map:
		return
	_cell = cell
	_map = w.map
	var share := _share(w.map, cell) if w.map.fort == null and w.hero_zone() == DungeonMap.ZONE_OUTDOORS else 0.0
	if not inside and share >= IN:
		inside = true
		_since = w.time
		w.note("woods", "in")
	elif inside and share < OUT:
		inside = false
		w.note("woods", "out", w.time - _since)


## How much of the land around [param cell] is under crowns, 0-1.
static func _share(map: DungeonMap, cell: Vector2i) -> float:
	if map.crowns.is_empty():
		return 0.0
	var under := 0
	for y: int in range(maxi(0, cell.y - NEAR), mini(map.height, cell.y + NEAR + 1)):
		for x: int in range(maxi(0, cell.x - NEAR), mini(map.width, cell.x + NEAR + 1)):
			under += map.crowns[y * map.width + x]
	return float(under) / ((NEAR * 2 + 1) * (NEAR * 2 + 1))
