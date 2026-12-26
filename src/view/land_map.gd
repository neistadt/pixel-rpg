class_name LandMap
extends Node2D
## The map of a larger world: what the hero has seen of it ([WorldAtlas]), and the names of the
## zones they have been in, with as much of their borders as was seen. All else stays hidden.
## With the debug map on (its button, for testing) the whole plan shows through, and a tap goes
## there.

const DIM := Color(0.55, 0.55, 0.62)
## The names of dungeons and forts show once a cell of the plan is this large (font px).
const PLACES_FROM := 5.0
## Marks this close to a tap (HUD pixels) are meant by it.
const NEAR := 7.0
## On the debug map zone names show from this much closer than all of it at once.
const NAMES_FROM := 1.5
## How much of a color is whose land it is.
const OWNED := 0.7
## The same where the hero hasn't been: only that somebody lives there.
const HEARSAY := 0.22
const ROAD := Color("#DDBB82")
## The map reaches at least this far around a mark (tiles).
const MARK_ROOM := 24.0
## No dungeon there (see [method entrance_near]).
const NOWHERE := Vector2i(-1, -1)


## Somewhere to go to on the debug map.
class Destination:
	extends RefCounted
	var name: String
	## In the world. Where a dungeon was planned stands for its entrance.
	var tile: Vector2i
	## Not a place to go to, but the dungeon (its plan cell) whose map to show.
	var inside: Vector2i = NOWHERE
	## Screen pixels from the finger.
	var far: float = 0.0

	func _init(title: String, at: Vector2i) -> void:
		name = title
		tile = at

## Tile (fractional, y up) in the middle of the screen.
var center: Vector2 = Vector2.ZERO
## Screen pixels per tile; 0 = whatever shows all there is to see.
var px: float = 0.0
## Marks on the map: [icon, tile, name, is it where to go], and the icons by id.
var marks: Array[Array] = []
var mark_icons: Dictionary = {}
## The waypoints the hero woke (tiles).
var waypoints: Array[Vector2i] = []
var _font: PixelAssets.PixelFont
## Ground index -> its color on the map.
var _colors: Array[Color] = []
## Marks a dungeon's entrance.
var _entrance: Texture2D = null
## Marks a way through the rock around mountains.
var _pass: Texture2D = null
var _def: WorldDef
var _names: PlaceNames = null
var _atlas: WorldAtlas = null
var _image: Image = null
var _texture: ImageTexture = null
var _painted: int = 0
## Shows whose land the seen part is, instead of how it looks ([method show_owners]).
var owners: bool = false
## The peoples ("" = nobody) whose land was seen.
var _owners_seen: Dictionary[String, bool] = {}
## What the hero was told of each people's land ([method _hear_of_lands]): its outline (cells, y up), the middle of it (cell),
## how far it reaches (cells), and a picture of it all, one pixel per cell. No more than that: what is there is for the hero to find.
var _lands: Dictionary[String, PackedVector2Array] = {}
var _land_middles: Dictionary[String, Vector2] = {}
var _lands_reach: Rect2 = Rect2()
var _lands_texture: ImageTexture = null
## All roads (pairs of points in tiles), and those the hero has seen.
var roads: PackedVector2Array = PackedVector2Array()
var _seen_roads: PackedVector2Array = PackedVector2Array()
## The whole plan, made the first time the debug map is shown.
var _plan_texture: ImageTexture = null
## The part of [member _outlines] the hero has seen.
var _seen_lines: PackedVector2Array = PackedVector2Array()
## Zone -> how many spots of it were seen, and all their tiles added up.
var _seen_count: Dictionary = {}
## Where names were drawn this time: none goes over another.
var _named: Array[Rect2] = []
var _seen_sum: Dictionary = {}
## Outlines (cells, y up) of the zones in [member _outlined].
var _outlines: PackedVector2Array = PackedVector2Array()
var _outlined: int = -1
## The land and zones to show (tiles): the map can be looked around in as far as this.
var _shown: Rect2 = Rect2()
var _screen: Vector2 = Vector2.ONE
var _safe: Rect2 = Rect2()
var _unit: float = 1.0
var _bottom: float = 0.0
var _warp: bool = false
var _hero: Vector2 = Vector2.ZERO


