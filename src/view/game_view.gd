class_name GameView
extends Node2D
## The game screen: a full-screen, camera-following dungeon with two-thumb controls.
## Movement thumb: touch anywhere (except the attack button) and steer.
## Attack thumb: the attack button floating in a bottom corner, usable while moving.
## Everything is drawn in _draw() from the world state, at a whole-number pixel scale.

const MAP_SIZE := 96
const RADII: Array[float] = [0.55, 0.8, 1.0]
const FLOOR := 1
const WALL := 2

## Plays itself with scripted input (CI smoke test).
var smoke: bool = false
## "sex,race,seed" to use instead of the saved hero (dev screenshots).
var hero_override: String = ""
## Dev screenshots: a pretend notch-safe area, a phone-like UI scale and an open TUNE panel.
var safe_override: Rect2i = Rect2i()
var ui_scale_override: float = 0.0
var open_tune: bool = false

# Sweetie 16 palette.
var c_outline := Color.html("#1a1c2c")
var c_muted := Color.html("#566c86")
var c_gold := Color.html("#ffcd75")
var c_shadow := Color.html("#b13e53")
var c_shadow_dim := Color.html("#5d275d")
var c_white := Color.html("#f4f4f4")
var c_debug := Color.html("#73eff7")

var _store: Stores.TuningStore
var _settings: Stores.Settings
var _world: GameWorld
var _layout: ControlsLayout = ControlsLayout.compute(1, 1, ControlsLayout.Side.RIGHT)
var _scale: int = 2
## Screen area clear of the notch, system bars and curved corners (see ControlsLayout).
var _safe: Rect2i = Rect2i(0, 0, 1, 1)
var _size: Vector2 = Vector2.ONE
var _cam_base: Vector2 = Vector2.ZERO
var _font: PixelAssets.PixelFont
var _defs: Array[EnemyDef] = []
var _textures: Dictionary = {}
var _hero: HeroSprites
var _white_textures: Dictionary = {}
var _tile_kinds: PackedByteArray = PackedByteArray()
var _tile_kinds_for: DungeonMap = null
var _shake_rng := RandomNumberGenerator.new()

var _move_index: int = -1
var _move_pos: Vector2 = Vector2.ZERO
var _anchor: Vector2 = Vector2.ZERO
var _button_index: int = -1

var _ui_layer: CanvasLayer
var _tune_button: Button
var _panel: TuningPanel

var _smoke_time: float = 0.0
var _smoke_frames: int = 0
var _smoke_next_attack: float = 0.0


func tuning() -> Tuning:
	return _store.current


func tuning_store() -> Stores.TuningStore:
	return _store


func settings() -> Stores.Settings:
	return _settings


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_store = Stores.TuningStore.new(PixelAssets.read_text("res://assets/tuning/defaults.json"))
	_settings = Stores.Settings.new()
	_font = PixelAssets.parse_font(PixelAssets.read_text("res://assets/ui/font5x7.json"))
	var sex := _settings.sex
	var race := _settings.race
	var look_seed := _settings.look_seed
	if hero_override != "":
		var parts := hero_override.split(",")
		sex = parts[0]
		race = parts[1] if parts.size() > 1 else race
		look_seed = int(parts[2]) if parts.size() > 2 else look_seed
	_hero = HeroSprites.new(HeroSprites.roll(sex, race, look_seed))
	_load_texture("floor", "res://assets/sprites/floor.json", {})
	_load_texture("wall", "res://assets/sprites/wall.json", {})
	_load_texture("shield", "res://assets/sprites/shield.json", {})
	_defs = EnemyDef.parse_all(PixelAssets.read_text("res://assets/content/enemies.json"))
	for def: EnemyDef in _defs:
		_load_texture("enemy:" + def.id, "res://assets/" + def.sprite_path, def.palette_override)
	var seed_value := Time.get_ticks_usec()
	_world = GameWorld.new(DungeonMap.generate(MAP_SIZE, MAP_SIZE, seed_value), tuning(), _defs, seed_value)
	_build_ui()
	get_viewport().size_changed.connect(relayout)
	relayout()


