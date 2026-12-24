extends TestCase
## Waypoints: where they stand, waking them, traveling, coming to there after dying, and XP for what is found.

var _world: WorldDef
var _terrain: TerrainDef
var _plans: Dictionary = {}


func _plan(seed_value: int, tiles: int = 1024) -> WorldPlan:
	_world = WorldDef.parse(asset("content/world.json"))
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	if not _plans.has(seed_value):
		var o := WorldPlanner.Options.new()
		o.world_tiles = tiles
		_plans[seed_value] = WorldPlanner.plan(_world, o, seed_value, "human")
	return _plans[seed_value]


func _game(seed_value: int = 42) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var plan := _plan(seed_value)
	var stream := LandStream.new(LandStore.new(plan, _world, _terrain))
	stream.in_step = true
	stream.home = plan.tile_of(plan.start)
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, [], 1)
	w.enter_land(stream, 1, stream.home)
	w.update(0.01)
	return w


func _sites(w: GameWorld) -> Array[WaypointSites.Site]:
	w.land.store.waypoints_in(Rect2i(0, 0, 1, 1))
	return w.land.store._waypoints.all


## The first [param count] waypoints outside towns, each found.
func _found(w: GameWorld, count: int) -> Array[WaypointSites.Site]:
	var out: Array[WaypointSites.Site] = []
	for s: WaypointSites.Site in _sites(w):
		if out.size() < count and not s.is_town() and not s.tries.is_empty():
			w.land.store.waypoints_in(Rect2i(s.tries[0], Vector2i.ONE))
			if s.tile != WaypointSites.NOWHERE:
				out.append(s)
	return out


func _tile(w: GameWorld) -> Vector2i:
	return Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin


func _go(w: GameWorld, tile: Vector2i) -> void:
	w.land.go_to(tile)
	w.update(0.01)
	w.update(0.01)


func _step(w: GameWorld, seconds: float) -> void:
	for _i: int in ceili(seconds / 0.05):
		w.update(0.05)


func test_every_zone_and_town_has_one() -> void:
	var plan := _plan(42, 1024)
	var sites := WaypointSites.of(plan, null)
	var ids: Dictionary = {}
	for s: WaypointSites.Site in sites.all:
		check(not ids.has(s.id), "twice: " + s.id)
		ids[s.id] = true
		check(WaypointSites.name_of(plan, s.id) != "", s.id + " has a name")
		check(s.tile != WaypointSites.NOWHERE or not s.tries.is_empty(), s.id + " has a place")
	var with_town: Dictionary = {}
	for f: WorldPlan.Placed in plan.features:
		if WaypointSites.is_town(f):
			check(ids.has(WaypointSites.town_id(f)), f.name + " has one")
			with_town[f.zone] = true
			var middle := plan.site_of(f).position + Vector2i(TownSite.SQUARE.floor())
			check(sites.all.any(func(s: WaypointSites.Site) -> bool: return s.tile == middle), "in the middle of the square of " + f.name)
	for z: int in plan.zones.size():
		check(ids.has("zone:%d" % z) != with_town.has(z), "one in zone %d" % z)


func test_they_stand_on_open_ground_in_their_zone() -> void:
	var w := _game()
	var plan := w.land.store.plan
	var none := 0
	for s: WaypointSites.Site in _sites(w).slice(0, 14):
		if s.is_town():
			continue
		w.land.store.waypoints_in(Rect2i(s.tries[0], Vector2i.ONE) if not s.tries.is_empty() else Rect2i(s.tile, Vector2i.ONE))
		if s.tile == WaypointSites.NOWHERE:
			none += 1
			continue
		eq("zone:%d" % plan.zone_at(s.tile / plan.cell_tiles), s.id, "in its zone")
		var map := LandWindow.build(w.land.store, LandStream.corner_for(s.tile))
		var c := s.tile - map.origin
		check(map.waypoints.has(s), "on the map")
		check(map.is_solid(c.x, c.y), "the stone is solid")
		for dy: int in range(-WaypointSites.ROOM, WaypointSites.ROOM + 1):
			for dx: int in range(-WaypointSites.ROOM, WaypointSites.ROOM + 1):
				if dx != 0 or dy != 0:
					check(not map.is_solid(c.x + dx, c.y + dy), "%s: room at %d,%d" % [s.id, dx, dy])
	check(none <= 1, "zones without a place: %d" % none)


func test_they_stay_where_they_are() -> void:
	const FOLDER := "user://test_waypoints"
	for file: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))
	var plan := _plan(42)
	var tiles: Array[Vector2i] = []
	for round_number: int in 2:
		var store := LandStore.new(plan, _world, _terrain, FOLDER)
		if round_number == 0:
			store.waypoints_in(Rect2i(0, 0, 1, 1))
		var planned := WaypointSites.of(plan, null)
		var first := planned.all.filter(func(s: WaypointSites.Site) -> bool: return not s.is_town())[0] as WaypointSites.Site
		for s: WaypointSites.Site in store.waypoints_in(Rect2i(first.tries[0], Vector2i.ONE).grow(WaypointSites.FAR)):
			if s.id == first.id:
				tiles.append(s.tile)
		if round_number == 1:
			eq(store.made, 0, "not looked for again")
	eq(tiles.size(), 2, "found both times")
	eq(tiles[0], tiles[-1], "the same tile")
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))


