class_name MapView
extends Node2D
## The minimap in the top right corner and the full-screen world map it opens into (tap it;
## drag to look around, pinch to zoom). Both show the same picture, one pixel per tile, painted from what
## [WorldChart] has discovered, with symbols and the hero on top.
##
## They show where the hero is, never two places at once: outside only the surface, with an arch
## at every entrance found; in a dungeon only its inside, with its way out. Each floor is a level
## of its own, drawn where it really is under the ground floor, and the full map's buttons step
## through the levels you have been on, the surface on top. A tap beside the dungeon goes to the
## surface too, and a tap on an arch there to that dungeon.
##
## In a larger world the surface of the full map is [LandMap], a dungeon's ground floor is the
## hall in its hill (part of the land, drawn by itself here), and its other floors are a map of
## their own.

const BACK := Color("#1a1c2c")
const FRAME := Color("#566c86")
const BORDER := Color("#ffcd75")
const NAME_COLOR := Color("#f4f4f4")
const DUNGEON_FLOOR := Color("#5a6988")
const FORT_ROOF := Color("#c0b59c")
const FORT_YARD := Color("#7d766c")
const FORT_WALL := Color("#5b5654")
const FORT_WOOD := Color("#8a5a38")
const DUNGEON_WALL := Color("#94b0c2")
const ARENA_FLOOR := Color("#86576b")
const STAIRS_FLOOR := Color("#b8925a")
## How much brighter each height level is on the map.
## Land under trees.
const WOODS := Color("#25573a")
const LEVEL := 0.1
## Cells painted per frame while playing, at most.
const PAINT_AT_ONCE := 150
## Tiles across the screen's short side: the closest pinching gets, and the closest a map
## of little land opens.
const CLOSEST := 24.0
const OPENING := 96.0

## The surface as a level of the map: above every dungeon's ground floor (0).
const SURFACE := -1
## So near the tracked place (tiles) a boss has no mark of its own.
const BOSS_ROOM := 8.0
## The arrow to a place off the minimap: half its length and width (icon pixels), and its color for each kind of mark.
const ARROW := Vector2(3.5, 3.5)
const OUTLINE := Color("#1a1c2c")
const ARROW_COLORS: Dictionary[String, Color] = {"quest_spot": Color("#ff6b5a"), "quest_turn_in": Color("#5fe36b")}
## How near (HUD pixels) a tap has to be to a symbol or to land that is on the map.
const NEAR := 6.0
## Seconds a notice stays.
const NOTICE := 2.0


## A painted part of the map, one pixel per tile, and where its lower left corner goes.
class Sheet:
	extends RefCounted
	var image: Image
	var texture: ImageTexture
	var corner: Vector2i = Vector2i.ZERO

	func _init(size: Vector2i) -> void:
		image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		texture = ImageTexture.create_from_image(image)

	func put(cell: Vector2i, c: Color) -> void:
		image.set_pixel(cell.x, image.get_height() - 1 - cell.y, c)

	## Is anything painted within [param reach] cells of [param cell] (of the ground plan)?
	func has_near(cell: Vector2, reach: float) -> bool:
		var at := cell - Vector2(corner)
		for y: int in range(floori(at.y - reach), floori(at.y + reach) + 1):
			for x: int in range(floori(at.x - reach), floori(at.x + reach) + 1):
				if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height() and image.get_pixel(x, image.get_height() - 1 - y).a > 0.0:
					return true
		return false

	## The part painted, in cells of the ground plan.
	func area() -> Rect2i:
		var used := image.get_used_rect()
		return Rect2i(corner + Vector2i(used.position.x, image.get_height() - used.end.y), used.size)


## What was painted of one place (the land, or a dungeon), kept while the hero is in another:
## the chart only lists what is new since its window last moved.
class Picture:
	extends RefCounted
	var map: DungeonMap = null
	## Level -> [Sheet]. The levels are laid out like the ground level.
	var sheets: Dictionary = {}
	var painted: int = 0
	var resets: int = -1
	var moves: int = 0


## The full-screen map is open (the game pauses).
var open: bool = false
var close_button: Button
## The map of a larger world, shown instead of the full map while the hero is in one.
var land: LandMap
## The larger world's dungeon whose inside is shown, or was before the surface.
var site: DungeonSite = null
## A dungeon was opened: its floors are in reach of the level buttons.
var _inside: bool = false
## Words on the map for a moment, until then (ms).
var _notice: String = ""
var _notice_end: int = 0
## Charts of dungeons the hero hasn't been in since the game started: site -> [WorldChart].
var _recalled: Dictionary = {}
## The hero wants to go to a place tapped on the debug map: func(tile: Vector2i).
var warp: Callable = Callable()
var _tap_from: Vector2 = Vector2.INF
## Where the minimap is on screen (no area: turned off).
var mini_rect: Rect2 = Rect2()
## Cell (fractional, y up) in the middle of the full map.
var center: Vector2 = Vector2.ZERO

