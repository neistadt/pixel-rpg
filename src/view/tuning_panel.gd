class_name TuningPanel
extends PanelContainer
## Dev-only tuning panel, built in code with Godot's UI controls. Values apply live and are
## saved on the device.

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
	# Matches TouchControls' tap threshold: a touch scrolls only once it's clearly a drag.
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
	_slider("Move speed while charging", 0.0, 1.0, 0.05, "charge_move_factor")

	_header("Weapon sets and drops")
	_slider("Quiver size (arrows)", 0.0, 60.0, 1.0, "quiver_size")
	_slider("Weapon swap time (s)", 0.0, 1.0, 0.05, "weapon_swap_time")
	_toggle("Empty quiver swaps to the melee set", "empty_quiver_swaps")
	_toggle("Swap animation: buttons trade places (off = flip over)", "swap_trade_places")
	_slider("Drop rate (x every enemy's chance)", 0.0, 3.0, 0.1, "drop_rate_factor")
	_slider("Drop need boost (1 = double when nearly out)", 0.0, 3.0, 0.25, "drop_need_boost")
	_slider("Pickups fade after (s; 0 = never)", 0.0, 60.0, 5.0, "pickup_lifetime")
	_slider("Punch damage, no weapon (share of a hit)", 0.1, 1.0, 0.05, "punch_damage")

	_header("Stamina")
	_toggle("Stamina (blocks and charging spend it)", "stamina_enabled")
	_slider("Shield block cost (of 100)", 0.0, 60.0, 5.0, "stamina_block_cost")
	_slider("Charging cost per second", 0.0, 100.0, 5.0, "stamina_charge_drain")
	_slider("Refill per second", 5.0, 150.0, 5.0, "stamina_regen_rate")
	_slider("Pause before refilling (s)", 0.0, 3.0, 0.1, "stamina_regen_delay")
	_slider("Tired: pause before refilling (s)", 0.0, 6.0, 0.25, "stamina_tired_delay")
	_slider("Tired: move speed", 0.2, 1.0, 0.05, "stamina_tired_speed")
	_slider("Tired until stamina is back to", 0.1, 1.0, 0.05, "stamina_tired_until")
	_toggle("Running dry mid-charge releases the move", "stamina_release_when_empty")

	_header("Dash")
	_toggle("Swipe off ATK: dash attack", "swipe_dash_attack")
	_toggle("Double-tap steering: dash", "steer_double_tap_dash")
	_slider("Dash speed", 100.0, 600.0, 10.0, "dash_speed")
	_slider("Dash time (s)", 0.05, 0.4, 0.01, "dash_time")
	_slider("Dash cooldown (s)", 0.0, 2.0, 0.05, "dash_cooldown")

	_header("Elements")
	_slider("Fire burn time (s; 1 damage per second)", 0.0, 8.0, 0.5, "burn_time")
	_slider("Ice freeze time (s)", 0.5, 6.0, 0.25, "freeze_time")
	_slider("Electric stun time (s)", 0.2, 3.0, 0.1, "shock_time")
	_slider("Bleed time, piercing arrows (s; 1 damage per second)", 0.0, 8.0, 0.5, "bleed_time")

	_header("Shield and weight")
	_toggle("Shield (faces where you steer)", "shield_enabled")
	_slider("Bump bounce", 0.0, 1.0, 0.05, "bump_restitution")
	_slider("Player mass", 0.5, 12.0, 0.5, "player_mass")
	_toggle("Touching enemies always hurts", "touch_always_hurts")
	_slider("Aggression speed (touch hurts above, when the toggle is off)", 0.0, 120.0, 5.0, "aggression_speed")
	_slider("Touch knockback (shield cuts it)", 0.0, 400.0, 10.0, "touch_knockback")
	_slider("Stagger after knockback (s)", 0.0, 0.6, 0.05, "stagger_time")
	_toggle("Enemies bump into each other", "enemy_collisions")

	_header("Juice")
	_slider("Hitstop (s)", 0.0, 0.2, 0.01, "hitstop")
	_slider("Screen shake", 0.0, 6.0, 0.5, "screen_shake")
	_slider("Knockback", 0.0, 400.0, 10.0, "knockback")

	_header("Lighting")
	_toggle("Lighting (dim dungeon, lights brighten it)", "lighting")
	_slider("Darkness", 0.0, 0.9, 0.05, "darkness")
	_toggle("Wall torches (flickering)", "wall_torches")
	_slider("Torch spacing (tiles)", 3.0, 16.0, 1.0, "torch_spacing")
	_slider("Torch light reach", 24.0, 128.0, 4.0, "torch_radius")
	_toggle("Hero lantern", "hero_light")
	_slider("Hero lantern reach", 16.0, 112.0, 4.0, "hero_light_radius")
	_toggle("Elements, blasts and slime balls glow", "element_lights")
	_toggle("Pixel light bands (dithered edges)", "light_bands")
	_toggle("Bright glow on top (extra pass)", "light_glow")
	_toggle("Drop shadows under characters", "drop_shadows")
	_toggle("Wall base shadows", "wall_shade")

	_header("Outdoors")
	_toggle("Sun light outdoors (off = dungeon dimming)", "sun_light")
	_slider("Sun warmth", 0.0, 1.0, 0.1, "sun_warmth")
	_toggle("Shadows fall away from the sun", "sun_shadows")
	_slider("Cliff style (0 rock tiles, 1 seamless rock, 2 grassy banks, 3 connected)", 0.0, 3.0, 1.0, "cliff_style")
	_toggle("Layered ground edges (grass overhangs, dirt ends)", "layered_edges")
	_slider("Height: brighter per level up", 0.0, 0.3, 0.02, "level_brightness")
	_toggle("Height: cliffs lit on top, dark at the foot", "cliff_bevel")
	_toggle("Height: high ground casts shadows on low ground", "cliff_shadows")
	_toggle("Hop down small cliffs (push against them from above)", "ledge_hop")
	_toggle("Slope shading (sun from the upper left)", "slope_shading")
	_slider("Slope shading strength", 0.0, 3.0, 0.1, "slope_shade_strength")
	_slider("Hills: slower uphill, faster downhill (x)", 0.0, 3.0, 0.1, "slope_speed")
	_slider("Mud slides you downhill (other ground: sure footing)", 0.0, 300.0, 10.0, "slope_pull")
	_toggle("Ground types change speed (sand, tall grass, water)", "ground_speeds")
	_toggle("Tall grass and shallow water hide feet", "tall_grass_hides")
	var area_row := HBoxContainer.new()
	area_row.add_theme_constant_override("separation", int(8 * _ui_scale))
	area_row.add_child(_button("Go outdoors / back in", func() -> void:
		_game.travel()
		visible = false
	))
	area_row.add_child(_button("Go to the door", func() -> void:
		_game.go_to_exit()
		visible = false
	))
	_col.add_child(area_row)

	_header("World")
	_slider("Enemy count", 0.0, 40.0, 1.0, "enemy_count")
	_toggle("Show debug overlay", "show_debug_overlay")

	_header("Enemy test")
	_spawn_picker()
	_spawn_buttons()
	_toggle("Shield blocks explosions", "shield_blocks_explosions")
	_toggle("Attacks hit jumpers mid-air", "hit_jumpers_midair")
	_slider("Armored enemies turn speed (x)", 0.2, 2.0, 0.1, "armor_turn_factor")
	_toggle("Boss door locks behind you", "boss_door_locks")
	_slider("Boss max minions alive", 0.0, 20.0, 1.0, "boss_max_minions")
	_toggle("Boss death ceremony (off = shatter)", "boss_death_ceremony")
	_slider("Boss death length (s)", 1.0, 8.0, 0.5, "boss_death_time")
	_toggle("Shield blocks the boss fist", "shield_blocks_fist")
	_slider("Clinger slow (x)", 0.0, 3.0, 0.1, "cling_slow_factor")
	_slider("Max slow from clingers", 0.0, 0.95, 0.05, "cling_max_slow")
	_slider("Extra clinger grip (+)", 0.0, 5.0, 1.0, "cling_grip_bonus")
	_toggle("Dash loosens clingers", "dash_shakes_clingers")
	_toggle("Charged swings hit every clinger", "charged_hits_clingers")
	_toggle("Area attacks hit every clinger", "aoe_hits_clingers")
	_toggle("Shield bats away clingers", "shield_blocks_clingers")
	_slider("Swarm spawn chance (x)", 0.0, 2.0, 0.1, "swarm_chance_factor")
	var boss_row := HBoxContainer.new()
	boss_row.add_theme_constant_override("separation", int(8 * _ui_scale))
	boss_row.add_child(_button("Go to the boss door", func() -> void:
		_game.go_to_boss_door()
		visible = false
	))
	_col.add_child(boss_row)

	_header("Settings")
	var settings := _game.settings()
	_col.add_child(TouchControls.TuneToggle.new("Attack button on the left (left-handed)",
		settings.attack_side == ControlsLayout.Side.LEFT, _ui_scale, func(on: bool) -> void:
			settings.attack_side = ControlsLayout.Side.LEFT if on else ControlsLayout.Side.RIGHT
			settings.save()
			_game.relayout()
	))
	_col.add_child(TouchControls.TuneToggle.new("Vibrate on attack", settings.haptics, _ui_scale,
		func(on: bool) -> void:
			settings.haptics = on
			settings.save()
	))
	var margin_title := "Screen edge margin (curved corners)"
	_col.add_child(TouchControls.TuneSlider.new(0.0, 0.1, 0.01, settings.edge_margin, _ui_scale,
		func(v: float) -> String:
			settings.edge_margin = v
			settings.save()
			_game.relayout()
			return "%s: %s" % [margin_title, _format(v, 0.01)],
		"%s: %s" % [margin_title, _format(settings.edge_margin, 0.01)]))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * _ui_scale))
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
	picker.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.item_selected.connect(func(index: int) -> void:
		t.steering_mode = Steering.MODES[index]
		_game.tuning_store().save()
	)
	# Opens on a tap only, so scrolling past it doesn't pop up the list.
	_col.add_child(TouchControls.TapArea.new(picker, _ui_scale, func() -> void: picker.show_popup()))


