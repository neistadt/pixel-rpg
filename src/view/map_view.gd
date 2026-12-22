class_name MapView
extends Node2D
## The minimap in the top right corner and the full-screen world map it opens into (tap it;
## drag to look around). Both show the same picture, one pixel per tile, painted from what
## [WorldChart] has discovered, with zone borders, boss symbols and the hero on top.

const BACK := Color("#1a1c2c")
## Undiscovered land inside the world's edges, on the full map.
const UNKNOWN_LAND := Color("#212438")
const FRAME := Color("#566c86")
const BORDER := Color("#ffcd75")
const NAME_COLOR := Color("#f4f4f4")
const DUNGEON_FLOOR := Color("#5a6988")
const DUNGEON_WALL := Color("#94b0c2")
const ARENA_FLOOR := Color("#86576b")
## How much brighter each height level is on the map.
const LEVEL := 0.1
## Zone border dashes: this many tiles on, this many off.
const DASH := 2

## The full-screen map is open (the game pauses).
var open: bool = false
var close_button: Button
## Where the minimap is on screen (no area: turned off).
var mini_rect: Rect2 = Rect2()
## Cell (fractional, y up) in the middle of the full map.
var center: Vector2 = Vector2.ZERO

var _world: GameWorld
var _tuning: Tuning
## Zone -> its name on the map; zones without one get no border.
var _names: Dictionary = {}
var _font: PixelAssets.PixelFont
var _icons: Dictionary = {}
var _colors: Array[Color] = []
var _image: Image
var _texture: ImageTexture
var _painted: int = 0
var _painted_map: DungeonMap = null
var _painted_resets: int = -1
var _screen: Vector2 = Vector2.ONE
var _safe: Rect2 = Rect2()
var _unit: float = 1.0
var _drag_index: int = -1


func _init(font: PixelAssets.PixelFont, terrain: TerrainDef, names: Dictionary, ui_scale: float) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = font
	_names = names
	for id: String in ["hero", "boss_alive", "boss_beaten"]:
		var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/map/%s.json" % id))
		if sprite == null:
			push_error("Bad map icon %s: %s" % [id, PixelAssets.last_error])
			continue
		_icons[id] = PixelAssets.make_texture(sprite)
	if terrain != null:
		for g: GroundDef in terrain.grounds:
			_colors.append(_average(g.sprites[0]))
	close_button = Button.new()
	close_button.text = "CLOSE"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override("font_size", int(16 * ui_scale))
	close_button.custom_minimum_size = Vector2(90, 48) * ui_scale
	close_button.visible = false
	close_button.pressed.connect(close)
	add_child(close_button)


## Each frame: the world to show, and the screen it is on.
func refresh(world: GameWorld, tuning: Tuning, screen: Vector2, safe: Rect2, unit: float) -> void:
	_world = world
	_tuning = tuning
	_screen = screen
	_safe = safe
	_unit = unit
	mini_rect = Rect2()
	if tuning.minimap:
		var side := roundf(minf(screen.x, screen.y) * tuning.minimap_size)
		mini_rect = Rect2(roundf(safe.end.x - side - unit), safe.position.y + unit, side, side)
	close_button.reset_size()
	close_button.position = Vector2(safe.end.x - close_button.size.x, safe.position.y)
	_paint()
	queue_redraw()


## Opens the full map with the hero in the middle.
func show_full() -> void:
	open = true
	close_button.visible = true
	_drag_index = -1
	center = _clamped(_hero_cell())


func close() -> void:
	open = false
	close_button.visible = false
	_drag_index = -1


## Dragging with one finger pans the full map.
func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _drag_index < 0:
			_drag_index = touch.index
		elif not touch.pressed and touch.index == _drag_index:
			_drag_index = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _drag_index:
			pan(drag.relative)


## Moves the full map by [param pixels] on screen, as far as the world's edges.
func pan(pixels: Vector2) -> void:
	center = _clamped(center + Vector2(-pixels.x, pixels.y) / _full_px())


