class_name TuningPanel
extends PanelContainer
## Dev-only tuning panel, built in code with Godot's UI controls. Values apply live and are
## saved on the device. Themed tabs (wrapping onto several rows) pick which group of
## controls the scrolling list shows; the last tab opened is remembered.

## Tab titles, in order. Each one's controls are built by `_tab_<lowercase title>()`.
const TABS: Array[String] = ["Steering", "Movement", "Combat", "Weapons", "Stamina", "Dash", "Levels",
		"Elements", "Shield", "Juice", "Lighting", "Outdoors", "World", "Worldgen", "Enemies", "Settings"]

var _game: GameView
var _ui_scale: float
var _col: VBoxContainer
var _scroll: ScrollContainer
var _style: StyleBoxFlat
var _tab_buttons: Array[Button] = []
var _tab: int = 0


func _init(game: GameView, ui_scale: float) -> void:
	_game = game
	_ui_scale = ui_scale
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.1, 0.11, 0.17, 0.93)
	add_theme_stylebox_override("panel", _style)
	theme = Theme.new()
	theme.default_font_size = int(16 * ui_scale)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", int(8 * ui_scale))
	add_child(root)
	# Clears the TUNE and GEAR buttons, which sit on top of the panel's top right corner.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 40 * ui_scale)
	root.add_child(spacer)
	# The right margin keeps the first row of tabs clear of the LOG button under TUNE.
	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_right", int(80 * ui_scale))
	root.add_child(tab_margin)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", int(6 * ui_scale))
	tabs.add_theme_constant_override("v_separation", int(6 * ui_scale))
	tab_margin.add_child(tabs)
	for i: int in TABS.size():
		var index := i
		var b := Button.new()
		b.text = TABS[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 44 * ui_scale)
		b.add_theme_font_size_override("font_size", int(14 * ui_scale))
		b.pressed.connect(func() -> void: _show_tab(index))
		_style_tab(b)
		tabs.add_child(b)
		_tab_buttons.append(b)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Matches TouchControls' tap threshold: a touch scrolls only once it's clearly a drag.
	_scroll.scroll_deadzone = int(14 * ui_scale)
	root.add_child(_scroll)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override("separation", int(6 * ui_scale))
	_scroll.add_child(_col)
	# Always reachable, whichever tab is open and however far it is scrolled.
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * ui_scale))
	buttons.add_child(_button("New map", func() -> void:
		_game.new_map()
		_show_tab(_tab)
	))
	buttons.add_child(_button("Reset tuning", func() -> void:
		_game.tuning_store().reset()
		_show_tab(_tab)
	))
	buttons.add_child(_button("Close", func() -> void: visible = false))
	root.add_child(buttons)


## Keeps the controls clear of the notch and curved corners (screen pixels per side).
func set_insets(left: int, top: int, right: int, bottom: int) -> void:
	var pad := 8 * _ui_scale
	_style.content_margin_left = left + pad
	_style.content_margin_top = top
	_style.content_margin_right = right + pad
	_style.content_margin_bottom = bottom + pad


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var start := _game.open_tune_tab if _game.open_tune_tab != "" else _game.settings().tune_tab
	_show_tab(tab_index(TABS, start))


## Where `saved` is in `tabs` (case ignored); the first tab when it's unknown or empty.
static func tab_index(tabs: Array[String], saved: String) -> int:
	for i: int in tabs.size():
		if tabs[i].to_lower() == saved.to_lower():
			return i
	return 0


func _show_tab(index: int) -> void:
	_tab = index
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == index)
	var settings := _game.settings()
	if settings.tune_tab != TABS[index]:
		settings.tune_tab = TABS[index]
		settings.save()
	for child: Node in _col.get_children():
		_col.remove_child(child)
		child.queue_free()
	call("_tab_" + TABS[index].to_lower())
	_scroll.scroll_vertical = 0


## Selected tab: gold with dark text; the rest: dim blue.
func _style_tab(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color.html("#333c57")
	normal.set_corner_radius_all(int(6 * _ui_scale))
	normal.content_margin_left = 9 * _ui_scale
	normal.content_margin_right = 9 * _ui_scale
	var picked := normal.duplicate() as StyleBoxFlat
	picked.bg_color = Color.html("#ffcd75")
	for state: String in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, normal)
	for state: String in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, picked)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.html("#1a1c2c"))