func _slider(title: String, lo: float, hi: float, step: float, prop: String) -> void:
	var t := _game.tuning()
	var start := float(t.get(prop))
	var is_int := typeof(t.get(prop)) == TYPE_INT
	_col.add_child(TouchControls.TuneSlider.new(lo, hi, step, start, _ui_scale,
		func(v: float) -> String:
			if is_int:
				t.set(prop, roundi(v))
			else:
				t.set(prop, v)
			_game.tuning_store().save()
			return "%s: %s" % [title, _format(v, step)],
		"%s: %s" % [title, _format(start, step)]))


func _toggle(title: String, prop: String) -> void:
	var t := _game.tuning()
	_col.add_child(TouchControls.TuneToggle.new(title, bool(t.get(prop)), _ui_scale, func(on: bool) -> void:
		t.set(prop, on)
		_game.tuning_store().save()
	))


func _button(title: String, action: Callable) -> Control:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	return TouchControls.TapArea.new(b, _ui_scale, action)


func _format(value: float, step: float) -> String:
	return str(roundi(value)) if step >= 1.0 else "%.2f" % value


## Which enemies random spawns pick from: every type, or just one to test it.
func _spawn_picker() -> void:
	var t := _game.tuning()
	var defs := _game.enemy_defs()
	var picker := OptionButton.new()
	picker.add_item("Random spawns: every type", 0)
	var selected := 0
	for i: int in defs.size():
		picker.add_item("Random spawns: only %s" % defs[i].display_name, i + 1)
		if defs[i].id == t.spawn_only:
			selected = i + 1
	picker.select(selected)
	picker.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.item_selected.connect(func(index: int) -> void:
		t.spawn_only = "" if index == 0 else defs[index - 1].id
		_game.tuning_store().save()
	)
	_col.add_child(TouchControls.TapArea.new(picker, _ui_scale, func() -> void: picker.show_popup()))


## One button per enemy type: drops it in front of the hero and closes the panel.
func _spawn_buttons() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(8 * _ui_scale))
	grid.add_theme_constant_override("v_separation", int(6 * _ui_scale))
	for def: EnemyDef in _game.enemy_defs():
		var id := def.id
		var b := _button("+ " + def.display_name, func() -> void:
			_game.spawn_enemy(id)
			visible = false
		)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	grid.add_child(_button("Clear enemies", func() -> void:
		_game.clear_enemies()
		visible = false
	))
	_col.add_child(grid)
