class_name Torches
extends RefCounted
## Where wall torches hang and how their flames flicker. Pure rules: the view draws the
## torches and turns them into lights.
##
## A torch hangs on the face of a wall tile that has floor right below it (y points up,
## so "below" is ty - 1), where the player looks straight at it. Torches keep at least
## [param spacing] tiles between each other so rooms get pools of light with dimmer gaps.
##
## Each stairwell has one torch over its landing and none of the others nearby, so both of
## its copies are lit alike and changing floors shows no change (see [Stairwell]).

## No torch hangs this close (tiles) to a stairwell but its own.
const STAIRS_CLEAR := 3


## Torch tiles for [param map], scanned top to bottom so placement is stable for a map.
static func place(map: DungeonMap, spacing: int) -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	var gap := maxi(1, spacing)
	var stairwells: Array[Rect2i] = []
	for s: Stairwell in map.stairs:
		stairwells.append(s.rect(false).grow(STAIRS_CLEAR))
		stairwells.append(s.rect(true).grow(STAIRS_CLEAR))
	# On open land only the halls in it have walls.
	var areas: Array[Rect2i] = map.halls if map.windowed else ([Rect2i(0, 0, map.width, map.height)] as Array[Rect2i])
	for area: Rect2i in areas:
		if map.fort != null or _is_fort(map, area):
			continue
		for ty: int in range(area.end.y - 1, maxi(0, area.position.y - 1), -1):
			for tx: int in range(area.position.x, area.end.x):
				# Quick look first: most of a big map is open land or solid rock.
				var i := ty * map.width + tx
				if map._solid[i] == 0 or map._solid[i - map.width] == 1:
					continue
				if map.windowed and map.zone[i] == DungeonMap.ZONE_OUTDOORS:
					# A mountain's outside, seen past its corners.
					continue
				if not is_wall_face(map, tx, ty):
					continue
				var near := false
				# The newest are the closest rows.
				for k: int in range(placed.size() - 1, -1, -1):
					if placed[k].y - ty >= gap:
						break
					if absi(placed[k].x - tx) < gap:
						near = true
						break
				for r: Rect2i in stairwells:
					near = near or r.has_point(Vector2i(tx, ty))
				if not near:
					placed.append(Vector2i(tx, ty))
	for s: Stairwell in map.stairs:
		placed.append(s.torch(false))
		if s.site == null or not map.windowed:
			placed.append(s.torch(true))
	# A fort has its own.
	for site: FortSite in map.forts if map.fort == null else ([map.fort] as Array[FortSite]):
		for t: Vector3i in site.plan.torches:
			var at := Vector2i(t.x, t.y) + site.corner - map.origin
			if t.z == map.storey and at.x >= 0 and at.y >= 0 and at.x < map.width and at.y < map.height:
				placed.append(at)
	return placed


static func _is_fort(map: DungeonMap, area: Rect2i) -> bool:
	for site: FortSite in map.forts:
		if Rect2i(site.corner - map.origin, site.plan.size).encloses(area):
			return true
	return false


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
