class_name TuningPanel
extends PanelContainer
## Dev-only tuning panel, built in code with Godot's UI controls. Values apply live and are
## saved on the device.

var _game: GameView
var _ui_scale: float
var _col: VBoxContainer


func _init(game: GameView, ui_scale: float) -> void:
	_game = game
	_ui_scale = ui_scale
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.17, 0.93)
	add_theme_stylebox_override("panel", style)
	theme = Theme.new()
	theme.default_font_size = int(16 * ui_scale)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_col)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	for child: Node in _col.get_children():
		child.queue_free()
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	_col.add_child(spacer)

	_header("Steering")
	_mode_picker()
	_slider("Trackpad size", 0.05, 0.3, 0.01, "trackpad_size")
	_slider("Drag distance for full speed", 0.03, 0.2, 0.01, "drag_size")
	_slider("Camera offset (hero away from thumbs)", 0.0, 0.35, 0.01, "camera_offset")
	_slider("View tiles (zoom; snaps to whole pixels)", 7.0, 20.0, 1.0, "view_tiles")

	_header("Movement")
	_slider("Move speed", 30.0, 200.0, 5.0, "move_speed")
	_slider("Acceleration (0 = instant)", 0.0, 3000.0, 50.0, "acceleration")
	_slider("Dead zone", 0.0, 32.0, 1.0, "dead_zone")
	_slider("Full-speed distance", 8.0, 120.0, 4.0, "full_speed_distance")
	_toggle("Speed scales with finger distance", "proportional_speed")

	_header("Combat")
	_slider("Attack cooldown (s)", 0.1, 1.0, 0.05, "attack_cooldown")
	_slider("Attack range", 10.0, 48.0, 1.0, "attack_range")
	_slider("Attack arc (degrees)", 30.0, 360.0, 10.0, "attack_arc_degrees")
	_toggle("Auto-aim at nearest enemy", "auto_aim")

	_header("Shield and weight")
	_toggle("Shield (faces where you steer)", "shield_enabled")
	_slider("Shield arc (degrees)", 30.0, 240.0, 10.0, "shield_arc_degrees")
	_slider("Shield bounce", 0.0, 1.5, 0.05, "shield_bounce")
	_slider("Bump bounce", 0.0, 1.0, 0.05, "bump_restitution")
	_slider("Player mass", 0.5, 12.0, 0.5, "player_mass")
	_slider("Aggression speed (contact hurts above)", 0.0, 120.0, 5.0, "aggression_speed")
	_slider("Stagger after knockback (s)", 0.0, 0.6, 0.05, "stagger_time")
	_toggle("Enemies bump into each other", "enemy_collisions")

	_header("Juice")
	_slider("Hitstop (s)", 0.0, 0.2, 0.01, "hitstop")
	_slider("Screen shake", 0.0, 6.0, 0.5, "screen_shake")
	_slider("Knockback", 0.0, 400.0, 10.0, "knockback")

	_header("World")
	_slider("Enemy count", 0.0, 40.0, 1.0, "enemy_count")
	_toggle("Show debug overlay", "show_debug_overlay")

	_header("Settings")
	var settings := _game.settings()
	var lefty := CheckButton.new()
	lefty.text = "Attack button on the left (left-handed)"
	lefty.button_pressed = settings.attack_side == ControlsLayout.Side.LEFT
	lefty.toggled.connect(func(on: bool) -> void:
		settings.attack_side = ControlsLayout.Side.LEFT if on else ControlsLayout.Side.RIGHT
		settings.save()
		_game.relayout()
	)
	_col.add_child(lefty)
	var haptics := CheckButton.new()
	haptics.text = "Vibrate on attack"
	haptics.button_pressed = settings.haptics
	haptics.toggled.connect(func(on: bool) -> void:
		settings.haptics = on
		settings.save()
	)
	_col.add_child(haptics)

	var buttons := HBoxContainer.new()
	buttons.add_child(_button("New map", func() -> void: _game.new_map()))
	buttons.add_child(_button("Reset tuning", func() -> void:
		_game.tuning_store().reset()
		_build()
	))
	buttons.add_child(_button("Close", func() -> void: visible = false))
	_col.add_child(buttons)


func _header(title: String) -> void:
	var label := Label.new()
	label.text = title.to_upper()
	label.add_theme_color_override("font_color", Color.html("#ffcd75"))
	_col.add_child(label)


func _mode_picker() -> void:
	var t := _game.tuning()
	var picker := OptionButton.new()
	picker.add_item("Point: run toward your thumb", 0)
	picker.add_item("Trackpad: thumb offset from its home spot", 1)
	picker.add_item("Drag: thumb offset from where it touched", 2)
	picker.select(Steering.MODES.find(Steering.mode_of(t.steering_mode)))
	picker.custom_minimum_size = Vector2(0, 44 * _ui_scale)
	picker.item_selected.connect(func(index: int) -> void:
		t.steering_mode = Steering.MODES[index]
		_game.tuning_store().save()
	)
	_col.add_child(picker)


func _slider(title: String, lo: float, hi: float, step: float, prop: String) -> void:
	var t := _game.tuning()
	var label := Label.new()
	var start := float(t.get(prop))
	label.text = "%s: %s" % [title, _format(start, step)]
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = start
	slider.custom_minimum_size = Vector2(0, 44 * _ui_scale)
	var is_int := typeof(t.get(prop)) == TYPE_INT
	slider.value_changed.connect(func(v: float) -> void:
		if is_int:
			t.set(prop, roundi(v))
		else:
			t.set(prop, v)
		label.text = "%s: %s" % [title, _format(v, step)]
		_game.tuning_store().save()
	)
	_col.add_child(label)
	_col.add_child(slider)


func _toggle(title: String, prop: String) -> void:
	var t := _game.tuning()
	var check := CheckButton.new()
	check.text = title
	check.button_pressed = bool(t.get(prop))
	check.toggled.connect(func(on: bool) -> void:
		t.set(prop, on)
		_game.tuning_store().save()
	)
	_col.add_child(check)


func _button(title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(0, 44 * _ui_scale)
	b.pressed.connect(action)
	return b


func _format(value: float, step: float) -> String:
	return str(roundi(value)) if step >= 1.0 else "%.2f" % value