func _init(font: PixelAssets.PixelFont, colors: Array[Color], entrance: Texture2D = null, through: Texture2D = null) -> void:
	_pass = through
	_entrance = entrance
	_font = font
	_colors = colors
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false


## Shows what [param atlas] knows with the hero ([param tile]) in the middle.
func open(atlas: WorldAtlas, tile: Vector2) -> void:
	picture(atlas)
	if atlas.visited.size() != _outlined:
		_outlines = outlines(atlas.plan, atlas.visited)
		_outlined = atlas.visited.size()
	_seen_lines = seen_part(_outlines, atlas)
	_seen_roads.clear()
	for k: int in range(0, roads.size(), 2):
		if atlas.has_seen(Vector2i(((roads[k] + roads[k + 1]) / 2.0).floor())):
			_seen_roads.append_array([roads[k], roads[k + 1]])
	_hero = tile
	center = tile
	visible = true


## The land seen so far, one pixel per spot of [param atlas] and north up ([method pixel_of]).
func picture(atlas: WorldAtlas) -> Texture2D:
	if atlas != _atlas:
		_atlas = atlas
		_names = null
		_image = Image.create_empty(atlas.size, atlas.size, false, Image.FORMAT_RGBA8)
		_texture = ImageTexture.create_from_image(_image)
		_plan_texture = null
		_lands_texture = null
		_outlined = -1
		_seen_count.clear()
		_seen_sum.clear()
		_owners_seen.clear()
		# Only where something is known: a large world has a million spots.
		for i: int in _seen_spots():
			_count(i)
			_paint(i)
		_painted = atlas.news.size()
	for k: int in range(_painted, atlas.news.size()):
		_count(atlas.news[k])
		_paint(atlas.news[k])
	_painted = atlas.news.size()
	_texture.update(_image)
	return _texture


## Where a tile of the world is on [method picture].
static func pixel_of(atlas: WorldAtlas, tile: Vector2) -> Vector2:
	var spot := tile / WorldAtlas.SPOT + Vector2.ONE * WorldAtlas.MARGIN
	return Vector2(spot.x, atlas.size - spot.y)


## Colors the land seen by whose it is, or back to how it looks.
func show_owners(on: bool) -> void:
	if on == owners:
		return
	owners = on
	if _atlas != null:
		for i: int in _seen_spots():
			_paint(i)
		_texture.update(_image)


## Where everybody lives, as told to the hero (David, Dec 25: outlines, no details).
func _hear_of_lands() -> void:
	var plan := _atlas.plan
	_lands.clear()
	_land_middles.clear()
	_lands_reach = Rect2()
	var image := Image.create_empty(plan.size, plan.size, false, Image.FORMAT_RGBA8)
	for who: WorldDef.People in _world_def().peoples:
		var theirs := {}
		var sum := Vector2.ZERO
		var cells := 0
		for id: int in plan.zones.size():
			if plan.zones[id].people == who.id:
				theirs[id] = true
		if theirs.is_empty():
			continue
		for i: int in plan.zone.size():
			if theirs.has(plan.zone[i]):
				var c := plan.cell_at(i)
				image.set_pixel(c.x, plan.size - 1 - c.y, Color(who.color, HEARSAY))
				sum += Vector2(c)
				cells += 1
				var at := Rect2(Vector2(c), Vector2.ONE)
				_lands_reach = at if _lands_reach.size == Vector2.ZERO else _lands_reach.merge(at)
		_lands[who.id] = outlines(plan, theirs, true)
		# In the middle of the zone nearest to the middle of it all, so that it is on their land.
		var middle := sum / cells
		var best := Vector2.INF
		for id: int in theirs:
			if Vector2(plan.zones[id].center).distance_to(middle) < best.distance_to(middle):
				best = Vector2(plan.zones[id].center)
		_land_middles[who.id] = best
	_lands_texture = ImageTexture.create_from_image(image)


