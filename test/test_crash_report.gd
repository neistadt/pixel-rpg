extends TestCase
## The report the game writes of its own crash: what is left on the device and what becomes of it (docs/bug-reports.md).

const ROOT := "user://test_crash_report"
const Reports := preload("res://test/test_bug_report.gd")
const AppReports := preload("res://test/test_app_report.gd")


func _clear() -> void:
	for folder: String in ["play", "logs", "reports", "sent"]:
		var path := ROOT.path_join(folder)
		if DirAccess.dir_exists_absolute(path):
			for file: String in DirAccess.get_files_at(path):
				DirAccess.remove_absolute(path.path_join(file))
		DirAccess.make_dir_recursive_absolute(path)


func _ended(pid: int, time: int = 1766300000000) -> AppCrashReport:
	return AppCrashReport.parse(JSON.stringify({"device": "Test phone", "javaCrash": "", "diary": "a created\n",
		"exits": [{"time": time, "pid": pid, "reason": 5, "status": 11, "importance": 100, "process": "p", "description": "crash"}]}))


func _trace(_index: int) -> PackedByteArray:
	return AppReports.new()._tombstone()


func test_a_crash_brings_the_last_half_minute_to_play_again() -> void:
	_clear()
	var shared := BotTestCase.new()
	var run := BotRun.new(shared._order(BotRun.JOURNEY, [], 5), shared._shared(), ROOT)
	run.world.play_log.on = true
	var recorder := PlayRecorder.new()
	recorder.step_rate = roundi(1.0 / run.dt)
	recorder.backup = PlayBackup.new(ROOT.path_join("play"))
	recorder.backup.facts = func() -> Dictionary: return {"World": "seed 5"}
	Reports.new()._play(run, recorder, 45.0)
	run.world.save_land()
	# The process is gone here: nothing was closed. The last thing was half written.
	var new_file := ROOT.path_join("play").path_join(PlayBackup.NEW)
	recorder.backup._file = null
	var f := FileAccess.open(new_file, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_32(5000)
	f.store_32(1)
	f.close()
	check(PlayBackup.read(OS.get_process_id() + 1, ROOT.path_join("play")) == null, "another process left nothing")
	var kept := PlayBackup.read(OS.get_process_id(), ROOT.path_join("play"))
	eq(kept.rows.size(), run.world.play_log.rows.size(), "all that happened")
	check(recorder.step - kept.last_step <= PlayBackup.EVERY, "up to the end")
	var logs := FileAccess.open(ROOT.path_join("logs/old.log"), FileAccess.WRITE)
	logs.store_string("Godot\n%s\nScreen: GameView\n" % CrashReport.first_line(1300, OS.get_process_id()))
	logs.close()
	var report := CrashReport.write(_ended(OS.get_process_id()), _trace, 1400, ROOT.path_join("play"), ROOT.path_join("logs"))
	run.clean_up()
	eq(report.title, "[Bug] Crash (SIGABRT)", "title")
	for part: String in ["| Build | 1300 |", "| World | seed 5 |", "| Menu | none open |", "onRenderThreadExiting", BugReport.FILES]:
		check(report.body.contains(part), "says %s in %s" % [part, report.body])
	eq(report.files.keys(), ["crash.txt", "log.txt", "bug.run", "state.json", "history.txt"], "files")
	var trace := report.files["crash.txt"].get_string_from_utf8()
	check(trace.contains("idle") and trace.contains("a created"), "every thread, and the diary")
	var r := RunRecording.from_bytes(report.files["bug.run"])
	check(r.is_report() and r.seconds() >= 30.0 and r.seconds() <= 33.0, "goes back half a minute, not %.1f s" % r.seconds())
	var gear := shared._gear()
	var w := shared._watched(r, gear)
	var player := RunPlayer.new(r)
	shared._watch(player, w, gear, r.steps + 20000)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	w.land.finish()


func test_a_crash_outside_a_game_is_reported_too() -> void:
	_clear()
	var report := CrashReport.write(_ended(77), _trace, 1400, ROOT.path_join("play"), ROOT.path_join("logs"))
	check(report.body.contains("not known, reported by 1400"), "which build it was isn't made up")
	eq(report.files.keys(), ["crash.txt"], "files")


func test_every_crash_is_reported_once_without_asking() -> void:
	_clear()
	var reports := ROOT.path_join("reports")
	var sent := ROOT.path_join("sent")
	var keep := func(ended: AppCrashReport) -> bool: return CrashReport.keep(ended, _trace, 1400, reports, ROOT.path_join("play"), ROOT.path_join("logs"), sent)
	DirAccess.make_dir_recursive_absolute(reports)
	FileAccess.open(reports.path_join("1-1.json"), FileAccess.WRITE).store_string("{}")
	check(not CrashReport.is_new(AppCrashReport.parse("{}"), reports), "no crash")
	check(CrashReport.is_new(_ended(77), reports) and bool(keep.call(_ended(77))), "a new one")
	check(not CrashReport.is_new(_ended(77), reports), "not again")
	eq([BugReport.waiting(reports).size(), BugReport.waiting(sent).size()], [0, 1], "waits to be sent like the others, and one that was never sent is gone")
	var report := BugReport.read(BugReport.waiting(sent)[0])
	check(report.title.begins_with(BugReport.TITLE_PREFIX) and report.body.contains("The game crashed"), "as a bug")
	check(report.body.contains("| World |") and report.body.contains("| Build |"), "with seed and build")
	check(CrashReport.is_new(_ended(78, 1766300009000), reports) and bool(keep.call(_ended(78, 1766300009000))), "the next one")
	eq(BugReport.waiting(sent).size(), 2, "beside the first")
	_clear()


func test_nothing_stays_of_a_game_that_was_left() -> void:
	_clear()
	var play := ROOT.path_join("play")
	FileAccess.open(play.path_join(PlayBackup.NEW), FileAccess.WRITE).store_32(0)
	check(PlayBackup.read(1, play) == null, "an empty one is no game")
	PlayBackup.new(play).forget()
	eq(Array(DirAccess.get_files_at(play)), [], "gone")
