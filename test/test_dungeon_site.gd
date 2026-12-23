extends TestCase
## Dungeons at their planned spots in a larger world: the hill with the cave mouth, the way
## down into the floors and back, and storing them.

const FOLDER := "user://test_worlds/dungeons"

var _def: DungeonDef = null


func _store(seed_value: int, folder: String = "") -> LandStore:
	var world := WorldDef.parse(asset("content/world.json"))
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	_def = DungeonDef.parse_all(asset("content/dungeons.json"))[0]
	var o := WorldPlanner.Options.new()
	o.world_tiles = 512
	o.zone_tiles = 160
	var store := LandStore.new(WorldPlanner.plan(world, o, seed_value), world, terrain, folder)
	store.add_dungeons([_def])
	return store


func _clear_folder() -> void:
	for file: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))


func _all(store: LandStore) -> Array[DungeonSite]:
	var tiles := store.plan.size * store.plan.cell_tiles
	return store.dungeons_in(Rect2i(0, 0, tiles, tiles))


func _planned(store: LandStore) -> int:
	return store.plan.features.filter(func(f: WorldPlan.Placed) -> bool: return f.feature == "dungeon").size()


## The window around the entrance of [param site].
func _window(store: LandStore, site: DungeonSite) -> DungeonMap:
	return LandWindow.build(store, LandStream.corner_for(site.front()))


func test_every_planned_dungeon_finds_a_place() -> void:
	for s: int in [3, 42]:
		var store := _store(s)
		var sites := _all(store)
		eq(sites.size(), _planned(store), "seed %d" % s)
		for site: DungeonSite in sites:
			var map := _window(store, site)
			var plain := LandWindow.build(_store_without(store), LandStream.corner_for(site.front()))
			var from := site.front() - map.origin
			var reached := Terrain._reach(map._solid, map.width, map.height, from)
			var stairs := site.stairs().moved(-map.origin)
			check(reached[stairs.opening(false)[0].y * map.width + stairs.opening(false)[0].x] == 1, "seed %d: the stairs can be walked to" % s)
			# The hill closes nothing off.
			var before := Terrain._reach(plain._solid, map.width, map.height, from)
			var lost := 0
			for i: int in before.size():
				if before[i] == 1 and reached[i] == 0 and map._solid[i] == 0:
					lost += 1
			eq(lost, 0, "seed %d: ground cut off" % s)


func _store_without(store: LandStore) -> LandStore:
	var world := WorldDef.parse(asset("content/world.json"))
	return LandStore.new(store.plan, world, store.terrain)


