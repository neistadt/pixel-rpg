class_name GridPhysics
extends RefCounted
## Box-vs-tile collision. Moves in 1px steps so fast knockback can't tunnel through walls.

const TILE := 16


class MoveResult:
	extends RefCounted
	var x: float = 0.0
	var y: float = 0.0
	var hit_x: bool = false
	var hit_y: bool = false


## [param slips]: walking head-on into a tree it goes around the trunk instead of stopping.
static func move(map: DungeonMap, x: float, y: float, half_w: float, half_h: float, dx: float, dy: float, swims: bool = false, slips: bool = false, under: bool = false) -> MoveResult:
	var steps := maxi(1, ceili(maxf(absf(dx), absf(dy))))
	var sx := dx / steps
	var sy := dy / steps
	var r := MoveResult.new()
	r.x = x
	r.y = y
	for _i: int in steps:
		if not r.hit_x and sx != 0.0:
			var nx := r.x + sx
			if overlaps(map, nx, r.y, half_w, half_h, swims, under):
				var by := _around_trunk(map, r.y, floori((nx + signf(sx) * half_w) / TILE), sx, sy, true, nx) if slips else 0.0
				if by != 0.0 and not overlaps(map, r.x, r.y + by, half_w, half_h, swims, under):
					r.y += by
				else:
					r.hit_x = true
			else:
				r.x = nx
		if not r.hit_y and sy != 0.0:
			var ny := r.y + sy
			if overlaps(map, r.x, ny, half_w, half_h, swims, under):
				var by := _around_trunk(map, r.x, floori((ny + signf(sy) * half_h) / TILE), sy, sx, false, ny) if slips else 0.0
				if by != 0.0 and not overlaps(map, r.x + by, r.y, half_w, half_h, swims, under):
					r.x += by
				else:
					r.hit_y = true
			else:
				r.y = ny
	return r


## How far to step aside to get around the tree in the way, 0 if it isn't a tree or it is walked
## past anyway. [param at]: where it is across its way; [param cell]: the column (row) of cells
## it runs into; [param ahead], [param aside]: its steps.
static func _around_trunk(map: DungeonMap, at: float, cell: int, ahead: float, aside: float, along_x: bool, front: float) -> float:
	if map.trees.is_empty() or absf(aside) > absf(ahead) * 0.5:
		return 0.0
	var best := 0.0
	var least := INF
	for k: int in range(-1, 2):
		var side := floori(at / TILE) + k
		# The front may be in the trunk's cell already, or just before it.
		for c: int in [cell, floori(front / TILE)]:
			var tree := Vector2i(c if along_x else side, side if along_x else c)
			if map.tree_at(tree.x, tree.y) > 0 and not map.branches_at(tree.x, tree.y):
				var off := at - (side + 0.5) * TILE
				if absf(off) < least:
					least = absf(off)
					best = -1.0 if off < 0.0 else 1.0
	return best * absf(ahead) * 0.8


## [param swims]: deep water doesn't stop it. [param under]: it is down in the water, where bridges are overhead and only
## what they stand on stops it.
static func overlaps(map: DungeonMap, cx: float, cy: float, half_w: float, half_h: float, swims: bool = false, under: bool = false) -> bool:
	var x0 := floori((cx - half_w) / TILE)
	var x1 := floori((cx + half_w - 0.01) / TILE)
	var y0 := floori((cy - half_h) / TILE)
	var y1 := floori((cy + half_h - 0.01) / TILE)
	if not under and map.rail_within(x0, y0, x1, y1):
		return true
	for ty: int in range(y0, y1 + 1):
		for tx: int in range(x0, x1 + 1):
			if under and map.is_deck(tx, ty) and not map.is_under_deck(tx, ty):
				return true
			if map.is_solid(tx, ty) and not (swims and map.is_swim(tx, ty)):
				if map.tree_at(tx, ty) > 0 and not DungeonMap.trunk_hits(tx, ty, cx, cy, half_w, half_h) and not map.branches_at(tx, ty):
					continue
				return true
	return false