func _tab_steering() -> void:
	_mode_picker()
	_toggle("Show the joystick", "show_joystick")
	_slider("Trackpad size", 0.05, 0.3, 0.01, "trackpad_size")
	_slider("Drag distance for full speed", 0.03, 0.2, 0.01, "drag_size")
	_slider("Camera offset (hero away from thumbs)", 0.0, 0.35, 0.01, "camera_offset")
	_slider("View tiles (zoom; snaps to whole pixels)", 7.0, 20.0, 1.0, "view_tiles")


func _tab_movement() -> void:
	_slider("Move speed", 30.0, 200.0, 5.0, "move_speed")
	_slider("Acceleration (0 = instant)", 0.0, 3000.0, 50.0, "acceleration")
	_slider("Dead zone", 0.0, 32.0, 1.0, "dead_zone")
	_slider("Full-speed distance", 8.0, 120.0, 4.0, "full_speed_distance")
	_toggle("Speed scales with finger distance", "proportional_speed")
	_toggle("Fixed game steps (same feel at any frame rate)", "fixed_step")
	_slider("Game steps per second (fixed steps on)", 60.0, 240.0, 30.0, "step_rate")


func _tab_combat() -> void:
	_slider("Attack cooldown (s)", 0.1, 1.0, 0.05, "attack_cooldown")
	_slider("Attack range", 10.0, 48.0, 1.0, "attack_range")
	_slider("Attack arc (degrees)", 30.0, 360.0, 10.0, "attack_arc_degrees")
	_toggle("Auto-aim at nearest enemy", "auto_aim")
	_slider("Move speed while charging", 0.0, 1.0, 0.05, "charge_move_factor")


func _tab_weapons() -> void:
	_slider("Quiver size (arrows)", 0.0, 60.0, 1.0, "quiver_size")
	_slider("Weapon swap time (s)", 0.0, 1.0, 0.05, "weapon_swap_time")
	_toggle("Empty quiver swaps to the melee set", "empty_quiver_swaps")
	_toggle("Swap animation: buttons trade places (off = flip over)", "swap_trade_places")
	_slider("Drop rate (x every enemy's chance)", 0.0, 3.0, 0.1, "drop_rate_factor")
	_slider("Drop need boost (1 = double when nearly out)", 0.0, 3.0, 0.25, "drop_need_boost")
	_slider("Pickups fade after (s; 0 = never)", 0.0, 60.0, 5.0, "pickup_lifetime")
	_slider("Punch damage, no weapon (share of a hit)", 0.1, 1.0, 0.05, "punch_damage")
	_slider("Armor strength (x its defense)", 0.0, 3.0, 0.25, "armor_strength")


func _tab_stamina() -> void:
	_toggle("Stamina (blocks and charging spend it)", "stamina_enabled")
	_slider("Shield block cost (of 100)", 0.0, 60.0, 5.0, "stamina_block_cost")
	_slider("Charging cost per second", 0.0, 100.0, 5.0, "stamina_charge_drain")
	_slider("Refill per second", 5.0, 150.0, 5.0, "stamina_regen_rate")
	_slider("Pause before refilling (s)", 0.0, 3.0, 0.1, "stamina_regen_delay")
	_slider("Tired: pause before refilling (s)", 0.0, 6.0, 0.25, "stamina_tired_delay")
	_slider("Tired: move speed", 0.2, 1.0, 0.05, "stamina_tired_speed")
	_slider("Tired until stamina is back to", 0.1, 1.0, 0.05, "stamina_tired_until")
	_toggle("Running dry mid-charge releases the move", "stamina_release_when_empty")
	_toggle("Swim in deep water (push against it to hop in)", "swimming")
	_slider("Swimming cost per second, no gear", 0.0, 30.0, 1.0, "swim_drain")
	_slider("Swimming cost per second, extra per kg of gear", 0.0, 3.0, 0.1, "swim_drain_per_kg")
	_slider("Covered in mud: speed", 0.2, 1.0, 0.05, "mud_slow")
	_slider("Covered in mud: seconds until it is off", 2.0, 60.0, 1.0, "mud_lasts")
	_slider("Swaying after too much to drink (0 = none)", 0.0, 2.0, 0.1, "drunk_sway")


func _tab_dash() -> void:
	_toggle("Swipe off ATK: dash attack", "swipe_dash_attack")
	_toggle("Double-tap steering: dash", "steer_double_tap_dash")
	_slider("Dash speed", 100.0, 600.0, 10.0, "dash_speed")
	_slider("Dash time (s)", 0.05, 0.4, 0.01, "dash_time")
	_slider("Dash cooldown (s)", 0.0, 2.0, 0.05, "dash_cooldown")


