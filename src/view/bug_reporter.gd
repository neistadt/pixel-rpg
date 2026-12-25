class_name BugReporter
extends Node
## Waits for the phone to be shaken, lets the player say what is wrong ([BugReportView]) while everything stands still,
## and has the finished [BugReport] sent ([BugSender]). Without a [ReportPass] shaking does nothing at all (David, Dec 24).

const GROUP := "bug_reporter"

## The longest side of the picture that goes along (px).
const PICTURE := 1200
## Bytes of the engine's log.
const MOST_LOG := 100000

## Somebody signed in, or that is known to have failed.
signal signed_in

## What is on now: a [GameView] or one of the screens before it. func() -> Node.
var screen: Callable
var _shake := ShakeDetector.new()
var _view: BugReportView
var _settings := Stores.Settings.new()
## What was on the screen when the phone was shaken.
var _picture: Image = null
var sender := BugSender.new()
var _has_pass: bool = ReportPass.read() != ""
var _checking: bool = false
## Dev screenshots.
var ui_scale: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	add_child(sender)
	sender.sent.connect(func(number: int) -> void: _say("Bug report sent: #%d" % number))
	sender.stopped.connect(func(why: String) -> void: _say("Bug report kept for later: " + why))


func _ready() -> void:
	# The GitHub key that was pasted here before there was a sign-in (Dec 25).
	ReportPass.forget("user://github_key")
	# What is left from last time.
	finish_sign_in()
	sender.send_all()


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
		_say("Signed in, but you can't send bug reports")
	elif ReportPass.keep(new_pass):
		_has_pass = true
		_say("Signed in. Shake the phone to report a bug" if why == "" else "Signed in. Bug reports are sent once you are approved")
		sender.send_all()
	signed_in.emit()


func sign_out() -> void:
	ReportPass.forget()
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
	if _view.visible:
		return
	_picture = get_viewport().get_texture().get_image()
	var game: GameView = screen.call() as GameView
	if game != null:
		game.let_go()
	# Screenshots are taken by a node that would stop too.
	get_tree().paused = ui_scale <= 0.0
	_view.open(game != null and (game.has_recent_play() or keyboard > 0))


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
	if _view == null or not _view.visible:
		return false
	_view.close()
	return true


func _on_written(title: String, words: String, with_play: bool) -> void:
	if write(title, words, with_play).save() == "":
		_say("The bug report could not be saved")
		return
	_say("Sending the bug report...")
	sender.send_all()


func write(title: String, words: String, with_play: bool) -> BugReport:
	var game: GameView = screen.call() as GameView
	var info: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json"))
	var facts := {
		"Build": int(info.get("build", 0)),
		"Device": "%s, %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version()],
		"Screen": "%s (%s)" % [str(DisplayServer.window_get_size()), _name_of(game)],
	}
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


func _name_of(game: GameView) -> String:
	if game != null:
		return "game" if game.replay == null else "watching a run"
	return ((screen.call() as Node).get_script() as Script).get_global_name()


## What the engine wrote since the app was opened, errors above all: the end of it.
static func _engine_log() -> PackedByteArray:
	var f := FileAccess.open(str(ProjectSettings.get_setting("debug/file_logging/log_path")), FileAccess.READ)
	if f == null:
		return PackedByteArray()
	f.seek(maxi(0, f.get_length() - MOST_LOG))
	return f.get_buffer(MOST_LOG)


static func _small(image: Image) -> PackedByteArray:
	if image == null or image.is_empty():
		return PackedByteArray()
	var scale := minf(1.0, float(PICTURE) / maxi(image.get_width(), image.get_height()))
	if scale < 1.0:
		image.resize(roundi(image.get_width() * scale), roundi(image.get_height() * scale))
	return image.save_webp_to_buffer(true, 0.7)