## Screen pixels per tile on the full map.
func _full_px() -> float:
	return pixels_per_tile(minf(_screen.x, _screen.y), _tuning.map_tiles)


static func pixels_per_tile(length: float, tiles: int) -> float:
	return maxf(1.0, roundf(length / maxi(1, tiles)))


func _clamped(at: Vector2) -> Vector2:
	var map := _world.map
	# Room past the world's edges, so nothing hides under the notch, title or CLOSE button.
	var margin := (_safe.position.y + _unit * 30.0) / _full_px()
	return clamp_center(at, Vector2(map.width, map.height), _screen / _full_px(), margin)


## Keeps a [param view]-sized window (cells) around [param at] inside a [param world]-sized
## map plus [param margin] cells all around; an axis the whole world fits on is centered
## instead.
static func clamp_center(at: Vector2, world: Vector2, view: Vector2, margin: float = 0.0) -> Vector2:
	var c := world / 2.0
	if world.x > view.x:
		c.x = clampf(at.x, view.x / 2.0 - margin, world.x - view.x / 2.0 + margin)
	if world.y > view.y:
		c.y = clampf(at.y, view.y / 2.0 - margin, world.y - view.y / 2.0 + margin)
	return c


func _hero_cell() -> Vector2:
	return Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE


## Paints the cells discovered since the last frame.
func _paint() -> void:
	var map := _world.map
	var chart := _world.chart
	if _painted_map != map or _painted_resets != chart.resets:
		_painted_map = map
		_painted_resets = chart.resets
		_painted = 0
		_image = Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
		_texture = ImageTexture.create_from_image(_image)
	if _painted == chart.found.size():
		return
	for k: int in range(_painted, chart.found.size()):
		var i := chart.found[k]
		_image.set_pixel(i % map.width, map.height - 1 - i / map.width, _cell_color(map, i, chart.state[i]))
	_painted = chart.found.size()
	_texture.update(_image)


func _cell_color(map: DungeonMap, i: int, state: int) -> Color:
	var tx := i % map.width
	var ty := i / map.width
	if state == WorldChart.SEEN and map.zone_at(tx, ty) == DungeonMap.ZONE_DUNGEON:
		if map._solid[i] == 1:
			return DUNGEON_WALL
		return ARENA_FLOOR if map.in_boss_room(tx, ty) else DUNGEON_FLOOR
	if map.ground.is_empty() or _colors.is_empty():
		return DUNGEON_WALL
	var g := int(map.ground[i])
	var level := int(map.tiers[i])
	if not map.cover_ground.is_empty() and map.cover_ground[i] != DungeonMap.NO_COVER:
		g = int(map.cover_ground[i])
		level = int(map.cover_tiers[i])
	if level == Terrain.HIGH:
		level = 0
	var c := _colors[g]
	return Color(c * (0.9 + LEVEL * minf(level, 5.0)), 1.0).clamp()


## The average color of a ground's sprite.
func _average(path: String) -> Color:
	var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + path))
	if sprite == null:
		return FRAME
	var image := PixelAssets.make_image(sprite)
	var sum := Vector3.ZERO
	for y: int in image.get_height():
		for x: int in image.get_width():
			var c := image.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
	sum /= image.get_width() * image.get_height()
	return Color(sum.x, sum.y, sum.z)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if _world == null or _texture == null:
		return
	if open:
		_draw_full()
	elif mini_rect.has_area():
		_draw_mini()


func _draw_mini() -> void:
	var r := mini_rect
	var px := pixels_per_tile(r.size.x, _tuning.minimap_tiles)
	draw_rect(r.grow(_unit), BACK)
	_draw_map(r, _hero_cell(), px, _unit)
	draw_rect(r.grow(_unit * 0.5), FRAME, false, _unit)


