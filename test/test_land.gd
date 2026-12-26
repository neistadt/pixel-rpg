extends TestCase
## The land of a larger world: made chunk by chunk, stored, and walked through a window that
## moves along with the hero.

const S := LandChunk.SIZE
const FOLDER := "user://test_worlds/land"


## A small world joined into one grid, to look at as a whole.
class Whole:
	extends RefCounted
	var width: int
	var solid: PackedByteArray = []
	var tiers: PackedByteArray = []
	var ground: PackedByteArray = []

	func _init(chunks: Dictionary, across: int) -> void:
		width = across * S
		for y: int in width:
			for cx: int in across:
				var c: LandChunk = chunks[Vector2i(cx, y / S)]
				var from := y % S * S
				solid.append_array(c.solid.slice(from, from + S))
				tiers.append_array(c.tiers.slice(from, from + S))
				ground.append_array(c.ground.slice(from, from + S))

	func reached(start: Vector2i) -> PackedByteArray:
		return Terrain._reach(solid, width, width, start)


var _world: WorldDef = null
var _terrain: TerrainDef = null


func _load() -> void:
	_world = WorldDef.parse(asset("content/world.json"))
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	check(_world != null and _terrain != null, "data: " + PixelAssets.last_error)


func _plan(seed_value: int, tiles: int = 384) -> WorldPlan:
	_load()
	var o := WorldPlanner.Options.new()
	o.world_tiles = tiles
	o.zone_tiles = 160
	return WorldPlanner.plan(_world, o, seed_value)


## Every chunk of a world, made on all processor cores.
func _make_all(maker: LandMaker) -> Dictionary:
	var across := maker.chunks_across()
	var made: Array[LandChunk] = []
	made.resize(across * across)
	var one := func(i: int) -> void: made[i] = maker.make(Vector2i(i % across, i / across))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(one, made.size(), -1, true))
	var chunks: Dictionary = {}
	for i: int in made.size():
		chunks[Vector2i(i % across, i / across)] = made[i]
	return chunks


func _same(a: LandChunk, b: LandChunk) -> bool:
	return a.ground == b.ground and a.tiers == b.tiers and a.solid == b.solid and a.rise == b.rise and a.heights == b.heights and a.trees == b.trees


## Checks that all ground of the world's zones can be walked to from the start, and that no
## hop down a ledge ends anywhere else.
func _check_walkable(plan: WorldPlan, land: Whole, name: String) -> void:
	var start := plan.tile_of(plan.start)
	var steps := 0
	while land.solid[start.y * land.width + start.x] == 1 and steps < 12:
		start.x += steps if steps % 2 == 0 else -steps
		steps += 1
	check(steps < 12, name + ": there is open ground at the start")
	var reached := land.reached(start)
	var lost := 0
	var traps := 0
	var open := 0
	var w := land.width
	for i: int in w * w:
		if land.solid[i] == 1:
			continue
		if reached[i] == 0:
			lost += 1 if plan.zone_at(Vector2i(i % w, i / w) / plan.cell_tiles) >= 0 else 0
			continue
		open += 1
		for step: int in [1, -1, w, -w]:
			for k: int in range(1, GameWorld.LEDGE_MAX_SPAN + 2):
				var j := i + step * k
				if j < 0 or j >= w * w:
					break
				if land.solid[j] == 1:
					if not _terrain.grounds[land.ground[j]].blocks_shots:
						break
					continue
				if reached[j] == 0 and land.tiers[j] < land.tiers[i]:
					traps += 1
				break
	check(open > w * w / 5, "%s: only %d cells to walk on" % [name, open])
	eq(lost, 0, name + ": ground nobody can walk to")
	eq(traps, 0, name + ": hops into a trap")


func test_everywhere_can_be_walked_to() -> void:
	for s: int in [3, 42]:
		var plan := _plan(s)
		_check_walkable(plan, Whole.new(_make_all(LandMaker.new(plan, _world, _terrain)), plan.size * plan.cell_tiles / S), "seed %d" % s)


