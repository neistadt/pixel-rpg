extends TestCase
## What the minimap and world map know: only discovered cells, entered zones, met bosses.


func test_only_places_in_sight_are_discovered_and_stay_discovered() -> void:
	var world := _dungeon_world()
	world.update_sight()
	var chart := world.chart
	var here := Vector2i(world.map.start_x, world.map.start_y)
	eq(chart.state_at(here.x, here.y), WorldChart.SEEN, "the hero's own cell")
	var room := world.map.boss_room.get_center()
	eq(chart.state_at(room.x, room.y), WorldChart.UNKNOWN, "boss room not seen yet")
	check(chart.found.size() < world.map.width * world.map.height / 4, "not the whole map")
	world.go_to_boss_door()
	world.update_sight()
	eq(chart.state_at(here.x, here.y), WorldChart.SEEN, "still on the map after leaving")


func test_field_of_view_off_does_not_reveal_the_map() -> void:
	var world := _dungeon_world()
	world.tuning().field_of_view = false
	world.update_sight()
	var room := world.map.boss_room.get_center()
	eq(world.chart.state_at(room.x, room.y), WorldChart.UNKNOWN, "far places stay unknown")


func test_boss_is_marked_when_met_and_changes_when_beaten() -> void:
	for ceremony: bool in [true, false]:
		var world := _dungeon_world()
		world.tuning().boss_death_ceremony = ceremony
		world.update_sight()
		eq(world.chart.bosses.size(), 0, "no mark before meeting it")
		var room := world.map.boss_room
		world.player.x = (room.position.x + room.size.x / 2.0) * GridPhysics.TILE
		world.player.y = (room.position.y + 4.0) * GridPhysics.TILE
		world.update_sight()
		eq(world.chart.bosses.size(), 1, "met")
		check(not world.chart.bosses[0].beaten, "alive")
		check(room.has_point(world.chart.bosses[0].cell), "marked in its room")
		for e: Actors.Enemy in world.enemies:
			e.hp = 0
			e.shell_hp = 0
		world.update(1.0 / 120.0)
		world.update_sight()
		eq(world.chart.bosses.size(), 1, "same mark")
		check(world.chart.bosses[0].beaten, "beaten")


func test_new_world_starts_with_an_empty_map() -> void:
	var world := _dungeon_world()
	world.update_sight()
	var resets := world.chart.resets
	world.regenerate(DungeonMap.generate(96, 96, 8, 0.35, true, true), 8)
	eq(world.chart.found.size(), 0, "nothing discovered")
	check(world.chart.resets > resets, "the view starts over")


func test_zones_are_named_once_entered_and_the_mountain_hides_the_dungeon() -> void:
	var world := _merged_world()
	var map := world.map
	world.player.x = map.arrival.x
	world.player.y = map.arrival.y
	world.update_sight()
	var chart := world.chart
	check(chart.entered.has(DungeonMap.ZONE_OUTDOORS), "outdoors entered")
	check(not chart.entered.has(DungeonMap.ZONE_DUNGEON), "dungeon not entered")
	var hidden := 0
	for i: int in map.width * map.height:
		if map.roof[i] == 1 or map.cover_ground[i] != DungeonMap.NO_COVER and map._solid[i] == 1:
			check(chart.state[i] == WorldChart.UNKNOWN, "the mountain and the dungeon under it stay off the map")
			hidden += 1
	check(hidden > 0, "there is a mountain")
	world.player.x = map.inside_arrival.x
	world.player.y = map.inside_arrival.y
	world.update_sight()
	check(chart.entered.has(DungeonMap.ZONE_DUNGEON), "dungeon entered")
	var at := map.inside_arrival / GridPhysics.TILE
	eq(chart.state_at(floori(at.x), floori(at.y)), WorldChart.SEEN, "seen from inside")
	for z: int in [DungeonMap.ZONE_OUTDOORS, DungeonMap.ZONE_DUNGEON]:
		var spot := chart.label_spot(map, z, 4.0)
		eq(map.zone_at(floori(spot.x), floori(spot.y)), z, "name sits in its own zone")
	# Each is on its own level of the map: inside no land, outside no rooms.
	var view := MapView.new(null, null, null, 1.0)
	view._world = world
	view._paint(map, chart, true)
	var sheets := view._picture(chart).sheets
	var both := [0, 0]
	for i: int in chart.found:
		var cell := Vector2i(i % map.width, i / map.width)
		var outside := map.zone[i] == DungeonMap.ZONE_OUTDOORS
		var on: MapView.Sheet = sheets[MapView.SURFACE if outside else 0]
		var other: MapView.Sheet = sheets[0 if outside else MapView.SURFACE]
		both[0] += 1 if on.has_near(Vector2(cell), 0.0) else 0
		both[1] += 1 if other.has_near(Vector2(cell), 0.0) else 0
	eq(both, [chart.found.size(), 0], "never both")
	view.free()


