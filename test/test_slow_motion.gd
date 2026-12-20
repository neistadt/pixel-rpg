extends TestCase
## Boss deaths play in slow motion for a moment (TUNE), then ease back to normal speed.


func test_slow_motion_slows_the_game_then_eases_back() -> void:
	var world := _world()
	world.start_slow_motion()
	var t := world.time
	world.update(0.1)
	near(world.time - t, 0.1 * world._tuning.slow_motion_scale, 0.0001, "game time runs slow")
	for _i: int in 200:
		world.update(0.01)
	near(world.time_scale(), 1.0, 0.0001, "normal speed after its real-time length")
	t = world.time
	world.update(0.1)
	near(world.time - t, 0.1, 0.0001, "game time back to normal")


func test_speed_comes_back_smoothly() -> void:
	var world := _world()
	world.start_slow_motion()
	var last := world.time_scale()
	for _i: int in 130:
		world.update(0.01)
		check(world.time_scale() >= last - 0.0001, "never slows down again")
		last = world.time_scale()


func test_toggle_off_keeps_normal_speed() -> void:
	var world := _world()
	world._tuning.boss_slow_motion = false
	world.start_slow_motion()
	near(world.time_scale(), 1.0, 0.0001, "off")


func _world() -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	var w := 16
	var solid := PackedByteArray()
	solid.resize(w * w)
	return GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), t, no_defs, 1)
