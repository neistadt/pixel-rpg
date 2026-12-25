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
	check(full.body.contains("seconds and the world around the hero are in the comments below") and full.body.contains("\n| | |\n|---|---|\n"), "what scripts/bug_report.py looks for to tidy it up")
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


## GitHub as far as [BugSender] knows it: answers with [member answers] in turn, then always 201.
class PretendSender:
	extends BugSender
	var answers: Array[int] = []
	var asked: Array[Array] = []

	func _init() -> void:
		super()
		pause = 0.0
		key_path = "user://test_github_key"
		folder = FOLDER.path_join("waiting")

	func _ask(_method: HTTPClient.Method, url: String, body: Dictionary, _key: String) -> Array:
		asked.append([url, body])
		var code := 201
		if not answers.is_empty():
			code = answers.pop_front()
		return [code, {"number": 12} if code == 201 else {}]


func _waiting_report() -> BugReport:
	var r := BugReport.new()
	r.title = "[Bug] Stuck"
	r.body = "Help"
	r.comments = ["one", "two"]
	r.save(FOLDER.path_join("waiting"))
	return r


func test_a_report_is_sent_once_even_if_the_connection_breaks() -> void:
	var s := PretendSender.new()
	var told: Array[String] = []
	s.sent.connect(func(number: int) -> void: told.append("sent %d" % number))
	s.stopped.connect(func(why: String) -> void: told.append(why))
	ReportKey.forget(s.key_path)
	_waiting_report()
	s.send_all()
	eq(s.asked.size(), 0, "nothing without a key")
	ReportKey.keep("github_pat_test", s.key_path)
	s.answers = [0]
	s.send_all()
	eq(told, [BugSender.NO_CONNECTION] as Array[String], "says so")
	s.answers = [201, 201, 0]
	s.send_all()
	eq(BugReport.waiting(s.folder).size(), 1, "still waits")
	s.asked.clear()
	s.send_all()
	eq(s.asked, [["https://api.github.com/repos/neistadt/pixel-rpg/issues/12/comments", {"body": "two"}]] as Array[Array], "only what was missing")
	eq(told[-1], "sent 12", "the issue's number")
	eq(BugReport.waiting(s.folder).size(), 0, "nothing waits any more")
	_waiting_report()
	s.answers = [401]
	s.send_all()
	eq(told[-1], BugSender.BAD_KEY, "an expired key")
	# Files are named by the millisecond.
	OS.delay_msec(2)
	_waiting_report()
	s.answers = [422]
	s.send_all()
	eq(BugReport.waiting(s.folder).size(), 1, "one that is turned down doesn't hold up the next")
	eq(told[-1], BugSender.why_not(422), "but is told")
	for path: String in BugReport.waiting(s.folder):
		DirAccess.remove_absolute(path)
	ReportKey.forget(s.key_path)
	s.free()


func test_the_server_gets_a_report_whole() -> void:
	var s := PretendSender.new()
	var told: Array[String] = []
	s.sent.connect(func(number: int) -> void: told.append("sent %d" % number))
	s.stopped.connect(func(why: String) -> void: told.append(why))
	ReportKey.keep("prpg_abcdefghijklmnopqrstuvwxyz234567", s.key_path)
	_waiting_report()
	s.answers = [0]
	s.send_all()
	eq(BugReport.waiting(s.folder).size(), 1, "waits without a connection")
	s.send_all()
	eq(s.asked.size(), 2, "one request each time")
	eq(s.asked[0], s.asked[1], "the same id again")
	eq(s.asked[1][0], "https://pixel-rpg-server.netlify.app/api/bug-reports", "to the server")
	var whole: Dictionary = s.asked[1][1]
	eq([whole["title"], whole["body"], whole["comments"]], ["[Bug] Stuck", "Help", ["one", "two"]], "all of it")
	check(RegEx.create_from_string("^[A-Za-z0-9-]{8,64}$").search(str(whole["id"])) != null, "an id the server takes")
	eq(told, [BugSender.NO_CONNECTION, "sent 12"] as Array[String], "says so")
	eq(BugReport.waiting(s.folder).size(), 0, "nothing waits any more")
	s.answers = [200, 401, 0]
	var said: Array[String] = []
	for i: int in 3:
		said.append(await s.check("prpg_abcdefghijklmnopqrstuvwxyz234567"))
	check(said[0] == "" and said[1].contains("know") and said[2] == BugSender.NO_CONNECTION, "checks a key")
	ReportKey.forget(s.key_path)
	s.free()


func test_only_a_narrow_key_is_taken() -> void:
	eq(ReportKey.problem(" github_pat_11ABCDEFG0123456789_abcdefghijkl \n"), "", "GitHub's fine-grained one")
	eq(ReportKey.problem("prpg_abcdefghijklmnopqrstuvwxyz234567"), "", "the server's")
	for bad: String in ["", "prpg_short", "ghp_0123456789012345678901234567890123456789", "hello", "github_pat_11ABCDEFG0123456789\nX-Evil: 1"]:
		check(ReportKey.problem(bad) != "", "not '%s'" % bad)
	var s := PretendSender.new()
	s.answers = [422, 403, 401, 0]
	var said: Array[String] = []
	for i: int in 4:
		said.append(await s.check("github_pat_x"))
	eq(said[0], "", "may write issues")
	check(said[1].contains("Issues") and said[2] != "" and said[3] == BugSender.NO_CONNECTION, "says what is wrong")
	s.free()


func test_no_shaking_without_a_key() -> void:
	var kept := ReportKey.read()
	ReportKey.forget()
	var without := BugReporter.new()
	check(not without.has_key(), "no key")
	without.free()
	ReportKey.keep("github_pat_test")
	var with := BugReporter.new()
	check(with.has_key(), "a key")
	with.forget_key()
	check(not with.has_key() and ReportKey.read() == "", "forgotten")
	with.free()
	if kept != "":
		ReportKey.keep(kept)
