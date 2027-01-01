extends TestCase
## TUNE and the other dev tools are only for whom the server says; everybody else plays with the game's own values.


## The server as far as [BugSender] knows it: always gives [member answer] ([code, body]).
class PretendSender:
	extends BugSender
	var answer: Array = []
	var asked: int = 0

	func _init() -> void:
		super()
		pass_path = "user://test_dev_tools_pass"
		folder = "user://test_dev_tools_reports"

	func _ask(_method: HTTPClient.Method, _path: String, _body: Dictionary, _with_pass: String) -> Array:
		asked += 1
		return answer


func _remembered() -> bool:
	return FileAccess.file_exists(DevTools.PATH) and DevTools._kept


func test_the_phone_remembers_what_the_server_said() -> void:
	var s := PretendSender.new()
	ReportPass.keep(ReportPass.make(), s.pass_path)
	DevTools.give(false)
	# Signing in.
	for step: Array in [[[200, {"state": "waiting", "tools": false}], false], [[200, {"state": "approved", "tools": true}], true], [[0, {}], true], [[401, {}], true]]:
		s.answer = step[0]
		s.check("prpg_x")
		eq(_remembered(), step[1], "signing in, after %s" % [step[0]])
	# A pass that isn't in yet says nothing about the one that is. With a report the pass is the phone's own.
	for step: Array in [[[201, {"number": 1, "tools": false}], false], [[201, {"number": 1, "tools": true}], true], [[0, {}], true], [[502, {}], true],
			[[201, {"number": 1}], true], [[401, {}], false], [[200, {"number": 1, "tools": true}], true], [[403, {"state": "blocked"}], false]]:
		for path: String in BugReport.waiting(s.folder):
			DirAccess.remove_absolute(path)
		var r := BugReport.new()
		r.title = "[Bug] Stuck"
		r.save(s.folder)
		s.answer = step[0]
		s.send_all()
		eq(_remembered(), step[1], "a report, after %s" % [step[0]])
	for path: String in BugReport.waiting(s.folder):
		DirAccess.remove_absolute(path)
	var before := s.asked
	s.send_all()
	eq(s.asked, before, "with nothing to send nobody is asked")
	ReportPass.forget(s.pass_path)
	s.free()


func test_signing_out_takes_them_away() -> void:
	var kept := ReportPass.read()
	DevTools.give(true)
	check(_remembered(), "there")
	var bugs := BugReporter.new()
	bugs.sign_out()
	check(not _remembered(), "gone")
	bugs.free()
	if kept != "":
		ReportPass.keep(kept)


func test_from_the_sources_they_are_there_unless_told_otherwise() -> void:
	check(DevTools.on(), "screenshots, tests and bots need them")
	DevTools.as_player = true
	check(not DevTools.on(), "as a player")
	DevTools.as_player = false


func test_players_get_the_games_own_values() -> void:
	var path := Stores.TuningStore.PATH
	var kept := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var json := PixelAssets.read_text("res://assets/tuning/defaults.json")
	var davids := Stores.TuningStore.new(json, true)
	var usual := davids.defaults.move_speed
	davids.current.move_speed = usual + 50.0
	davids.save()
	var players := Stores.TuningStore.new(json, false)
	eq(players.current.move_speed, usual, "what was changed doesn't count")
	check(not players.current.warp_map and not players.current.show_debug_overlay, "no debug map, no debug overlay")
	eq(players.current.overrides(players.defaults), {}, "a report says that nothing was changed")
	players.current.move_speed = 1.0
	players.save()
	eq(Stores.TuningStore.new(json, true).current.move_speed, usual + 50.0, "and is still there when the tools come back")
	if kept != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(kept)
	else:
		DirAccess.remove_absolute(path)