func _seen_spots() -> PackedInt32Array:
	var out := PackedInt32Array()
	var first := _atlas.known.position / WorldAtlas.SPOT + Vector2i.ONE * WorldAtlas.MARGIN
	for y: int in range(first.y, first.y + _atlas.known.size.y / WorldAtlas.SPOT):
		for i: int in range(y * _atlas.size + first.x, y * _atlas.size + first.x + _atlas.known.size.x / WorldAtlas.SPOT):
			if _atlas.spots[i] != 0:
				out.append(i)
	return out


## [param bottom]: how far down the screen is free of buttons.
func refresh(screen: Vector2, safe: Rect2, unit: float, warp: bool, tile: Vector2, bottom: float) -> void:
	if not visible:
		return
	_screen = screen
	_safe = safe
	_unit = unit
	_bottom = bottom
	_warp = warp
	_hero = tile
	if _warp and _plan_texture == null:
		_plan_texture = ImageTexture.create_from_image(WorldPreview.paint(_world_def(), _atlas.plan, WorldPreview.LAND))
	_shown = Rect2(0.0, 0.0, _tiles(), _tiles()) if _warp else Rect2(_atlas.known)
	if owners:
		if _lands_texture == null:
			_hear_of_lands()
		_shown = _shown.merge(Rect2(_lands_reach.position * _atlas.plan.cell_tiles, _lands_reach.size * _atlas.plan.cell_tiles))
	for m: Array in marks:
		_shown = _shown.merge(Rect2(Vector2(m[1] as Vector2i), Vector2.ONE).grow(MARK_ROOM))
	center = _clamped(center)
	queue_redraw()


func pan(pixels: Vector2) -> void:
	center = _clamped(center + Vector2(-pixels.x, pixels.y) / _px())


## Makes everything [param by] times larger, keeping what is at [param point] there.
func zoom_at(point: Vector2, by: float) -> void:
	var least := _all_px()
	var next := clampf(_px() * by, least, maxf(least, minf(_screen.x, _screen.y) / MapView.CLOSEST))
	center = MapView.zoomed_center(center, point - _screen / 2.0, _px(), next)
	px = next
	center = _clamped(center)


## The world tile at a point on the screen.
func tile_at(point: Vector2) -> Vector2i:
	var from := (point - _screen / 2.0) / _px()
	return Vector2i((center + Vector2(from.x, -from.y)).floor())


## Where a tap at [param point] can take the hero: that spot first, then every feature of its
## zone and whatever is marked close to the finger, nearest first.
func places_at(point: Vector2) -> Array[Destination]:
	var plan := _atlas.plan
	var tile := tile_at(point)
	var zone := plan.zone_at(Vector2i((Vector2(tile) / plan.cell_tiles).floor()))
	var marked: Array[Destination] = []
	for f: WorldPlan.Placed in plan.features:
		var place := Destination.new(_feature_name(f), plan.tile_of(f.cell))
		place.far = INF
		for at: Vector2i in _atlas.entrances.get(f.cell, [place.tile]):
			place.far = minf(place.far, _to_screen(Vector2(at)).distance_to(point))
		if f.zone == zone or place.far < _unit * NEAR:
			marked.append(place)
	for p: Vector2i in plan.passes:
		var place := Destination.new("Mountain pass", plan.pass_tile(p))
		place.far = _to_screen(Vector2(place.tile)).distance_to(point)
		if place.far < _unit * NEAR:
			marked.append(place)
	marked.sort_custom(func(x: Destination, y: Destination) -> bool: return x.far < y.far)
	var places: Array[Destination] = []
	if zone != WorldPlan.NO_ZONE:
		places.append(Destination.new("Here in " + plan.zones[zone].name, tile))
	# More of a kind are told apart by a number.
	var count: Dictionary = {}
	for place: Destination in marked:
		count[place.name] = int(count.get(place.name, 0)) + 1
	var given: Dictionary = {}
	for place: Destination in marked:
		var kind := place.name
		if int(count[kind]) > 1:
			given[kind] = int(given.get(kind, 0)) + 1
			place.name = "%s %d" % [kind, int(given[kind])]
	places.append_array(marked)
	return places