func _tab_levels() -> void:
	_slider("XP from enemies (x)", 0.0, 10.0, 0.25, "xp_factor")
	_slider("XP for the first level", 5.0, 200.0, 5.0, "xp_first_level")
	_slider("Later levels take longer (0 = all the same)", 0.0, 3.0, 0.1, "xp_curve")
	_toggle("A new level fills health and stamina", "level_up_heals")
	_toggle("Animals that only run away give XP", "shy_animals_xp")
	_toggle("XP numbers float up from beaten enemies", "xp_numbers")
	_slider("XP for finding zones and places (x)", 0.0, 5.0, 0.25, "discovery_xp")
	_slider("Points for each level", 0.0, 10.0, 1.0, "points_per_level")
	_slider("What a point does (x)", 0.5, 5.0, 0.5, "point_strength")
	_slider("Critical hits: damage (x)", 1.0, 5.0, 0.25, "crit_damage")
	_col.add_child(_button("Take all points back", func() -> void:
		_game.world().stats.take_all_back(_game.world())
		visible = false
	))
	_col.add_child(_button("Gain a level", func() -> void:
		_game.world().leveling.skip_ahead(_game.world())
		visible = false
	))


func _tab_elements() -> void:
	_slider("Fire burn time (s; 1 damage per second)", 0.0, 8.0, 0.5, "burn_time")
	_slider("Ice freeze time (s)", 0.5, 6.0, 0.25, "freeze_time")
	_slider("Electric stun time (s)", 0.2, 3.0, 0.1, "shock_time")
	_slider("Bleed time, piercing arrows (s; 1 damage per second)", 0.0, 8.0, 0.5, "bleed_time")


func _tab_shield() -> void:
	_toggle("Shield (faces where you steer)", "shield_enabled")
	_slider("Bump bounce", 0.0, 1.0, 0.05, "bump_restitution")
	_slider("Player mass", 0.5, 12.0, 0.5, "player_mass")
	_toggle("Touching enemies always hurts", "touch_always_hurts")
	_slider("Aggression speed (touch hurts above, when the toggle is off)", 0.0, 120.0, 5.0, "aggression_speed")
	_slider("Touch knockback (shield cuts it)", 0.0, 400.0, 10.0, "touch_knockback")
	_slider("Stagger after knockback (s)", 0.0, 0.6, 0.05, "stagger_time")
	_toggle("Enemies bump into each other", "enemy_collisions")


func _tab_juice() -> void:
	_slider("Hitstop (s)", 0.0, 0.2, 0.01, "hitstop")
	_slider("Screen shake", 0.0, 6.0, 0.5, "screen_shake")
	_slider("Knockback", 0.0, 400.0, 10.0, "knockback")
	_toggle("Letterbox bars for big moments (boss intro)", "letterbox")
	_toggle("Big text for bosses and new areas", "big_text")
	_slider("Area names: seconds to wipe in, and away", 0.4, 3.0, 0.1, "title_wipe")
	_slider("Zoom punch-in on big moves (pixel steps, 0 = off)", 0.0, 3.0, 1.0, "zoom_punch")
	_toggle("Eyes adjust at doorways (glare outside, dark inside)", "eye_adaptation")
	_slider("Eyes adjust time (s)", 0.3, 4.0, 0.1, "eye_adapt_time")
	_toggle("Larger world: opening scene on the beach", "opening_scene")
	_toggle("The storm at sea before it", "storm_scene")
	_col.add_child(_button("Play the opening again (in the larger world)", func() -> void: _game.play_opening()))
	_toggle("Ocean waves wash over the beach", "ocean_waves")
	_slider("Ocean: seconds per wave", 4.0, 12.0, 0.5, "wave_time")
	_slider("Footsteps volume (0 = off)", 0.0, 1.0, 0.05, "step_volume")
	_toggle("Footsteps inside dungeons too", "steps_inside")
	_slider("Birds volume (0 = off)", 0.0, 1.0, 0.05, "bird_volume")
	_slider("Animals volume (0 = off)", 0.0, 1.0, 0.05, "animal_volume")