func test_full_map_pans_only_as_far_as_the_world() -> void:
	var world := Rect2(0, 0, 200, 300)
	var view := Vector2(100, 400)
	eq(MapView.clamp_center(Vector2(0, 0), world, view), Vector2(50, 150), "left edge; fits top to bottom")
	eq(MapView.clamp_center(Vector2(120, 9), world, view), Vector2(120, 150), "free in the middle")
	eq(MapView.clamp_center(Vector2(999, 9), world, view), Vector2(150, 150), "right edge")
	eq(MapView.clamp_center(Vector2(999, 9), world, view, 10.0), Vector2(160, 150), "a little past it with a margin")
	eq(MapView.clamp_center(Vector2(0, 0), Rect2(500, 0, 200, 300), view), Vector2(550, 150), "around what is known, wherever that is")


func test_pinching_keeps_the_place_under_the_fingers() -> void:
	var middle := Vector2(100, 100)
	var from := Vector2(60, -40)
	var next := MapView.zoomed_center(middle, from, 2.0, 5.0)
	var before := middle + Vector2(from.x, -from.y) / 2.0
	var after := next + Vector2(from.x, -from.y) / 5.0
	check(before.distance_to(after) < 0.001, "%s stays at %s" % [before, after])


func test_two_fingers_zoom_the_map_and_one_drags_it() -> void:
	var map := MapView.new(null, null, null, 1.0)
	map._world = _dungeon_world()
	map._tuning = defaults()
	map._screen = Vector2(400, 800)
	map.center = Vector2(48, 48)
	var before := map._full_px()
	map.handle(_touch(0, Vector2(150, 400), true))
	map.handle(_touch(1, Vector2(250, 400), true))
	map.handle(_drag(1, Vector2(350, 400), Vector2(100, 0)))
	check(is_equal_approx(map._full_px(), before * 2.0), "twice as far apart, twice as large: %s, %s" % [before, map._full_px()])
	check(map._tap_from == Vector2.INF, "a pinch is no tap")
	map.handle(_touch(1, Vector2(350, 400), false))
	map.handle(_drag(0, Vector2(100, 400), Vector2(-50, 0)))
	check(is_equal_approx(map._full_px(), before * 2.0), "one finger only drags")
	for _i: int in 40:
		map.zoom_at(Vector2(200, 400), 0.5)
	check(map._full_px() > 0.5, "zooming out ends: %s" % map._full_px())
	map.free()


func _touch(index: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	return e


func _drag(index: int, at: Vector2, by: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	e.relative = by
	return e


func _dungeon_world() -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	return GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true, true), t, _defs(), 7)


func _merged_world() -> GameWorld:
	var world := _dungeon_world()
	var def := TerrainDef.parse(asset("content/terrain.json"))
	world.outdoor_maker = func(s: int, w: int, h: int) -> DungeonMap: return Terrain.generate(def, w, h, s)
	world.travel()
	return world


func _defs() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/enemies.json"))


func test_the_arrow_to_a_far_place_sits_on_the_edge_of_the_minimap() -> void:
	var room := Rect2(10, 10, 100, 100)
	var hero := Vector2(60, 60)
	eq(MapView.edge_point(room, hero, Vector2(60, -900)), Vector2(60, 10), "straight up")
	eq(MapView.edge_point(room, hero, Vector2(560, 160)), Vector2(110, 70), "mostly to the right")
	eq(MapView.edge_point(room, hero, Vector2(-440, 560)), Vector2(10, 110), "into a corner")
	eq(MapView.edge_point(room, Vector2(20, 60), Vector2(20, 960)), Vector2(20, 110), "under a hero off the middle")
	check(room.grow(0.01).has_point(MapView.edge_point(room, Vector2(-30, 60), Vector2(-500, 90))), "never outside")