var _world: GameWorld
var _tuning: Tuning
## The level shown on the full map: [constant SURFACE], 0 = ground floor, 1 = B1, ...
var level: int = SURFACE
var up_button: Button
## Turns the debug map on or off, and tells whoever saves that: func().
var debug_button: Button
var debug_changed: Callable = Callable()
## Is there a button for it ([DevTools])?
var with_debug: bool = true
var _menu: WarpMenu
## Switches the larger world's map to whose land is whose, once the hero knows.
var lands_button: Button
var down_button: Button
## Names the zones and floors.
var _moments: Cinematic
var _font: PixelAssets.PixelFont
var _icons: Dictionary = {}
var _colors: Array[Color] = []
## What the map was opened in: the land of a larger world, or not.
var _opened_on_land: bool = false
## Draws the level's name between the buttons, over either map.
var _level_bar: Node2D
## Chart -> [Picture] of the places in this world.
var _pictures: Dictionary = {}
## Site -> [Sheet] of the hall in its hill, and how much of it was seen then.
var _halls: Dictionary = {}
var _halls_seen: Dictionary = {}
var _pictures_land: LandStream = null
## [method _known], and what it was worked out for.
var _known_area: Rect2 = Rect2()
var _known_for: Array = []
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
	for id: String in ["hero", "boss_alive", "boss_beaten", "stairs_up", "stairs_down", "pass", "entrance", "exit", "home", "quest_spot", "quest_turn_in", "quest_offer", "town", "capital", "waypoint"]:
		var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/map/%s.json" % id))
		if sprite == null:
			push_error("Bad map icon %s: %s" % [id, PixelAssets.last_error])
			continue
		_icons[id] = PixelAssets.make_texture(sprite)
	if terrain != null:
		for g: GroundDef in terrain.grounds:
			_colors.append(_average(g.sprites[0]))
	land = LandMap.new(font, _colors, _icons.get("entrance"), _icons.get("pass"))
	land.mark_icons = _icons
	add_child(land)
	_level_bar = Node2D.new()
	_level_bar.draw.connect(_draw_level_bar)
	add_child(_level_bar)
	close_button = _button("CLOSE", ui_scale, close)
	debug_button = _button("DEBUG MAP: OFF", ui_scale, _toggle_debug)
	lands_button = _button("LANDS", ui_scale, func() -> void: land.show_owners(not land.owners))
	up_button = _button("LEVEL UP", ui_scale, func() -> void: show_level(level - 1))
	down_button = _button("LEVEL DOWN", ui_scale, func() -> void: show_level(level + 1))
	_menu = WarpMenu.new(ui_scale)
	add_child(_menu)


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
	debug_button.visible = open and land.visible and with_debug
	debug_button.text = "DEBUG MAP: ON" if tuning.warp_map else "DEBUG MAP: OFF"
	debug_button.reset_size()
	debug_button.position = Vector2(safe.end.x - debug_button.size.x, close_button.position.y + close_button.size.y + unit * 3.0)
	var told := world.land != null and (world.land.atlas.knows_owners or tuning.owners_on_map) and world.land.atlas.plan.has_owners()
	if not told:
		land.show_owners(false)
	lands_button.visible = open and land.visible and told
	lands_button.text = "LANDS: ON" if land.owners else "LANDS: OFF"
	lands_button.reset_size()
	lands_button.position = Vector2(safe.end.x - lands_button.size.x, (debug_button if with_debug else close_button).get_rect().end.y + unit * 3.0)
	# The larger world went away under the open map, or came.
	if open and _opened_on_land != _on_land():
		close()
	# The level buttons sit at the bottom, in reach of a thumb, with the level's name between them.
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
	land.marks.clear()
	land.marks.assign(_marks())
	land.waypoints.assign(world.waypoints.awake.values())
	if land.visible:
		land.refresh(screen, safe, unit, tuning.warp_map, _land_tile(), y - unit * 2.0 if up_button.visible else safe.end.y)
	_level_bar.queue_redraw()
	if _world.land != _pictures_land:
		_pictures_land = _world.land
		_pictures.clear()
		_halls.clear()
		_halls_seen.clear()
		_recalled.clear()
	_paint(_world.map, _world.chart, open)
	if site != null and open and site != _world.below and not site is HomeSite:
		_paint(site.map, _chart_of(site), true)
	queue_redraw()


## Opens the full map where the hero is, with them in the middle.
func show_full() -> void:
	open = true
	close_button.visible = true
	_fingers.clear()
	_notice = ""
	_opened_on_land = _on_land()
	site = _here()
	level = hero_level()
	_inside = level != SURFACE
	center = _hero_cell()
	show_level(level)


## Turns the full map to a tile of the larger world.
func look_at_tile(tile: Vector2i) -> void:
	show_level(SURFACE)
	if land.visible:
		land.center = Vector2(tile)


## The dungeon, fort or house the hero is in, or null.
func _here() -> DungeonSite:
	var here := _world.dungeon_here()
	if here != null or _world.land == null or not _world.map.windowed or _world.hero_zone() == DungeonMap.ZONE_OUTDOORS:
		return here
	var tile := Vector2i((Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE).floor()) + _world.map.origin
	for s: FortSite in _world.map.forts:
		if s.is_inside(tile):
			return s
	return null