## The plan cell of the dungeon whose arch is at [param point], or [constant NOWHERE].
func entrance_near(point: Vector2) -> Vector2i:
	var best := NOWHERE
	var least := _unit * NEAR
	for cell: Vector2i in _atlas.entrances:
		for at: Vector2i in _atlas.entrances[cell]:
			var far := _to_screen(Vector2(at)).distance_to(point)
			if far < least:
				least = far
				best = cell
	return best


func _feature_name(f: WorldPlan.Placed) -> String:
	var def := _world_def().feature(f.feature)
	var kind := def.name if def != null else f.feature
	var called := _place_names().of(f.cell)
	return kind if called == "" else "%s, %s" % [called, kind.to_lower()]


func _place_names() -> PlaceNames:
	if _names == null:
		_names = PlaceNames.new(_world_def(), _atlas.plan)
	return _names


func _world_def() -> WorldDef:
	if _def == null:
		_def = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	return _def


## The lines (pairs of points, in cells, y up) around each of [param zones], except along the
## rim of the world: nothing says where that is. As [param one] piece only around all of them together.
static func outlines(plan: WorldPlan, zones: Dictionary, one: bool = false) -> PackedVector2Array:
	var lines := PackedVector2Array()
	for y: int in plan.size:
		for x: int in plan.size:
			var z := plan.zone[y * plan.size + x]
			if not zones.has(z):
				continue
			# Between two visited zones one line is enough.
			for side: Vector2i in LandMaker.SIDES:
				var other := plan.zone_at(Vector2i(x, y) + side)
				if other == WorldPlan.NO_ZONE and plan.is_rim(Vector2i(x, y) + side):
					continue
				if other == z or (zones.has(other) and (one or side.x < 0 or side.y < 0)):
					continue
				var a := Vector2(x + maxi(side.x, 0), y + maxi(side.y, 0))
				lines.append(a)
				lines.append(a + Vector2(absi(side.y), absi(side.x)))
	return lines


## The stretches of [param lines] beside land the hero has seen, on either side.
static func seen_part(lines: PackedVector2Array, atlas: WorldAtlas) -> PackedVector2Array:
	var out := PackedVector2Array()
	var pieces := atlas.plan.cell_tiles / WorldAtlas.SPOT
	for k: int in range(0, lines.size(), 2):
		var along := (lines[k + 1] - lines[k]) / pieces
		# To the middle of the spots left and right of the line.
		var beside := Vector2(along.y, along.x) / 2.0
		for piece: int in pieces:
			var from := lines[k] + along * piece
			var middle := from + along / 2.0
			for side: Vector2 in [middle + beside, middle - beside]:
				if atlas.has_seen(Vector2i((side * atlas.plan.cell_tiles).floor())):
					out.append(from)
					out.append(from + along)
					break
	return out


func _tiles() -> float:
	return float(_atlas.plan.size * _atlas.plan.cell_tiles)


func _px() -> float:
	return maxf(px, _all_px()) if px > 0.0 else _all_px()


## Screen pixels per tile that show everything there is (but no closer than
## [constant MapView.OPENING] tiles across when that is little).
func _all_px() -> float:
	return MapView.fitting_px(_shown.size, _screen, _safe, _unit)