func _load_texture(key: String, path: String, palette_override: Dictionary) -> void:
	var sprite := PixelAssets.parse_sprite(PixelAssets.read_text(path))
	if sprite == null:
		push_error("Bad sprite %s: %s" % [path, PixelAssets.last_error])
		return
	_textures[key] = PixelAssets.make_texture(sprite, palette_override)
	_white_textures[key] = PixelAssets.make_texture(sprite, palette_override, true)


func _build_ui() -> void:
	var ui_scale := ui_scale_override if ui_scale_override > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	_panel = TuningPanel.new(self, ui_scale)
	_panel.visible = false
	_ui_layer.add_child(_panel)
	_tune_button = Button.new()
	_tune_button.text = "TUNE"
	_tune_button.modulate = Color(1, 1, 1, 0.6)
	_tune_button.add_theme_font_size_override("font_size", int(16 * ui_scale))
	_tune_button.custom_minimum_size = Vector2(90, 40) * ui_scale
	_ui_layer.add_child(_tune_button)
	_tune_button.pressed.connect(_toggle_panel)
	_panel.visible = open_tune


func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_move_index = -1
	_button_index = -1


## Recomputes button placement and pixel scale (rotation, handedness changes).
func relayout() -> void:
	_size = get_viewport_rect().size
	var w := int(_size.x)
	var h := int(_size.y)
	var system_safe := _system_safe_area()
	# The attack button already sits well inside the corners, so it only avoids the notch.
	_layout = ControlsLayout.compute(w, h, _settings.attack_side, system_safe)
	_safe = ControlsLayout.safe_rect(w, h, system_safe, _settings.edge_margin)
	if _tune_button != null:
		_tune_button.reset_size()
		# Top right of the safe area, clear of the HP readout on narrow portrait screens.
		_tune_button.position = Vector2(_safe.end.x - _tune_button.size.x, _safe.position.y)
		_panel.set_insets(_safe.position.x, _safe.position.y, w - _safe.end.x, h - _safe.end.y)
	_scale = _pixel_scale()
	queue_redraw()


## The notch-free part of the screen in viewport pixels; empty when the platform has none.
func _system_safe_area() -> Rect2i:
	if safe_override.has_area():
		return safe_override
	if not OS.has_feature("mobile"):
		return Rect2i()
	var area := DisplayServer.get_display_safe_area()
	area.position -= DisplayServer.window_get_position()
	return area


## Where the hero is drawn: the middle of the safe area, so the notch never hides it.
func _view_center() -> Vector2:
	return Vector2(_safe.get_center())


## Whole-number pixel scale so every art pixel is the same size, closest to the tuned
## number of tiles across the screen's short side.
func _pixel_scale() -> int:
	var short_side := minf(_size.x, _size.y)
	return maxi(2, roundi(short_side / (GridPhysics.TILE * maxf(1.0, tuning().view_tiles))))


func new_map() -> void:
	_world.regenerate(DungeonMap.generate(MAP_SIZE, MAP_SIZE, Time.get_ticks_usec()))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_scale = _pixel_scale()
	if smoke:
		_drive_smoke(dt)
	_update_camera_base()
	_update_move_target()
	_world.update(dt)
	_update_camera_base()
	queue_redraw()


## Camera position that puts the hero at the screen center, raised by the camera-offset tuning.
func _update_camera_base() -> void:
	_cam_base = Vector2(_world.camera.x, _world.camera.y - tuning().camera_offset * _size.y / _scale)


func _update_move_target() -> void:
	if _move_index < 0:
		_world.has_move_target = false
		return
	_world.has_move_target = true
	var p := _world.player
	var t := tuning()
	var short_side := minf(_size.x, _size.y)
	match Steering.mode_of(t.steering_mode):
		Steering.POINT:
			_world.move_target = Vector2(
				_cam_base.x + (_move_pos.x - _view_center().x) / _scale,
				_cam_base.y + (_view_center().y - _move_pos.y) / _scale)
		Steering.TRACKPAD:
			var home := Vector2(_layout.home_x, _layout.home_y)
			var off := Steering.pad_offset(_move_pos, home, t.trackpad_size * short_side, t.full_speed_distance)
			_world.move_target = Vector2(p.x, p.y) + off
		_:
			var off := Steering.pad_offset(_move_pos, _anchor, t.drag_size * short_side, t.full_speed_distance)
			_world.move_target = Vector2(p.x, p.y) + off