## In the open of a larger world, which has its own map ([member land]).
func _on_land() -> bool:
	return _world.land != null and _world.below == null


func _toggle_debug() -> void:
	_tuning.warp_map = not _tuning.warp_map
	_menu.visible = false
	if debug_changed.is_valid():
		debug_changed.call()


## Where the hero is in the larger world; in a dungeon, its entrance.
func _land_tile() -> Vector2:
	if _world.below != null:
		return Vector2(_world.below.front())
	return Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE + Vector2(_world.map.origin)


## The marks on the map: [icon, tile of the world, name, is it where to go]. Where the tracked quest goes
## on, and the neighbor's home (a yellow "?" while they have a quest to give).
func _marks() -> Array[Array]:
	var out: Array[Array] = []
	if _world.land == null:
		return out
	var to := _world.quests.mark(_world)
	var home := _world.mission.known_home(_world)
	if home != null and (to == null or to.place.tile != home.tile):
		out.append(["quest_offer" if _world.mission.offers(_world) else "home", home.tile, home.name, false])
	var cart := _world.mission.known_cart(_world)
	if cart != null:
		out.append(["quest_offer", cart.tile, cart.name, false])
	if to != null:
		out.append(["quest_" + to.kind, to.place.tile, to.place.name, true])
	return out


## The picture of an icon on the map, or null.
func icon(id: String) -> Texture2D:
	return _icons.get(id, null)


## The marks on the minimap. While the one to go to is farther off, an arrow at the edge points there
## instead (David, Dec 24).
func _draw_marks(view: Rect2, at: Vector2, px: float, icon_px: float) -> void:
	for m: Array in _marks():
		var tex := icon(m[0])
		if tex == null:
			continue
		var spot := _to_screen(Vector2((m[1] as Vector2i) - _world.map.origin) + Vector2(0.5, 0.5), view, at, px)
		var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		if view.grow(-maxf(tex.get_width(), tex.get_height()) * icon_px / 2.0 - icon_px).has_point(spot):
			if m[3]:
				draw_arc(spot, icon_px * (3.0 + 3.0 * beat), 0.0, TAU, 24, Color(BORDER, 1.0 - beat), icon_px)
			_draw_icon(m[0], spot, icon_px, view)
		elif m[3]:
			# It nudges outward, so that it catches the eye.
			var room := view.grow(-icon_px * (ARROW.x + 2.0 - sin(beat * PI)))
			var from := _to_screen(_hero_cell(), view, at, px)
			_draw_arrow(edge_point(room, from, spot), (spot - from).angle(), icon_px, ARROW_COLORS.get(m[0], BORDER))


## Where the way from [param from] straight to [param to] leaves [param room].
static func edge_point(room: Rect2, from: Vector2, to: Vector2) -> Vector2:
	var start := from.clamp(room.position, room.end)
	var way := to - start
	var part := 1.0
	for axis: int in 2:
		if way[axis] != 0.0:
			part = minf(part, ((room.end if way[axis] > 0.0 else room.position)[axis] - start[axis]) / way[axis])
	return start + way * part


## An arrowhead around [param at], outlined like the icons.
func _draw_arrow(at: Vector2, angle: float, px: float, color: Color) -> void:
	var turned := Transform2D(angle, at)
	var shape := PackedVector2Array([Vector2(ARROW.x, 0.0), Vector2(-ARROW.x, ARROW.y), Vector2(-ARROW.x * 0.6, 0.0), Vector2(-ARROW.x, -ARROW.y)])
	var points: PackedVector2Array = []
	for corner: Vector2 in shape:
		points.append(turned * (corner * px))
	var around := points.duplicate()
	around.append(points[0])
	around.append(points[1])
	draw_polyline(around, OUTLINE, px * 2.0)
	# Two halves, because of the notch.
	draw_colored_polygon(PackedVector2Array([points[0], points[1], points[2]]), color)
	draw_colored_polygon(PackedVector2Array([points[0], points[2], points[3]]), color)


## The level the hero is on.
func hero_level() -> int:
	return SURFACE if _world.hero_zone() == DungeonMap.ZONE_OUTDOORS else _world.hero_depth()


## The levels in reach on the full map: outside just the surface, until a dungeon is opened.
func highest() -> int:
	return SURFACE if _world.land != null or _world.chart.entered.has(DungeonMap.ZONE_OUTDOORS) else 0


func deepest() -> int:
	if not _inside:
		return SURFACE
	var most := _first_floor()
	for z: int in _chart_of(site).entered:
		if z != DungeonMap.ZONE_OUTDOORS:
			most = maxi(most, DungeonMap.zone_depth(z))
	return most


## The dungeon's highest floor on the map (its hall may be unknown in a world from before it
## was noted).
func _first_floor() -> int:
	return 1 if site != null and not site is HomeSite and not _world.land.atlas.insides.has(site.cell) else 0


## What was discovered of dungeon [param of]; null = of the map the hero is on.
func _chart_of(of: DungeonSite) -> WorldChart:
	if of == null or of is HomeSite:
		return _world.chart
	var chart := _world.chart_of(of)
	if chart != null:
		return chart
	if not _recalled.has(of):
		chart = WorldChart.new()
		chart.recall(of.map)
		_recalled[of] = chart
	return _recalled[of]