func _clamped(at: Vector2) -> Vector2:
	return MapView.clamp_center(at, _shown, _screen / _px(), MapView.edge_room(_safe, _unit) / _px())


func _zone_of(i: int) -> int:
	return _atlas.plan.zone_at(Vector2i((Vector2(_atlas.tile_of(i)) / _atlas.plan.cell_tiles).floor()))


func _count(i: int) -> void:
	var zone := _zone_of(i)
	_seen_count[zone] = int(_seen_count.get(zone, 0)) + 1
	_seen_sum[zone] = (_seen_sum.get(zone, Vector2.ZERO) as Vector2) + Vector2(_atlas.tile_of(i))
	if zone != WorldPlan.NO_ZONE:
		_owners_seen[_atlas.plan.zones[zone].people] = true


func _owner_color(id: String) -> Color:
	var who := _world_def().people(id)
	return who.color if who != null else WorldPreview.FREE


func _paint(i: int) -> void:
	var spot := _atlas.spots[i]
	var g := WorldAtlas.ground_of(spot)
	var c := MapView.WOODS if g == WorldAtlas.WOODS else _colors[g] if g < _colors.size() else DIM
	c = Color(c * (0.9 + MapView.LEVEL * 0.7 * WorldAtlas.level_of(spot)), 1.0).clamp()
	if owners:
		var zone := _zone_of(i)
		if zone != WorldPlan.NO_ZONE:
			c = c.lerp(_owner_color(_atlas.plan.zones[zone].people), OWNED)
	_image.set_pixel(i % _atlas.size, _atlas.size - 1 - i / _atlas.size, c)


func _to_screen(tile: Vector2) -> Vector2:
	return _screen / 2.0 + Vector2(tile.x - center.x, center.y - tile.y) * _px()


func _draw() -> void:
	if _atlas == null:
		return
	draw_rect(Rect2(Vector2.ZERO, _screen), MapView.BACK)
	var plan := _atlas.plan
	var world := Rect2(_to_screen(Vector2(0.0, _tiles())), Vector2.ONE * _tiles() * _px())
	if _warp:
		draw_texture_rect(_plan_texture, world, false, DIM)
	if owners and _lands_texture != null:
		draw_texture_rect(_lands_texture, world, false)
	# The picture reaches past the world's edges.
	draw_texture_rect(_texture, world.grow(WorldAtlas.MARGIN * WorldAtlas.SPOT * _px()), false)
	var cell := float(plan.cell_tiles)
	var borders := _outlines if _warp else _seen_lines
	if not borders.is_empty():
		var lines := PackedVector2Array()
		for p: Vector2 in borders:
			lines.append(_to_screen(p * cell))
		draw_multiline(lines, MapView.BORDER, maxf(1.0, _unit * 0.5))
	if not _seen_roads.is_empty():
		var lines := PackedVector2Array()
		for p: Vector2 in _seen_roads:
			lines.append(_to_screen(p))
		draw_multiline(lines, ROAD, maxf(_unit * 0.75, _px() * 2.0))
	if owners:
		for id: String in _lands:
			var lines := PackedVector2Array()
			for p: Vector2 in _lands[id]:
				lines.append(_to_screen(p * cell))
			draw_multiline(lines, _owner_color(id).lightened(0.25), maxf(1.0, _unit))
	if _warp:
		for f: WorldPlan.Placed in plan.features:
			if not _atlas.entrances.has(f.cell) and not _atlas.towns.has(f.cell):
				_marker(_to_screen(Vector2(plan.tile_of(f.cell))), WorldPreview.TOWN if f.name != "" else WorldPreview.FEATURE)
	for p: Vector2i in plan.passes:
		if _warp or _atlas.has_seen(plan.pass_tile(p)):
			_icon(_pass, plan.pass_tile(p))
	for found: Array in _atlas.entrances.values():
		for at: Vector2i in found:
			_icon(_entrance, at)
	for at: Vector2i in waypoints:
		if _town_at(at) == null:
			_icon(mark_icons.get("waypoint", null), at)
	_named.clear()
	for m: Array in marks:
		_draw_mark(m)
	for f: WorldPlan.Placed in plan.features:
		if _atlas.towns.has(f.cell):
			_draw_town(f)
	if owners:
		for id: String in _land_middles:
			_draw_people(id)
	for id: int in plan.zones.size():
		if (_warp or _atlas.visited.has(id)) and _name_fits(id):
			_name(plan, id, MapView.BORDER if _atlas.visited.has(id) else WorldPreview.TEXT.darkened(0.25))
	if not owners and _px() * cell >= PLACES_FROM * _unit:
		for f: WorldPlan.Placed in plan.features:
			if _atlas.entrances.has(f.cell):
				_name_below(_place_names().of(f.cell), Vector2((_atlas.entrances[f.cell] as Array)[0]), MapView.BORDER)
	var hero := _to_screen(_hero)
	var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
	draw_arc(hero, _unit * (4.0 + 8.0 * beat), 0.0, TAU, 32, Color(MapView.BORDER, 1.0 - beat), _unit)
	_marker(hero, WorldPreview.TEXT)
	_text("MAP", _safe.position + Vector2(_unit, _unit) * 3.0, _unit * 2.0, MapView.BORDER)
	if owners:
		_draw_owners()
	if _warp:
		_text("TAP A PLACE TO GO THERE", Vector2(_safe.position.x + _unit * 3.0, _bottom - _unit * 12.0), _unit, WorldPreview.TEXT)


