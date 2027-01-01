extends Node
## Switches between the title screen, the hero step of a new game and the game. Android back:
## game or hero step -> title -> quit.
## Run with `-- --smoke` to skip the title and let the game play itself (CI), in the old
## dungeon; with `--beach` too it starts where a real game does.
## `-- --player`: as somebody without the dev tools ([DevTools]).
## Dev screenshots (scripts/screenshot.sh): `-- --screenshot=<png> [--make-hero (the hero step) --typing=900 (its name, over a keyboard 900 px high)] [--heroes (their cards)] [--settings] [--whats-new=1453 (read up to that build)] [--title [--manifest=<latest.json> --build=<installed>] [--from-play] [--report=<app report json>]] [--hero=<sex,race,seed>]`
## [--tune] [--tune-tab=Outdoors] [--gear] [--safe=x,y,w,h (pretend notch)] [--ui-scale=2.6 (phone-sized UI)]
## [--pose=swing|charge|full|spin|wave|dash (stage an attack)|status (burning, frozen, shocked enemies)|enemies (enemy traits)|boss|boss_bare|swarm] [--weapon=<id>] [--shield=<id>] [--face=down|up|left|right] [--seed=<map seed>] [--outdoors (start outside)] [--set=<tuning key>=<number>] [--runs --list=<runs.json> --live=<file> --tab=boss (the bot runs)] [--replay=<file.run> --from=<second> (watch one)] [--live-bot=<skill> --from=<second> (a bot plays)] saves the screen after a couple of
## [--report-bug=900 (the popup to report a bug, over a keyboard 900 px high) [--idea (for an idea)]] [--crashed (what is asked after a crash)]
## seconds (or once the pose is staged) and quits.

var _current: Node = null
## The beach behind every screen before the game, or null; and what to do once it has faded to black.
var _backdrop: TitleSceneView = null
var _then: Callable = Callable()
## It was seen since the app started: from then on the name and the menu are there right away.
var _seen: bool = false
## Shaking the phone reports a bug, wherever in the app (F8 on a computer).
var _bugs: BugReporter


var _screenshot_path: String = ""
var _screenshot_frames: int = 0
## Screenshots of a recorded run: the second to jump to once it has started (-1 = none).
var _replay_from: float = -1.0
## Screenshots: how high the keyboard is under the popup to report a bug (px; -1 = no popup).
var _report_keyboard: int = -1
## The popup is about an idea.
var _reports_idea: bool = false


func _ready() -> void:
	# A crash report finds the log of the process that crashed by this.
	print(CrashReport.first_line(BugReporter.build_number(), OS.get_process_id()))
	MoveIn.run()
	DevTools.as_player = OS.get_cmdline_user_args().has("--player")
	_bugs = BugReporter.new()
	_bugs.screen = func() -> Node: return _current
	add_child(_bugs)
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--screenshot="):
			_screenshot_path = arg.trim_prefix("--screenshot=")
	if _screenshot_path != "":
		_seen = true
		_start_screenshot(args)
	elif args.has("--smoke"):
		_start_game(true, args.has("--beach"))
	else:
		_show_title()


