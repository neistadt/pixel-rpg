extends TestCase
## Reporting a bug from the game: the last half minute, the shake, the report (docs/bug-reports.md).

const FOLDER := "user://test_bug_report"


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
	var shared := BotTestCase.new()
	var run := BotRun.new(shared._order(BotRun.JOURNEY, [], 5), shared._shared(), FOLDER)
	var recorder := PlayRecorder.new()
	recorder.step_rate = roundi(1.0 / run.dt)
	_play(run, recorder, 36.0)
	run.world.save_land()
	var bytes := recorder.recording(run.world, run.gear.ranged_active, run._folder).to_bytes()
	run.clean_up()
	check(bytes.size() < 1500000, "small enough to send, not %d bytes" % bytes.size())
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
	var shared := BotTestCase.new()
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
	eq(BugReport.title_of("[Idea] A dragon", ""), "A dragon", "nor the other one")
	eq(BugReport.title_of("", "He fell\nand fell"), "He fell", "from the description")
	eq(BugReport.title_of("", " "), BugReport.NO_TITLE, "nothing")
	check(BugReport.write("Stuck", "", {}, [], {}).title == "[Bug] Stuck", "prefix")
	check(BugReport.write("A dragon", "", {}, [], {}, "", true).title == "[Idea] A dragon", "an idea's")


func _row(t: float, what: String) -> PlayLog.Row:
	var row := PlayLog.Row.new()
	row.t = t
	row.kind = "hurt"
	row.what = what
	return row


func test_a_report_brings_its_files_unless_the_player_says_no() -> void:
	var rows: Array[PlayLog.Row] = [_row(10.0, "old crab"), _row(100.0, "boar bump")]
	var none := BugReport.write("Stuck", "Help", {"Build": 1300}, rows, {}, "the player left it out")
	check(none.files.is_empty() and not none.body.contains("boar bump") and none.body.contains("left it out") and not none.body.contains(BugReport.FILES), "nothing goes along")
	var noise := PackedByteArray()
	for i: int in 120000:
		noise.append(randi() % 256)
	var full := BugReport.write("Stuck", "x".repeat(100000), {"Build": 1300}, rows, {"bug.run": noise, "log.txt": "hello".to_utf8_buffer()})
	check(full.body.contains("boar bump") and not full.body.contains("old crab"), "says what happened in the last half minute")
	check(full.body.contains("\n%s\n" % BugReport.FILES) and full.body.length() < 60000, "what the server takes")
	var path := full.save(FOLDER)
	eq(Array(BugReport.waiting(FOLDER)), [path], "waits on the device")
	eq(BugReport.read(path).files, full.files, "comes back whole")
	DirAccess.remove_absolute(path)


## The server as far as [BugSender] knows it: answers with [member answers] in turn ([code, body]), then always 201.
class PretendSender:
	extends BugSender
	var answers: Array[Array] = []
	var asked: Array[Array] = []

	func _init() -> void:
		super()
		pass_path = "user://test_report_pass"
		folder = FOLDER.path_join("waiting")

	func _ask(_method: HTTPClient.Method, path: String, body: Dictionary, with_pass: String) -> Array:
		asked.append([path, body, with_pass])
		return answers.pop_front() if not answers.is_empty() else [201, {"number": 12}]


func test_an_idea_brings_the_picture_and_nothing_else() -> void:
	var bugs := BugReporter.new()
	bugs.screen = func() -> Node: return bugs
	for with_picture: bool in [true, false]:
		bugs._picture = Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
		var r := bugs.write_idea("A dragon", "To ride", with_picture)
		eq([r.title, r.files.keys()], ["[Idea] A dragon", ["screen.webp"] if with_picture else []], "with the picture: %s" % with_picture)
		check(r.body.begins_with("To ride") and r.body.contains("| Build |") and r.body.contains(BugReport.FILES) == with_picture, "what the server reads")
	bugs.free()


func test_the_popup_says_bug_or_idea() -> void:
	var view := BugReportView.new(1.0)
	var said: Array[Array] = []
	view.written.connect(func(title: String, _words: String, is_idea: bool, with_more: bool) -> void: said.append([title, is_idea, with_more]))
	view._has_play = false
	view._is_private = true
	view.choose(false)
	check(view._note.text.contains(BugReportView.PRIVATE) and view._note.text.contains(BugReportView.NOTHING_TO_SHOW), "who reads it, and that nothing goes along")
	view._title.text = "A dragon"
	view._done.pressed.emit()
	view.choose(true)
	eq(view._title.text, "A dragon", "what was typed stays")
	view._done.pressed.emit()
	eq(said, [["A dragon", false, false], ["A dragon", true, true]] as Array[Array], "an idea can always bring the picture")
	view._told.free()
	view.free()