## Grows [param reached] by hops over one-tile clefts in the rock (see [method GameWorld.gap_landing]).
func _hop_clefts(land: Whole, reached: PackedByteArray) -> void:
	var w := land.width
	var queue := PackedInt32Array()
	for i: int in reached.size():
		if reached[i] == 1:
			queue.append(i)
	while not queue.is_empty():
		var i := queue[queue.size() - 1]
		queue.resize(queue.size() - 1)
		for step: int in [1, -1, w, -w]:
			var j := i + step
			if land.solid[j] == 1:
				if _terrain.grounds[land.ground[j]].swim or land.tiers[j] >= land.tiers[i]:
					continue
				j += step
				if land.tiers[j] != land.tiers[i]:
					continue
			if land.solid[j] == 0 and reached[j] == 0:
				reached[j] = 1
				queue.append(j)


## With every pass blocked, nobody walks or hops from the start to the far side of a ridge.
func test_mountains_are_only_entered_by_a_pass() -> void:
	var plan := _plan(42, 640)
	check(plan.passes.size() >= 2, "there are passes (%d)" % plan.passes.size())
	var land := Whole.new(_make_all(LandMaker.new(plan, _world, _terrain)), plan.size * plan.cell_tiles / S)
	_check_walkable(plan, land, "with passes")
	for p: Vector2i in plan.passes:
		var way := Rect2i(plan.pass_tile(p), Vector2i.ZERO).grow(7)
		for y: int in range(way.position.y, way.end.y):
			for x: int in range(way.position.x, way.end.x):
				land.solid[y * land.width + x] = 1
	var reached := land.reached(plan.tile_of(plan.start))
	_hop_clefts(land, reached)
	var far := 0
	var crossed := 0
	for i: int in plan.kind.size():
		if plan.is_dry(i) and plan.side[i] != plan.side[plan.index(plan.start)]:
			var at := plan.tile_of(plan.cell_at(i))
			far += 1
			crossed += reached[at.y * land.width + at.x]
	check(far > 100, "there are mountains (%d cells)" % far)
	eq(crossed, 0, "cells reached without a pass")


func test_a_chunk_is_the_same_in_any_order() -> void:
	var plan := _plan(42)
	var one := LandMaker.new(plan, _world, _terrain)
	var other := LandMaker.new(_plan(42), _world, _terrain)
	var here := LandChunk.of_tile(plan.tile_of(plan.start))
	var spots: Array[Vector2i] = []
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			spots.append(here + Vector2i(dx, dy))
	var first: Dictionary = {}
	for at: Vector2i in spots:
		first[at] = one.make(at)
	spots.reverse()
	for at: Vector2i in spots:
		check(_same(first[at], other.make(at)), "chunk %s" % at)


func test_a_plan_survives_storage() -> void:
	var plan := _plan(7)
	var back := WorldPlan.from_bytes(plan.to_bytes(_world), _world)
	eq(back.kind, plan.kind, "land")
	eq(back.river_point, plan.river_point, "rivers")
	eq(back.start, plan.start, "start")
	eq(back.zones[1].name, plan.zones[1].name, "zone name")
	eq(back.features.size(), plan.features.size(), "features")
	eq(back.side, plan.side, "closed borders")
	eq(back.passes, plan.passes, "passes")
	# Worlds from before there were passes stay open.
	var outer: Array = bytes_to_var(plan.to_bytes(_world))
	var d: Array = bytes_to_var((outer[2] as PackedByteArray).decompress(int(outer[1]), FileAccess.COMPRESSION_ZSTD))
	var raw := var_to_bytes(d.slice(0, 13))
	var older := WorldPlan.from_bytes(var_to_bytes([WorldPlan.FORMAT, raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD)]), _world)
	check(older != null and older.passes.is_empty() and older.side.is_empty(), "an older plan has no closed borders")
	check(WorldPlan.from_bytes(PackedByteArray([1, 2, 3]), _world) == null, "rubbish is no plan")


func _clear_folder() -> void:
	for file: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))