## Shows level [param to] of the full map, looking at the same place.
func show_level(to: int) -> void:
	if to == 0 and _inside and _first_floor() > 0:
		to = 1 if level == SURFACE else SURFACE
	level = clampi(to, highest(), deepest())
	var on_land := _world.land != null and level == SURFACE
	if on_land and not land.visible:
		land.roads = _world.land.store.road_lines()
		land.open(_world.land.atlas, _land_tile())
		if site != null:
			land.center = Vector2(site.front())
	land.visible = on_land
	_menu.visible = false


## Shows the inside of a dungeon from its top floor; [param of] is the larger world's (null: the
## only one there is).
func _look_inside(of: DungeonSite) -> void:
	site = of
	_inside = true
	level = _first_floor()
	_paint(_world.map if of == null else of.map, _chart_of(of), true)
	if level > deepest() or _known_inside().size() == 0:
		# Found, but never been in.
		_inside = false
		site = null
		level = SURFACE
		_notice = "YOU HAVEN'T BEEN IN THERE YET"
		_notice_end = Time.get_ticks_msec() + int(NOTICE * 1000.0)
		return
	center = _hero_cell() if _hero_shown() else _known().get_center()
	show_level(level)


## Shows the dungeon planned in [param cell] of the larger world.
func _look_inside_at(cell: Vector2i) -> void:
	_look_inside(_world.land.dungeon_at(cell))


func close() -> void:
	open = false
	close_button.visible = false
	land.visible = false
	up_button.visible = false
	debug_button.visible = false
	lands_button.visible = false
	_menu.visible = false
	down_button.visible = false
	_fingers.clear()


## Dragging pans the full map, two fingers zoom it too.
func handle(event: InputEvent) -> void:
	if _menu.visible:
		# A touch beside the question closes it.
		var beside := event as InputEventScreenTouch
		if beside != null and beside.pressed and not _menu.get_rect().has_point(beside.position):
			_menu.visible = false
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_fingers[touch.index] = touch.position
			var tap := _fingers.size() == 1
			for b: Button in [close_button, debug_button, lands_button, up_button, down_button]:
				tap = tap and not (b.visible and b.get_rect().has_point(touch.position))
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
	if site is HomeSite:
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


## A finger came up at [param at] without having moved the map. An arch on the surface opens the
## map of that dungeon, and there a tap on the way out or beside the dungeon goes back. The debug
## map goes to the place tapped, or asks where to if there is more than one.
func _tap(at: Vector2) -> void:
	if _tap_from.distance_to(at) > _unit * 4.0:
		return
	if not land.visible:
		_tap_picture(at)
		return
	var arch := land.entrance_near(at)
	if not _tuning.warp_map:
		if arch != LandMap.NOWHERE:
			_look_inside_at(arch)
		return
	var places := land.places_at(at)
	if arch != LandMap.NOWHERE:
		var look := LandMap.Destination.new("Map of this dungeon", Vector2i.ZERO)
		look.inside = arch
		places.append(look)
	if places.size() == 1:
		_go(places[0])
	elif places.size() > 1:
		_menu.ask(places, at, _safe.grow(-_unit * 4.0), _go)


func _tap_picture(at: Vector2) -> void:
	var from := (at - _screen / 2.0) / _full_px()
	var cell := center + Vector2(from.x, -from.y)
	var at_door := false
	for door: Vector2 in _doors():
		at_door = at_door or door.distance_to(cell) * _full_px() < _unit * NEAR
	if level == SURFACE:
		if at_door:
			_look_inside(null)
		return
	var sheet := _sheet(level)
	if highest() == SURFACE and (at_door or sheet == null or not sheet.has_near(cell, maxf(1.0, _unit * NEAR / _full_px()))):
		show_level(SURFACE)


## Screenshots: brings [param tile] to the middle and taps it.
func tap_tile(tile: Vector2i) -> void:
	land.center = Vector2(tile)
	refresh(_world, _tuning, _screen, _safe, _unit)
	_tap_from = land._to_screen(Vector2(tile))
	_tap(_tap_from)


func _go(place: LandMap.Destination) -> void:
	if place.inside != LandMap.NOWHERE:
		_look_inside_at(place.inside)
	elif warp.is_valid():
		close()
		warp.call(place.tile)


## Moves the full map by [param pixels] on screen, as far as there is something on it.
func pan(pixels: Vector2) -> void:
	if land.visible:
		land.pan(pixels)
		return
	center = _clamped(center + Vector2(-pixels.x, pixels.y) / _full_px())


## Screen pixels per tile on the full map.
func _full_px() -> float:
	if site is HomeSite and level == 0:
		# A house is small: always as large as fits.
		return maxf(1.0, floorf(fitting_px(site.size() + Vector2i(2, 2), _screen, _safe, _unit)))
	return _px if _px > 0.0 else pixels_per_tile(minf(_screen.x, _screen.y), _tuning.map_tiles)


static func pixels_per_tile(length: float, tiles: int) -> float:
	return maxf(1.0, roundf(length / maxi(1, tiles)))


