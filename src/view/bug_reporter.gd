class_name BugReporter
extends Node
## Waits for the phone to be shaken, lets the player say what is wrong ([BugReportView]) while everything stands still,
## and has the finished [BugReport] sent ([BugSender]). Without a [GitHubKey] shaking does nothing at all (David, Dec 24).

const GROUP := "bug_reporter"

## The longest side of the picture that goes along (px).
const PICTURE := 1200

## What is on now: a [GameView] or one of the screens before it. func() -> Node.
var screen: Callable
var _shake := ShakeDetector.new()
var _view: BugReportView
var _settings := Stores.Settings.new()
## What was on the screen when the phone was shaken.
var _picture: Image = null
var sender := BugSender.new()
var _has_key: bool = GitHubKey.read() != ""
## Dev screenshots.
var ui_scale: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	add_child(sender)
	sender.sent.connect(func(number: int) -> void: _say("Bug report sent: #%d" % number))
	sender.stopped.connect(func(why: String) -> void: _say("Bug report kept for later: " + why))


func _ready() -> void:
	# What is left from last time.
	sender.send_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		sender.send_all()


func has_key() -> bool:
	return _has_key


## Checks [param pasted] and keeps it if it works. Returns "" or what is wrong with it.
func take_key(pasted: String) -> String:
	var problem := GitHubKey.problem(pasted)
	if problem == "":
		problem = await sender.check(pasted.strip_edges())
	if problem != "":
		return problem
	if not GitHubKey.keep(pasted.strip_edges()):
		return "The key could not be stored"
	_has_key = true
	sender.send_all()
	return ""


func forget_key() -> void:
	GitHubKey.forget()
	_has_key = false


func _process(delta: float) -> void:
	if _has_key and _shake.update(Input.get_accelerometer(), _force(), delta):
		open()


func _unhandled_key_input(event: InputEvent) -> void:
	if _has_key and (event as InputEventKey).keycode == KEY_F8 and event.is_pressed() and not event.is_echo():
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
	if run != null:
		facts.merge(game.report_facts())
		rows = game.world().play_log.rows
		run.info["build"] = facts["Build"]
		run.info["played"] = int(Time.get_unix_time_from_system())
		run.picture = _small(_picture)
	_picture = null
	return BugReport.write(title, words, facts, rows, run, "the player left it out" if not with_play and game != null and game.has_recent_play() else "there was none")


func _name_of(game: GameView) -> String:
	if game != null:
		return "game" if game.replay == null else "watching a run"
	return ((screen.call() as Node).get_script() as Script).get_global_name()


static func _small(image: Image) -> PackedByteArray:
	if image == null or image.is_empty():
		return PackedByteArray()
	var scale := minf(1.0, float(PICTURE) / maxi(image.get_width(), image.get_height()))
	if scale < 1.0:
		image.resize(roundi(image.get_width() * scale), roundi(image.get_height() * scale))
	return image.save_webp_to_buffer(true, 0.7)