## An update that makes land differently: a world walked before it keeps its old land, and the
## new land around it can still be walked everywhere.
func test_visited_land_outlives_an_update() -> void:
	_clear_folder()
	var plan := _plan(42)
	var across := plan.size * plan.cell_tiles / S
	var store := LandStore.new(plan, _world, _terrain, FOLDER)
	# "Before the update": the same plan with other noise, so other hills and shores.
	var older := _plan(42)
	older.world_seed = 777
	store._maker = LandMaker.new(older, _world, _terrain)
	var visited: Dictionary = {}
	for at: Vector2i in _make_all(store._maker):
		if at.x >= 3 and at.x < 9 and at.y >= 3 and at.y < 9:
			visited[at] = store.chunk(at)
			(visited[at] as LandChunk).version = LandMaker.VERSION + 1
	store.save()

	var after := LandStore.new(LandStore.stored_plan(FOLDER, _world), _world, _terrain, FOLDER)
	var all: Dictionary = {}
	var fitted := 0
	for y: int in across:
		for x: int in across:
			var at := Vector2i(x, y)
			all[at] = after.chunk(at)
			fitted += 1 if (all[at] as LandChunk).version == LandMaker.FITTED else 0
	for at: Vector2i in visited:
		check(_same(visited[at], all[at]), "visited chunk %s changed" % at)
	eq(after.read, visited.size(), "chunks read back")
	check(fitted > 20, "new land is fitted to the old: %d chunks" % fitted)
	_check_walkable(after.plan, Whole.new(all, across), "after an update")
	_clear_folder()


func _game(stream: LandStream, tile: Vector2i) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, [], 1)
	stream.in_step = true
	w.enter_land(stream, 1, tile)
	w.update(0.01)
	return w


func _tile(w: GameWorld) -> Vector2i:
	return Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin


## Moves the hero straight to a world tile, step by step so that the land keeps up.
func _go(w: GameWorld, to: Vector2i) -> void:
	while _tile(w) != to:
		var d := (to - _tile(w)).clamp(Vector2i(-3, -3), Vector2i(3, 3))
		w.player.x += d.x * GridPhysics.TILE
		w.player.y += d.y * GridPhysics.TILE
		w.player.hp = Actors.Player.MAX_HP
		w._follow_land()
		w.update_sight()


func test_walking_away_and_back_finds_the_same_land() -> void:
	_clear_folder()
	var plan := _plan(42)
	var store := LandStore.new(plan, _world, _terrain, FOLDER)
	var stream := LandStream.new(store)
	var middle := Vector2i(150, 190)
	var w := _game(stream, middle)
	middle = _tile(w)
	check(not stream.loading, "the hero has arrived")
	check(not w.map.is_solid(w.sight.from.x, w.sight.from.y), "on open ground")
	w.update_sight()
	var before := w.map
	var known := w.chart.state.duplicate()
	var pickup := Actors.Pickup.new(PickupDef.new(), w.player.x + 20.0, w.player.y, Vector2.ZERO, 0.0, 0.0)
	w.pickups.append(pickup)
	_go(w, middle + Vector2i(40, 0))
	check(w.map != before, "the window moved")
	eq(w.map.origin - before.origin, Vector2i(S, 0), "by one chunk")
	near(pickup.x + w.map.origin.x * 16.0, (middle.x + 0.5) * 16.0 + 20.0, 0.01, "what lies there stays there")
	_go(w, middle + Vector2i(170, 60))
	check(w.pickups.is_empty(), "far things are let go")
	var made := store.made
	_go(w, middle)
	if w.map.origin != before.origin:
		# Came in from the other side: the same land, seen through another window.
		_go(w, middle + (before.origin - w.map.origin).sign() * 12)
		_go(w, middle)
	eq(w.map.origin, before.origin, "back at the same window")
	eq(w.map.ground, before.ground, "the same ground")
	eq(w.map._solid, before._solid, "the same walls")
	eq(w.map.tiers, before.tiers, "the same levels")
	eq(w.map.banks, before.banks, "the same banks")
	var forgotten := 0
	for i: int in known.size():
		forgotten += 1 if known[i] != 0 and w.chart.state[i] == 0 else 0
	eq(forgotten, 0, "cells forgotten")
	check(store.made - made < 40, "land was read back, not made again: %d" % (store.made - made))
	w.land.save(w.map, w.chart.state)

	# And after closing the game.
	var again := LandStore.new(LandStore.stored_plan(FOLDER, _world), _world, _terrain, FOLDER)
	var map := LandWindow.build(again, before.origin / S)
	eq(again.made, 0, "nothing made anew after a restart")
	eq(map.ground, before.ground, "the same ground after a restart")
	check(map.seen[known.find(WorldChart.SEEN)] != 0, "seen land is remembered")
	_clear_folder()