# ------------------------------------------------------------------ input

## Multi-touch: a finger on the attack button attacks; the first finger anywhere else steers.
## Both work at the same time. Desktop: mouse steers (emulated touch), Space attacks.
func _input(event: InputEvent) -> void:
	if _panel.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _tune_button.get_global_rect().has_point(touch.position):
				return
			if _layout.hits_button(touch.position):
				_button_index = touch.index
				_attack()
			elif _move_index < 0:
				_move_index = touch.index
				_move_pos = touch.position
				_anchor = touch.position
		else:
			if touch.index == _move_index:
				_move_index = -1
			if touch.index == _button_index:
				_button_index = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _move_index:
			_move_pos = drag.position
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_J):
			_attack()


func _attack() -> void:
	_world.queue_attack()
	if _settings.haptics:
		Input.vibrate_handheld(12)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _size), c_outline)
	if _world == null:
		return
	_draw_world()
	_draw_ui()


## World coordinates are y-up; locally we draw at (x, -y) under a scaled transform.
func _draw_world() -> void:
	var s := float(_scale)
	var shake_offset := Vector2.ZERO
	if _world.shake > 0.0:
		shake_offset = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * _world.shake
	# Snap to whole screen pixels so art pixels never land between screen pixels.
	var cam := ((_cam_base + shake_offset) * s).round() / s
	var center := _view_center()
	var origin := Vector2(roundf(center.x - cam.x * s), roundf(center.y + cam.y * s))
	draw_set_transform(origin, 0.0, Vector2(s, s))
	_draw_tiles(cam, s)
	_draw_entities(origin, s)
	_draw_slashes()
	if tuning().show_debug_overlay:
		_draw_debug_overlay()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tiles(cam: Vector2, s: float) -> void:
	var map := _world.map
	if _tile_kinds_for != map:
		_tile_kinds = PackedByteArray()
		_tile_kinds.resize(map.width * map.height)
		for i: int in map.width * map.height:
			var tx := i % map.width
			var ty := i / map.width
			if not map.is_solid(tx, ty):
				_tile_kinds[i] = FLOOR
			elif map.touches_floor(tx, ty):
				_tile_kinds[i] = WALL
			else:
				_tile_kinds[i] = 0
		_tile_kinds_for = map
	var t := float(GridPhysics.TILE)
	# Covers the screen even when the view center sits off the screen's middle.
	var half := (_size / 2.0 + (_view_center() - _size / 2.0).abs()) / s
	var x0 := maxi(0, floori((cam.x - half.x) / t) - 1)
	var x1 := mini(map.width - 1, ceili((cam.x + half.x) / t) + 1)
	var y0 := maxi(0, floori((cam.y - half.y) / t) - 1)
	var y1 := mini(map.height - 1, ceili((cam.y + half.y) / t) + 1)
	var floor_tex: Texture2D = _textures["floor"]
	var wall_tex: Texture2D = _textures["wall"]
	for ty: int in range(y0, y1 + 1):
		for tx: int in range(x0, x1 + 1):
			var kind: int = _tile_kinds[ty * map.width + tx]
			if kind == FLOOR:
				draw_texture_rect(floor_tex, Rect2(tx * t, -(ty * t + t), t, t), false)
			elif kind == WALL:
				draw_texture_rect(wall_tex, Rect2(tx * t, -(ty * t + t), t, t), false)