func _start_screenshot(args: PackedStringArray) -> void:
	for arg: String in args:
		if arg.begins_with("--report-bug"):
			_bugs.ui_scale = 2.6
			_report_keyboard = arg.trim_prefix("--report-bug").trim_prefix("=").to_int()
	_reports_idea = args.has("--idea")
	if args.has("--crashed"):
		_bugs.ui_scale = 2.6
		_bugs.ask_about_crash()
	if args.has("--make-hero"):
		var step := HeroView.new()
		for arg: String in args:
			if arg.begins_with("--typing="):
				step.keyboard_override = arg.trim_prefix("--typing=").to_int()
		_swap(step)
		return
	if args.has("--heroes"):
		_swap(HeroesView.new())
		return
	if args.has("--settings"):
		var settings := SettingsView.new()
		settings.ui_scale_override = 2.6
		_swap(settings)
		return
	for arg: String in args:
		if arg.begins_with("--whats-new="):
			_show_whats_new(arg.trim_prefix("--whats-new=").to_int())
			return
	if args.has("--title"):
		var title := TitleView.new()
		for arg: String in args:
			if arg.begins_with("--manifest="):
				title.manifest_override = arg.trim_prefix("--manifest=")
			elif arg.begins_with("--build="):
				title.build_override = arg.trim_prefix("--build=").to_int()
			elif arg.begins_with("--report="):
				title.report_override = arg.trim_prefix("--report=")
			elif arg == "--from-play":
				TitleView.from_play = true
		_swap(title)
		return
	if args.has("--runs"):
		var runs := RunsView.new()
		for arg: String in args:
			if arg.begins_with("--list="):
				runs.list_override = arg.trim_prefix("--list=")
			elif arg.begins_with("--live="):
				runs.live_override = arg.trim_prefix("--live=")
			elif arg.begins_with("--tab="):
				runs.tab_override = arg.trim_prefix("--tab=")
		_swap(runs)
		return
	var game := GameView.new()
	for arg: String in args:
		if arg.begins_with("--replay="):
			game.replay = RunRecording.from_bytes(FileAccess.get_file_as_bytes(arg.trim_prefix("--replay=")))
			_replay_from = 0.0
		elif arg.begins_with("--live-bot="):
			var book := BotSkill.parse(PixelAssets.read_text("res://assets/content/bots.json"))
			game = _live_game(LiveBot.new(book.skill(arg.trim_prefix("--live-bot=")), book, 5))
			_replay_from = 0.0
		elif arg.begins_with("--from="):
			_replay_from = arg.trim_prefix("--from=").to_float()
	game.smoke = game.replay == null
	for arg: String in args:
		if arg.begins_with("--hero="):
			game.hero_override = arg.trim_prefix("--hero=")
		elif arg.begins_with("--safe="):
			var n := arg.trim_prefix("--safe=").split_floats(",")
			game.safe_override = Rect2i(int(n[0]), int(n[1]), int(n[2]), int(n[3]))
		elif arg.begins_with("--seed="):
			game.map_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--cove="):
			game.cove_kind = arg.trim_prefix("--cove=")
		elif arg.begins_with("--face="):
			game.face_override = arg.trim_prefix("--face=")
		elif arg.begins_with("--shield="):
			game.shield_override = arg.trim_prefix("--shield=")
		elif arg.begins_with("--weapon="):
			game.weapon_override = arg.trim_prefix("--weapon=")
		elif arg.begins_with("--arrows="):
			game.arrow_override = arg.trim_prefix("--arrows=")
		elif arg.begins_with("--tune-tab="):
			game.open_tune_tab = arg.trim_prefix("--tune-tab=")
		elif arg.begins_with("--log="):
			game.open_log = arg.trim_prefix("--log=")
		elif arg.begins_with("--pose="):
			game.pose = arg.trim_prefix("--pose=")
		elif arg.begins_with("--set="):
			var kv := arg.trim_prefix("--set=").split("=")
			game.tuning_overrides[kv[0]] = kv[1].to_float()
		elif arg.begins_with("--ui-scale="):
			game.ui_scale_override = arg.trim_prefix("--ui-scale=").to_float()
	game.smoke_on_beach = args.has("--beach") or game.pose.begins_with("opening") or game.pose.begins_with("cove") or game.pose.begins_with("home")
	game.start_outdoors = args.has("--outdoors")
	game.open_tune = args.has("--tune")
	game.open_gear = args.has("--gear")
	_swap(game)


func _process(_delta: float) -> void:
	if _then.is_valid() and _backdrop.scene.gone():
		var then := _then
		_then = Callable()
		then.call()
	if _screenshot_path == "":
		return
	var game := _current as GameView
	if _replay_from >= 0.0 and game != null and game.replay != null:
		if (game.live_bot != null and game.world().land == null) or (game.world().land != null and game.world().land.loading):
			return
		game.watch_from(_replay_from)
		_replay_from = -1.0
	_screenshot_frames += 1
	if _report_keyboard >= 0 and _screenshot_frames == 120:
		_bugs.open(_report_keyboard)
		if _reports_idea:
			_bugs.choose_idea()
	var posed := game != null and game.pose != ""
	if (posed and game.shot_ready) or (not posed and _screenshot_frames == 150) or _screenshot_frames == 590:
		get_viewport().get_texture().get_image().save_png(_screenshot_path)
		print("SCREENSHOT " + _screenshot_path)
		get_tree().quit()