func test_dying_brings_the_hero_back_to_where_they_woke_up() -> void:
	var plan := _plan(42)
	var stream := LandStream.new(LandStore.new(plan, _world, _terrain))
	stream.home = plan.tile_of(plan.start)
	var w := _game(stream, Vector2i(190, 190))
	w.respawn.revive(w)
	check(stream.loading, "the way back is being made")
	w.update(0.01)
	check((_tile(w) - stream.home).length() < 8.0, "home: %s, not %s" % [stream.home, _tile(w)])


func test_a_chunk_is_painted_the_same_through_any_window() -> void:
	var plan := _plan(42)
	var store := LandStore.new(plan, _world, _terrain)
	var baker := GroundBaker.new(_terrain)
	var corner := LandStream.corner_for(Vector2i(150, 190))
	var here := LandWindow.build(store, corner)
	var there := LandWindow.build(store, corner + Vector2i(1, -1))
	var a := baker.bake_region(here, Rect2i(S * 2, S * 2, S, S), true, 3, false, true, true, true, true)
	var b := baker.bake_region(there, Rect2i(S, S * 3, S, S), true, 3, false, true, true, true, true)
	check(a.get_data() == b.get_data(), "pixel for pixel")


## Stored worlds keep their land when the way it is made changes, but only if the new chunks
## know the old ones are different: that is what the version is for.
func test_changed_land_gets_a_new_version() -> void:
	var plan := _plan(42)
	var maker := LandMaker.new(plan, _world, _terrain)
	var sum := 0
	for at: Vector2i in [Vector2i(3, 5), Vector2i(6, 6), Vector2i(8, 2), Vector2i(2, 9), LandChunk.of_tile(plan.pass_tile(plan.passes[0]))]:
		var c := maker.make(at)
		sum = hash([sum, c.ground, c.tiers, c.solid, c.rise, c.trees])
	eq([LandMaker.VERSION, sum], [7, 1607927692], "The land is made differently now. Raise LandMaker.VERSION, then put both numbers here:")


## A world planned before there were territories (seed 42, 384 tiles).
func test_worlds_from_before_stay_as_they_were() -> void:
	_load()
	var plan := WorldPlan.from_bytes(FileAccess.get_file_as_bytes("res://test/data/old_world.bin"), _world)
	check(plan != null and plan.origins.is_empty() and plan.roads.is_empty(), "nobody owns land")
	var start := plan.start
	plan.begin("elf")
	eq([plan.start, plan.people], [start, ""], "one start for everybody")
	var maker := LandMaker.new(plan, _world, _terrain)
	var sum := 0
	for at: Vector2i in [Vector2i(3, 5), Vector2i(6, 6), Vector2i(8, 2), Vector2i(2, 9), LandChunk.of_tile(plan.pass_tile(plan.passes[0]))]:
		var c := maker.make(at)
		sum = hash([sum, c.ground, c.tiers, c.solid, c.rise, c.trees])
	eq([LandMaker.VERSION, sum], [7, 2006644125], "New land in old worlds is made differently now. Raise LandMaker.VERSION, then put both numbers here:")


## A world planned before land was kept for set places (seed 42, 1024 tiles).
func test_worlds_from_before_set_places_stay_as_they_were() -> void:
	_load()
	var plan := WorldPlan.from_bytes(FileAccess.get_file_as_bytes("res://test/data/territory_world.bin"), _world)
	check(plan != null and plan.origins.size() == 3 and plan.reserved.is_empty(), "no land kept")
	plan.begin("elf")
	var maker := LandMaker.new(plan, _world, _terrain)
	var home := LandChunk.of_tile(plan.tile_of(plan.start))
	var sum := 0
	for at: Vector2i in [home, home + Vector2i.LEFT, home + Vector2i.DOWN, Vector2i(6, 6), Vector2i(12, 9)]:
		var c := maker.make(at)
		sum = hash([sum, c.ground, c.tiers, c.solid, c.rise, c.trees])
	eq([LandMaker.VERSION, sum], [7, 2378047875], "New land in worlds from Dec 24 is made differently now. Raise LandMaker.VERSION, then put both numbers here:")