func _clamped(at: Vector2) -> Vector2:
	return clamp_center(at, _known(), _screen / _full_px(), edge_room(_safe, _unit) / _full_px())


## What the full map shows (cells of the ground level): everything discovered outside, or on any
## level inside. Not the world: how large that is stays unknown.
func _known() -> Rect2:
	var chart := _chart_of(site)
	var now := [chart, _picture(chart).painted, level == SURFACE, _hall_seen(site)]
	if now == _known_for and _known_area.has_area():
		return _known_area
	var parts: Array[Rect2i] = _known_inside()
	if level == SURFACE:
		parts.clear()
		if _picture(chart).sheets.has(SURFACE):
			parts.append((_picture(chart).sheets[SURFACE] as Sheet).area())
	if _hero_shown() or parts.is_empty():
		parts.append(Rect2i(Vector2i(_hero_cell() if _hero_shown() else center), Vector2i.ONE))
	var area := parts[0]
	for part: Rect2i in parts:
		area = area.merge(part)
	_known_for = now
	_known_area = Rect2(area)
	return _known_area


## The parts discovered of the dungeon shown, one per level.
func _known_inside() -> Array[Rect2i]:
	var parts: Array[Rect2i] = []
	var sheets := _picture(_chart_of(site)).sheets
	for depth: int in sheets:
		if depth != SURFACE:
			parts.append((sheets[depth] as Sheet).area())
	if _hall_seen(site) > 0:
		parts.append(_hall(site).area())
	return parts


## Keeps a [param view]-sized window (cells) around [param at] inside [param area] plus
## [param margin] cells all around; an axis all of it fits on is centered instead.
static func clamp_center(at: Vector2, area: Rect2, view: Vector2, margin: float = 0.0) -> Vector2:
	var c := area.get_center()
	if area.size.x > view.x:
		c.x = clampf(at.x, area.position.x + view.x / 2.0 - margin, area.end.x - view.x / 2.0 + margin)
	if area.size.y > view.y:
		c.y = clampf(at.y, area.position.y + view.y / 2.0 - margin, area.end.y - view.y / 2.0 + margin)
	return c


## Is the hero in the place shown (on any level)?
func _hero_shown() -> bool:
	return (level == SURFACE) == (hero_level() == SURFACE) and site == _here()


## Where the hero is, seen from above (cells of the ground level; in a larger world's dungeon
## those of its own map).
func _hero_cell() -> Vector2:
	var at := Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE
	var here := _here()
	if _on_storey():
		return at
	if here is HomeSite:
		return at + Vector2(_world.map.origin)
	if here != null and here != _world.below:
		return at + Vector2(_world.map.origin + here.over_plan())
	return _on_plan(_world.map, at)


## A position on any level of [param map] -> the spot at ground level right above it.
func _on_plan(map: DungeonMap, cell: Vector2) -> Vector2:
	return cell + Vector2(map.plan_shift(map.depth_at(floori(cell.y))))


## Does the minimap show an upper storey of a fort? It is a map of its own. A house has the same one as the full map.
func _on_storey() -> bool:
	return not open and _world.map.fort != null and not _world.map.fort is HomeSite


func _picture(chart: WorldChart) -> Picture:
	if not _pictures.has(chart):
		_pictures[chart] = Picture.new()
	return _pictures[chart]


## Paints the cells of a place discovered since last time, [param all] of them or some.
func _paint(map: DungeonMap, chart: WorldChart, all: bool) -> void:
	var p := _picture(chart)
	if chart.moves != p.moves:
		if chart.moves == p.moves + 1 and p.resets == chart.resets and p.map != null and Vector2i(p.map.width, p.map.height) == Vector2i(map.width, map.height):
			_move_picture(p, map, chart.moved_by)
		p.moves = chart.moves
	if p.map != map or p.resets != chart.resets:
		p.map = map
		p.resets = chart.resets
		p.painted = 0
		p.sheets.clear()
		if chart.moves > 0:
			# Only the land seen last is listed as found.
			var cells := PackedInt32Array()
			for i: int in chart.state.size():
				if chart.state[i] == WorldChart.SEEN:
					cells.append(i)
			_paint_cells(p, chart, cells)
			p.painted = chart.found.size()
			chart.painted = p.painted
	if p.painted == chart.found.size():
		return
	# A few at a time while playing: land coming back from storage is a lot at once.
	var to := chart.found.size() if all else mini(chart.found.size(), p.painted + PAINT_AT_ONCE)
	_paint_cells(p, chart, chart.found.slice(p.painted, to))
	p.painted = to
	chart.painted = to


func _paint_cells(p: Picture, chart: WorldChart, cells: PackedInt32Array) -> void:
	var map := p.map
	var changed: Dictionary = {}
	for i: int in cells:
		var cell := Vector2i(i % map.width, i / map.width)
		var on := _level_of(map, cell)
		if not p.sheets.has(on):
			p.sheets[on] = Sheet.new(Vector2i(map.width, map.ground_rows()))
		(p.sheets[on] as Sheet).put(cell + map.plan_shift(maxi(on, 0)), _cell_color(map, i, chart.state[i]))
		changed[on] = true
	for on: int in changed:
		var sheet: Sheet = p.sheets[on]
		sheet.texture.update(sheet.image)


