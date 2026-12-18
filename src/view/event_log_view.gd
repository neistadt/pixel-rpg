class_name EventLogView
extends Control
## Debug event log on screen (see [member GameWorld.events]). With the debug overlay on, the
## newest lines float near the top in small outlined text with no background, so the game
## stays visible. The LOG button opens the whole log (the game pauses) and closes it again.

## Lines shown while the log is collapsed.
const STRIP_LINES := 5

var expanded: bool = false
var button: Button

var _ui_scale: float
var _strip: Label
var _full: PanelContainer
var _scroll: ScrollContainer
var _full_text: Label
var _style: StyleBoxFlat
## What the strip shows now, so its text only changes when a line is added.
var _shown_count: int = -1
var _shown_last: String = ""


func _init(ui_scale: float) -> void:
	_ui_scale = ui_scale
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_strip = Label.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.clip_text = true
	_strip.add_theme_font_size_override("font_size", int(10 * ui_scale))
	_strip.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_strip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_strip.add_theme_constant_override("outline_size", maxi(2, int(3 * ui_scale)))
	add_child(_strip)

	_full = PanelContainer.new()
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.06, 0.1, 0.85)
	_full.add_theme_stylebox_override("panel", _style)
	_full.visible = false
	add_child(_full)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(14 * ui_scale)
	_full.add_child(_scroll)
	_full_text = Label.new()
	_full_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_full_text.add_theme_font_size_override("font_size", int(12 * ui_scale))
	_scroll.add_child(_full_text)

	button = Button.new()
	button.text = "LOG"
	button.modulate = Color(1, 1, 1, 0.6)
	button.add_theme_font_size_override("font_size", int(16 * ui_scale))
	button.custom_minimum_size = Vector2(70, 40) * ui_scale
	button.pressed.connect(toggle)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Places the strip at [param strip_top] across the safe area, and the full log over the
## safe area below the top buttons.
func layout(safe: Rect2i, strip_top: float, full_top: float) -> void:
	_strip.position = Vector2(safe.position.x + 4.0 * _ui_scale, strip_top)
	_strip.size = Vector2(safe.size.x - 8.0 * _ui_scale, 0.0)
	_full.position = Vector2(safe.position.x, full_top)
	_full.size = Vector2(safe.size.x, safe.end.y - full_top)
	var pad := 8.0 * _ui_scale
	_style.content_margin_left = pad
	_style.content_margin_right = pad
	_style.content_margin_top = pad
	_style.content_margin_bottom = pad


func toggle() -> void:
	set_expanded(not expanded)


func set_expanded(open: bool) -> void:
	expanded = open
	_full.visible = open
	button.text = "CLOSE" if open else "LOG"
	_shown_count = -1


## Shows the newest [param events]; [param debug_on] is the debug overlay setting.
func refresh(events: Array[String], debug_on: bool) -> void:
	button.visible = debug_on or expanded
	_strip.visible = debug_on and not expanded
	var last := "" if events.is_empty() else events[-1]
	if events.size() == _shown_count and last == _shown_last:
		return
	_shown_count = events.size()
	_shown_last = last
	if expanded:
		_full_text.text = "\n".join(events) if not events.is_empty() else "(no events yet)"
		# Show the newest lines first; the player scrolls up for older ones.
		_scroll_to_end.call_deferred()
	else:
		_strip.text = "\n".join(strip_lines(events))


func _scroll_to_end() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


## The newest [constant STRIP_LINES] lines, oldest first.
static func strip_lines(events: Array[String]) -> Array[String]:
	var from := maxi(0, events.size() - STRIP_LINES)
	var lines: Array[String] = []
	for i: int in range(from, events.size()):
		lines.append(events[i])
	return lines