func test_the_map_shows_only_zones_the_hero_has_been_in() -> void:
	_clear_folder()
	var plan := _plan(42)
	var stream := LandStream.new(LandStore.new(plan, _world, _terrain, FOLDER))
	var w := _game(stream, plan.tile_of(plan.start))
	for _i: int in 200:
		w.player.hp = Actors.Player.MAX_HP
		w.update(0.01)
	var atlas := stream.atlas
	eq(atlas.visited.keys(), [plan.start_zone()], "only the zone the hero woke up in")
	check(w.cues.has("zone:" + plan.zones[plan.start_zone()].name), "its name is announced: %s" % str(w.cues))
	var known := atlas.spots.size() - atlas.spots.count(0)
	check(known > 5 and known < atlas.spots.size() / 4, "only the land around: %d spots" % known)
	for line: Vector2 in LandMap.outlines(plan, atlas.visited):
		var beside := false
		for d: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			beside = beside or plan.zone_at(Vector2i(line) + d) == plan.start_zone()
		check(beside, "no line away from the visited zone")
	# A closed and reopened game still knows them.
	w.land.save(w.map, w.chart.state)
	var again := LandStream.new(LandStore.new(LandStore.stored_plan(FOLDER, _world), _world, _terrain, FOLDER))
	eq(again.atlas.visited.keys(), atlas.visited.keys(), "zones after a restart")
	check(again.atlas.spots == atlas.spots, "land after a restart")
	check(again.atlas.known.has_area() and again.atlas.known == atlas.known, "how far it reaches")
	_clear_folder()


func _land_map(plan: WorldPlan, px: float) -> LandMap:
	var map := LandMap.new(PixelAssets.parse_font(asset("ui/font5x7.json")), [])
	map._atlas = WorldAtlas.new(plan)
	map._warp = true
	map._screen = Vector2(400, 800)
	map._safe = Rect2(0, 0, 400, 800)
	map._shown = Rect2(0, 0, 384, 384)
	map.px = px
	map.center = Vector2(200, 180)
	return map


func test_the_map_can_show_whose_land_is_whose() -> void:
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = 2048
	var plan := WorldPlanner.plan(WorldDef.parse(asset("content/world.json")), o, 42, "elf")
	var atlas := WorldAtlas.new(plan)
	var free := -1
	for z: WorldPlan.Zone in plan.zones:
		if z.people == "" and free < 0:
			free = plan.zones.find(z)
	var spots: Array[int] = []
	for id: int in [plan.start_zone(), free]:
		for i: int in atlas.spots.size():
			if plan.zone_at(atlas.tile_of(i) / plan.cell_tiles) == id:
				atlas.spots[i] = 1
				atlas.news.append(i)
				atlas._know(i)
				spots.append(i)
				break
	var map := LandMap.new(PixelAssets.parse_font(asset("ui/font5x7.json")), [Color.DARK_GREEN])
	map.open(atlas, Vector2.ZERO)
	var before := map._image.get_data()
	map.show_owners(true)
	eq(map._owners_seen, {"elf": true, "": true} as Dictionary[String, bool], "only those whose land was seen")
	var colors: Array[Color] = []
	for i: int in spots:
		colors.append(map._image.get_pixel(i % atlas.size, atlas.size - 1 - i / atlas.size))
	check(colors[0] != colors[1], "told apart")
	eq(map._image.get_pixel(0, 0).a, 0.0, "nothing of what is unknown")
	# Told of all their lands: outlines and names, also where the hero hasn't been.
	map.refresh(Vector2(400, 800), Rect2(0, 0, 400, 800), 1.0, false, Vector2.ZERO, 800.0)
	for id: String in ["human", "elf", "orc"]:
		check(not map._lands[id].is_empty(), id + " have an outline")
		var middle := map._land_middles[id]
		eq(plan.zones[plan.zone_at(Vector2i(middle))].people, id, "the name is on their land")
		check(map._shown.has_point(middle * plan.cell_tiles), "the map reaches there")
		for k: int in range(0, map._lands[id].size(), 2):
			# No border between two zones of theirs: that would be a detail.
			var a := map._lands[id][k]
			var along := map._lands[id][k + 1] - a
			var beside := Vector2(along.y, along.x) / 2.0
			var sides: Array[bool] = []
			for at: Vector2 in [a + along / 2.0 + beside, a + along / 2.0 - beside]:
				var zone := plan.zone_at(Vector2i(at.floor()))
				sides.append(zone != WorldPlan.NO_ZONE and plan.zones[zone].people == id)
			if sides[0] == sides[1]:
				check(false, "a line inside the land of " + id)
				break
	map.show_owners(false)
	map.refresh(Vector2(400, 800), Rect2(0, 0, 400, 800), 1.0, false, Vector2.ZERO, 800.0)
	check(not map._shown.has_point(map._land_middles["orc"] * plan.cell_tiles), "and no further than what was seen without it")
	check(map._image.get_data() == before, "and back")
	check(not atlas.knows_owners, "a stranger doesn't know")
	atlas.knows_owners = true
	var again := WorldAtlas.new(plan)
	again.restore(WorldAtlas.pack(atlas.snapshot()))
	check(again.knows_owners, "once told, the hero remembers")
	map.free()


