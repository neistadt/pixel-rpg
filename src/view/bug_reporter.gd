class_name BugReporter
extends Node
## Waits for the phone to be shaken, lets the player say what is wrong ([BugReportView]) while everything stands still,
## and has the finished [BugReport] sent ([BugSender]). After a crash it offers to send a [CrashReport]. Without a [ReportPass] shaking does nothing at all (David, Dec 24).

const GROUP := "bug_reporter"

## The longest side of the picture that goes along (px).
const PICTURE := 1200

## Somebody signed in, or that is known to have failed.
signal signed_in

## What is on now: a [GameView] or one of the screens before it. func() -> Node.
var screen: Callable
var _shake := ShakeDetector.new()
var _view: BugReportView
var _settings := Stores.Settings.new()
## What was on the screen when the phone was shaken.
var _picture: Image = null
var _crash_view: CrashReportView = null
var sender := BugSender.new()
var _has_pass: bool = ReportPass.read() != ""
var _checking: bool = false
## Dev screenshots.
var ui_scale: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	add_child(sender)
	sender.sent.connect(func(number: int) -> void: _say("Report sent: #%d" % number))
	sender.stopped.connect(func(why: String) -> void: _say("Report kept for later: " + why))


func _ready() -> void:
	# The GitHub key that was pasted here before there was a sign-in (Dec 25).
	ReportPass.forget("user://github_key")
	# What is left from last time.
	finish_sign_in()
	sender.send_all()
	if _has_pass:
		_look_for_crash(AppCrashReport.from_phone())


## Did the app crash last time? Then its report is written now, before another game writes over what is left, and the player is asked once.
func _look_for_crash(ended: AppCrashReport) -> void:
	if ended != null and CrashReport.is_new(ended) and CrashReport.keep(ended, AppCrashReport.phone_trace, build_number()):
		ask_about_crash()
	PlayBackup.forget_all()


## Is there a report of a crash that wasn't sent?
func has_crash() -> bool:
	return _has_pass and not BugReport.waiting(CrashReport.FOLDER).is_empty()


func ask_about_crash() -> void:
	if _crash_view != null:
		return
	_crash_view = CrashReportView.new(ui_scale if ui_scale > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0), ReportPass.is_private())
	_crash_view.closed.connect(func() -> void:
		_crash_view.queue_free()
		_crash_view = null
		get_tree().paused = false
	)
	_crash_view.agreed.connect(func() -> void:
		_say("Sending the crash report..." if CrashReport.let_go() else "The crash report could not be sent")
		sender.send_all()
	)
	get_tree().paused = ui_scale <= 0.0
	add_child(_crash_view)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		finish_sign_in()
		sender.send_all()


func has_pass() -> bool:
	return _has_pass


## Begins to sign in, or goes on with what was begun. Returns the letters that the page in the browser will ask about.
func begin_sign_in() -> String:
	var new_pass := ReportPass.unfinished()
	if new_pass == "":
		new_pass = ReportPass.make()
	# Also when it is there already: the time counts from now.
	return ReportPass.code(new_pass) if ReportPass.keep(new_pass, ReportPass.NEW_PATH) else ""


func open_sign_in_page() -> void:
	OS.shell_open("%s/login?game=%s" % [sender.server, ReportPass.fingerprint(ReportPass.unfinished())])


## Did somebody sign in meanwhile? Nothing happens if nobody was about to.
func finish_sign_in() -> void:
	var new_pass := ReportPass.unfinished()
	if new_pass == "" or _checking:
		return
	_checking = true
	var why := await sender.check(new_pass)
	_checking = false
	# Back from the browser without having signed in, or offline: next time, then.
	if why != "" and why != BugSender.WAITING and why != BugSender.BLOCKED:
		return
	ReportPass.forget(ReportPass.NEW_PATH)
	if why == BugSender.BLOCKED:
		_say("Signed in, but you can't send reports")
	elif ReportPass.keep(new_pass):
		if sender.is_private:
			ReportPass.keep("yes", ReportPass.PRIVATE_PATH)
		else:
			ReportPass.forget(ReportPass.PRIVATE_PATH)
		_has_pass = true
		_say("Signed in. Shake the phone to report a bug or an idea" if why == "" else "Signed in. Your reports are sent once David has approved you")
		sender.send_all()
	signed_in.emit()


func sign_out() -> void:
	ReportPass.forget()
	ReportPass.forget(ReportPass.PRIVATE_PATH)
	_has_pass = false


func _process(delta: float) -> void:
	if _has_pass and _shake.update(Input.get_accelerometer(), _force(), delta):
		open()


