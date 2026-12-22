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


static func move(map: DungeonMap, x: float, y: float, half_w: float, half_h: float, dx: float, dy: float, swims: bool = false) -> MoveResult:
	var steps := maxi(1, ceili(maxf(absf(dx), absf(dy))))
	var sx := dx / steps
	var sy := dy / steps
	var r := MoveResult.new()
	r.x = x
	r.y = y
	for _i: int in steps:
		if not r.hit_x and sx != 0.0:
			var nx := r.x + sx
			if overlaps(map, nx, r.y, half_w, half_h, swims):
				r.hit_x = true
			else:
				r.x = nx
		if not r.hit_y and sy != 0.0:
			var ny := r.y + sy
			if overlaps(map, r.x, ny, half_w, half_h, swims):
				r.hit_y = true
			else:
				r.y = ny
	return r


## [param swims]: deep water doesn't stop it.
static func overlaps(map: DungeonMap, cx: float, cy: float, half_w: float, half_h: float, swims: bool = false) -> bool:
	var x0 := floori((cx - half_w) / TILE)
	var x1 := floori((cx + half_w - 0.01) / TILE)
	var y0 := floori((cy - half_h) / TILE)
	var y1 := floori((cy + half_h - 0.01) / TILE)
	for ty: int in range(y0, y1 + 1):
		for tx: int in range(x0, x1 + 1):
			if map.is_solid(tx, ty) and not (swims and map.is_swim(tx, ty)):
				return true
	return false