func test_a_tap_on_the_debug_map_offers_every_place_there() -> void:
	var plan := _plan(42)
	var map := _land_map(plan, 2.0)
	var tile := Vector2(230.5, 150.5)
	eq(map.tile_at(map._to_screen(tile)), Vector2i(230, 150), "there and back")
	# Two features in one zone, one in another.
	plan.features.clear()
	var zone := plan.start_zone()
	var cells: Array[Vector2i] = [plan.start, plan.zones[zone].center]
	for cell: Vector2i in cells:
		var f := WorldPlan.Placed.new()
		f.feature = "dungeon"
		f.zone = zone
		f.cell = cell
		plan.features.append(f)
	var elsewhere := (zone + 1) % plan.zones.size()
	var other := WorldPlan.Placed.new()
	other.feature = "tower"
	other.zone = elsewhere
	other.cell = plan.zones[elsewhere].center
	plan.features.append(other)
	plan.passes.clear()
	var at := map._to_screen(Vector2(plan.tile_of(cells[1])))
	var places := map.places_at(at)
	eq(places.map(func(p: LandMap.Destination) -> Vector2i: return p.tile), [plan.tile_of(cells[1]), plan.tile_of(cells[1]), plan.tile_of(cells[0])], "here, then the zone's features, nearest first")
	check(places[0].name.contains(plan.zones[zone].name) and places[1].name.ends_with(", dungeon") and places[2].name.ends_with(", dungeon") and places[1].name != places[2].name, "named: %s, %s" % [places[0].name, places[1].name])
	places = map.places_at(map._to_screen(Vector2(plan.tile_of(other.cell))))
	check(places.any(func(p: LandMap.Destination) -> bool: return p.name.begins_with("tower")), "any kind of feature")
	plan.features.clear()
	eq(map.places_at(at).size(), 1, "nothing to choose from")
	eq(map.places_at(map._to_screen(Vector2(-50, 3))).size(), 0, "nowhere outside the world")
	map.free()


func test_borders_show_only_where_they_were_seen() -> void:
	var plan := _plan(42)
	var id := plan.start_zone()
	var atlas := WorldAtlas.new(plan)
	atlas.visited[id] = true
	var lines := LandMap.outlines(plan, atlas.visited)
	eq(LandMap.seen_part(lines, atlas).size(), 0, "nothing seen yet")
	# A few spots along one line of it are seen, from the inside.
	var middle := (lines[0] + lines[1]) / 2.0 * plan.cell_tiles
	var near := Rect2i(Vector2i(middle), Vector2i.ZERO).grow(6)
	for i: int in atlas.spots.size():
		var tile := atlas.tile_of(i)
		if near.has_point(tile) and plan.zone_at(Vector2i((Vector2(tile) / plan.cell_tiles).floor())) == id:
			atlas.spots[i] = 9
			atlas.news.append(i)
			atlas._know(i)
	var seen := LandMap.seen_part(lines, atlas)
	check(seen.size() >= 2 and seen.size() < lines.size(), "%d of %d points" % [seen.size(), lines.size()])
	for p: Vector2 in seen:
		check(p.distance_to(middle / plan.cell_tiles) < 1.0, "%s is close to what was seen" % p)
	var map := _land_map(plan, 0.0)
	map._colors.resize(40)
	map.open(atlas, middle)
	map.refresh(Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0, false, middle, 800.0)
	eq(map._shown, Rect2(atlas.known), "zooming out stops there")
	check(map._name_spot(id).distance_to(middle) < 12.0, "the name is there too")
	map.refresh(Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0, true, middle, 800.0)
	eq(map._name_spot(id), Vector2(plan.tile_of(plan.zones[id].center)), "but in the middle on the debug map")
	map.free()


