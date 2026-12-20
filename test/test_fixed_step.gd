extends TestCase
## Fixed rule steps: the game plays the same whatever the screen's frame rate.


func test_frames_turn_into_whole_steps() -> void:
	var s := FixedStep.new()
	eq(s.steps_for(1.0 / 30.0, 120), 4, "30 Hz frame: four steps")
	eq(s.steps_for(1.0 / 120.0, 120), 1, "120 Hz frame: one step")
	near(s.step, 1.0 / 120.0, 0.0000001, "step length")


func test_leftover_time_carries_over() -> void:
	var s := FixedStep.new()
	var total := 0
	for _i: int in 90:
		total += s.steps_for(1.0 / 90.0, 120)
	eq(total, 120, "a second of 90 Hz frames is 120 steps")


func test_a_long_hitch_does_not_pile_up_steps() -> void:
	var s := FixedStep.new()
	eq(s.steps_for(1.0, 120), FixedStep.MAX_STEPS, "capped")
	eq(s.steps_for(1.0 / 120.0, 120), 1, "no backlog afterwards")


## The point of fixed steps: walking for a second ends in the same place at 30, 60 and
## 120 frames per second.
func test_same_walk_at_any_frame_rate() -> void:
	var ends: Array[Vector2] = []
	for fps: int in [30, 60, 120]:
		var world := _arena()
		world.has_move_target = true
		world.move_target = Vector2(world.player.x + 60.0, world.player.y + 25.0)
		var s := FixedStep.new()
		for _f: int in fps:
			for _i: int in s.steps_for(1.0 / float(fps), 120):
				world.update(s.step)
		ends.append(Vector2(world.player.x, world.player.y))
	check(ends[0].distance_to(Vector2(190.0, 190.0)) > 10.0, "the hero walked")
	near(ends[0].distance_to(ends[1]), 0.0, 0.0001, "30 fps = 60 fps")
	near(ends[1].distance_to(ends[2]), 0.0, 0.0001, "60 fps = 120 fps")


func _arena() -> GameWorld:
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for y: int in w:
		for x: int in w:
			solid[y * w + x] = 1 if x == 0 or y == 0 or x == w - 1 or y == w - 1 else 0
	var tuning := defaults()
	tuning.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, no_defs, 1)
	world.player.x = 190.0
	world.player.y = 190.0
	return world
