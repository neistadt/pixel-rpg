class_name MapView
extends Node2D
## The minimap in the top right corner and the full-screen world map it opens into (tap it;
## drag to look around, pinch to zoom). Both show the same picture, one pixel per tile, painted from what
## [WorldChart] has discovered, with zone borders, boss symbols and the hero on top.
##
## A dungeon's floors are levels of the map: each is its own picture, drawn where it really is
## under the ground floor. The full map's arrows step through the levels you have been on.

const BACK := Color("#1a1c2c")
const FRAME := Color("#566c86")
const BORDER := Color("#ffcd75")
const NAME_COLOR := Color("#f4f4f4")
const DUNGEON_FLOOR := Color("#5a6988")
const DUNGEON_WALL := Color("#94b0c2")
const ARENA_FLOOR := Color("#86576b")
const STAIRS_FLOOR := Color("#b8925a")
## How much brighter each height level is on the map.
const LEVEL := 0.1
## Zone border dashes: this many tiles on, this many off.
const DASH := 2
## Cells painted per frame while playing, at most.
const PAINT_AT_ONCE := 150
## Tiles across the screen's short side: the closest pinching gets, and the closest a map
## of little land opens.
const CLOSEST := 24.0
const OPENING := 96.0

## The full-screen map is open (the game pauses).
var open: bool = false
var close_button: Button
## The map of a larger world, shown instead of the full map while the hero is in one.
var land: LandMap
## The hero wants to go to a place tapped on the warp map: func(tile: Vector2i).
var warp: Callable = Callable()
var _tap_from: Vector2 = Vector2.INF
## Where the minimap is on screen (no area: turned off).
var mini_rect: Rect2 = Rect2()
## Cell (fractional, y up) in the middle of the full map.
var center: Vector2 = Vector2.ZERO

var _world: GameWorld
var _tuning: Tuning
## The level shown on the full map: 0 = ground, 1 = B1, ...
var level: int = 0
var up_button: Button
var down_button: Button
## Names the zones and floors; zones without a name get no border.
var _moments: Cinematic
var _font: PixelAssets.PixelFont
var _icons: Dictionary = {}
var _colors: Array[Color] = []
## Level -> its picture, one pixel per tile, laid out like the ground level.
var _images: Dictionary = {}
var _textures: Dictionary = {}
var _painted: int = 0
## [method _known] when that many cells were painted.
var _known_area: Rect2 = Rect2()
var _known_for: int = -1
var _painted_map: DungeonMap = null
var _painted_resets: int = -1
var _painted_moves: int = 0
var _screen: Vector2 = Vector2.ONE
var _safe: Rect2 = Rect2()
var _unit: float = 1.0
## Fingers on the full map: index -> where.
var _fingers: Dictionary = {}
## Screen pixels per tile of the full map once pinched (0 = TUNE's).
var _px: float = 0.0


func _init(font: PixelAssets.PixelFont, terrain: TerrainDef, moments: Cinematic, ui_scale: float) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = font
	_moments = moments
	for id: String in ["hero", "boss_alive", "boss_beaten", "stairs_up", "stairs_down", "pass"]:
		var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/map/%s.json" % id))
		if sprite == null:
			push_error("Bad map icon %s: %s" % [id, PixelAssets.last_error])
			continue
		_icons[id] = PixelAssets.make_texture(sprite)
	if terrain != null:
		for g: GroundDef in terrain.grounds:
			_colors.append(_average(g.sprites[0]))
	land = LandMap.new(font, _colors, _icons.get("stairs_down"), _icons.get("pass"))
	add_child(land)
	close_button = _button("CLOSE", ui_scale, close)
	up_button = _button("LEVEL UP", ui_scale, func() -> void: show_level(level - 1))
	down_button = _button("LEVEL DOWN", ui_scale, func() -> void: show_level(level + 1))


