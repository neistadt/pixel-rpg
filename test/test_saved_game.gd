extends TestCase
## CONTINUE: a game saved in a larger world goes on where the hero left off, and old worlds
## are only deleted as TUNE says.

const ROOT := "user://test_worlds/saved"
const FOLDER := ROOT + "/one"

var _def: DungeonDef = null


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name: String in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(name))
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## The world as a newly opened app has it: read back from storage if it is there.
func _store(folder: String = FOLDER) -> LandStore:
	var world := WorldDef.parse(asset("content/world.json"))
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	_def = DungeonDef.parse_all(asset("content/dungeons.json"))[0]
	var o := WorldPlanner.Options.new()
	o.world_tiles = 512
	o.zone_tiles = 160
	var store := LandStore.new(LandStore.plan_for(folder, world, o, 42), world, terrain, folder)
	store.add_dungeons([_def])
	return store


func _world() -> GameWorld:
	return GameWorld.new(DungeonMap.generate(32, 32, 1), defaults(), EnemyDef.parse_all(asset("content/enemies.json")), 42)


func _stream() -> LandStream:
	var stream := LandStream.new(_store())
	stream.in_step = true
	return stream


func _new_game() -> GameWorld:
	var g := _world()
	var stream := _stream()
	stream.home = stream.store.plan.tile_of(stream.store.plan.start)
	g.enter_land(stream, 42, stream.home)
	g.update(0.01)
	return g


## Closes the app and continues.
func _reopened() -> GameWorld:
	var g := _world()
	var stream := _stream()
	stream.home = stream.store.plan.tile_of(stream.store.plan.start)
	g.resume(stream, SavedGame.read(FOLDER))
	g.update(0.0001)
	return g


func _in_world(g: GameWorld) -> Vector2:
	return Vector2(g.player.x, g.player.y) + Vector2(g.map.origin) * GridPhysics.TILE


func _go_down(g: GameWorld, site: DungeonSite) -> void:
	for s: Stairwell in g.map.stairs:
		if s.site != null and s.site.cell == site.cell:
			g.go_below(s)
			return
	check(false, "no stairs to the dungeon")


func test_goes_on_where_the_hero_was() -> void:
	_clear(ROOT)
	var g := _new_game()
	check(SavedGame.read(FOLDER) == null, "nothing saved yet")
	g.look = {"sex": "female", "race": "orc", "seed": 7}
	# Some steps away, on any free spot that isn't the middle of a tile.
	var tile := LandStream.standing_spot(g.map, g.land.home + Vector2i(9, 6))
	g.player.x = (tile.x + 0.6) * GridPhysics.TILE
	g.player.y = (tile.y + 0.45) * GridPhysics.TILE
	g.player.hp = 2
	g.player.facing_left = true
	g.arrows_left = 3
	g.stamina.value = 40.0
	var at := _in_world(g)
	g.save_land()
	var saved := SavedGame.all(ROOT)
	eq(saved.size(), 1, "one game to continue")
	eq(saved[0].look, g.look, "the hero's look")
	eq(saved[0].world_seed, 42, "seed")
	var back := _reopened()
	near(_in_world(back).distance_to(at), 0.0, 0.01, "the same spot")
	eq([back.player.hp, back.arrows_left, back.player.facing_left], [2, 3, true], "hit points, arrows, facing")
	near(back.stamina.value, 40.0, 1.0, "stamina")
	eq(back.land.home, g.land.home, "still comes back to the beach after dying")
	check(back.enemies.size() > 0, "enemies about")
	# Starting over in the same world is a new game.
	var over := _new_game()
	eq(over.player.hp, Actors.Player.MAX_HP, "a new game starts afresh")
	_clear(ROOT)


func test_goes_on_swimming() -> void:
	_clear(ROOT)
	var g := _new_game()
	var water := Vector2i(-1, -1)
	for i: int in g.map.width * g.map.height:
		var c := Vector2i(i % g.map.width, i / g.map.width)
		if g.map.is_swim(c.x, c.y) and g.map.is_swim(c.x + 1, c.y) and g.map.is_swim(c.x - 1, c.y) and g.map.is_swim(c.x, c.y + 1) and g.map.is_swim(c.x, c.y - 1):
			water = c
			break
	check(water.x >= 0, "there is deep water")
	g.swim.entry = Vector2(g.player.x, g.player.y)
	g.swim.entry_hp = 3
	g.swim.active = true
	g.player.x = (water.x + 0.5) * GridPhysics.TILE
	g.player.y = (water.y + 0.5) * GridPhysics.TILE
	var at := _in_world(g)
	var entry := g.swim.entry + Vector2(g.map.origin) * GridPhysics.TILE
	g.save_land()
	var back := _reopened()
	near(_in_world(back).distance_to(at), 0.0, 0.01, "in the water")
	check(back.swim.active, "swimming")
	eq(back.swim.entry_hp, 3, "health to come back with")
	near((back.swim.entry + Vector2(back.map.origin) * GridPhysics.TILE).distance_to(entry), 0.0, 0.01, "where they went in")
	_clear(ROOT)