## Who lives there, in the middle of their land.
func _draw_people(id: String) -> void:
	var title := _world_def().people(id).name.to_upper()
	var wide := PixelText.width(_font, title) * _unit
	var at := _to_screen(_land_middles[id] * _atlas.plan.cell_tiles) - Vector2(wide / 2.0, 4.0 * _unit)
	var room := Rect2(at, Vector2(wide, 9.0 * _unit))
	if _named.any(func(other: Rect2) -> bool: return other.intersects(room)):
		return
	_named.append(room)
	_text(title, at.round(), _unit, _owner_color(id).lightened(0.55))


## Which color is whose: every people the hero was told of, and nobody's land once some was seen.
func _draw_owners() -> void:
	var at := _safe.position + Vector2(3.0, 24.0) * _unit
	for id: String in _world_def().peoples.map(func(p: WorldDef.People) -> String: return p.id) + [""]:
		if not _owners_seen.has(id) and not _lands.has(id):
			continue
		_marker(at + Vector2(3.0, 3.5) * _unit, _owner_color(id))
		var who := _world_def().people(id)
		_text(who.name.to_upper() if who != null else "NOBODY'S", at + Vector2(10.0, 0.0) * _unit, _unit, WorldPreview.TEXT)
		at.y += 11.0 * _unit


## Zone names come in when zoomed in far enough that they don't cover the map.
func _name_fits(id: int) -> bool:
	if _warp and _px() < _all_px() * NAMES_FROM:
		return false
	var wide := 0
	for word: String in _atlas.plan.zones[id].name.split(" "):
		wide = maxi(wide, PixelText.width(_font, word))
	var across := float(_atlas.plan.zone_width_tiles(id))
	if not _warp:
		across = sqrt(float(_seen_count.get(id, 0))) * WorldAtlas.SPOT
	return wide * _unit <= across * _px()


## Where a zone's name goes (tile): amid what was seen of it, as its real middle would tell
## how far it goes on.
func _name_spot(id: int) -> Vector2:
	if _warp or not _seen_count.has(id):
		return Vector2(_atlas.plan.tile_of(_atlas.plan.zones[id].center))
	return (_seen_sum[id] as Vector2) / int(_seen_count[id])