## The level a cell is drawn on. In a larger world the land's map is all surface: from there
## the halls are rock.
func _level_of(map: DungeonMap, cell: Vector2i) -> int:
	if map.windowed or map.zone_at(cell.x, cell.y) == DungeonMap.ZONE_OUTDOORS:
		return SURFACE
	return map.depth_at(cell.y)


## The map is a window that moved [param by] cells over a larger world: so does its picture.
func _move_picture(p: Picture, map: DungeonMap, by: Vector2i) -> void:
	p.map = map
	p.painted = 0
	for on: int in p.sheets:
		var sheet: Sheet = p.sheets[on]
		var image := Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
		image.blit_rect(sheet.image, Rect2i(0, 0, map.width, map.height), Vector2i(-by.x, by.y))
		sheet.image = image
		sheet.texture.update(image)


## How many cells of the hall of [param of] the hero has seen. A house is known at a glance: 1 downstairs, 2 upstairs.
func _hall_seen(of: DungeonSite) -> int:
	if of is HomeSite:
		return 1 + _world.map.storey
	return 0 if of == null else _world.land.atlas.inside_seen(of.cell)


## The ground floor of a larger world's dungeon: the hall in its hill.
func _hall(of: DungeonSite) -> Sheet:
	var count := _hall_seen(of)
	var area := of.inside()
	if not _halls.has(of) or int(_halls_seen[of]) != count:
		if of is HomeSite:
			_halls[of] = _house(of as HomeSite, _world.map.storey)
			_halls_seen[of] = count
			return _halls[of]
		var sheet := Sheet.new(area.size)
		sheet.corner = area.position + of.over_plan()
		var open_cells := of.open_cells()
		var stairs := of.stairs().rect(false).grow(-1)
		for y: int in area.size.y:
			for x: int in area.size.x:
				var tile := area.position + Vector2i(x, y)
				if not _world.land.atlas.has_seen_inside(of, tile):
					continue
				var c := DUNGEON_WALL
				if open_cells.has(tile - of.corner):
					c = STAIRS_FLOOR if stairs.has_point(tile) else DUNGEON_FLOOR
				sheet.put(Vector2i(x, y), c)
		sheet.texture.update(sheet.image)
		_halls[of] = sheet
		_halls_seen[of] = count
	return _halls[of]


## A storey of a house: its walls, its floor and what stands on it.
static func _house(of: HomeSite, storey: int) -> Sheet:
	var sheet := Sheet.new(of.plan.size)
	sheet.corner = of.corner
	var free := of.plan.walkable(storey)
	for y: int in of.plan.size.y:
		for x: int in of.plan.size.x:
			var c := Vector2i(x, y)
			match of.plan.at(c, storey):
				FortPlan.ROOM, FortPlan.DOOR:
					sheet.put(c, FORT_WOOD if free.has(c) else FORT_WOOD.darkened(0.45))
				FortPlan.STAIRS:
					sheet.put(c, STAIRS_FLOOR)
				FortPlan.WALL, FortPlan.TIMBER, FortPlan.PILLAR:
					sheet.put(c, FORT_ROOF)
	for f: FortFlight in of.plan.flights:
		if storey == f.level or storey == f.level + 1:
			for c: Vector2i in FortPlan._of(f.rect):
				sheet.put(c, STAIRS_FLOOR)
	sheet.texture.update(sheet.image)
	return sheet


## The painted part of level [param on] in the place shown, or null.
func _sheet(on: int) -> Sheet:
	if _on_storey():
		return _picture(_world.chart).sheets.get(SURFACE)
	if on == 0 and site != null:
		return _hall(site) if _hall_seen(site) > 0 else null
	return _picture(_chart_of(site)).sheets.get(on)


func _cell_color(map: DungeonMap, i: int, state: int) -> Color:
	var tx := i % map.width
	var ty := i / map.width
	if state == WorldChart.SEEN and _level_of(map, Vector2i(tx, ty)) != SURFACE:
		if map._solid[i] == 1:
			return DUNGEON_WALL
		var stairwell := map.stairwell_at(tx, ty)
		if stairwell.has_area() and stairwell.grow(-1).has_point(Vector2i(tx, ty)):
			return STAIRS_FLOOR
		return ARENA_FLOOR if map.in_boss_room(tx, ty) else DUNGEON_FLOOR
	if map.ground.is_empty() or _colors.is_empty():
		return DUNGEON_WALL
	var tile := Vector2i(tx, ty) + map.origin
	for site: FortSite in map.forts if map.fort == null else ([map.fort] as Array[FortSite]):
		if site.holds(tile):
			return _fort_color(site.plan, tile - site.corner, map.storey)
	var g := int(map.ground[i])
	var level := int(map.tiers[i])
	if not map.cover_ground.is_empty() and map.cover_ground[i] != DungeonMap.NO_COVER:
		g = int(map.cover_ground[i])
		level = int(map.cover_tiers[i])
	if level == Terrain.HIGH:
		level = 0
	var c := WOODS if not map.crowns.is_empty() and map.crowns[i] == 1 else _colors[g]
	return Color(c * (0.9 + LEVEL * minf(level, 5.0)), 1.0).clamp()


