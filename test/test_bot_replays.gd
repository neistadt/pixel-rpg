extends BotTestCase
## Recordings play again exactly, and a bot can finish the first mission. Unlike test_bots.gd, merging
## waits for these.


func test_a_recorded_fight_comes_out_the_same() -> void:
	var run := BotRun.new(_order(BotRun.GROUP, ["red_slime", "hopper", "pip"], 3), _shared())
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	check(r != null, "reads back")
	eq(r.steps, run.step, "steps")
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, r.steps + 10)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	_same_end(w, run.world, "end")


func test_watching_can_jump_and_snapshots_put_it_right() -> void:
	var run := BotRun.new(_order(BotRun.GROUP, ["red_slime", "brute"], 5), _shared())
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, 100)
	# As if this device had played differently.
	w.player.x += 9.0
	_watch(player, w, gear, 200)
	check(player.corrections >= 1, "noticed")
	player.jump(w, r.steps / 2)
	_watch(player, w, gear, r.steps)
	_same_end(w, run.world, "after a jump")
	player.jump(w, 0)
	_watch(player, w, gear, 1)
	eq(player.step, 1, "from the start again")


func test_a_recorded_journey_comes_out_the_same_with_land_made_beside_the_game() -> void:
	var o := _order(BotRun.JOURNEY, [], 5)
	o.limit = 25.0
	var run := BotRun.new(o, _shared(), FOLDER)
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	run.clean_up()
	check(r.land.has(LandStore.PLAN_FILE), "brings its land")
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, r.steps + 20000)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	_same_end(w, run.world, "end")
	w.land.finish()


func test_bad_recordings_are_refused() -> void:
	eq(RunRecording.from_bytes(PackedByteArray()), null, "empty")
	eq(RunRecording.from_bytes("not a recording at all".to_utf8_buffer()), null, "text")
	eq(RunRecording.from_bytes(var_to_bytes([RunRecording.FORMAT + 1, 10, PackedByteArray([1])])), null, "another format")
	eq(RunRecording.from_bytes(var_to_bytes([RunRecording.FORMAT, RunRecording.MOST_BYTES + 1, PackedByteArray([1])])), null, "too large")
	# Land files stay in their folder.
	var r := RunRecording.new()
	r.land = {"../escaped.bin": PackedByteArray([1]), "fine.bin": PackedByteArray([1])}
	r.unpack_land(FOLDER.path_join("land"))
	check(FileAccess.file_exists(FOLDER.path_join("land/fine.bin")), "fine")
	check(not FileAccess.file_exists(FOLDER.path_join("escaped.bin")), "outside")


## From the signpost to the ruins, without being told.
func test_a_bot_does_the_first_mission() -> void:
	# On 1 and 2 it loses to the guardian and trains for longer than this looks on.
	var o := _order(BotRun.JOURNEY, [], 3)
	o.style = "sword"
	o.limit = 400.0
	var run := BotRun.new(o, _shared(), FOLDER)
	while not run.done() and not run.world.mission.quest.is_over():
		run.advance()
	run.clean_up()
	var did := run.world.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for what: String in ["child met", "child home", "talk offer", "mission shield old_shield", "lesson blocked", "mission reached ruins",
			"mission guardian beaten", "mission chest padded_tunic", "mission den open", "pet friend", "mission stage done"]:
		check(did.has(what), what)