func _name(plan: WorldPlan, id: int, color: Color) -> void:
	var z := plan.zones[id]
	var words := z.name.split(" ")
	var at := _to_screen(_name_spot(id))
	var room := Rect2(at, Vector2.ZERO)
	for word: String in words:
		var half := PixelText.width(_font, word) * _unit / 2.0
		room = room.merge(Rect2(at.x - half, at.y - words.size() * 4.5 * _unit, half * 2.0, words.size() * 9.0 * _unit))
	for other: Rect2 in _named:
		if other.intersects(room):
			return
	_named.append(room)
	for k: int in words.size():
		var wide := PixelText.width(_font, words[k]) * _unit
		_text(words[k], (at + Vector2(-wide / 2.0, (k - words.size() / 2.0) * 9.0 * _unit)).round(), _unit, color)


## The town around [param tile] if the hero has been in it, else null.
func _town_at(tile: Vector2i) -> WorldPlan.Placed:
	for f: WorldPlan.Placed in _atlas.plan.features:
		if _atlas.towns.has(f.cell) and _atlas.plan.site_of(f).has_point(tile):
			return f
	return null


## A town the hero has been in: its icon, with the gem beside it once its waypoint is awake, and its name
## below unless another one is there.
func _draw_town(f: WorldPlan.Placed) -> void:
	var tile := _atlas.plan.tile_of(f.cell)
	var icon: Texture2D = mark_icons.get(f.feature, null)
	_icon(icon, tile)
	var gem: Texture2D = mark_icons.get("waypoint", null)
	if icon != null and gem != null and waypoints.any(func(at: Vector2i) -> bool: return _town_at(at) == f):
		_icon(gem, tile, (icon.get_width() + gem.get_width()) / 2.0 + 1.0)
	_name_below(f.name, Vector2(tile), WorldPreview.TEXT)


## The name of what is at [param tile] below its icon, unless another one is there.
func _name_below(called: String, tile: Vector2, color: Color) -> void:
	var wide := PixelText.width(_font, called) * _unit
	var room := Rect2(_to_screen(tile) + Vector2(-wide / 2.0, 7.0 * _unit), Vector2(wide, 9.0 * _unit))
	if called == "" or _named.any(func(other: Rect2) -> bool: return other.intersects(room)):
		return
	_named.append(room)
	_text(called, room.position.round(), _unit, color)


func _draw_mark(m: Array) -> void:
	var at := _to_screen(Vector2(m[1] as Vector2i))
	if bool(m[3]):
		var beat := fmod(Time.get_ticks_msec() / 1000.0 + 0.8, 1.6) / 1.6
		draw_arc(at, _unit * (5.0 + 7.0 * beat), 0.0, TAU, 32, Color(MapView.BORDER, 1.0 - beat), _unit)
	_icon(mark_icons.get(m[0], null), m[1])
	var wide := PixelText.width(_font, str(m[2])) * _unit
	var room := Rect2(at + Vector2(-wide / 2.0, 7.0 * _unit), Vector2(wide, 9.0 * _unit))
	_named.append(room)
	_text(str(m[2]), room.position.round(), _unit, MapView.BORDER)


## [param aside]: so many of its pixels to the right.
func _icon(icon: Texture2D, tile: Vector2i, aside: float = 0.0) -> void:
	if icon == null:
		return
	var size := icon.get_size() * _unit
	draw_texture_rect(icon, Rect2((_to_screen(Vector2(tile)) + Vector2(aside * _unit, 0.0) - size / 2.0).round(), size), false)


func _marker(at: Vector2, color: Color) -> void:
	var half := _unit * 1.5
	draw_rect(Rect2(at - Vector2.ONE * (half + _unit), Vector2.ONE * (half + _unit) * 2.0), MapView.BACK)
	draw_rect(Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0), color)


func _text(text: String, at: Vector2, px: float, color: Color) -> void:
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(self, _font, text, at + o * px, px, MapView.BACK)
	PixelText.draw(self, _font, text, at, px, color)