func _unhandled_key_input(event: InputEvent) -> void:
	if _has_pass and (event as InputEventKey).keycode == KEY_F8 and event.is_pressed() and not event.is_echo():
		open()


func _force() -> float:
	var game: GameView = screen.call() as GameView
	return game.settings().shake_force if game != null else _settings.shake_force


## [param keyboard]: dev screenshots.
func open(keyboard: int = 0) -> void:
	_make_view()
	_view.keyboard_override = keyboard
	if _view.visible or _crash_view != null:
		return
	_picture = get_viewport().get_texture().get_image()
	var game: GameView = screen.call() as GameView
	if game != null:
		game.let_go()
	# Screenshots are taken by a node that would stop too.
	get_tree().paused = ui_scale <= 0.0
	_view.open(game != null and (game.has_recent_play() or keyboard > 0), ReportPass.is_private())


## Dev screenshots.
func choose_idea() -> void:
	_view.choose(true)


func _make_view() -> void:
	if _view == null:
		_view = BugReportView.new(ui_scale if ui_scale > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0))
		_view.closed.connect(func() -> void: get_tree().paused = false)
		_view.written.connect(_on_written)
		add_child(_view)


func _say(line: String) -> void:
	# Tests have no screen to say it on.
	if not is_inside_tree():
		return
	_make_view()
	_view.say(line)


## False if there was nothing to close.
func close() -> bool:
	if _crash_view != null:
		_crash_view.closed.emit()
		return true
	if _view == null or not _view.visible:
		return false
	_view.close()
	return true


func _on_written(title: String, words: String, is_idea: bool, with_more: bool) -> void:
	if (write_idea(title, words, with_more) if is_idea else write(title, words, with_more)).save() == "":
		_say("The report could not be saved")
		return
	_say("Sending the report...")
	sender.send_all()


func write(title: String, words: String, with_play: bool) -> BugReport:
	var game: GameView = screen.call() as GameView
	var facts := _facts(game)
	var run := game.recent_play() if with_play and game != null else null
	var rows: Array[PlayLog.Row] = []
	var along: Dictionary[String, PackedByteArray] = {}
	if run != null:
		facts.merge(game.report_facts())
		rows = game.world().play_log.rows
		run.info["build"] = facts["Build"]
		run.info["played"] = int(Time.get_unix_time_from_system())
		along["screen.webp"] = _small(_picture)
		along["bug.run"] = run.to_bytes()
		along["state.json"] = JSON.stringify(game.report_state(), "\t").to_utf8_buffer()
		along["history.txt"] = "\n".join(BugReport.history(rows)).to_utf8_buffer()
		along["log.txt"] = _engine_log()
		for name: String in along.keys():
			if along[name].is_empty():
				along.erase(name)
	_picture = null
	return BugReport.write(title, words, facts, rows, along, "the player left it out" if not with_play and game != null and game.has_recent_play() else "there was none")


## An idea needs no recording: the words and, unless the player says no, the picture.
func write_idea(title: String, words: String, with_picture: bool) -> BugReport:
	var along: Dictionary[String, PackedByteArray] = {}
	var picture := _small(_picture) if with_picture else PackedByteArray()
	if not picture.is_empty():
		along["screen.webp"] = picture
	_picture = null
	return BugReport.write(title, words, _facts(screen.call() as GameView), [], along, "there was none" if with_picture else "the player left it out", true)


func _facts(game: GameView) -> Dictionary:
	return {
		"Build": build_number(),
		"Device": device(),
		"Screen": "%s (%s)" % [str(DisplayServer.window_get_size()), _name_of(game)],
	}


static func build_number() -> int:
	return int((PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json")) as Dictionary).get("build", 0))


static func device() -> String:
	return "%s, %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version()]


func _name_of(game: GameView) -> String:
	if game != null:
		return "game" if game.replay == null else "watching a run"
	return ((screen.call() as Node).get_script() as Script).get_global_name()


## What the engine wrote since the app was opened, errors above all: the end of it.
static func _engine_log() -> PackedByteArray:
	return CrashReport.end_of(str(ProjectSettings.get_setting("debug/file_logging/log_path")))


static func _small(image: Image) -> PackedByteArray:
	if image == null or image.is_empty():
		return PackedByteArray()
	var scale := minf(1.0, float(PICTURE) / maxi(image.get_width(), image.get_height()))
	if scale < 1.0:
		image.resize(roundi(image.get_width() * scale), roundi(image.get_height() * scale))
	return image.save_webp_to_buffer(true, 0.7)
