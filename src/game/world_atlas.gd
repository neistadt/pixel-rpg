class_name WorldAtlas
extends RefCounted
## What the hero knows of a larger world as a whole: the zones they have been in, and the
## land they have seen, coarsely (one spot per [constant SPOT] x [constant SPOT] tiles), so
## the map of even a huge world stays small. Stored with the world ([LandStream]).

const SPOT := 4
const FORMAT := 1
## Spots noted past the world's edges, so what is seen there isn't cut off along a line.
const MARGIN := 16
## Seconds in another zone before it counts as gone to (walking along a border would
## announce both over and over).
const SETTLE := 1.2
## Cells noted per call, at most: land coming back from storage is a lot at once.
const AT_ONCE := 600
## Stands for the crowns of trees where a spot's ground is (no ground has this index).
const WOODS := 30

var plan: WorldPlan
## Spots per side, margins included.
var size: int
## The land seen, in tiles of the world.
var known: Rect2i = Rect2i()
## Per spot (y * size + x, y up; the first one is [constant MARGIN] out from the corner): 0 = not seen, else see [method ground_of], [method level_of].
var spots: PackedByteArray = PackedByteArray()
## Spots seen since the start, in order, so the view only paints what is new.
var news: PackedInt32Array = PackedInt32Array()
## Zone -> true.
var visited: Dictionary = {}
## Dungeon entrances seen: plan cell -> the tiles in front of them (Array[Vector2i]).
var entrances: Dictionary = {}
## What was seen in the halls of dungeons: plan cell -> 1 per cell of [method DungeonSite.inside]
## that was, row by row.
var insides: Dictionary = {}
## Has somebody told the hero whose land is whose? Only then the map can show it.
var knows_owners: bool = false
## The towns the hero has been in: plan cell -> true.
var towns: Dictionary = {}
var _zone: int = WorldPlan.NO_ZONE
var _next: int = WorldPlan.NO_ZONE
var _next_time: float = 0.0
## How much of [member WorldChart.found] was noted, and for which window.
var _noted: int = 0
## What [method note_inside] was last called with: nothing new, nothing to do.
var _inside_noted: Array = []
var _moves: int = -1


func _init(world_plan: WorldPlan) -> void:
	plan = world_plan
	size = ceili(float(plan.size * plan.cell_tiles) / SPOT) + MARGIN * 2
	spots.resize(size * size)


## Notes what [param chart] shows of the window [param map] that wasn't noted yet.
func note(map: DungeonMap, chart: WorldChart) -> void:
	if chart.moves != _moves:
		_moves = chart.moves
		_noted = 0
	var to := mini(chart.found.size(), _noted + AT_ONCE)
	for k: int in range(_noted, to):
		var i := chart.found[k]
		var tx := i % map.width + map.origin.x + MARGIN * SPOT
		var ty := i / map.width + map.origin.y + MARGIN * SPOT
		if tx % SPOT != SPOT / 2 or ty % SPOT != SPOT / 2 or tx < 0 or ty < 0 or tx >= size * SPOT or ty >= size * SPOT:
			continue
		var at := ty / SPOT * size + tx / SPOT
		if spots[at] == 0:
			# From here the halls are rock, like the hills they are in.
			var covered := not map.cover_ground.is_empty() and map.cover_ground[i] != DungeonMap.NO_COVER
			var ground := map.cover_ground[i] if covered else map.ground[i]
			ground = WOODS if not map.crowns.is_empty() and map.crowns[i] == 1 else mini(WOODS - 1, map.grounds[ground].on_map)
			spots[at] = 1 + ground * 8 + mini(7, map.cover_tiers[i] if covered else map.tiers[i])
			news.append(at)
			_know(at)
	_noted = to
	chart.noted = to
	for s: Stairwell in map.stairs:
		if s.site == null:
			continue
		var found: Array = entrances.get(s.site.cell, [])
		if found.size() == s.site.mouths().size():
			continue
		for mouth: DungeonSite.Mouth in s.site.mouths():
			var tile := s.site.front_of(mouth)
			var at := tile - map.origin
			if chart.state_at(at.x, at.y) == WorldChart.SEEN and not found.has(tile):
				found.append(tile)
				entrances[s.site.cell] = found


## The hero is in the hall of [param site]: notes what [param chart] shows of it.
func note_inside(site: DungeonSite, map: DungeonMap, chart: WorldChart) -> void:
	var now := [site, chart.found.size(), chart.moves, chart.resets]
	if now == _inside_noted:
		return
	_inside_noted = now
	var area := site.inside()
	var seen: PackedByteArray = insides.get(site.cell, PackedByteArray())
	seen.resize(area.size.x * area.size.y)
	for y: int in area.size.y:
		for x: int in area.size.x:
			if seen[y * area.size.x + x] == 1 or not site.is_inside(area.position + Vector2i(x, y)):
				continue
			var at := area.position + Vector2i(x, y) - map.origin
			if chart.state_at(at.x, at.y) == WorldChart.SEEN:
				seen[y * area.size.x + x] = 1
	insides[site.cell] = seen