func _show_title() -> void:
	# Before the title looks for games to continue.
	if _current is GameView:
		(_current as GameView).save_land()
	var title := TitleView.new()
	title.continue_requested.connect(_go_on)
	title.heroes_requested.connect(_show_heroes)
	title.new_game_requested.connect(_show_hero_step)
	title.runs_requested.connect(_show_runs)
	title.settings_requested.connect(_show_settings)
	title.whats_new_requested.connect(_show_whats_new)
	_swap(title)


## What changed, apart from what the player has read: that up to build [param seen].
func _show_whats_new(seen: int) -> void:
	var news := WhatsNewView.new()
	news.seen = seen
	news.back_requested.connect(_show_title)
	_swap(news)


func _show_settings() -> void:
	var settings := SettingsView.new()
	settings.back_requested.connect(_show_title)
	_swap(settings)


func _show_heroes() -> void:
	var heroes := HeroesView.new()
	heroes.continue_requested.connect(_go_on)
	heroes.back_requested.connect(_show_title)
	_swap(heroes)


## Back to where that hero left off. One from before heroes had names is asked for theirs first.
func _go_on(saved: SavedGame) -> void:
	if saved.hero_name() != "":
		_fade_out(_start_game.bind(false, false, saved))
		return
	var step := HeroView.new()
	step.naming = saved
	step.start_requested.connect(_fade_out.bind(_start_game.bind(false, false, saved)))
	step.back_requested.connect(_show_title)
	_swap(step)


## The recorded bot runs to watch, from the title.
func _show_runs() -> void:
	var runs := RunsView.new()
	runs.back_requested.connect(_show_title)
	runs.watch_requested.connect(_watch)
	runs.live_requested.connect(_watch_live)
	_swap(runs)


## A bot plays a new game on this device.
func _watch_live(bot: LiveBot) -> void:
	var game := _live_game(bot)
	game.live_again.connect(func() -> void: _watch_live(bot.another()))
	_swap(game)


func _live_game(bot: LiveBot) -> GameView:
	var game := GameView.new()
	game.live_bot = bot
	game.replay = bot.run
	game.replay_closed.connect(_show_runs)
	return game


func _watch(run: RunRecording) -> void:
	var game := GameView.new()
	game.replay = run
	game.replay_closed.connect(_show_runs)
	_swap(game)


func _show_hero_step() -> void:
	var step := HeroView.new()
	step.start_requested.connect(_fade_out.bind(_start_game.bind(false)))
	step.back_requested.connect(_show_title)
	_swap(step)


## [param saved]: the game to go on with, or null for a new one.
func _start_game(smoke: bool, beach: bool = false, saved: SavedGame = null) -> void:
	var game := GameView.new()
	game.smoke = smoke
	game.smoke_on_beach = beach
	game.resume = saved
	_swap(game)


## The picture and the sound of the beach fade out, then the game comes.
func _fade_out(then: Callable) -> void:
	if _then.is_valid():
		return
	if _backdrop == null:
		then.call()
		return
	_backdrop.scene.leave()
	_then = then


## The beach stays while screens before the game follow each other, and goes with the last of them.
func _set_backdrop(next: Node) -> void:
	var screen := next as PixelScreen
	if screen == null or screen is RunsView:
		if _backdrop != null:
			_backdrop.queue_free()
			_backdrop = null
		return
	if _backdrop == null:
		_backdrop = TitleSceneView.new(TitleScene.parse(PixelAssets.read_text(TitleSceneView.TIMES)))
		var settings := Stores.Settings.new()
		_backdrop.sound.set_volume(settings.sound, settings.sfx_volume)
		if _seen:
			_backdrop.scene.hurry()
		_seen = true
		add_child(_backdrop)
	screen.backdrop = _backdrop


func _swap(next: Node) -> void:
	_set_backdrop(next)
	if _current != null:
		_current.queue_free()
	_current = next
	_bugs.read_settings()
	print("Screen: %s" % (next.get_script() as Script).get_global_name())
	add_child(next)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _current is GameView:
		(_current as GameView).save_land()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _bugs.close() or _then.is_valid():
			return
		if _current is GameView:
			if (_current as GameView).close_map():
				return
			if (_current as GameView).replay != null:
				_show_runs()
			else:
				_show_title()
		elif _current is HeroView and (_current as HeroView).stop_typing():
			return
		elif _current is HeroView or _current is RunsView or _current is HeroesView or _current is SettingsView or _current is WhatsNewView:
			_show_title()
		else:
			get_tree().quit()