func _tab_lighting() -> void:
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
	_toggle("Field of view (walls hide what's behind them)", "field_of_view")
	_slider("Sight range indoors (tiles)", 4.0, 30.0, 1.0, "sight_range")
	_toggle("Field of view outdoors too", "sight_outdoors")
	_slider("Outdoors: cliff height that hides (levels)", 1.0, 6.0, 1.0, "sight_cliff_levels")
	_slider("Sight range outdoors (tiles)", 4.0, 40.0, 1.0, "sight_range_outdoors")
	_toggle("Remember places you've seen (dimmed)", "remember_seen")
	_slider("Remembered places brightness", 0.0, 1.0, 0.05, "seen_brightness")
	_slider("Remembered places fade in (s)", 0.0, 1.0, 0.05, "sight_fade")
	_toggle("Soft shadow edges (off = crisp lines)", "soft_sight")
	_slider("Blur at the edge of sight (tiles)", 0.0, 3.0, 0.1, "sight_blur")
	_toggle("Daylight falls into dungeons", "daylight_in")


func _tab_outdoors() -> void:
	_slider("Outdoor size (tiles, takes effect on New map)", 64.0, 320.0, 32.0, "outdoor_size")
	_toggle("Sun light outdoors (off = dungeon dimming)", "sun_light")
	_slider("Sun warmth", 0.0, 1.0, 0.1, "sun_warmth")
	_toggle("Shadows fall away from the sun", "sun_shadows")
	_slider("Cliff style (0 rock tiles, 1 seamless rock, 2 grassy banks, 3 connected)", 0.0, 3.0, 1.0, "cliff_style")
	_toggle("Layered ground edges (grass overhangs, dirt ends)", "layered_edges")
	_slider("Height: brighter per level up", 0.0, 0.3, 0.02, "level_brightness")
	_toggle("Height: cliffs lit on top, dark at the foot", "cliff_bevel")
	_toggle("Height: high ground casts shadows on low ground", "cliff_shadows")
	_toggle("Hop down small cliffs (push against them from above)", "ledge_hop")
	_toggle("Hop over one-tile gaps (water, clefts between ledges)", "gap_hop")
	_toggle("Slope shading (sun from the upper left)", "slope_shading")
	_slider("Slope shading strength", 0.0, 3.0, 0.1, "slope_shade_strength")
	_toggle("Hills: half-step pieces (off = smooth hills)", "hill_pieces")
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


func _tab_world() -> void:
	_seed_button()
	_slider("Dungeon difficulty: harder goes deeper (takes effect on New map)", 1.0, 5.0, 1.0, "dungeon_difficulty")
	_slider("Dungeon floors (0 = by difficulty; takes effect on New map)", 0.0, 8.0, 1.0, "dungeon_floors")
	_slider("Stairs down per floor, at most (takes effect on New map)", 1.0, 4.0, 1.0, "stairs_per_floor")
	_col.add_child(_button("Go to the stairs down", func() -> void:
		_game.go_to_stairs()
		visible = false
	))
	_toggle("Respawn on the floor you died on (off = at the start)", "respawn_on_floor")
	_toggle("Dying in the open: wake at the nearest waypoint (off = always on the beach)", "wake_at_waypoint")
	_toggle("Waypoint list opens when you walk up to one (off = tap the gem button)", "waypoint_opens")
	_toggle("Bosses heal when you die (and their minions are gone)", "boss_heals")
	_toggle("Stay dead: killed monsters don't come back while you are around (off = a new one after 3 s)", "stay_dead")
	_slider("Stay dead until you are this many tiles away (200 = about 27 s of walking)", 100.0, 800.0, 50.0, "stay_dead_tiles")
	_slider("Enemy count", 0.0, 40.0, 1.0, "enemy_count")
	_toggle("Minimap in the corner (tap it for the world map)", "minimap")
	_slider("Minimap size (share of the screen's short side)", 0.14, 0.4, 0.02, "minimap_size")
	_slider("Minimap: tiles across (zoom)", 24.0, 120.0, 8.0, "minimap_tiles")
	_slider("World map: tiles across the short side (zoom)", 60.0, 240.0, 20.0, "map_tiles")
	_toggle("Show debug overlay", "show_debug_overlay")


