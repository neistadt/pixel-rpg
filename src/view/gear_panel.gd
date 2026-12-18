class_name GearPanel
extends PanelContainer
## Dev-only gear screen: what's in each slot, arrows to switch the sword and shield between
## their data variants, and up/down arrows to tweak each one's properties. Saved on the device.

var _game: GameView
var _ui_scale: float
var _col: VBoxContainer
var _style: StyleBoxFlat


func _init(game: GameView, ui_scale: float) -> void:
	_game = game
	_ui_scale = ui_scale
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.1, 0.11, 0.17, 0.93)
	add_theme_stylebox_override("panel", _style)
	theme = Theme.new()
	theme.default_font_size = int(16 * ui_scale)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = int(14 * ui_scale)
	add_child(scroll)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override("separation", int(6 * ui_scale))
	scroll.add_child(_col)


## Keeps the controls clear of the notch and curved corners (screen pixels per side).
func set_insets(left: int, top: int, right: int, bottom: int) -> void:
	var pad := 8 * _ui_scale
	_style.content_margin_left = left + pad
	_style.content_margin_top = top
	_style.content_margin_right = right + pad
	_style.content_margin_bottom = bottom


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rebuild()


func rebuild() -> void:
	for child: Node in _col.get_children():
		_col.remove_child(child)
		child.queue_free()
	var eq := _game.equipment()
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	_col.add_child(spacer)

	_header("Equipped")
	for slot: String in Equipment.SLOTS:
		var text := "%s: %s" % [slot, eq.slot_item(slot)]
		match slot:
			"Right hand":
				_row(text, "<", ">", func(step: int) -> void: eq.cycle_weapon(step), true)
			"Left hand" when eq.shield_free():
				_row(text, "<", ">", func(step: int) -> void: eq.cycle_shield(step), true)
			"Quiver" when eq.weapon().ranged:
				_row(text, "<", ">", func(step: int) -> void: eq.cycle_arrows(step), true)
			_:
				var label := _label(text)
				label.modulate = Color(1, 1, 1, 0.5)
				_col.add_child(label)

	_header("Right hand: " + eq.weapon().display_name)
	for prop: String in eq.weapon_props():
		_row(eq.describe_weapon(prop), "▼", "▲", func(step: int) -> void: eq.adjust_weapon(prop, step), false)

	if eq.weapon().ranged:
		_header("Quiver: " + eq.quiver().display_name)
		for prop: String in Equipment.ARROW_PROPS:
			_row(eq.describe_arrows(prop), "▼", "▲", func(step: int) -> void: eq.adjust_arrows(prop, step), false)

	if eq.shield_free():
		_header("Left hand: " + eq.shield().display_name)
		for prop: String in Equipment.SHIELD_PROPS:
			_row(eq.describe_shield(prop), "▼", "▲", func(step: int) -> void: eq.adjust_shield(prop, step), false)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * _ui_scale))
	buttons.add_child(_wide_button("Reset gear", func() -> void:
		eq.reset()
		_changed(true)
	))
	buttons.add_child(_wide_button("Close", func() -> void: visible = false))
	_col.add_child(buttons)


func _header(title: String) -> void:
	var label := _label(title.to_upper())
	label.add_theme_color_override("font_color", Color.html("#ffcd75"))
	_col.add_child(label)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## A label with a pair of arrow buttons: the first steps -1, the second +1.
func _row(text: String, down: String, up: String, step: Callable, switches_item: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * _ui_scale))
	row.add_child(_label(text))
	for pair: Array in [[down, -1], [up, 1]]:
		var dir: int = pair[1]
		row.add_child(_arrow(str(pair[0]), func() -> void:
			step.call(dir)
			_changed(switches_item)
		))
	_col.add_child(row)


func _arrow(text: String, action: Callable) -> Control:
	var b := Button.new()
	b.text = text
	var area := TouchControls.TapArea.new(b, _ui_scale, action)
	area.size_flags_horizontal = Control.SIZE_SHRINK_END
	area.custom_minimum_size = Vector2(64, 56) * _ui_scale
	return area


func _wide_button(title: String, action: Callable) -> Control:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	return TouchControls.TapArea.new(b, _ui_scale, action)


## Applies and saves a change, then redraws the rows so the values update. Rebuilding is
## deferred, since the tap that caused it came from one of the rows.
func _changed(switched_item: bool) -> void:
	_game.apply_equipment(switched_item)
	rebuild.call_deferred()
