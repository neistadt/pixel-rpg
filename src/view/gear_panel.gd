class_name GearPanel
extends PanelContainer
## Dev-only gear screen ([DevTools]): the two weapons, arrows to switch each slot between
## the data's variants, up/down arrows to tweak their properties, and the quiver's arrow count
## (with a Fill button for testing). Saved on the device.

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

	var carried := _game.world().carried_weight()
	_col.add_child(_label("Weight carried: %.1f kg (swims for about %.0f s)" % [carried, _game.world().stamina.most / maxf(0.1, Swimming.drain(carried, _game.tuning()))]))
	_header("Weapons")
	if eq.can_swap():
		_button_row("In hand: " + eq.weapon().display_name, "Swap", func() -> void:
			_game.swap_sets()
			rebuild.call_deferred()
		)
	else:
		_col.add_child(_label("In hand: " + eq.weapon().display_name))
	for at: int in 2:
		_weapon_rows(eq, at)

	_header("Shield")
	_row((eq.shield().display_name + _kg(eq.shield().weight) if eq.shield_equipped() else "(empty)"), "<", ">",
		func(step: int) -> void: eq.cycle_shield(step), true)
	if eq.shield_equipped():
		if eq.shield_goes_with().is_empty():
			_dim("No hand free with these weapons")
		for prop: String in Equipment.SHIELD_PROPS:
			_row(eq.describe_shield(prop), "▼", "▲", func(step: int) -> void: eq.adjust_shield(prop, step), false)

	if eq.has_bow():
		_header("Quiver")
		_row((eq.quiver().display_name + _kg(eq.quiver().weight * _game.world().arrows_left) if eq.arrows_equipped() else "(empty)"), "<", ">",
			func(step: int) -> void: eq.cycle_arrows(step), true)
		var world := _game.world()
		_button_row("Arrows in the quiver: %d/%d" % [world.arrows_left, world.quiver_size()], "Fill", func() -> void:
			world.refill_quiver()
			rebuild.call_deferred()
		)
		for prop: String in Equipment.ARROW_PROPS if eq.arrows_equipped() else Equipment.NO_PROPS:
			_row(eq.describe_arrows(prop), "▼", "▲", func(step: int) -> void: eq.adjust_arrows(prop, step), false)

	_header("Armor")
	for slot: String in Equipment.ARMOR_SLOTS:
		_dim("%s: %s" % [slot, eq.slot_item(slot)])

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * _ui_scale))
	buttons.add_child(_wide_button("Reset gear", func() -> void:
		eq.reset()
		_changed(true)
	))
	buttons.add_child(_wide_button("Close", func() -> void: visible = false))
	_col.add_child(buttons)


## One of the two weapons: which it is, and its properties.
func _weapon_rows(eq: Equipment, at: int) -> void:
	var w := eq.weapon_at(at)
	_header(Equipment.WEAPON_PLACES[at] + (" (in hand)" if at == eq.in_use() else ""))
	_row((w.display_name + (" (both hands)" if w.two_handed else "") + _kg(w.weight) if w != null else "(empty)"), "<", ">",
		func(step: int) -> void: eq.cycle_place(at, step), true)
	for prop: String in eq.weapon_props(w) if w != null else Equipment.NO_PROPS:
		_row(eq.describe_weapon(prop, w), "▼", "▲", func(step: int) -> void: eq.adjust_weapon(prop, step, w), false)


func _kg(weight: float) -> String:
	return ", %.1f kg" % weight if weight > 0.0 else ""


func _header(title: String) -> void:
	var label := _label(title.to_upper())
	label.add_theme_color_override("font_color", Color.html("#ffcd75"))
	_col.add_child(label)


func _dim(text: String) -> void:
	var label := _label(text)
	label.modulate = Color(1, 1, 1, 0.5)
	_col.add_child(label)


## A label with one wide-ish button.
func _button_row(text: String, title: String, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * _ui_scale))
	row.add_child(_label(text))
	var b := Button.new()
	b.text = title
	var area := TouchControls.TapArea.new(b, _ui_scale, action)
	area.size_flags_horizontal = Control.SIZE_SHRINK_END
	area.custom_minimum_size = Vector2(136, 56) * _ui_scale
	row.add_child(area)
	_col.add_child(row)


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
