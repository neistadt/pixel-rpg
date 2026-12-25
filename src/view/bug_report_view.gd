class_name BugReportView
extends CanvasLayer
## The popup to report a bug, over whatever is on the screen (David, Dec 24): a title, what happened, and whether the
## world and the last half minute go along (yes, unless the player says no). Everything under it stands still.
## With the keyboard up it makes do with what is left of the screen.

signal closed
## [param with_play]: the world and the last half minute may go along.
signal written(title: String, words: String, with_play: bool)

const INCLUDE := "Include my world and my last minutes"
const PUBLIC := "Everybody can read reports on GitHub, with your name there."
const NOTHING_TO_SHOW := "There is no game to include from here."

var _ui_scale: float
var _frame: PanelContainer
var _style: StyleBoxFlat
var _box: BoxContainer
var _side: VBoxContainer
var _title: LineEdit
## For [method say]: this layer is hidden by then.
var _told := CanvasLayer.new()
var _words: TextEdit
## Where the switch goes, and what it says.
var _include: MarginContainer
var _with_play: bool = true
var _note: Label
var _done: Button
var _cancel: Button
## Dev screenshots: a keyboard this high (px).
var keyboard_override: int = 0


func _init(ui_scale: float) -> void:
	_ui_scale = ui_scale
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_told.layer = layer
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.11, 0.17, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_frame = PanelContainer.new()
	_style = frame_style(ui_scale)
	_frame.add_theme_stylebox_override("panel", _style)
	_frame.theme = Theme.new()
	_frame.theme.default_font_size = int(16 * ui_scale)
	add_child(_frame)
	_box = BoxContainer.new()
	_box.add_theme_constant_override("separation", int(10 * ui_scale))
	_frame.add_child(_box)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", int(8 * ui_scale))
	_box.add_child(fields)
	var first := HBoxContainer.new()
	fields.add_child(first)
	var prefix := Label.new()
	prefix.text = BugReport.TITLE_PREFIX.strip_edges()
	prefix.add_theme_color_override("font_color", Color.html("#ffcd75"))
	first.add_child(prefix)
	_title = LineEdit.new()
	_title.placeholder_text = "Title"
	_title.max_length = BugReport.MOST_TITLE
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.custom_minimum_size = Vector2(0, 44 * ui_scale)
	_title.text_changed.connect(func(_t: String) -> void: _check())
	_title.text_submitted.connect(func(_t: String) -> void: _words.grab_focus())
	first.add_child(_title)
	_words = TextEdit.new()
	_words.placeholder_text = "What happened? What should have happened?"
	_words.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_words.custom_minimum_size = Vector2(0, 56 * ui_scale)
	_words.text_changed.connect(_check)
	fields.add_child(_words)
	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", int(8 * ui_scale))
	_box.add_child(_side)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * ui_scale))
	_side.add_child(buttons)
	_cancel = button("Cancel", Color.html("#333c57"), Color.html("#f4f4f4"), ui_scale, close)
	buttons.add_child(_cancel)
	_done = button("Send", Color.html("#ffcd75"), Color.html("#1a1c2c"), ui_scale, func() -> void:
		close()
		written.emit(_title.text, _words.text, _with_play)
	)
	buttons.add_child(_done)
	_include = MarginContainer.new()
	_side.add_child(_include)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", int(12 * ui_scale))
	_note.add_theme_color_override("font_color", Color.html("#94b0c2"))
	_side.add_child(_note)


func _ready() -> void:
	add_sibling.call_deferred(_told)


static func frame_style(ui_scale: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.html("#1a1c2c")
	style.border_color = Color.html("#ffcd75")
	style.set_border_width_all(int(2 * ui_scale))
	style.set_content_margin_all(12 * ui_scale)
	return style


static func button(text: String, fill: Color, ink: Color, ui_scale: float, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(90, 44) * ui_scale
	for look: Array in [["normal", fill], ["hover", fill], ["pressed", fill.darkened(0.2)], ["disabled", Color.html("#29304a")]]:
		var box := StyleBoxFlat.new()
		box.bg_color = look[1]
		b.add_theme_stylebox_override(str(look[0]), box)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.pressed.connect(pressed)
	return b


## Opens it. [param has_play]: there is a game whose last moments could go along.
func open(has_play: bool) -> void:
	_title.text = ""
	_words.text = ""
	_with_play = has_play
	for old: Node in _include.get_children():
		old.queue_free()
	if has_play:
		_include.add_child(TouchControls.TuneToggle.new(INCLUDE, true, _ui_scale, func(on: bool) -> void: _with_play = on))
	_note.text = PUBLIC if has_play else NOTHING_TO_SHOW + " " + PUBLIC
	_check()
	visible = true
	_lay_out()
	_title.grab_focus()


## A line at the top of the screen for a moment, once the popup is gone.
func say(line: String) -> void:
	for old: Node in _told.get_children():
		old.queue_free()
	var shown := Label.new()
	shown.text = line
	shown.add_theme_font_size_override("font_size", int(16 * _ui_scale))
	shown.add_theme_color_override("font_color", Color.html("#ffcd75"))
	shown.add_theme_stylebox_override("normal", _style)
	shown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.custom_minimum_size.x = minf(get_viewport().get_visible_rect().size.x * 0.9, 420.0 * _ui_scale)
	_told.add_child(shown)
	shown.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(40 * _ui_scale))
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if is_instance_valid(shown):
			shown.queue_free()
	)


func close() -> void:
	if not visible:
		return
	_title.release_focus()
	_words.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	visible = false
	closed.emit()


## Something has to be said about it.
func _check() -> void:
	_done.disabled = _title.text.strip_edges() == "" and _words.text.strip_edges() == ""


func _process(_delta: float) -> void:
	if visible:
		_lay_out()


func _lay_out() -> void:
	var screen := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ZERO, screen)
	if OS.has_feature("mobile"):
		safe = safe.intersection(Rect2(DisplayServer.get_display_safe_area()))
	var keyboard := keyboard_override
	if keyboard <= 0 and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		keyboard = DisplayServer.virtual_keyboard_get_height()
	safe.end.y = minf(safe.end.y, screen.y - keyboard)
	safe = safe.grow(-8.0 * _ui_scale)
	var is_wide := screen.x > screen.y
	_box.vertical = not is_wide
	_side.custom_minimum_size.x = 210.0 * _ui_scale if is_wide else 0.0
	var size := Vector2(minf(safe.size.x, 640.0 * _ui_scale), minf(safe.size.y, (260.0 if is_wide else 420.0) * _ui_scale))
	_frame.position = Vector2(safe.get_center().x - size.x / 2.0, safe.position.y)
	_frame.size = size