func _waiting_report() -> BugReport:
	var r := BugReport.new()
	r.title = "[Bug] Stuck"
	r.body = "Help"
	r.files = {"log.txt": "hello".to_utf8_buffer()}
	r.save(FOLDER.path_join("waiting"))
	return r


func test_a_report_is_sent_whole_and_waits_until_it_can_be() -> void:
	var s := PretendSender.new()
	var told: Array[String] = []
	s.sent.connect(func(number: int) -> void: told.append("sent %d" % number))
	s.stopped.connect(func(why: String) -> void: told.append(why))
	ReportPass.forget(s.pass_path)
	_waiting_report()
	# Files are named by the millisecond.
	OS.delay_msec(2)
	_waiting_report()
	s.send_all()
	eq(s.asked.size(), 0, "nothing without a pass")
	var mine := ReportPass.make()
	ReportPass.keep(mine, s.pass_path)
	for answer: Array in [[0, {}], [401, {}], [403, {"state": "waiting"}], [403, {"state": "blocked"}]]:
		s.answers = [answer]
		s.send_all()
	eq(told, [BugSender.NO_CONNECTION, BugSender.SIGNED_OUT, BugSender.WAITING, BugSender.BLOCKED] as Array[String], "says why")
	eq(s.asked.size(), 4, "the second isn't tried when the first can't go")
	eq(s.asked[0], s.asked[3], "the same id every time")
	eq([s.asked[0][0], s.asked[0][2]], ["/api/bug-reports", mine], "with the pass")
	var whole: Dictionary = s.asked[0][1]
	eq([whole["title"], whole["body"], whole["files"]], ["[Bug] Stuck", "Help", {"log.txt": "aGVsbG8="}], "all of it")
	check(RegEx.create_from_string("^[A-Za-z0-9-]{8,64}$").search(str(whole["id"])) != null, "an id the server takes")
	s.answers = [[400, {}]]
	s.send_all()
	eq(BugReport.waiting(s.folder).size(), 1, "one that is turned down doesn't hold up the next")
	eq(told.slice(4), ["sent 12", BugSender.why_not(400)] as Array[String], "but is told")
	s.send_all()
	eq(BugReport.waiting(s.folder).size(), 0, "nothing waits any more")
	ReportPass.forget(s.pass_path)
	s.free()


func test_a_pass_and_its_letters() -> void:
	var one := ReportPass.make()
	check(RegEx.create_from_string("^prpg_[a-z2-7]{32}$").search(one) != null and one != ReportPass.make(), "what the server takes, never the same")
	# The server's test has the same ones.
	eq(ReportPass.fingerprint("prpg_abcdefghijklmnopqrstuvwxyz234567"), "d973dc964af17ede3e0c16e47b19341cd048e2befad5b370326404352dc0b44c", "fingerprint")
	eq(ReportPass.code("prpg_abcdefghijklmnopqrstuvwxyz234567"), "3V6Y", "letters")


func test_signing_in() -> void:
	var kept := ReportPass.read()
	ReportPass.forget()
	ReportPass.forget(ReportPass.NEW_PATH)
	var bugs := BugReporter.new()
	var s := PretendSender.new()
	bugs.sender.free()
	bugs.sender = s
	check(not bugs.has_pass(), "no shaking before")
	bugs.finish_sign_in()
	eq(s.asked.size(), 0, "nobody was about to sign in")
	var code := bugs.begin_sign_in()
	eq(bugs.begin_sign_in(), code, "the same letters when tapped again")
	var new_pass := ReportPass.unfinished()
	eq(ReportPass.code(new_pass), code, "the letters of what waits")
	for answer: Array in [[401, {}], [0, {}]]:
		s.answers = [answer]
		bugs.finish_sign_in()
		check(not bugs.has_pass() and ReportPass.unfinished() == new_pass, "not yet")
	s.answers = [[200, {"name": "Ann", "state": "waiting", "private": true}]]
	bugs.finish_sign_in()
	check(ReportPass.is_private(), "only David reads hers")
	check(bugs.has_pass() and ReportPass.read() == new_pass and ReportPass.unfinished() == "", "signed in")
	bugs.sign_out()
	check(not bugs.has_pass() and ReportPass.read() == "" and not ReportPass.is_private(), "signed out")
	bugs.begin_sign_in()
	s.answers = [[200, {"name": "Ann", "state": "blocked"}]]
	bugs.finish_sign_in()
	check(not bugs.has_pass() and ReportPass.unfinished() == "", "blocked")
	s.free()
	bugs.free()
	if kept != "":
		ReportPass.keep(kept)