func _draw_entities(origin: Vector2, s: float) -> void:
	var p := _world.player
	# Back to front: higher y is farther away (y points up).
	var sorted: Array[Actors.Enemy] = []
	sorted.assign(_world.enemies)
	sorted.sort_custom(func(a: Actors.Enemy, b: Actors.Enemy) -> bool: return a.y > b.y)
	var player_drawn := false
	for e: Actors.Enemy in sorted:
		if not player_drawn and e.y < p.y:
			_draw_player(origin, s)
			player_drawn = true
		_draw_enemy(e, origin, s)
	if not player_drawn:
		_draw_player(origin, s)


func _draw_player(origin: Vector2, s: float) -> void:
	var p := _world.player
	if p.invulnerable > 0.0 and int(_world.time * 12.0) % 2 == 0:
		return
	var t := tuning()
	# The shield sits on the steering side; it goes behind the hero when facing away (up).
	var shield_behind := p.aim.y > 0.35
	if t.shield_enabled and shield_behind:
		_draw_shield(origin, s)
	_draw_hero(p, origin, s)
	if t.shield_enabled and not shield_behind:
		_draw_shield(origin, s)


## The paper-doll hero, facing where the player steers, feet at the body's bottom edge.
func _draw_hero(p: Actors.Player, origin: Vector2, s: float) -> void:
	var direction := PaperDoll.direction_for(p.aim)
	var tex := _hero.texture(direction, PaperDoll.walk_frame(p.moving, _world.time))
	if tex == null:
		return
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var left := floorf(p.x - w / 2.0)
	var bottom := floorf(p.y - p.radius - 1.0)
	var rect := Rect2(left, -(bottom + h), w, h)
	if PaperDoll.faces_left(p.aim):
		draw_set_transform(Vector2(origin.x + 2.0 * (left + w / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
		draw_texture_rect(tex, rect, false)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	else:
		draw_texture_rect(tex, rect, false)


func _draw_shield(origin: Vector2, s: float) -> void:
	var p := _world.player
	_draw_sprite("shield", p.x + p.aim.x * 7.0, p.y + p.aim.y * 6.0 + 4.0, false, p.shield_flash > 0.0, origin, s, 1)


func _draw_enemy(e: Actors.Enemy, origin: Vector2, s: float) -> void:
	var windup_blink := e.state == Actors.Enemy.State.WINDUP and int(_world.time * 16.0) % 2 == 0
	_draw_sprite("enemy:" + e.def.id, e.x, e.y, e.facing_left, e.flash > 0.0 or windup_blink, origin, s, e.def.scale)


func _draw_sprite(key: String, x: float, y: float, flip_x: bool, flash: bool, origin: Vector2, s: float, sprite_scale: int) -> void:
	var source: Dictionary = _white_textures if flash else _textures
	if not source.has(key):
		return
	var tex: Texture2D = source[key]
	var w := float(tex.get_width() * sprite_scale)
	var h := float(tex.get_height() * sprite_scale)
	var left := floorf(x - w / 2.0)
	var bottom := floorf(y - h / 2.0)
	var rect := Rect2(left, -(bottom + h), w, h)
	if flip_x:
		# Mirror around the sprite's center line.
		draw_set_transform(Vector2(origin.x + 2.0 * (left + w / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
		draw_texture_rect(tex, rect, false)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	else:
		draw_texture_rect(tex, rect, false)


## The swing: chunky pixels along an arc, fading out.
func _draw_slashes() -> void:
	for sl: Actors.Slash in _world.slashes:
		var alpha := 1.0 - sl.age / Actors.Slash.DURATION
		var color := Color(1, 1, 1, alpha)
		var base := sl.dir.angle()
		var half := deg_to_rad(sl.arc_degrees / 2.0)
		var steps := maxi(3, int(sl.arc_degrees / 8.0))
		for i: int in steps + 1:
			var a := base - half + 2.0 * half * i / steps
			for rr: float in RADII:
				var r := sl.attack_range * rr
				var px := floorf(sl.x + cos(a) * r)
				var py := floorf(sl.y + sin(a) * r)
				draw_rect(Rect2(px, -(py + 1.0), 1.0, 1.0), color)


## Shows the math: steering line, dead zone, attack reach, shield arc, enemy sizes.
func _draw_debug_overlay() -> void:
	var p := _world.player
	var t := tuning()
	var pos := Vector2(p.x, -p.y)
	if _world.has_move_target:
		draw_line(pos, Vector2(_world.move_target.x, -_world.move_target.y), c_debug, -1.0)
	draw_arc(pos, t.dead_zone, 0.0, TAU, 24, c_debug, -1.0)
	draw_arc(pos, t.attack_range, 0.0, TAU, 24, c_shadow, -1.0)
	if t.shield_enabled:
		var base := p.aim.angle()
		var half := deg_to_rad(t.shield_arc_degrees / 2.0)
		for edge: float in [base - half, base + half]:
			draw_line(pos, Vector2(p.x + cos(edge) * 14.0, -(p.y + sin(edge) * 14.0)), c_gold, -1.0)
	for e: Actors.Enemy in _world.enemies:
		draw_arc(Vector2(e.x, -e.y), e.radius, 0.0, TAU, 16, c_muted, -1.0)


func _draw_ui() -> void:
	var u := float(maxi(2, int(minf(_size.x, _size.y)) / 180))
	var bpos := Vector2(_layout.button_x, _layout.button_y)
	var r := float(_layout.button_radius)
	draw_circle(bpos, r, Color(c_outline, 0.55))
	var fill := c_shadow
	if _button_index >= 0:
		fill = c_gold
	elif _world.player.cooldown > 0.0:
		fill = c_shadow_dim
	draw_circle(bpos, r - u * 2.0, Color(fill, 0.7))
	var label_scale := maxf(2.0, floorf(r / 10.0))
	var label := "ATK"
	var label_color := c_outline if _button_index >= 0 else c_white
	PixelText.draw(self, _font, label,
		Vector2(bpos.x - PixelText.width(_font, label) * label_scale / 2.0, bpos.y - _font.height * label_scale / 2.0),
		label_scale, label_color)
	var p := _world.player
	PixelText.draw(self, _font, "HP %d/%d" % [p.hp, Actors.Player.MAX_HP], Vector2(_safe.position) + Vector2(u * 2.0, u * 2.0), u * 2.0, c_white)
	if tuning().show_debug_overlay:
		_draw_steering_guide()


## Debug only: shows the trackpad or drag circle so you can learn where full speed is.
func _draw_steering_guide() -> void:
	var t := tuning()
	var mode := Steering.mode_of(t.steering_mode)
	if mode == Steering.POINT:
		return
	var short_side := minf(_size.x, _size.y)
	var center: Vector2
	var radius: float
	if mode == Steering.TRACKPAD:
		center = Vector2(_layout.home_x, _layout.home_y)
		radius = t.trackpad_size * short_side
	else:
		if _move_index < 0:
			return
		center = _anchor
		radius = t.drag_size * short_side
	draw_arc(center, radius, 0.0, TAU, 48, c_debug, 2.0)
	draw_circle(center, 4.0, c_debug)
	if _move_index >= 0:
		draw_line(center, _move_pos, c_debug, 2.0)


# ------------------------------------------------------------------ CI smoke test

## Steers in circles, attacks regularly, opens the tuning panel and regenerates the map,
## so every code path runs in CI. Prints SMOKE OK when done.
func _drive_smoke(dt: float) -> void:
	_smoke_time += dt
	_smoke_frames += 1
	_move_index = 0
	_anchor = Vector2(_size.x * 0.3, _size.y * 0.7)
	_move_pos = _anchor + Vector2(cos(_smoke_time), sin(_smoke_time)) * 80.0
	if _smoke_time >= _smoke_next_attack:
		_smoke_next_attack = _smoke_time + 0.4
		_attack()
	if _smoke_frames == 200:
		_toggle_panel()
	if _smoke_frames == 210:
		_toggle_panel()
		_move_index = 0
	if _smoke_frames == 300:
		new_map()
	if _smoke_frames == 600:
		print("SMOKE OK frames=%d enemies=%d hp=%d" % [_smoke_frames, _world.enemies.size(), _world.player.hp])