func test_zone_names_come_in_when_zoomed_in() -> void:
	var plan := _plan(42)
	var map := _land_map(plan, 0.0)
	var id := plan.start_zone()
	check(not map._name_fits(id), "not with the whole debug map in view")
	map.px = map._all_px() * 8.0
	check(map._name_fits(id), "close by")
	map.free()


func test_looking_around_in_the_background_finds_the_same() -> void:
	var plan := _plan(42)
	var map := LandWindow.build(LandStore.new(plan, _world, _terrain), LandStream.corner_for(plan.tile_of(plan.zones[1].center)))
	var now := Sight.new()
	var later := Sight.new()
	later.background = true
	var found: Dictionary = {}
	for step: int in 12:
		var cell := Vector2i(70 + step, 80)
		now.look(map, cell, 30)
		later.look(map, cell, 30)
		for i: int in later.fresh:
			found[i] = true
		if later._task >= 0:
			while not WorkerThreadPool.is_task_completed(later._task):
				OS.delay_msec(1)
			later.look(map, cell, 30)
		for i: int in later.fresh:
			found[i] = true
		eq(later.from, cell, "caught up")
		check(now.visible == later.visible and now.seen == later.seen and now.open == later.open, "the same at step %d" % step)
	eq(found.size(), now.seen.count(1), "each cell reported once it was seen")
	# A scout comes back just when the hero jumps far ahead: what it saw counts too.
	now.take_fresh()
	later.take_fresh()
	later.look(map, Vector2i(82, 80), 30)
	while later._task >= 0 and not WorkerThreadPool.is_task_completed(later._task):
		OS.delay_msec(1)
	var known := later.seen.count(1)
	later.look(map, Vector2i(95, 80), 30)
	eq(later.from, Vector2i(95, 80), "looked right away")
	eq(later.take_fresh().size(), later.seen.count(1) - known, "nothing seen on the way is lost")
	# The window moves on: the same land stays in sight without looking again.
	var next := DungeonMap.new(LandWindow.CELLS, LandWindow.CELLS, map._solid, 0, 0)
	next.seen = map.seen
	var before := now.visible.count(1)
	now.move_window(next, Vector2i(S, 0))
	eq(now.from, Vector2i(81 - S, 80), "the hero's cell on the new window")
	eq(now.visible.count(1), before, "as much in sight as before")
	later.reset()


func test_land_seen_just_before_the_window_moves_still_gets_on_the_map() -> void:
	var plan := _plan(42)
	var store := LandStore.new(plan, _world, _terrain)
	var corner := LandStream.corner_for(plan.tile_of(plan.zones[1].center))
	var map := LandWindow.build(store, corner)
	var sight := Sight.new()
	var chart := WorldChart.new()
	var enemies: Array[Actors.Enemy] = []
	var atlas := WorldAtlas.new(plan)
	sight.move_window(map, Vector2i.ZERO)
	chart.move_window(map, Vector2i(LandWindow.CELLS, 0))
	sight.look(map, Vector2i(96, 80), 30)
	chart.update(map, sight, 30, enemies)
	# Nobody has painted or noted any of it when the hero crosses over.
	var next := LandWindow.build(store, corner + Vector2i(1, 0))
	sight.move_window(next, Vector2i(S, 0))
	chart.move_window(next, Vector2i(S, 0))
	var listed: Dictionary = {}
	for i: int in chart.found:
		listed[i] = true
	var missing := 0
	for i: int in chart.state.size():
		if chart.state[i] == WorldChart.SEEN and not listed.has(i):
			missing += 1
	eq(missing, 0, "seen cells nobody will paint")
	for _i: int in 20:
		atlas.note(next, chart)
	check(atlas.spots.count(0) < atlas.spots.size() - 50, "and the big map has them too")