func _button(title: String, ui_scale: float, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(16 * ui_scale))
	b.custom_minimum_size = Vector2(90, 48) * ui_scale
	b.visible = false
	b.pressed.connect(action)
	add_child(b)
	return b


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
	# The larger world went away under the open map, or came.
	if open and land.visible != _on_land():
		close()
	if land.visible:
		land.refresh(screen, safe, unit, tuning.warp_map, _hero_cell() + Vector2(world.map.origin))
	# The level buttons sit at the bottom, in reach of a thumb, with the level's name between them.
	level = clampi(level, highest(), deepest())
	for b: Button in [up_button, down_button]:
		b.visible = open and deepest() > highest()
		b.reset_size()
	up_button.disabled = level <= highest()
	down_button.disabled = level >= deepest()
	var wide := maxf(up_button.size.x, down_button.size.x)
	up_button.size.x = wide
	down_button.size.x = wide
	var gap := minf(unit * 84.0, safe.size.x - wide * 2.0) / 2.0
	var y := safe.end.y - up_button.size.y - unit * 3.0
	up_button.position = Vector2(safe.get_center().x - gap - wide, y)
	down_button.position = Vector2(safe.get_center().x + gap, y)
	_paint()
	queue_redraw()


## Opens the full map with the hero in the middle.
func show_full() -> void:
	open = true
	close_button.visible = true
	_fingers.clear()
	level = _world.hero_depth()
	center = _clamped(_hero_cell())
	if _on_land():
		land.open(_world.land.atlas, _hero_cell() + Vector2(_world.map.origin))


## In the open of a larger world, which has its own map ([member land]).
func _on_land() -> bool:
	return _world.land != null and _world.below == null


## The deepest level the hero has been on.
func deepest() -> int:
	var most := 0
	for z: int in _world.chart.entered:
		most = maxi(most, DungeonMap.zone_depth(z))
	return most


## The topmost level this map has: under a larger world the ground is another map.
func highest() -> int:
	return 1 if _world.below != null else 0


## Shows level [param to] of the full map, looking at the same place.
func show_level(to: int) -> void:
	level = clampi(to, highest(), deepest())


func close() -> void:
	open = false
	close_button.visible = false
	land.visible = false
	up_button.visible = false
	down_button.visible = false
	_fingers.clear()


