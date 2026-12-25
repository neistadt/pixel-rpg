extends TestCase
## Reporting a bug from the game: the last half minute, the shake, the report (docs/bug-reports.md).

const FOLDER := "user://test_bug_report"
const Bots := preload("res://test/test_bots.gd")


## A bot plays for [param seconds], and [param recorder] watches it like a player.
func _play(run: BotRun, recorder: PlayRecorder, seconds: float) -> void:
	for _i: int in roundi(seconds / run.dt):
		var c := run.bot.decide(run.world)
		if c.acts & HeroControls.SWIPE:
			recorder.controls.swipe(c.swipe_dir())
			c.fine = HeroControls.PLAYER_FINE
			c.way = recorder.controls.way
			c.thumb *= c.fine
		recorder.controls.acts |= c.acts
		recorder.controls.stat = c.stat
		c.apply(run.world, run.swap)
		c.thumb = Vector2i(c.offset())
		c.fine = 1
		recorder.before_step(run.world, run.gear.ranged_active)
		run.world.update(run.dt)
		if run.world.swap_requested:
			run.world.swap_requested = false
			if run.gear.ranged_active:
				run.swap()
		recorder.after_step(run.dt)


func test_the_last_half_minute_can_be_played_again() -> void:
	var shared := Bots.new()
	var run := BotRun.new(shared._order(BotRun.JOURNEY, [], 5), shared._shared(), FOLDER)
	var recorder := PlayRecorder.new()
	recorder.step_rate = roundi(1.0 / run.dt)
	_play(run, recorder, 36.0)
	run.world.save_land()
	var bytes := recorder.recording(run.world, run.gear.ranged_active, run._folder).to_bytes()
	run.clean_up()
	check(bytes.size() < 250000, "small enough for a few comments, not %d bytes" % bytes.size())
	var r := RunRecording.from_bytes(bytes)
	check(r.is_report() and r.seconds() >= 30.0 and r.seconds() <= 33.0, "goes back half a minute, not %.1f s" % r.seconds())
	var gear := shared._gear()
	var w := shared._watched(r, gear)
	var player := RunPlayer.new(r)
	shared._watch(player, w, gear, r.steps + 20000)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	eq(w.player.hp, run.world.player.hp, "hp at the end")
	var there := Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * 16.0
	var here := Vector2(run.world.player.x, run.world.player.y) + Vector2(run.world.map.origin) * 16.0
	# One step further on.
	check(there.distance_to(here) < 3.0, "ends where the hero was, not %s from %s" % [there - here, here])
	w.land.finish()


func test_a_menu_in_between_makes_a_new_snapshot() -> void:
	var shared := Bots.new()
	var run := BotRun.new(shared._order(BotRun.JOURNEY, [], 5), shared._shared(), FOLDER)
	var recorder := PlayRecorder.new()
	recorder.step_rate = roundi(1.0 / run.dt)
	_play(run, recorder, 0.5)
	eq(recorder._pieces.size(), 1, "one at first")
	recorder.controls.acts = HeroControls.PRESS
	recorder.pause()
	eq(recorder.controls.acts, 0, "what was tapped before is in the snapshot")
	run.world.player.hp = 3
	_play(run, recorder, 0.5)
	eq(recorder._pieces.size(), 2, "another after the menu")
	eq(int(recorder._pieces[1].snapshot["player"].get("hp", 0)), 3, "with what changed there")
	recorder.reset()
	check(recorder.is_empty(), "nothing is left of another world")
	run.clean_up()


## Shakes for [param seconds] at [param rate] swings a second, [param g] hard. How often that counted.
func _shaken(g: float, rate: float, seconds: float, force: float = ShakeDetector.USUAL) -> int:
	var d := ShakeDetector.new()
	var many := 0
	for i: int in 60:
		d.update(Vector3(0.0, -9.81, 0.0), force, 1.0 / 60.0)
	for i: int in roundi(seconds * 60.0):
		var push := Vector3(sin(i / 60.0 * rate * PI) * g * 9.81, 0.0, 0.0)
		many += int(d.update(Vector3(0.0, -9.81, 0.0) + push, force, 1.0 / 60.0))
	return many


func test_only_a_real_shake_counts() -> void:
	eq(_shaken(2.5, 8.0, 1.0), 1, "a hard shake")
	eq(_shaken(0.8, 8.0, 3.0), 0, "a gentle one")
	eq(_shaken(2.5, 8.0, 0.25), 0, "one knock")
	eq(_shaken(2.5, 1.5, 3.0), 0, "slow swings, like walking")
	eq(_shaken(2.5, 8.0, 1.0, 0.0), 0, "switched off")
	var d := ShakeDetector.new()
	eq(d.update(Vector3.ZERO, ShakeDetector.USUAL, 0.1), false, "no accelerometer")


func test_every_title_starts_the_same() -> void:
	eq(BugReport.title_of(" Hero stuck ", ""), "Hero stuck", "as typed")
	eq(BugReport.title_of("[bug] Hero stuck", ""), "Hero stuck", "not twice")
	eq(BugReport.title_of("", "He fell\nand fell"), "He fell", "from the description")
	eq(BugReport.title_of("", " "), BugReport.NO_TITLE, "nothing")
	check(BugReport.write("Stuck", "", {}, [], null).title == "[Bug] Stuck", "prefix")
	check(BugReport.LABEL in BugReport.write("Stuck", "", {}, [], null).labels, "label")


func test_a_report_brings_its_recording_unless_the_player_says_no() -> void:
	var row := PlayLog.Row.new()
	row.kind = "hurt"
	row.what = "boar bump"
	var none := BugReport.write("Stuck", "Help", {"Build": 1300}, [row], null, "the player left it out")
	check(none.comments.is_empty() and not none.body.contains("boar bump") and none.body.contains("left it out"), "nothing goes along")
	var run := RunRecording.new()
	run.info = {"kind": RunRecording.REPORT}
	var noise := PackedByteArray()
	for i: int in 120000:
		noise.append(randi() % 256)
	run.picture = noise
	var full := BugReport.write("Stuck", "x".repeat(100000), {"Build": 1300}, [row], run)
	check(full.body.contains("boar bump"), "says what happened")
	check(full.comments.size() == 3 and full.body.length() < 65536, "in pieces GitHub takes")
	var path := full.save(FOLDER)
	eq(Array(BugReport.waiting(FOLDER)), [path], "waits on the device")
	var back := BugReport.read(path)
	var code := ""
	for c: String in back.comments:
		check(c.length() < 65536, "a comment GitHub takes")
		code += c.get_slice("```\n", 1).get_slice("\n```", 0)
	eq(RunRecording.from_bytes(Marshalls.base64_to_raw(code)).picture, noise, "comes back whole")
	DirAccess.remove_absolute(path)