func _draw_full() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), BACK)
	var px := _full_px()
	center = _clamped(center)
	var map := _world.map
	var corner := _to_screen(Vector2(0, map.height), Rect2(Vector2.ZERO, _screen), center, px)
	draw_rect(Rect2(corner, Vector2(map.width, map.height) * px), UNKNOWN_LAND)
	_draw_map(Rect2(Vector2.ZERO, _screen), center, px, _unit * 1.5)
	_draw_text("MAP", _safe.position + Vector2(_unit, _unit) * 3.0, _unit * 2.0, BORDER)


## A cell position (y up) on screen, in a map drawn into [param view] around [param at].
func _to_screen(cell: Vector2, view: Rect2, at: Vector2, px: float) -> Vector2:
	return (view.get_center() + Vector2(cell.x - at.x, at.y - cell.y) * px).round()


## The discovered map, zone borders and symbols, clipped to [param view].
func _draw_map(view: Rect2, at: Vector2, px: float, icon_px: float) -> void:
	var map := _world.map
	var corner := _to_screen(Vector2(0, map.height), view, at, px)
	var shown := Rect2(corner, Vector2(map.width, map.height) * px).intersection(view)
	if shown.has_area():
		draw_texture_rect_region(_texture, shown, Rect2((shown.position - corner) / px, shown.size / px))
	var borders := map.zone_borders()
	for zone: int in _world.chart.entered:
		if _names.has(zone) and borders.has(zone):
			_draw_border(borders[zone], view, at, px)
	if open:
		_draw_names(px)
	for m: WorldChart.BossMark in _world.chart.bosses:
		var spot := _to_screen(Vector2(m.cell) + Vector2(0.5, 0.5), view, at, px)
		_draw_icon("boss_beaten" if m.beaten else "boss_alive", spot, icon_px, view)
	var hero := _to_screen(_hero_cell(), view, at, px)
	if open:
		# A slow ring so you find yourself at a glance.
		var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		draw_arc(hero, icon_px * (4.0 + 8.0 * beat), 0.0, TAU, 32, Color(BORDER, 1.0 - beat), icon_px)
	_draw_icon("hero", hero, icon_px, view)


## Dashed lines along a zone's outline (see [method DungeonMap.zone_borders]).
func _draw_border(runs: PackedInt32Array, view: Rect2, at: Vector2, px: float) -> void:
	var thick := maxf(1.0, roundf(_unit * 0.4))
	for k: int in range(0, runs.size(), 4):
		var a := Vector2i(runs[k], runs[k + 1])
		var b := Vector2i(runs[k + 2], runs[k + 3])
		var along := Vector2i.RIGHT if a.y == b.y else Vector2i.DOWN
		var length := absi(b.x - a.x) + absi(b.y - a.y)
		for d: int in range(0, length, DASH * 2):
			var p := _to_screen(Vector2(a + along * d), view, at, px)
			var q := _to_screen(Vector2(a + along * mini(length, d + DASH)), view, at, px)
			var dash := Rect2(p, Vector2.ZERO).expand(q).grow(thick / 2.0).intersection(view)
			if dash.has_area():
				draw_rect(dash, BORDER)


## An icon centered on [param at], if it fits inside [param view].
func _draw_icon(id: String, at: Vector2, px: float, view: Rect2) -> void:
	var tex: Texture2D = _icons.get(id, null)
	if tex == null:
		return
	var size := tex.get_size() * px
	var r := Rect2((at - size / 2.0).round(), size)
	if view.encloses(r):
		draw_texture_rect(tex, r, false)


func _draw_names(px: float) -> void:
	var text_px := _unit * 1.5
	for zone: int in _world.chart.entered:
		if not _names.has(zone):
			continue
		var text: String = _names[zone]
		var spot := _world.chart.label_spot(_world.map, zone, text_px * 9.0 / px)
		var at := _to_screen(spot, Rect2(Vector2.ZERO, _screen), center, px)
		var size := Vector2(PixelText.width(_font, text), _font.height) * text_px
		_draw_text(text, (at - size / 2.0).round(), text_px, NAME_COLOR)


func _draw_text(text: String, at: Vector2, px: float, color: Color) -> void:
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(self, _font, text, at + o * px, px, BACK)
	PixelText.draw(self, _font, text, at, px, color)
