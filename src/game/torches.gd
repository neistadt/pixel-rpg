class_name Torches
extends RefCounted
## Where wall torches hang and how their flames flicker. Pure rules: the view draws the
## torches and turns them into lights.
##
## A torch hangs on the face of a wall tile that has floor right below it (y points up,
## so "below" is ty - 1), where the player looks straight at it. Torches keep at least
## [param spacing] tiles between each other so rooms get pools of light with dimmer gaps.


## Torch tiles for [param map], scanned top to bottom so placement is stable for a map.
static func place(map: DungeonMap, spacing: int) -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	var gap := maxi(1, spacing)
	for ty: int in range(map.height - 1, 0, -1):
		for tx: int in map.width:
			if not is_wall_face(map, tx, ty):
				continue
			var near := false
			for other: Vector2i in placed:
				if absi(other.x - tx) < gap and absi(other.y - ty) < gap:
					near = true
					break
			if not near:
				placed.append(Vector2i(tx, ty))
	return placed


## A wall tile you see the front of: solid, with walkable floor right below it. Boss doors
## don't count, even while locked.
static func is_wall_face(map: DungeonMap, tx: int, ty: int) -> bool:
	if map.door_cells.has(ty * map.width + tx):
		return false
	return map.is_solid(tx, ty) and not map.is_solid(tx, ty - 1)


## Brightness multiplier for a flame at [param time] seconds. [param phase] keeps torches
## out of step. Stays between 0.75 and 1.0: a slow sway, a faster waver and quick dips.
static func flicker(time: float, phase: float) -> float:
	var sway := sin(time * 2.3 + phase) * 0.5 + 0.5
	var waver := sin(time * 7.9 + phase * 2.7) * 0.5 + 0.5
	var dip := maxf(0.0, sin(time * 17.3 + phase * 5.1)) * maxf(0.0, sin(time * 3.1 + phase))
	return clampf(1.0 - 0.1 * sway - 0.08 * waver - 0.07 * dip, 0.75, 1.0)


## Stable per-torch phase, so each flame flickers on its own rhythm.
static func phase_of(tile: Vector2i) -> float:
	return fmod(float(tile.x * 73 + tile.y * 151), 100.0) * 0.37
