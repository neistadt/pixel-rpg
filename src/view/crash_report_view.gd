class_name CrashReportView
extends CanvasLayer
## Asks once whether a crash may be reported ([CrashReport]), when the app is opened again: one button (David, Dec 25).

## Answered, either way.
signal closed
signal agreed

const ASK := "The game crashed last time"
const WHAT := "A report with your world and your last minutes helps to fix it."


## [param is_private]: only David can read what is sent from here.
func _init(ui_scale: float, is_private: bool) -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.11, 0.17, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", BugReportView.frame_style(ui_scale))
	frame.theme = Theme.new()
	frame.theme.default_font_size = int(16 * ui_scale)
	middle.add_child(frame)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 320 * ui_scale
	box.add_theme_constant_override("separation", int(12 * ui_scale))
	frame.add_child(box)
	var ask := Label.new()
	ask.text = ASK
	ask.add_theme_color_override("font_color", Color.html("#ffcd75"))
	box.add_child(ask)
	var what := Label.new()
	what.text = "%s %s" % [WHAT, BugReportView.PRIVATE if is_private else BugReportView.PUBLIC]
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.add_theme_font_size_override("font_size", int(14 * ui_scale))
	box.add_child(what)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * ui_scale))
	box.add_child(buttons)
	buttons.add_child(BugReportView.button("Not now", Color.html("#333c57"), Color.html("#f4f4f4"), ui_scale, func() -> void: closed.emit()))
	buttons.add_child(BugReportView.button("Send report", Color.html("#ffcd75"), Color.html("#1a1c2c"), ui_scale, func() -> void:
		agreed.emit()
		closed.emit()
	))
