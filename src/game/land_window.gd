class_name LandWindow
extends RefCounted
## The part of a larger world that is in play: [constant CHUNKS] x [constant CHUNKS] chunks
## around the hero as one [DungeonMap], so all rules work in it as on any map. Its
## [member DungeonMap.origin] says where in the world it is. As the hero walks, [LandStream]
## makes the next one, and what they share is the same cell for cell.

const CHUNKS := 5
const CELLS := CHUNKS * LandChunk.SIZE


## The window whose lower left chunk is [param corner].
static func build(store: LandStore, corner: Vector2i) -> DungeonMap:
	const S := LandChunk.SIZE
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	var solid := PackedByteArray()
	var rise := PackedByteArray()
	var seen := PackedByteArray()
	var heights := PackedByteArray()
	var trees := PackedByteArray()
	for cy: int in CHUNKS:
		var row: Array[LandChunk] = []
		for cx: int in CHUNKS:
			row.append(store.chunk(corner + Vector2i(cx, cy)))
		for y: int in S:
			for c: LandChunk in row:
				ground.append_array(c.ground.slice(y * S, y * S + S))
				tiers.append_array(c.tiers.slice(y * S, y * S + S))
				solid.append_array(c.solid.slice(y * S, y * S + S))
				rise.append_array(c.rise.slice(y * S, y * S + S))
				seen.append_array(c.seen.slice(y * S, y * S + S))
				heights.append_array(c.heights.slice(y * S, y * S + S))
				trees.append_array(c.trees.slice(y * S, y * S + S))
	var area := Rect2i(corner * S, Vector2i(CELLS, CELLS))
	var decks := store.lay_roads(area, ground, solid, trees)
	var props: Array[Scenery.Prop] = []
	var scene := store.start_scene()
	var beach := store.terrain.ground_index(scene.ground)
	for t: Vector2i in scene.beach:
		if area.has_point(t):
			ground[(t.y - area.position.y) * CELLS + t.x - area.position.x] = beach
			trees[(t.y - area.position.y) * CELLS + t.x - area.position.x] = 0
	var cove := store.start_cove()
	for p: Scenery.Prop in scene.props:
		if not area.grow(8).has_point(Vector2i(p.at)):
			continue
		props.append(p)
	var map := DungeonMap.new(CELLS, CELLS, solid, CELLS / 2, CELLS / 2)
	map.windowed = true
	map.origin = corner * S
	map.outdoor = true
	map.props = props
	map.grounds = store.terrain.grounds
	map.terrain = store.terrain
	map.ground = ground
	map.decks = decks
	map.tiers = tiers
	map.rise = rise
	map.seen = seen
	map.heights.resize(CELLS * CELLS)
	for i: int in CELLS * CELLS:
		map.heights[i] = heights[i] / 32.0
	if cove != null:
		cove.stamp(map, trees)
		map.cove = cove
		if store.scenery != null and store.scenery.cove != null and store.scenery.cove.reef != null:
			props.append_array(Reef.of(cove, store.scenery, map))
	var home := store.start_home()
	if home != null:
		home.stamp(map, trees)
		map.home = home
		for p: Scenery.Prop in home.props:
			if area.grow(8).has_point(Vector2i(p.at)):
				props.append(p)
	for town: TownSite in store.towns_in(area):
		town.stamp(map, trees)
	for s: TownSite.Sign in store.road_signs_in(area):
		RoadSigns.stamp(s, store.scenery.by_id("signpost"), map, trees)
	# The wreck stands on the beach, whatever was there before.
	for p: Scenery.Prop in props:
		var piece := p.def as FortDef.Piece
		if piece != null and piece.hangs:
			# Rugs, and what hangs on the walls of a home.
			continue
		for c: Vector2i in p.cells():
			if area.has_point(c):
				map._solid[(c.y - area.position.y) * CELLS + c.x - area.position.x] = 1
				if p.def.breaks:
					map.pots[c] = p
	var clear: Array[Rect2i] = []
	for site: DungeonSite in store.dungeons_in(area):
		site.stamp(map)
		clear.append(site.clearing())
	clear.append_array(scene.treeless())
	if scene.loot != "":
		# The sword is there to be seen: no tree on it or in front of it.
		clear.append(Rect2i(Vector2i(scene.loot_at.floor()) - Vector2i(2, 3), Vector2i(5, 6)))
	if home != null:
		if area.has_point(home.person):
			map._solid[(home.person.y - area.position.y) * CELLS + home.person.x - area.position.x] = 1
		if home.has_camp():
			if area.has_point(home.hunter):
				map._solid[(home.hunter.y - area.position.y) * CELLS + home.hunter.x - area.position.x] = 1
		for place: Rect2i in home.places():
			# The pack is to be seen: no tree in front of the camp.
			clear.append(place.grow_side(SIDE_TOP, 3))
		clear.append(home.yard_area())
		clear.append(home.house.behind())
		clear.append(home.den.behind())
		clear.append(home.ruins_area())
	for site: WaypointSites.Site in store.waypoints_in(area):
		WaypointSites.stamp(site, map, trees, store)
		clear.append(site.clearing())
	Woods.lay(map, trees, clear)
	map.banks = Terrain._banks(store.terrain, map.rise, map.tiers, map.ground, CELLS, CELLS)
	# No surf in the pond of the first valley.
	ShoreWaves.prepare(map, func(tile: Vector2i) -> bool: return (cove == null or not cove.is_way(tile)) and Scenery._by_ocean(store.plan, tile))
	# Worked out here, on the background thread, instead of when the hero gets there.
	map.floor_cells()
	Sight.prepare(map)
	if map.has_zones():
		map.surface = Overworld.surface(map)
	for site: FortSite in map.forts:
		map.storeys[site.cell] = site.raise(map)
	return map


## Per-cell values of a window as seen from another one [param by] cells further on: what
## both cover comes from [param old], the rest from [param fresh].
static func moved(old: PackedByteArray, fresh: PackedByteArray, by: Vector2i) -> PackedByteArray:
	if absi(by.x) >= CELLS or absi(by.y) >= CELLS:
		return fresh
	var out := PackedByteArray()
	for y: int in CELLS:
		var from := (y + by.y) * CELLS
		if y + by.y < 0 or y + by.y >= CELLS:
			out.append_array(fresh.slice(y * CELLS, y * CELLS + CELLS))
			continue
		if by.x < 0:
			out.append_array(fresh.slice(y * CELLS, y * CELLS - by.x))
		out.append_array(old.slice(from + maxi(0, by.x), from + CELLS + mini(0, by.x)))
		if by.x > 0:
			out.append_array(fresh.slice(y * CELLS + CELLS - by.x, y * CELLS + CELLS))
	return out


## The cells both a window and the one [param by] cells further on cover, in the new one.
static func shared(by: Vector2i) -> Rect2i:
	return Rect2i(-by, Vector2i(CELLS, CELLS)).intersection(Rect2i(0, 0, CELLS, CELLS))