## From outside a fort's rooms stay off the map (see [WorldChart]): only its roofs and its yard.
func _fort_color(plan: FortPlan, c: Vector2i, storey: int) -> Color:
	match plan.at(c, storey):
		FortPlan.OPEN:
			return FORT_YARD if storey == 0 else FORT_ROOF
		FortPlan.PARAPET, FortPlan.CHIMNEY:
			return FORT_WALL
		FortPlan.TIMBER, FortPlan.ROOM, FortPlan.DOOR, FortPlan.PILLAR:
			return FORT_WOOD if storey > 0 else FORT_ROOF
		FortPlan.VOID:
			return FORT_YARD.darkened(0.4)
	return FORT_WALL if storey > 0 else FORT_ROOF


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
	# Always where the hero is.
	site = _here()
	level = SURFACE if _on_storey() else hero_level()
	if site is HomeSite:
		# All of the house, as large as fits.
		var size := Vector2(site.size())
		_draw_map(r, Vector2(site.corner) + size / 2.0, maxf(1.0, floorf(r.size.x / (maxf(size.x, size.y) + 2.0))), _unit)
	else:
		_draw_map(r, _hero_cell(), px, _unit)
	draw_rect(r.grow(_unit * 0.5), FRAME, false, _unit)


func _draw_full() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), BACK)
	var px := _full_px()
	center = _clamped(center)
	_draw_map(Rect2(Vector2.ZERO, _screen), center, px, _unit * 1.5)
	_draw_text("MAP", _safe.position + Vector2(_unit, _unit) * 3.0, _unit * 2.0, BORDER)


## Behind the level buttons, with the level's name between them.
func _draw_level_bar() -> void:
	if open and _notice != "" and Time.get_ticks_msec() < _notice_end:
		var wide := Vector2(PixelText.width(_font, _notice), _font.height) * _unit
		var at := (_screen / 2.0 - wide / 2.0).round()
		_level_bar.draw_rect(Rect2(at, wide).grow(_unit * 4.0), Color(BACK, 0.9))
		_draw_text(_notice, at, _unit, NAME_COLOR, _level_bar)
	if not up_button.visible:
		return
	var from := up_button.position
	_level_bar.draw_rect(Rect2(from, down_button.position + down_button.size - from).grow(_unit * 2.0), Color(BACK, 0.85))
	var text := "SURFACE" if level == SURFACE else _moments.floor_name(GameWorld.zone_cue(DungeonMap.ZONE_DUNGEON + level))
	if site is HomeSite and level == 0 and _world.map.storey > 0:
		text = "UPSTAIRS"
	var room := down_button.position.x - up_button.position.x - up_button.size.x - _unit * 4.0
	var text_px := minf(_unit, room / PixelText.width(_font, text))
	var size := Vector2(PixelText.width(_font, text), _font.height) * text_px
	var middle := Vector2((up_button.position.x + up_button.size.x + down_button.position.x) / 2.0, up_button.position.y + up_button.size.y / 2.0)
	_draw_text(text, (middle - size / 2.0).round(), text_px, NAME_COLOR, _level_bar)


## A cell position (y up) on screen, in a map drawn into [param view] around [param at].
func _to_screen(cell: Vector2, view: Rect2, at: Vector2, px: float) -> Vector2:
	return (view.get_center() + Vector2(cell.x - at.x, at.y - cell.y) * px).round()


## The ways between inside and outside in the place shown (cells of its ground level) that were
## found from the side shown.
func _doors() -> Array[Vector2]:
	var doors: Array[Vector2] = []
	if site is HomeSite:
		if level == 0 and _world.map.storey == 0:
			doors.append(site.mouths()[0].middle() + Vector2(site.corner))
		return doors
	if site != null:
		for mouth: DungeonSite.Mouth in site.mouths() if level == 0 else [] as Array[DungeonSite.Mouth]:
			if _world.land.atlas.has_seen_inside(site, site.corner + mouth.cells(1)[0]):
				doors.append(mouth.middle() + Vector2(site.corner + site.over_plan()))
		return doors
	var map := _world.map
	if level > 0 or map.inside_arrival == Vector2.ZERO:
		return doors
	var side := Vector2i(((map.arrival if level == SURFACE else map.inside_arrival) / GridPhysics.TILE).floor())
	if _world.chart.state_at(side.x, side.y) != WorldChart.SEEN:
		return doors
	doors.append((map.arrival + map.inside_arrival) / 2.0 / GridPhysics.TILE)
	return doors