## Dragging pans the full map, two fingers zoom it too.
func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_fingers[touch.index] = touch.position
			var tap := _fingers.size() == 1 and not close_button.get_rect().has_point(touch.position)
			_tap_from = touch.position if tap else Vector2.INF
		elif _fingers.erase(touch.index) and _fingers.is_empty():
			_tap(touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if not _fingers.has(drag.index):
			return
		# With two fingers down the map follows both: their middle, and how far apart they are.
		var pair: Array = _fingers.keys().slice(0, 2)
		if not pair.has(drag.index):
			return
		var before := _span(pair)
		_fingers[drag.index] = drag.position
		var after := _span(pair)
		pan(after.position - before.position)
		if pair.size() == 2 and before.size.x > 1.0 and after.size.x > 1.0:
			zoom_at(after.position, after.size.x / before.size.x)


## The middle of fingers [param pair] (position) and how far apart they are (size.x).
func _span(pair: Array) -> Rect2:
	var a: Vector2 = _fingers[pair[0]]
	var b: Vector2 = _fingers[pair[-1]]
	return Rect2((a + b) / 2.0, Vector2(a.distance_to(b), 0.0))


## Makes the full map [param by] times larger, keeping what is at [param point] there.
func zoom_at(point: Vector2, by: float) -> void:
	if land.visible:
		land.zoom_at(point, by)
		return
	var usual := pixels_per_tile(minf(_screen.x, _screen.y), _tuning.map_tiles)
	var least := minf(usual, fitting_px(_known().size, _screen, _safe, _unit))
	var next := clampf(_full_px() * by, least, maxf(usual, minf(_screen.x, _screen.y) / CLOSEST))
	center = zoomed_center(center, point - _screen / 2.0, _full_px(), next)
	_px = next
	center = _clamped(center)


## The cell in the middle once the scale goes from [param px] to [param next] while the cell
## [param from] pixels off the middle stays under the fingers.
static func zoomed_center(at: Vector2, from: Vector2, px: float, next: float) -> Vector2:
	return at + Vector2(from.x, -from.y) * (1.0 / px - 1.0 / next)


## Screen pixels kept free around the map, so nothing hides under the notch, title or CLOSE.
static func edge_room(safe: Rect2, unit: float) -> float:
	return safe.position.y + unit * 30.0


## Screen pixels per tile that show [param size] tiles at once.
static func fitting_px(size: Vector2, screen: Vector2, safe: Rect2, unit: float) -> float:
	var room := screen - Vector2(unit * 8.0, edge_room(safe, unit) * 2.0)
	var fit := minf(room.x / maxf(1.0, size.x), room.y / maxf(1.0, size.y))
	return minf(fit, minf(screen.x, screen.y) / OPENING)


## A finger came up at [param at] without having moved the map: the warp map goes there.
func _tap(at: Vector2) -> void:
	if not land.visible or not _tuning.warp_map or _tap_from.distance_to(at) > _unit * 4.0:
		return
	var tile := land.tapped(at)
	if land.is_place(tile) and warp.is_valid():
		close()
		warp.call(tile)


## Moves the full map by [param pixels] on screen, as far as there is something on it.
func pan(pixels: Vector2) -> void:
	if land.visible:
		land.pan(pixels)
		return
	center = _clamped(center + Vector2(-pixels.x, pixels.y) / _full_px())


## Screen pixels per tile on the full map.
func _full_px() -> float:
	return _px if _px > 0.0 else pixels_per_tile(minf(_screen.x, _screen.y), _tuning.map_tiles)


static func pixels_per_tile(length: float, tiles: int) -> float:
	return maxf(1.0, roundf(length / maxi(1, tiles)))


func _clamped(at: Vector2) -> Vector2:
	return clamp_center(at, _known(), _screen / _full_px(), edge_room(_safe, _unit) / _full_px())


## What the full map shows (cells of the ground level): everything discovered, on any level.
## Not the world: how large that is stays unknown.
func _known() -> Rect2:
	if _known_for == _painted and _known_area.has_area():
		return _known_area
	var area := Rect2i(Vector2i(_hero_cell()), Vector2i.ONE)
	for depth: int in _images:
		var used := (_images[depth] as Image).get_used_rect()
		if used.has_area():
			area = area.merge(Rect2i(used.position.x, _world.map.ground_rows() - used.end.y, used.size.x, used.size.y))
	_known_for = _painted
	_known_area = Rect2(area)
	return _known_area


## Keeps a [param view]-sized window (cells) around [param at] inside [param area] plus
## [param margin] cells all around; an axis all of it fits on is centered instead.
static func clamp_center(at: Vector2, area: Rect2, view: Vector2, margin: float = 0.0) -> Vector2:
	var c := area.get_center()
	if area.size.x > view.x:
		c.x = clampf(at.x, area.position.x + view.x / 2.0 - margin, area.end.x - view.x / 2.0 + margin)
	if area.size.y > view.y:
		c.y = clampf(at.y, area.position.y + view.y / 2.0 - margin, area.end.y - view.y / 2.0 + margin)
	return c


## Where the hero is, seen from above (cells of the ground level).
func _hero_cell() -> Vector2:
	return _on_plan(Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE)


## A map position on any level -> the spot at ground level right above it.
func _on_plan(cell: Vector2) -> Vector2:
	return cell + Vector2(_world.map.plan_shift(_world.map.depth_at(floori(cell.y))))


## Paints the cells discovered since the last frame.
func _paint() -> void:
	var map := _world.map
	var chart := _world.chart
	if chart.moves != _painted_moves:
		if chart.moves == _painted_moves + 1 and _painted_resets == chart.resets and _painted_map != null and Vector2i(_painted_map.width, _painted_map.height) == Vector2i(map.width, map.height):
			_move_picture(map, chart.moved_by)
		_painted_moves = chart.moves
	if _painted_map != map or _painted_resets != chart.resets:
		_painted_map = map
		_painted_resets = chart.resets
		_painted = 0
		_images.clear()
		_textures.clear()
	if _painted == chart.found.size():
		return
	var rows := map.ground_rows()
	var changed: Dictionary = {}
	# A few at a time while playing: land coming back from storage is a lot at once.
	var to := chart.found.size() if open else mini(chart.found.size(), _painted + PAINT_AT_ONCE)
	for k: int in range(_painted, to):
		var i := chart.found[k]
		var depth := map.depth_at(i / map.width)
		var at := Vector2i(i % map.width, i / map.width) + map.plan_shift(depth)
		if not _images.has(depth):
			_images[depth] = Image.create_empty(map.width, rows, false, Image.FORMAT_RGBA8)
			_textures[depth] = ImageTexture.create_from_image(_images[depth])
		(_images[depth] as Image).set_pixel(at.x, rows - 1 - at.y, _cell_color(map, i, chart.state[i]))
		changed[depth] = true
	_painted = to
	chart.painted = to
	for depth: int in changed:
		(_textures[depth] as ImageTexture).update(_images[depth])


## The map is a window that moved [param by] cells over a larger world: so does its picture.
func _move_picture(map: DungeonMap, by: Vector2i) -> void:
	_painted_map = map
	_painted = 0
	for depth: int in _images:
		var old: Image = _images[depth]
		var image := Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
		image.blit_rect(old, Rect2i(0, 0, map.width, map.height), Vector2i(-by.x, by.y))
		_images[depth] = image
		(_textures[depth] as ImageTexture).update(image)
	center -= Vector2(by)


func _cell_color(map: DungeonMap, i: int, state: int) -> Color:
	var tx := i % map.width
	var ty := i / map.width
	if state == WorldChart.SEEN and map.zone_at(tx, ty) != DungeonMap.ZONE_OUTDOORS:
		if map._solid[i] == 1:
			return DUNGEON_WALL
		var stairwell := map.stairwell_at(tx, ty)
		if stairwell.has_area() and stairwell.grow(-1).has_point(Vector2i(tx, ty)):
			return STAIRS_FLOOR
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
	if _world == null:
		return
	if open and land.visible:
		return
	if open:
		_draw_full()
	elif mini_rect.has_area():
		_draw_mini()


func _draw_mini() -> void:
	var r := mini_rect
	var px := pixels_per_tile(r.size.x, _tuning.minimap_tiles)
	draw_rect(r.grow(_unit), BACK)
	_draw_map(r, _hero_cell(), px, _unit, _world.hero_depth())
	draw_rect(r.grow(_unit * 0.5), FRAME, false, _unit)


func _draw_full() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), BACK)
	var px := _full_px()
	center = _clamped(center)
	_draw_map(Rect2(Vector2.ZERO, _screen), center, px, _unit * 1.5, level)
	_draw_text("MAP", _safe.position + Vector2(_unit, _unit) * 3.0, _unit * 2.0, BORDER)
	if up_button.visible:
		var from := up_button.position
		draw_rect(Rect2(from, down_button.position + down_button.size - from).grow(_unit * 2.0), Color(BACK, 0.85))
		var text := _moments.floor_name(GameWorld.zone_cue(DungeonMap.ZONE_DUNGEON + level))
		var room := down_button.position.x - up_button.position.x - up_button.size.x - _unit * 4.0
		var text_px := minf(_unit, room / PixelText.width(_font, text))
		var size := Vector2(PixelText.width(_font, text), _font.height) * text_px
		var middle := Vector2((up_button.position.x + up_button.size.x + down_button.position.x) / 2.0, up_button.position.y + up_button.size.y / 2.0)
		_draw_text(text, (middle - size / 2.0).round(), text_px, NAME_COLOR)