## How many cells of the hall of the dungeon in [param cell] were seen.
func inside_seen(cell: Vector2i) -> int:
	return (insides[cell] as PackedByteArray).count(1) if insides.has(cell) else 0


## Was that tile of the hall of [param site] seen?
func has_seen_inside(site: DungeonSite, tile: Vector2i) -> bool:
	var area := site.inside()
	if not insides.has(site.cell) or not area.has_point(tile):
		return false
	var at := tile - area.position
	return (insides[site.cell] as PackedByteArray)[at.y * area.size.x + at.x] != 0


## The hero is in the town around [param tile].
func note_town(tile: Vector2i) -> void:
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO and plan.site_of(f).has_point(tile):
			towns[f.cell] = true


## Has the hero seen the land at [param tile]?
func has_seen(tile: Vector2i) -> bool:
	var spot := Vector2i((Vector2(tile) / SPOT).floor()) + Vector2i.ONE * MARGIN
	if spot.x < 0 or spot.y < 0 or spot.x >= size or spot.y >= size:
		return false
	return spots[spot.y * size + spot.x] != 0


## The first tile of a spot.
func tile_of(spot: int) -> Vector2i:
	return (Vector2i(spot % size, spot / size) - Vector2i.ONE * MARGIN) * SPOT


func _know(spot: int) -> void:
	var area := Rect2i(tile_of(spot), Vector2i.ONE * SPOT)
	known = known.merge(area) if known.has_area() else area


static func ground_of(spot: int) -> int:
	return (spot - 1) / 8


static func level_of(spot: int) -> int:
	return (spot - 1) % 8


## The hero is on [param tile], [param dt] seconds later. Returns the zone they have come
## to if it is another one than before, else [constant WorldPlan.NO_ZONE].
func walk(tile: Vector2i, dt: float) -> int:
	var here := plan.zone_at(Vector2i(floori(float(tile.x) / plan.cell_tiles), floori(float(tile.y) / plan.cell_tiles)))
	if here == WorldPlan.NO_ZONE or here == _zone:
		_next = WorldPlan.NO_ZONE
		return WorldPlan.NO_ZONE
	if here != _next:
		_next = here
		_next_time = 0.0
	_next_time += dt
	if _next_time < SETTLE:
		return WorldPlan.NO_ZONE
	_zone = here
	visited[here] = true
	return here


## The hero is somewhere else altogether: wherever that is gets announced.
func forget_place() -> void:
	_zone = WorldPlan.NO_ZONE
	_next = WorldPlan.NO_ZONE


## What is stored: safe to turn into bytes on another thread.
func snapshot() -> Array:
	return [FORMAT, size, visited.keys(), spots.duplicate(), entrances.duplicate(true), insides.duplicate(true), knows_owners, towns.duplicate()]


static func pack(shot: Array) -> PackedByteArray:
	return var_to_bytes([shot[0], shot[1], shot[2], (shot[3] as PackedByteArray).compress(FileAccess.COMPRESSION_ZSTD), shot[4], shot[5], shot[6], shot[7]])


## Takes over what was stored by [method pack] for the same world (anything else is ignored).
func restore(bytes: PackedByteArray) -> void:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Array or (stored as Array).size() < 4:
		return
	var d: Array = stored
	# Build 1178 stored it without margins.
	var side := int(d[1])
	var skip := (size - side) / 2
	if int(d[0]) != FORMAT or (skip != 0 and skip != MARGIN):
		return
	var raw := (d[3] as PackedByteArray).decompress(side * side, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != side * side:
		return
	for i: int in raw.size():
		if raw[i] != 0:
			var at := (i / side + skip) * size + i % side + skip
			spots[at] = raw[i]
			_know(at)
	# Added with the dungeons.
	if d.size() > 4:
		entrances = d[4]
		for cell: Vector2i in entrances:
			# One each, before there were dungeons with several.
			if entrances[cell] is Vector2i:
				entrances[cell] = [entrances[cell]]
	# Added when the map got an inside for them.
	if d.size() > 5:
		insides = d[5]
	# Added with the lands of the peoples.
	if d.size() > 6:
		knows_owners = d[6]
	if d.size() > 7:
		towns = d[7]
	for z: int in d[2]:
		if z >= 0 and z < plan.zones.size():
			visited[z] = true
