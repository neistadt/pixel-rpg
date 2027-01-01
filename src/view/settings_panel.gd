class_name SettingsPanel
extends PanelContainer
## The player's settings, for everybody: from the title ([SettingsView]) and from the stats of the character screen ([HeroBook]).
## Saved on the device at once. TUNE is something else: it changes the game itself, and only [DevTools] bring it.

signal closed
## Something was changed that shows or sounds different at once.
signal changed
## The volume moved: time for a sound to hear it by.
signal volume_tried
## The bots' recorded runs: only where somebody listens, which is on the title.
signal runs_wanted
## The tips of the tutorial are to come, or not.
signal tips_switched(on: bool)

const TITLE := "Settings"
const SURE := "Tap again to crash the game"
## Wider than this (dp) the list doesn't get.
const WIDEST := 560.0

## The tutorial of the game that is played (null on the title).
var tips: Tips = null
var _settings: Stores.Settings
var _ui_scale: float
var _style: StyleBoxFlat
var _col: VBoxContainer
var _bugs: BugReporter = null
var _root: VBoxContainer
var _bare: bool = false
var _insets: Vector4i = Vector4i.ZERO


func _init(settings: Stores.Settings, ui_scale: float) -> void:
	_settings = settings
	_ui_scale = ui_scale
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.1, 0.11, 0.17, 0.95)
	add_theme_stylebox_override("panel", _style)
	theme = Theme.new()
	theme.default_font_size = int(16 * ui_scale)
	var root := VBoxContainer.new()
	_root = root
	root.add_theme_constant_override("separation", int(8 * ui_scale))
	add_child(root)
	var title := Label.new()
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", int(22 * ui_scale))
	title.add_theme_color_override("font_color", Color.html("#ffcd75"))
	root.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Matches TouchControls' tap threshold: a touch scrolls only once it's clearly a drag.
	scroll.scroll_deadzone = int(14 * ui_scale)
	root.add_child(scroll)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override("separation", int(6 * ui_scale))
	scroll.add_child(_col)
	# Always reachable, however far the list is scrolled.
	root.add_child(BugReportView.button("Done", Color.html("#ffcd75"), Color.html("#1a1c2c"), ui_scale, func() -> void: closed.emit()))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bugs = get_tree().get_first_node_in_group(BugReporter.GROUP) as BugReporter
	if _bugs != null:
		_bugs.signed_in.connect(rebuild)
	rebuild()


## Keeps the controls clear of the notch and curved corners (screen pixels per side), and the list in the middle of a wide screen.
func set_insets(left: int, top: int, right: int, bottom: int) -> void:
	_insets = Vector4i(left, top, right, bottom)
	var pad := (20.0 if _bare else 8.0) * _ui_scale
	var spare := maxf(0.0, get_viewport_rect().size.x - left - right - WIDEST * _ui_scale) / 2.0
	_style.content_margin_left = left + maxf(pad, spare)
	_style.content_margin_right = right + maxf(pad, spare)
	# What the list doesn't need of the height is left above and below.
	var needs := _root.get_combined_minimum_size().y + _col.get_combined_minimum_size().y
	var over := maxf(0.0, get_viewport_rect().size.y - top - bottom - 2.0 * pad - needs) / 2.0 if _bare else 0.0
	_style.content_margin_top = top + pad + over
	_style.content_margin_bottom = bottom + pad + over


## Whether somebody else draws what is behind the list ([SettingsView], over the beach): then it only takes the room it needs.
func stand_on(other: bool) -> void:
	_bare = other
	if other:
		_style.bg_color = Color.TRANSPARENT
		# A longer list, or lines that break, need more room.
		_col.minimum_size_changed.connect(func() -> void:
			if is_inside_tree():
				set_insets(_insets.x, _insets.y, _insets.z, _insets.w)
		, CONNECT_DEFERRED)


## Where title, list and button are.
func content_rect() -> Rect2:
	return _root.get_global_rect()