## A cell position (y up) on screen, in a map drawn into [param view] around [param at].
func _to_screen(cell: Vector2, view: Rect2, at: Vector2, px: float) -> Vector2:
	return (view.get_center() + Vector2(cell.x - at.x, at.y - cell.y) * px).round()


## The discovered part of level [param depth], its zone borders and symbols, clipped to
## [param view].
func _draw_map(view: Rect2, at: Vector2, px: float, icon_px: float, depth: int) -> void:
	var map := _world.map
	var rows := map.ground_rows()
	var corner := _to_screen(Vector2(0, rows), view, at, px)
	var shown := Rect2(corner, Vector2(map.width, rows) * px).intersection(view)
	if shown.has_area() and _textures.has(depth):
		draw_texture_rect_region(_textures[depth], shown, Rect2((shown.position - corner) / px, shown.size / px))
	var borders := map.zone_borders()
	for zone: int in _world.chart.entered:
		if DungeonMap.zone_depth(zone) == depth and _name_of(zone) != "" and borders.has(zone):
			_draw_border(borders[zone], map.plan_shift(depth), view, at, px)
	for s: Stairwell in map.stairs:
		for on_lower: bool in [false, true]:
			var door := s.opening(on_lower)[0]
			if s.depth + (1 if on_lower else 0) == depth and _world.chart.state_at(door.x, door.y) == WorldChart.SEEN:
				# Between its two cells.
				var here := _to_screen(_on_plan(Vector2(door) + Vector2(1.0, 0.5)), view, at, px)
				_draw_icon("stairs_up" if on_lower else "stairs_down", here, icon_px, view)
	if open:
		_draw_names(px)
	for m: WorldChart.BossMark in _world.chart.bosses:
		if map.depth_at(m.cell.y) != depth:
			continue
		var spot := _to_screen(_on_plan(Vector2(m.cell) + Vector2(0.5, 0.5)), view, at, px)
		_draw_icon("boss_beaten" if m.beaten else "boss_alive", spot, icon_px, view)
	if _world.hero_depth() != depth:
		return
	var hero := _to_screen(_hero_cell(), view, at, px)
	if open:
		# A slow ring so you find yourself at a glance.
		var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		draw_arc(hero, icon_px * (4.0 + 8.0 * beat), 0.0, TAU, 32, Color(BORDER, 1.0 - beat), icon_px)
	_draw_icon("hero", hero, icon_px, view)