func test_harder_zones_have_deeper_dungeons() -> void:
	_store(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	eq(_def.floors_in_zone(1, 10, rng), _def.difficulties[0].x, "easiest zone")
	check(_def.floors_in_zone(10, 10, rng) >= _def.difficulties[-1].x, "hardest zone")
	check(_def.floors_in_zone(14, 10, rng) <= _def.difficulties[-1].y, "beyond it")


func _game(store: LandStore) -> GameWorld:
	var g := GameWorld.new(DungeonMap.generate(48, 48, 5), defaults(), EnemyDef.parse_all(asset("content/enemies.json")), 5)
	var stream := LandStream.new(store)
	stream.in_step = true
	g.enter_land(stream, 5, store.plan.tile_of(store.plan.start))
	return g


## Puts the hero [param past] pixels past the middle of the landing.
func _on_landing(g: GameWorld, s: Stairwell, lower: bool, past: float) -> void:
	var middle := (Vector2(s.rect(lower).position) + Vector2(Stairwell.SIZE.x / 2.0, Stairwell.LANDING_ROW + 1.0)) * GridPhysics.TILE
	g.player.x = middle.x + (-past if s.flip else past)
	g.player.y = middle.y


func test_down_the_stairs_and_back() -> void:
	_clear_folder()
	var store := _store(42, FOLDER)
	var site := _all(store)[0]
	var g := _game(store)
	g.update(0.01)
	g.land.go_to(store.plan.tile_of(site.cell))
	g.update(0.01)
	g.update(0.01)
	var hero := Vector2i(floori(g.player.x / GridPhysics.TILE), floori(g.player.y / GridPhysics.TILE)) + g.map.origin
	check((hero - site.front()).length() < 3.0, "warping to a dungeon ends at its mouth")
	var land := g.map
	check(g.land.atlas.entrances.has(site.cell), "its entrance is on the map")
	var kept := WorldAtlas.new(store.plan)
	kept.restore(WorldAtlas.pack(g.land.atlas.snapshot()))
	eq(kept.entrances, g.land.atlas.entrances, "and stored with it")
	var outside := g.enemies.size()
	check(outside > 0, "enemies outside")
	g.enemies.clear()
	var stairs: Stairwell = null
	for s: Stairwell in g.map.stairs:
		if s.site == site:
			stairs = s
	check(stairs != null, "stairs in the window")
	_on_landing(g, stairs, false, 2.0)
	Stairwell.update(g)
	check(g.below == null, "not past the middle yet")
	var other := Actors.Enemy.new(g._defs[0], g.player.x - 6.0, g.player.y)
	var left_behind := Actors.Enemy.new(g._defs[0], g.player.x + 600.0, g.player.y)
	g.enemies = [other, left_behind]
	_on_landing(g, stairs, false, 6.0)
	var spot := Vector2(g.player.x, g.player.y) - Vector2(stairs.upper) * GridPhysics.TILE
	Stairwell.update(g)
	check(g.below == site and g.map == site.map, "in the dungeon")
	near(spot.distance_to(Vector2(g.player.x, g.player.y) - Vector2(g.map.stairs[0].lower) * GridPhysics.TILE), 0.0, 0.01, "the same spot of the stairs")
	eq(g.hero_depth(), 1, "on B1")
	check(g.enemies.has(other) and not g.enemies.has(left_behind), "who is on the stairs comes along")
	check(g.boss_alive(), "a boss at the bottom")
	_check_a_bot_turns_back(g)
	for _i: int in 30:
		g.update(1.0 / 60.0)
	check(g.below == site, "still there")
	var down_there := g.enemies.size()
	# Dying keeps the hero on their floor.
	g.respawn.revive(g)
	check(g.below == site and not g.land.loading and g.hero_depth() == 1, "back on B1")
	_on_landing(g, g.map.stairs[0], true, -6.0)
	g.enemies.erase(other)
	Stairwell.update(g)
	check(g.below == null and g.map == land, "back on the same land")
	eq(g.enemies, [left_behind] as Array[Actors.Enemy], "as it was left")
	_on_landing(g, stairs, false, 6.0)
	Stairwell.update(g)
	check(g.enemies.size() >= down_there - 2, "the dungeon is as it was left")
	# Stored with what was seen, also while in it.
	g.update_sight()
	var seen := g.chart.state.count(WorldChart.SEEN)
	check(seen > 0, "something seen")
	g.save_land()
	var again := _store(42, FOLDER)
	var back: DungeonSite = null
	for s: DungeonSite in _all(again):
		if s.cell == site.cell:
			back = s
	eq(back.corner, site.corner, "same place")
	eq(back.map._solid, site.map._solid, "same floors")
	eq(back.map.floors.size(), site.map.floors.size(), "as deep")
	eq(back.map.seen.count(WorldChart.SEEN), seen, "seen")
	eq(back.map.stairs[0].lower, site.map.stairs[0].lower, "stairs")
	# Going far away from inside leaves it properly.
	g.land.go_to(g.land.home)
	g.update(0.01)
	check(g.below == null and g.map.windowed, "on the land again")
	eq(g.map.floors.size() <= 1, true, "no floors below the land")
	_clear_folder()


## The minimap still shows the land around once the hero comes back up, and the full map shows
## the whole land from down there.
func test_maps_of_the_land_and_the_dungeon_under_it() -> void:
	var store := _store(42)
	var site := _all(store)[0]
	var g := _game(store)
	g._tuning.enemy_count = 0
	g.land.go_to(site.front())
	g.update(0.01)
	g.update(0.01)
	var view := MapView.new(null, store.terrain, null, 1.0)
	var look := func() -> void: view.refresh(g, g.tuning(), Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0)
	# Off to the side and back, so that the window moves and only lists what is new.
	var home := Vector2(g.player.x, g.player.y) + Vector2(g.map.origin) * GridPhysics.TILE
	var moved := g.chart.moves
	for k: int in 41:
		var at := home + Vector2(minf(k, 40 - k) * 40.0, 0.0) - Vector2(g.map.origin) * GridPhysics.TILE
		g.player.x = at.x
		g.player.y = at.y
		g._follow_land()
		g.update_sight()
		for _i: int in 200:
			look.call()
	check(g.chart.moves > moved, "the window moved")
	check(g.chart.found.size() < g.chart.state.count(WorldChart.SEEN), "found is only the latest")
	var before := _land_picture(view, g)
	view.show_full()
	check(view.land.visible, "the land's own map")
	look.call()
	check(not view.up_button.visible, "with no levels")
	view.close()
	var stairs: Stairwell = null
	for s: Stairwell in g.map.stairs:
		if s.site == site:
			stairs = s
	_on_landing(g, stairs, false, 6.0)
	Stairwell.update(g)
	check(g.below == site, "in the dungeon")
	look.call()
	check(view._sheet(MapView.SURFACE) == null and view._sheet(1) != null, "only the dungeon down there")
	view.show_full()
	look.call()
	eq([view.level, view.land.visible], [1, false], "opens on B1")
	check(view.up_button.visible and not view.up_button.disabled and view.down_button.disabled, "up, but no deeper than the hero has been")
	view.show_level(MapView.SURFACE)
	look.call()
	check(view.open and view.land.visible, "the surface")
	eq(view.land._hero, Vector2(site.front()), "the hero is at the entrance there")
	check(view.up_button.disabled and not view.down_button.disabled, "and back down")
	view.show_level(1)
	check(not view.land.visible, "B1 again")
	view.close()
	_on_landing(g, g.map.stairs[0], true, -6.0)
	Stairwell.update(g)
	check(g.below == null, "back outside")
	look.call()
	var after := _land_picture(view, g)
	var lost := 0
	for i: int in range(3, before.size(), 4):
		lost += 1 if before[i] != 0 and after[i] == 0 else 0
	eq(lost, 0, "land gone from the minimap")
	# Without a kept picture it is painted anew, all of it.
	var fresh := MapView.new(null, store.terrain, null, 1.0)
	fresh.refresh(g, g.tuning(), Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0)
	eq(_land_picture(fresh, g) == after, true, "the same picture")
	view.free()
	fresh.free()


func _land_picture(view: MapView, g: GameWorld) -> PackedByteArray:
	return (view._picture(g.chart).sheets[MapView.SURFACE] as MapView.Sheet).image.get_data()


## Outside the map shows only the land, with an arch at the entrance; inside only the dungeon,
## with the way out. Taps go from one to the other.
func test_the_map_shows_the_outside_or_the_inside() -> void:
	var store := _store(42)
	var site := _all(store)[0]
	var g := _game(store)
	g._tuning.enemy_count = 0
	g._tuning.warp_map = false
	g.land.go_to(site.front())
	g.update(0.01)
	g.update(0.01)
	g.update_sight()
	var view := MapView.new(null, store.terrain, null, 1.0)
	var look := func() -> void: view.refresh(g, g.tuning(), Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0)
	var tap := func(at: Vector2) -> void:
		view._tap_from = at
		view._tap(at)
		look.call()
	look.call()
	var atlas := g.land.atlas
	eq(atlas.entrances[site.cell], [site.front()], "entrance found")
	eq(atlas.inside_seen(site.cell), 0, "nothing of the inside")
	view.show_full()
	look.call()
	eq([view.level, view.site, view.up_button.visible], [MapView.SURFACE, null, false], "outside")
	tap.call(view.land._to_screen(Vector2(site.front())))
	check(view.land.visible and view._notice != "", "never been in there")
	view.close()
	# Into the hall.
	for at: Vector2 in [Vector2(site.front() - g.map.origin) + Vector2(1.0, 4.5), site.stairs().moved(-g.map.origin).outside(false) / GridPhysics.TILE]:
		g.player.x = at.x * GridPhysics.TILE
		g.player.y = at.y * GridPhysics.TILE
		g.update_sight()
	eq(g.dungeon_here(), site, "in its hall")
	check(atlas.inside_seen(site.cell) > 0, "seen")
	view.show_full()
	look.call()
	eq([view.level, view.site, view.land.visible], [0, site, false], "opens on the ground floor")
	check(not view._doors().is_empty(), "with the way out")
	check(site.inside().has_point(Vector2i((view._hero_cell() - Vector2(site.over_plan())).floor())), "the hero is in it")
	check(view._known().size.x <= DungeonSite.INSIDE.size.x, "and no land around: %s" % view._known())
	tap.call(Vector2(200, 400))
	eq(view.level, 0, "a tap on the floor does nothing")
	tap.call(Vector2(200, 790))
	check(view.land.visible, "beside it is the surface")
	tap.call(view.land._to_screen(Vector2(site.front())))
	eq([view.level, view.site], [0, site], "and the arch leads back in")
	view.close()
	# Out again: only the land, but the arch still opens what was explored.
	g.player.x = (site.front().x + 1 - g.map.origin.x) * GridPhysics.TILE
	g.player.y = (site.front().y + 0.5 - g.map.origin.y) * GridPhysics.TILE
	g.update_sight()
	view.show_full()
	look.call()
	check(view.land.visible and not view.up_button.visible, "outside again")
	tap.call(view.land._to_screen(Vector2(site.front())))
	eq([view.level, view._hero_shown()], [0, false], "looking inside from outside")
	view.show_level(view.level - 1)
	check(view.land.visible, "LEVEL UP leads out too")
	# The hall is remembered with the world.
	var again := WorldAtlas.new(store.plan)
	again.restore(WorldAtlas.pack(atlas.snapshot()))
	eq(again.inside_seen(site.cell), atlas.inside_seen(site.cell), "stored")
	# The debug map offers it among the places to go.
	g._tuning.warp_map = true
	var offered := view._menu._list.get_child_count()
	tap.call(view.land._to_screen(Vector2(site.front())))
	check(view._menu.visible and view._menu._list.get_child_count() > offered + 1, "asks")
	view.free()


## A bot that can't beat the boss yet sees the rest of the dungeon, then leaves, and doesn't go
## back down to a floor it knows on the way.
func _check_a_bot_turns_back(g: GameWorld) -> void:
	var plan := BotPlan.new(1)
	check(plan.goes_down(g, 1) and not plan.leaves(g), "down to the boss")
	plan.lost_to(BotPlan.BOSS, g.leveling.level, 0.0)
	check(plan.goes_down(g, 1) and not plan.leaves(g), "first the rest of the dungeon")
	plan._seen_all[Vector3i(g.below.cell.x, g.below.cell.y, 2)] = true
	check(not plan.goes_down(g, 1) and not plan.leaves(g), "not down again, this floor is new")
	plan.nothing_new(g)
	check(plan.leaves(g) and plan.avoids(g.below.cell, g.leveling.level), "out, and elsewhere")