func test_waking_traveling_and_dying() -> void:
	var w := _game()
	w.play_log.on = true
	var two := _found(w, 2)
	w.respawn.died(w)
	w.update(0.01)
	check(_tile(w).distance_to(w.land.home) < 12.0, "none awake: back on the beach")

	_go(w, two[0].tile - Vector2i(0, 9))
	check(w.waypoints.awake.is_empty(), "asleep from afar")
	check(not w.waypoints.touch(w), "nothing to touch")
	for s: WaypointSites.Site in two:
		_go(w, s.arrival())
		eq(w.waypoints.awake.get(s.id, Vector2i.ZERO), s.tile, "awake")
	check(w.waypoints.touch(w) and w.waypoints.asked, "asks for the list")
	check(not w.waypoints.travel(w, two[1].id), "already here")
	check(not w.waypoints.travel(w, "zone:999"), "unknown")
	check(w.waypoints.travel(w, two[0].id), "off")
	var hp := w.player.hp
	w.move_target = Vector2(500.0, 0.0)
	w.has_move_target = true
	_step(w, Waypoints.LEAVE_TIME * 0.5)
	eq(_tile(w), two[1].arrival(), "stands still while leaving")
	w.has_move_target = false
	_step(w, Waypoints.LEAVE_TIME + Waypoints.ARRIVE_TIME)
	eq(w.waypoints.step, Waypoints.Step.NONE, "there")
	check(_tile(w).distance_to(two[0].arrival()) < 2.0, "in front of the other one")
	eq(w.player.hp, hp, "unhurt")

	_go(w, two[1].tile + Vector2i(14, 0))
	w.respawn.died(w)
	_step(w, 1.5)
	check(_tile(w).distance_to(two[1].arrival()) < 2.0, "comes to at the nearest one")
	w.tuning().wake_at_waypoint = false
	w.respawn.died(w)
	_step(w, 1.5)
	check(_tile(w).distance_to(w.land.home) < 12.0, "TUNE: the beach")
	for kind: String in ["waypoint", "travel", "woke"]:
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == kind), "noted: " + kind)


func test_the_veil_never_jumps() -> void:
	var p := Waypoints.new()
	var last := 0.0
	for step: Waypoints.Step in [Waypoints.Step.LEAVING, Waypoints.Step.ARRIVING]:
		p.step = step
		var time := Waypoints.LEAVE_TIME if step == Waypoints.Step.LEAVING else Waypoints.ARRIVE_TIME
		for k: int in 61:
			p.age = time * k / 60.0
			check(absf(p.veil() - last) < 0.08, "a step of %.2f" % absf(p.veil() - last))
			last = p.veil()
	near(last, 0.0, 0.001, "gone in the end")


func test_finding_things_gives_xp_once() -> void:
	var w := _game()
	var d := w.discoveries
	eq(d.came_to(w, 0), 0, "nothing for where they woke up")
	var worth := d.came_to(w, 1)
	check(worth >= _world.discovery_zone, "a new zone: %d" % worth)
	eq(w.leveling.total, worth, "it counts")
	eq(d.came_to(w, 1), 0, "only once")
	for f: WorldDef.Feature in _world.features:
		check(f.xp > 0, f.id + " is worth something")
	check(Discoveries.worth(20, 5, w) > Discoveries.worth(20, 1, w), "more where it is dangerous")


func test_saved_with_the_game() -> void:
	var w := _game()
	var one := _found(w, 1)[0]
	_go(w, one.arrival())
	w.discoveries.came_to(w, 1)
	var game := SavedGame.from_bytes(SavedGame.of(w).to_bytes())
	eq(game.waypoints, w.waypoints.to_dict(), "waypoints")
	w.resume(w.land, game)
	eq(w.waypoints.awake.get(one.id, Vector2i.ZERO), one.tile, "still awake")
	eq(w.discoveries.came_to(w, 1), 0, "found before")
	# A game from before there were any.
	w.land.atlas.visited[2] = true
	game.waypoints = {}
	game.found = {}
	w.resume(w.land, game)
	check(w.waypoints.awake.is_empty(), "none awake")
	eq(w.discoveries.came_to(w, 2), 0, "nothing for land seen long ago")


func test_the_list_has_the_nearest_first() -> void:
	var awake: Dictionary[String, Vector2i] = {"a": Vector2i(0, 0), "b": Vector2i(900, 0), "c": Vector2i(0, 100)}
	var want: Array[String] = ["c", "b"]
	eq(TravelView.others(awake, "a"), want, "sorted, without this one")
	eq(TravelView.walk_for(900.0), "2 min walk", "minutes")
	eq(TravelView.walk_for(150.0), "20 s walk", "seconds")