func _name_of(zone: int) -> String:
	return _moments.title(GameWorld.zone_cue(zone))


## Dashed lines along a zone's outline (see [method DungeonMap.zone_borders]), moved by
## [param shift] cells.
func _draw_border(runs: PackedInt32Array, shift: Vector2i, view: Rect2, at: Vector2, px: float) -> void:
	var thick := maxf(1.0, roundf(_unit * 0.4))
	for k: int in range(0, runs.size(), 4):
		var a := Vector2i(runs[k], runs[k + 1]) + shift
		var b := Vector2i(runs[k + 2], runs[k + 3]) + shift
		# Nothing says where the world ends.
		if a.x == b.x and (a.x <= 0 or a.x >= _world.map.width) or a.y == b.y and (a.y <= 0 or a.y >= _world.map.ground_rows()):
			continue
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
		var text := _name_of(zone)
		if text == "" or DungeonMap.zone_depth(zone) != level:
			continue
		var spot := _world.chart.label_spot(_world.map, zone, text_px * 9.0 / px) + Vector2(_world.map.plan_shift(level))
		var at := _to_screen(spot, Rect2(Vector2.ZERO, _screen), center, px)
		var size := Vector2(PixelText.width(_font, text), _font.height) * text_px
		_draw_text(text, (at - size / 2.0).round(), text_px, NAME_COLOR)


func _draw_text(text: String, at: Vector2, px: float, color: Color) -> void:
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(self, _font, text, at + o * px, px, BACK)
	PixelText.draw(self, _font, text, at, px, color)
