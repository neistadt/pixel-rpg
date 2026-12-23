class_name Woods
extends RefCounted
## Trees in a larger world: puts the ones a chunk has ([member LandChunk.trees]) on the map
## around the hero, and knows when the hero is among them.
##
## A tree stands on one tile, and only where all eight tiles around it are open. Those stay a
## ring you can walk, so no tree can ever close off a way, whatever grows, is dug or is built next to it.

const AROUND: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
## The hero is among trees when this share of the tiles this near is under crowns, and out again
## when it is below the second.
const NEAR := 4
const IN := 0.3
const OUT := 0.12

## Is the hero among trees, and since when?
var inside: bool = false
var _since: float = 0.0
var _cell: Vector2i = Vector2i(-1, -1)
var _map: DungeonMap = null


## Puts [param trees] (0 = none, else 1 + index into [member TerrainDef.trees], per cell) on
## [param map], but for those in the way of something built there ([param clear], world tiles).
static func lay(map: DungeonMap, trees: PackedByteArray, clear: Array[Rect2i]) -> void:
	var w := map.width
	map.trees.resize(w * map.height)
	map.crowns.resize(w * map.height)
	for y: int in range(1, map.height - 1):
		for x: int in range(1, w - 1):
			var i := y * w + x
			if trees[i] == 0 or map._solid[i] == 1 or not _has_room(map, i, w):
				continue
			var tile := Vector2i(x, y) + map.origin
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


## Each step: notes when the hero comes among trees and when they leave them again.
func update(w: GameWorld) -> void:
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