## The discovered part of the level shown and its symbols, clipped to [param view].
func _draw_map(view: Rect2, at: Vector2, px: float, icon_px: float) -> void:
	var sheet := _sheet(level)
	if sheet != null:
		var size := Vector2(sheet.image.get_size())
		var corner := _to_screen(Vector2(sheet.corner) + Vector2(0.0, size.y), view, at, px)
		var shown := Rect2(corner, size * px).intersection(view)
		if shown.has_area():
			draw_texture_rect_region(sheet.texture, shown, Rect2((shown.position - corner) / px, shown.size / px))
	if level == SURFACE:
		_draw_entrances(view, at, px, icon_px)
		if _world.map.windowed:
			for tile: Vector2i in _world.waypoints.awake.values():
				_draw_icon("waypoint", _to_screen(Vector2(tile - _world.map.origin) + Vector2(0.5, 0.5), view, at, px), icon_px, view)
		if _world.map.windowed and not open:
			_draw_marks(view, at, px, icon_px)
	else:
		_draw_stairs(view, at, px, icon_px)
	for door: Vector2 in _doors():
		_draw_icon("entrance" if level == SURFACE else "exit", _to_screen(door, view, at, px), icon_px, view)
	if open:
		_draw_names(px)
	var chart := _chart_of(site)
	var map := _picture(chart).map
	var goal := _world.quests.mark(_world) if level == SURFACE and _world.map.windowed else null
	for m: WorldChart.BossMark in chart.bosses:
		# The mark of the tracked quest isn't covered by a boss standing there.
		if goal != null and Vector2(goal.place.tile - _world.map.origin - m.cell).length() < BOSS_ROOM:
			continue
		if _level_of(map, m.cell) == level:
			var spot := _to_screen(_on_plan(map, Vector2(m.cell) + Vector2(0.5, 0.5)), view, at, px)
			_draw_icon("boss_beaten" if m.beaten else "boss_alive", spot, icon_px, view)
	if not _hero_shown() or hero_level() != level:
		return
	var hero := _to_screen(_hero_cell(), view, at, px)
	if open:
		# A slow ring so you find yourself at a glance.
		var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		draw_arc(hero, icon_px * (4.0 + 8.0 * beat), 0.0, TAU, 32, Color(BORDER, 1.0 - beat), icon_px)
	_draw_icon("hero", hero, icon_px, view)


## Arches at the dungeons found on the part of a larger world around the hero.
func _draw_entrances(view: Rect2, at: Vector2, px: float, icon_px: float) -> void:
	for s: Stairwell in _world.map.stairs:
		if s.site != null and _world.map.windowed and _world.land.atlas.entrances.has(s.site.cell):
			for mouth: DungeonSite.Mouth in s.site.mouths():
				if (_world.land.atlas.entrances[s.site.cell] as Array).has(s.site.front_of(mouth)):
					var middle := mouth.middle() + Vector2(s.site.corner - _world.map.origin)
					_draw_icon("entrance", _to_screen(middle, view, at, px), icon_px, view)


## Arrows at the stairs seen on the level shown.
func _draw_stairs(view: Rect2, at: Vector2, px: float, icon_px: float) -> void:
	if site is HomeSite:
		for f: FortFlight in (site as HomeSite).plan.flights:
			if _world.map.storey == f.level or _world.map.storey == f.level + 1:
				var middle := Vector2(site.corner + f.rect.position) + Vector2(f.rect.size) / 2.0
				_draw_icon("stairs_up" if _world.map.storey == f.level else "stairs_down", _to_screen(middle, view, at, px), icon_px, view)
		return
	if site != null and level == 0:
		var top := site.stairs().opening(false)[0]
		if _world.land.atlas.has_seen_inside(site, top):
			_draw_icon("stairs_down", _to_screen(Vector2(top + site.over_plan()) + Vector2(1.0, 0.5), view, at, px), icon_px, view)
		return
	var chart := _chart_of(site)
	var map := _picture(chart).map
	for s: Stairwell in map.stairs:
		for on_lower: bool in [false, true]:
			var door := s.opening(on_lower)[0]
			if s.depth + (1 if on_lower else 0) == level and chart.state_at(door.x, door.y) == WorldChart.SEEN:
				# Between its two cells.
				var here := _to_screen(_on_plan(map, Vector2(door) + Vector2(1.0, 0.5)), view, at, px)
				_draw_icon("stairs_up" if on_lower else "stairs_down", here, icon_px, view)


func _name_of(zone: int) -> String:
	var called := _world.land.store.names.of(site.cell) if site != null and _world.land != null and zone != DungeonMap.ZONE_OUTDOORS else ""
	return called if called != "" else _moments.title(GameWorld.zone_cue(zone))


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
	var chart := _chart_of(site)
	var map := _picture(chart).map
	if map.windowed:
		return
	for zone: int in chart.entered:
		var text := _name_of(zone)
		var on := SURFACE if zone == DungeonMap.ZONE_OUTDOORS else DungeonMap.zone_depth(zone)
		if text == "" or on != level:
			continue
		var spot := chart.label_spot(map, zone, text_px * 9.0 / px) + Vector2(map.plan_shift(maxi(on, 0)))
		var at := _to_screen(spot, Rect2(Vector2.ZERO, _screen), center, px)
		var size := Vector2(PixelText.width(_font, text), _font.height) * text_px
		_draw_text(text, (at - size / 2.0).round(), text_px, NAME_COLOR)


func _draw_text(text: String, at: Vector2, px: float, color: Color, on: CanvasItem = self) -> void:
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(on, _font, text, at + o * px, px, BACK)
	PixelText.draw(on, _font, text, at, px, color)
