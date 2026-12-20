extends TestCase
## One world seed makes the whole world (dungeon and outdoors), so a seed copied from the
## title or TUNE reproduces what the player saw.


func test_start_seed_picks_forced_then_same_world_then_fresh() -> void:
	eq(GameWorld.start_seed(42, true, 7, 99), 42, "forced (dev screenshots) wins")
	eq(GameWorld.start_seed(0, true, 7, 99), 7, "REPLAY replays the last seed")
	eq(GameWorld.start_seed(0, false, 7, 99), 99, "NEW WORLD takes a fresh seed")
	eq(GameWorld.start_seed(0, true, 0, 99), 99, "no last world yet: fresh")


func test_fresh_seeds_are_short() -> void:
	for _i: int in 200:
		var s := GameView.fresh_seed()
		check(s >= 1 and s <= 999_999, "seed %d in 1..999999" % s)


func test_outdoors_and_new_maps_follow_the_world_seed() -> void:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	var world := GameWorld.new(DungeonMap.generate(48, 48, 11, 0.35, true, true), defaults(), defs, 11)
	var asked: Array[int] = []
	var def := TerrainDef.parse(asset("content/terrain.json"))
	world.outdoor_maker = func(seed_value: int, w: int, h: int) -> DungeonMap:
		asked.append(seed_value)
		return Terrain.generate(def, w, h, seed_value)
	eq(world.world_seed(), 11, "world seed")
	world.travel()
	eq(asked[0], 11 + GameWorld.OUTDOOR_SEED_OFFSET, "outdoors made from the world seed")
	world.regenerate(DungeonMap.generate(48, 48, 23, 0.35, true, true), 23)
	eq(world.world_seed(), 23, "new map takes its seed")
	check(not world.joined(), "new world starts with the dungeon alone")
	world.travel()
	eq(asked[1], 23 + GameWorld.OUTDOOR_SEED_OFFSET, "new outdoors from the new seed")


func test_same_seed_same_dungeon() -> void:
	var a := DungeonMap.generate(48, 48, 123456, 0.35, true, true)
	var b := DungeonMap.generate(48, 48, 123456, 0.35, true, true)
	eq(a.floor_cells(), b.floor_cells(), "same floor")
	eq(Vector2i(a.start_x, a.start_y), Vector2i(b.start_x, b.start_y), "same start")