func rebuild() -> void:
	for child: Node in _col.get_children():
		_col.remove_child(child)
		child.queue_free()
	_toggle("Sound effects", _settings.sound, func(on: bool) -> void: _settings.sound = on)
	_slider("Effects volume", 0.0, 1.0, 0.05, _settings.sfx_volume, func(v: float) -> void:
		_settings.sfx_volume = v
		volume_tried.emit.call_deferred()
	)
	_toggle("Vibrate on attack", _settings.haptics, func(on: bool) -> void: _settings.haptics = on)
	_toggle("Screen shakes with big hits", _settings.screen_shake, func(on: bool) -> void: _settings.screen_shake = on)
	_toggle("Attack button on the left (left-handed)", _settings.attack_side == ControlsLayout.Side.LEFT,
		func(on: bool) -> void: _settings.attack_side = ControlsLayout.Side.LEFT if on else ControlsLayout.Side.RIGHT)
	if tips != null:
		# Switched on again it starts over.
		_toggle("Tutorial tips while playing", tips.on, func(on: bool) -> void: tips_switched.emit(on))
	_slider("Screen edge margin (curved corners)", 0.0, 0.1, 0.01, _settings.edge_margin, func(v: float) -> void: _settings.edge_margin = v)
	if _bugs != null:
		_add_reports()
	if DevTools.on():
		_add_debug()


## For David and his testers: what used to be on the title (David, Jan 1).
func _add_debug() -> void:
	_say("Debug").add_theme_color_override("font_color", Color.html("#ffcd75"))
	if _settings.world_seed > 0:
		_button("Copy the seed of the last world played: %d" % _settings.world_seed, func(b: Button) -> void:
			DisplayServer.clipboard_set(str(_settings.world_seed))
			b.text = "Seed %d copied" % _settings.world_seed
		)
	_button("Copy the app report (how the app last ended)", func(b: Button) -> void:
		var ended := AppCrashReport.from_phone()
		DisplayServer.clipboard_set((ended if ended != null else AppCrashReport.new()).text(BugReporter.build_number(), AppCrashReport.phone_trace))
		b.text = "App report copied"
	)
	if not TitleView.from_play and not runs_wanted.get_connections().is_empty():
		_button("Bot runs", func(_b: Button) -> void: runs_wanted.emit())
	_button("Crash the game", func(b: Button) -> void:
		if b.text != SURE:
			b.text = SURE
			return
		OS.crash("On purpose, from the debug settings")
	)
	if _bugs != null and not _bugs.has_pass():
		_say("Not signed in: a crash isn't reported")


## Signing in to send bug reports ([ReportPass]), and how hard to shake for one. Without having signed in there is no shaking.
func _add_reports() -> void:
	if _bugs.has_pass():
		_say("Bug reports and ideas: on. Shake the phone to send one. If the game crashes it sends a report by itself")
		_slider("Shake the phone this hard to report something (0 = never)", 0.0, 4.0, 0.25, _settings.shake_force, func(v: float) -> void: _settings.shake_force = v, "g")
		if DevTools.on():
			_say("You have the dev tools: MENU in the game, from the next time you open one")
		_button("Sign out on this phone", func(_b: Button) -> void:
			_bugs.sign_out()
			rebuild()
		)
		return
	var unfinished := ReportPass.unfinished()
	if unfinished == "":
		_say("Bug reports and ideas: off. Sign in to send them by shaking the phone")
		_button("Sign in", func(_b: Button) -> void:
			_bugs.begin_sign_in()
			rebuild()
		)
		return
	_say("Your letters are %s. The page in the browser asks whether they are the same. Come back here when you are done." % ReportPass.code(unfinished))
	_button("Open the sign-in page", func(_b: Button) -> void:
		# From now on there is time again. If that had run out there are new letters to look at first.
		if _bugs.begin_sign_in() == ReportPass.code(unfinished):
			_bugs.open_sign_in_page()
		else:
			rebuild()
	)


func _say(text: String) -> Label:
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.text = text
	_col.add_child(line)
	return line


## [param action]: func(button: Button).
func _button(title: String, action: Callable) -> void:
	var b := BugReportView.button(title, Color.html("#333c57"), Color.html("#f4f4f4"), _ui_scale, func() -> void: pass)
	b.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(TouchControls.TapArea.new(b, _ui_scale, action.bind(b)))


func _toggle(title: String, start: bool, set_to: Callable) -> void:
	_col.add_child(TouchControls.TuneToggle.new(title, start, _ui_scale, func(on: bool) -> void:
		set_to.call(on)
		_keep()
	))


## In percent, unless [param unit] says something else.
func _slider(title: String, lo: float, hi: float, step: float, start: float, set_to: Callable, unit: String = "") -> void:
	var says := func(v: float) -> String: return "%s: %s" % [title, "%d%%" % roundi(v * 100.0) if unit == "" else "%.2f %s" % [v, unit]]
	_col.add_child(TouchControls.TuneSlider.new(lo, hi, step, start, _ui_scale,
		func(v: float) -> String:
			set_to.call(v)
			_keep()
			return str(says.call(v)),
		str(says.call(start))))


func _keep() -> void:
	_settings.save()
	changed.emit()