func test_the_hero_starts_on_a_beach_beside_the_wreck() -> void:
	var scenery := SceneryDef.parse(asset("content/scenery.json"))
	check(scenery != null, "scenery: " + PixelAssets.last_error)
	# Only the wreck, without the neighbor's home.
	scenery.scenes.erase("home_farm")
	for seed_value: int in [42, 5, 7, 11]:
		var plan := _plan(seed_value)
		var store := LandStore.new(plan, _world, _terrain)
		store.scenery = scenery
		var stream := LandStream.new(store)
		stream.home = plan.tile_of(plan.start)
		var w := _game(stream, stream.home)
		var name := "seed %d" % seed_value
		eq(_wreckage(w.map).size(), scenery.scenes["shipwreck"].items.size() + 1, name + ": the wreck and the one who had the sword are there")
		var to_water := 99
		for p: Scenery.Prop in _wreckage(w.map):
			for c: Vector2i in p.cells() if p.def.id == "rowboat" else ([] as Array[Vector2i]):
				for dy: int in range(-4, 5):
					for dx: int in range(-4, 5):
						var g := w.map.ground_at(c.x + dx - w.map.origin.x, c.y + dy - w.map.origin.y)
						if g.wade or g.swim:
							to_water = mini(to_water, maxi(absi(dx), absi(dy)))
		check(to_water <= 2, "%s: the boat is at the water (%d tiles)" % [name, to_water])
		eq(_tile(w), store.start_scene().hero, name + ": the hero is beside it")
		eq(stream.home, _tile(w), name + ": and comes back there")
		var here := _tile(w) - w.map.origin
		eq(w.map.ground_at(here.x, here.y).id, "sand", name + ": on sand")
		var water := 0
		for dy: int in range(-14, 15):
			for dx: int in range(-14, 15):
				var g := w.map.ground_at(here.x + dx, here.y + dy)
				water += 1 if g != null and (g.wade or not g.walkable) else 0
		check(water > 20, "%s: by the water (%d tiles)" % [name, water])
		# Nobody walks through it, everybody gets around it, and arrows fly over it.
		var solid := PackedByteArray()
		for y: int in w.map.height:
			for x: int in w.map.width:
				solid.append(1 if w.map.is_solid(x, y) else 0)
		var reached := Terrain._reach(solid, w.map.width, w.map.height, here)
		for prop: Scenery.Prop in _wreckage(w.map):
			for c: Vector2i in prop.cells():
				var at := c - w.map.origin
				check(w.map.is_solid(at.x, at.y), name + ": solid")
				check(not w.map.blocks_flight(at.x, at.y), name + ": low")
				for side: Vector2i in LandMaker.SIDES:
					var n := at + side
					check(w.map.is_solid(n.x, n.y) or reached[n.y * w.map.width + n.x] == 1, name + ": open around it")
		# The next window has it in the same place.
		var other := LandWindow.build(store, w.map.origin / S + Vector2i(1, 0))
		for prop: Scenery.Prop in _wreckage(other):
			for c: Vector2i in prop.cells():
				check(other.is_solid(c.x - other.origin.x, c.y - other.origin.y), name + ": the same from the next window")


func test_a_world_walked_in_keeps_its_plan() -> void:
	_clear_folder()
	var plan := _plan(42)
	LandStore.new(plan, _world, _terrain, FOLDER)
	var other := WorldPlanner.Options.new()
	other.world_tiles = 512
	other.zone_tiles = 160
	eq(LandStore.plan_for(FOLDER, _world, other, 7).start, plan.start, "played before: as stored")
	eq(LandStore.plan_for("", _world, other, 7).world_seed, 7, "never played: planned now")
	_clear_folder()


## The things of the wreck on [param map], without the rocks in the sea.
func _wreckage(map: DungeonMap) -> Array[Scenery.Prop]:
	return map.props.filter(func(p: Scenery.Prop) -> bool: return not p.def.id.begins_with("reef"))