## The larger world: its plan, and walking in it.
func _tab_worldgen() -> void:
	_toggle("Start on the beach of the larger world (off = in the old dungeon; takes effect on New map)", "beach_start")
	_toggle("Start with nothing: find a sword, get past the crabs (new worlds)", "bare_start")
	_toggle("First neighbor's home fits the race: farm, elf grove, orc camp (off = always a farm)", "home_fits_race")
	_toggle("No tough animals along the road to the first neighbor", "quiet_road")
	_toggle("The first neighbor speaks up when you walk up (off = tap TALK)", "talk_by_itself")
	_slider("How far you may stray from the child before she calls you back (tiles)", 4.0, 20.0, 1.0, "child_leash")
	_slider("Saved worlds to keep (now %d). 0 = all; else a new game deletes the ones played longest ago, for good" % LandStore.worlds().size(), 0.0, 10.0, 1.0, "worlds_kept")
	_col.add_child(_button("Show the world preview", func() -> void: _game.open_world_preview()))
	_toggle("Debug map (also a button on the full map): shows all zones, tap to go there", "warp_map")
	_toggle("Map can show whose land is whose (off = only once the hero has been told)", "owners_on_map")
	_slider("World size (tiles per side; 450 tiles = 1 minute's walk)", 1024.0, 8192.0, 256.0, "world_tiles")
	_slider("Typical zone size (tiles across)", 160.0, 1200.0, 40.0, "zone_tiles")
	_slider("Smallest zone (share of the typical area)", 0.1, 1.0, 0.05, "zone_smallest")
	_slider("Largest zone (share of the typical area)", 1.0, 5.0, 0.25, "zone_largest")
	_slider("Rivers (x)", 0.25, 4.0, 0.25, "river_amount")
	_slider("Dangerous pockets near the start (chance per zone)", 0.0, 0.5, 0.02, "danger_pockets")
	_slider("Dungeons (share of zones with one)", 0.0, 1.0, 0.05, "dungeon_density")
	_slider("Mountain dungeons (share of zones; in mountains and hills only)", 0.0, 1.0, 0.05, "mountain_dungeon_density")
	_slider("Forts (share of zones; anywhere but in mountains)", 0.0, 1.0, 0.05, "fort_density")
	_slider("Land each race owns (share of zones; new worlds; 0 = none)", 0.0, 0.2, 0.02, "territory_share")
	_slider("Forests (share of zones; new worlds)", 0.0, 0.7, 0.05, "forest_share")
	_slider("Trees (x; land you haven't been to yet)", 0.0, 2.0, 0.25, "tree_amount")
	_toggle("Trees stop arrows and shots", "trees_stop_shots")
	_slider("Broken branches (x; land you haven't been to yet)", 0.0, 10.0, 0.5, "branch_amount")
	_slider("Sword blows to clear broken branches", 1.0, 5.0, 1.0, "branch_blows")
	_slider("Trees in front of you: how visible (1 = they hide you)", 0.0, 1.0, 0.1, "tree_fade")
	_toggle("Trees cast shadows on the ground", "tree_shadows")
	_slider("Mountain passes: tiles from one to the next (0 = no rock around mountains)", 0.0, 800.0, 40.0, "pass_tiles")


func _tab_enemies() -> void:
	_toggle("Animals live in the easier zones (off = monsters everywhere)", "animals")
	_toggle("Boars, bucks and others warn first, and stop when you back away", "animals_warn")
	_slider("Animals around you", 0.0, 200.0, 5.0, "animal_count")
	_slider("Monsters mixed in among the animals (share)", 0.0, 1.0, 0.05, "monster_share")
	_spawn_picker()
	_spawn_buttons()
	_toggle("Shield blocks explosions", "shield_blocks_explosions")
	_toggle("Attacks hit jumpers mid-air", "hit_jumpers_midair")
	_slider("Armored enemies turn speed (x)", 0.2, 2.0, 0.1, "armor_turn_factor")
	_toggle("Boss door locks behind you", "boss_door_locks")
	_slider("Boss max minions alive", 0.0, 20.0, 1.0, "boss_max_minions")
	_toggle("Boss death ceremony (off = shatter)", "boss_death_ceremony")
	_slider("Boss death length (s)", 1.0, 8.0, 0.5, "boss_death_time")
	_toggle("Boss death in slow motion", "boss_slow_motion")
	_slider("Slow motion speed", 0.1, 0.9, 0.05, "slow_motion_scale")
	_slider("Slow motion length (real s)", 0.3, 3.0, 0.1, "slow_motion_time")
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