func test_goes_on_in_a_dungeon_with_its_boss_beaten() -> void:
	_clear(ROOT)
	var g := _new_game()
	var tiles := g.land.store.plan.size * g.land.store.plan.cell_tiles
	var site := g.land.store.dungeons_in(Rect2i(0, 0, tiles, tiles))[0]
	g.land.go_to(site.front())
	g.update(0.01)
	_go_down(g, site)
	# A test boss from TUNE is not the dungeon's.
	var other := Actors.Enemy.new(g.boss_def(), g.player.x, g.player.y)
	other.hp = 0
	g.enemies.append(other)
	g.update(0.01)
	check(g.beaten.is_empty(), "only its own boss counts")
	g.boss_fall = null
	g.hitstop = 0.0
	g.enemies.assign(g.enemies.filter(func(e: Actors.Enemy) -> bool: return e.guarding))
	eq(g.enemies.size(), 1, "the boss waits")
	var fell := Vector2(g.enemies[0].x, g.enemies[0].y)
	g.enemies[0].hp = 0
	g.update(0.01)
	check(g.save_wanted, "that is saved at once")
	g.keep_game()
	check(SavedGame.read(FOLDER).beaten.has(site.cell), "beaten, even if the app dies now")
	# On the deepest floor, not where the stairs are.
	g.go_to_boss_door()
	var at := Vector2(g.player.x, g.player.y)
	var depth := g.hero_depth()
	g.respawn.arrived(depth, at)
	g.save_land()
	var back := _reopened()
	check(back.below != null and back.below.cell == site.cell, "in the dungeon")
	near(Vector2(back.player.x, back.player.y).distance_to(at), 0.0, 0.01, "the same spot")
	eq(back.hero_depth(), depth, "the same floor")
	check(not back.boss_alive(), "no new boss")
	eq(back.corpses.size(), 1, "it lies there")
	near(Vector2(back.corpses[0].x, back.corpses[0].y).distance_to(fell), 0.0, 1.0, "where it fell")
	check(back.chart.bosses.size() == 1 and back.chart.bosses[0].beaten, "a skull on the map")
	eq(back.respawn.point(back), at, "dying brings them back to the same stairs")
	check(back.enemies.size() > 0, "others live there")
	# And up to the land, which was made around the entrance.
	back.go_above(back.map.stairs[0])
	check(back.below == null and back.map.windowed, "back on the land")
	var hero := Vector2i((_in_world(back) / GridPhysics.TILE).floor())
	check(back.map.origin.x < hero.x and back.map.origin.y < hero.y, "inside its window")
	# In another game in this world the boss is back.
	var over := _new_game()
	check(over.beaten.is_empty(), "a new game has them again")
	_clear(ROOT)


func test_a_broken_file_falls_back_to_the_one_before() -> void:
	_clear(ROOT)
	var g := _new_game()
	g.player.hp = 4
	g.keep_game()
	g.player.hp = 3
	g.keep_game()
	eq(SavedGame.read(FOLDER).hp, 3, "the newest")
	var f := FileAccess.open(FOLDER.path_join(SavedGame.FILE), FileAccess.WRITE)
	f.close()
	eq(SavedGame.read(FOLDER).hp, 4, "the one before")
	g.keep_game()
	DirAccess.remove_absolute(FOLDER.path_join(LandStore.PLAN_FILE))
	check(SavedGame.read(FOLDER) == null, "no world, no game")
	check(SavedGame.from_bytes(var_to_bytes({"format": 99})) == null, "from a later version")
	_clear(ROOT)


func test_nothing_to_save_before_there_is_land() -> void:
	var g := _world()
	check(SavedGame.of(g) == null, "the old dungeon isn't saved")
	var stream := _stream()
	g.enter_land(stream, 42, Vector2i(100, 100))
	check(SavedGame.of(g) == null, "still on the way")
	_clear(ROOT)


func test_old_worlds_go_only_when_asked() -> void:
	_clear(ROOT)
	for name: String in ["a", "b", "c", "d"]:
		var folder := ROOT.path_join(name)
		DirAccess.make_dir_recursive_absolute(folder)
		var f := FileAccess.open(folder.path_join("map.bin"), FileAccess.WRITE)
		f.store_8(1)
		f.close()
	eq(defaults().worlds_kept, 5, "David's pick")
	eq(LandStore.forget_worlds(0, ROOT + "/a", ROOT), 0, "0 keeps all")
	eq(LandStore.worlds(ROOT).size(), 4, "all there")
	eq(LandStore.forget_worlds(9, ROOT + "/a", ROOT), 0, "room for more")
	eq(LandStore.forget_worlds(2, ROOT + "/a", ROOT), 2, "two too many")
	eq(LandStore.worlds(ROOT).size(), 2, "two left")
	check(LandStore.worlds(ROOT).has(ROOT + "/a"), "never the one being played")
	eq(LandStore.forget_worlds(1, ROOT + "/a", ROOT), 1, "only the one being played")
	eq(Array(LandStore.worlds(ROOT)), [ROOT + "/a"], "it is left")
	_clear(ROOT)