func _tab_settings() -> void:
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
	_col.add_child(TouchControls.TuneToggle.new("Sound effects", settings.sound, _ui_scale,
		func(on: bool) -> void:
			settings.sound = on
			settings.save()
			_game.apply_sound_settings()
	))
	# Sound lags on some Android phones (the system adds its own delay): this shows how much.
	var delay := Label.new()
	delay.text = "Sound delay on this device: %d ms" % roundi(AudioServer.get_output_latency() * 1000.0)
	_col.add_child(delay)
	var volume_title := "Effects volume"
	_col.add_child(TouchControls.TuneSlider.new(0.0, 1.0, 0.05, settings.sfx_volume, _ui_scale,
		func(v: float) -> String:
			settings.sfx_volume = v
			settings.save()
			_game.apply_sound_settings()
			_game.play_sound("pickup")
			return "%s: %s" % [volume_title, _format(v, 0.05)],
		"%s: %s" % [volume_title, _format(settings.sfx_volume, 0.05)]))
	_bug_settings()
	var margin_title := "Screen edge margin (curved corners)"
	_col.add_child(TouchControls.TuneSlider.new(0.0, 0.1, 0.01, settings.edge_margin, _ui_scale,
		func(v: float) -> String:
			settings.edge_margin = v
			settings.save()
			_game.relayout()
			return "%s: %s" % [margin_title, _format(v, 0.01)],
		"%s: %s" % [margin_title, _format(settings.edge_margin, 0.01)]))


## Signing in to send bug reports ([ReportPass]), and how hard to shake for one. Without having signed in there is no shaking.
func _bug_settings() -> void:
	var bugs := get_tree().get_first_node_in_group(BugReporter.GROUP) as BugReporter
	if bugs == null:
		return
	if not bugs.signed_in.is_connected(_on_signed_in):
		bugs.signed_in.connect(_on_signed_in)
	var state := Label.new()
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state.text = "Bug reports and ideas: on. Shake the phone to send one" if bugs.has_pass() else "Bug reports and ideas: off. Sign in to send them by shaking the phone"
	_col.add_child(state)
	if bugs.has_pass():
		var settings := _game.settings()
		var shake_title := "Shake the phone this hard to report a bug (g; 0 = off)"
		_col.add_child(TouchControls.TuneSlider.new(0.0, 4.0, 0.25, settings.shake_force, _ui_scale,
			func(v: float) -> String:
				settings.shake_force = v
				settings.save()
				return "%s: %s" % [shake_title, _format(v, 0.25)],
			"%s: %s" % [shake_title, _format(settings.shake_force, 0.25)]))
		_col.add_child(_button("Sign out on this phone", func() -> void:
			bugs.sign_out()
			_show_tab(_tab)
		))
		return
	var unfinished := ReportPass.unfinished()
	if unfinished == "":
		_col.add_child(_button("Sign in", func() -> void:
			bugs.begin_sign_in()
			_show_tab(_tab)
		))
		return
	state.text = "Your letters are %s. The page in the browser asks whether they are the same. Come back here when you are done." % ReportPass.code(unfinished)
	_col.add_child(_button("Open the sign-in page", func() -> void:
		# From now on there is time again. If that had run out there are new letters to look at first.
		if bugs.begin_sign_in() == ReportPass.code(unfinished):
			bugs.open_sign_in_page()
		else:
			_show_tab(_tab)
	))


func _on_signed_in() -> void:
	if is_visible_in_tree():
		_show_tab(_tab)


func _mode_picker() -> void:
	var t := _game.tuning()
	var picker := OptionButton.new()
	picker.add_item("Point: run toward your thumb", 0)
	picker.add_item("Trackpad: thumb offset from its home spot", 1)
	picker.add_item("Drag: thumb offset from where it touched", 2)
	picker.select(Steering.MODES.find(Steering.mode_of(t.steering_mode)))
	picker.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	picker.clip_text = true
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
	# Long titles wrap instead of pushing the panel wider than a portrait screen.
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return TouchControls.TapArea.new(b, _ui_scale, action)


## Shows the world seed; a tap copies it, to paste into a bug report.
func _seed_button() -> void:
	var seed_text := str(_game.world_seed())
	var b := Button.new()
	b.text = "World seed %s (tap to copy)" % seed_text
	b.custom_minimum_size = Vector2(0, 56 * _ui_scale)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(TouchControls.TapArea.new(b, _ui_scale, func() -> void:
		DisplayServer.clipboard_set(seed_text)
		b.text = "World seed %s copied" % seed_text
	))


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
	picker.clip_text = true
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
