class_name LandMap
extends Node2D
## The map of a larger world: what the hero has seen of it ([WorldAtlas]), and the outlines and
## names of the zones they have been in. Zones they haven't been in stay hidden, borders too.
## With TUNE "Warp map" on (for testing) the whole plan shows through, and a tap goes there.

const DIM := Color(0.55, 0.55, 0.62)

## Tile (fractional, y up) in the middle of the screen.
var center: Vector2 = Vector2.ZERO
## Screen pixels per tile; 0 = whatever shows all there is to see.
var px: float = 0.0
var _font: PixelAssets.PixelFont
## Ground index -> its color on the map.
var _colors: Array[Color] = []
## Marks a dungeon's entrance.
var _entrance: Texture2D = null
## Marks a way through the rock around mountains.
var _pass: Texture2D = null
var _def: WorldDef
var _atlas: WorldAtlas = null
var _image: Image = null
var _texture: ImageTexture = null
var _painted: int = 0
## The whole plan, made the first time the warp map is shown.
var _plan_texture: ImageTexture = null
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
	if atlas != _atlas:
		_atlas = atlas
		_image = Image.create_empty(atlas.size, atlas.size, false, Image.FORMAT_RGBA8)
		_texture = ImageTexture.create_from_image(_image)
		_plan_texture = null
		_outlined = -1
		for i: int in atlas.spots.size():
			if atlas.spots[i] != 0:
				_paint(i)
		_painted = atlas.news.size()
	for k: int in range(_painted, atlas.news.size()):
		_paint(atlas.news[k])
	_painted = atlas.news.size()
	_texture.update(_image)
	if atlas.visited.size() != _outlined:
		_outlines = outlines(atlas.plan, atlas.visited)
		_outlined = atlas.visited.size()
	_hero = tile
	center = tile
	visible = true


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
		if _def == null:
			_def = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
		_plan_texture = ImageTexture.create_from_image(WorldPreview.paint(_def, _atlas.plan, false))
	_shown = Rect2(0.0, 0.0, _tiles(), _tiles()) if _warp else Rect2(_atlas.known)
	if not _warp:
		for p: Vector2 in _outlines:
			_shown = _shown.expand(p * _atlas.plan.cell_tiles)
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


## Where a tap at [param point] goes: a marked place if it is close to one, else that tile.
func tapped(point: Vector2) -> Vector2i:
	var best := _unit * 7.0
	var tile := tile_at(point)
	for f: WorldPlan.Placed in _atlas.plan.features:
		var at := _to_screen(Vector2(_atlas.entrances.get(f.cell, _atlas.plan.tile_of(f.cell))))
		if at.distance_to(point) < best:
			best = at.distance_to(point)
			tile = _atlas.plan.tile_of(f.cell)
	for p: Vector2i in _atlas.plan.passes:
		var at := _to_screen(Vector2(_atlas.plan.pass_tile(p)))
		if at.distance_to(point) < best:
			best = at.distance_to(point)
			tile = _atlas.plan.pass_tile(p)
	return tile


## Can the hero go to that tile (a place in some zone)?
func is_place(tile: Vector2i) -> bool:
	return _atlas.plan.zone_at(Vector2i((Vector2(tile) / _atlas.plan.cell_tiles).floor())) != WorldPlan.NO_ZONE


## The lines (pairs of points, in cells, y up) around each of [param zones], except along the
## rim of the world: nothing says where that is.
static func outlines(plan: WorldPlan, zones: Dictionary) -> PackedVector2Array:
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
				if other == z or (zones.has(other) and (side.x < 0 or side.y < 0)):
					continue
				var a := Vector2(x + maxi(side.x, 0), y + maxi(side.y, 0))
				lines.append(a)
				lines.append(a + Vector2(absi(side.y), absi(side.x)))
	return lines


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


func _paint(i: int) -> void:
	var spot := _atlas.spots[i]
	var g := WorldAtlas.ground_of(spot)
	var c := _colors[g] if g < _colors.size() else DIM
	c = Color(c * (0.9 + MapView.LEVEL * 0.7 * WorldAtlas.level_of(spot)), 1.0).clamp()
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
	# The picture reaches past the world's edges.
	draw_texture_rect(_texture, world.grow(WorldAtlas.MARGIN * WorldAtlas.SPOT * _px()), false)
	var cell := float(plan.cell_tiles)
	if not _outlines.is_empty():
		var lines := PackedVector2Array()
		for p: Vector2 in _outlines:
			lines.append(_to_screen(p * cell))
		draw_multiline(lines, MapView.BORDER, maxf(1.0, _unit * 0.5))
	if _warp:
		for f: WorldPlan.Placed in plan.features:
			if not _atlas.entrances.has(f.cell):
				_marker(_to_screen(Vector2(plan.tile_of(f.cell))), WorldPreview.FEATURE)
	for p: Vector2i in plan.passes:
		if _warp or _atlas.has_seen(plan.pass_tile(p)):
			_icon(_pass, plan.pass_tile(p))
	for at: Vector2i in _atlas.entrances.values():
		_icon(_entrance, at)
	for id: int in _atlas.plan.zones.size() if _warp and _px() > _all_px() * 1.5 else 0:
		if not _atlas.visited.has(id):
			_name(plan, id, WorldPreview.TEXT.darkened(0.25))
	for id: int in _atlas.visited:
		_name(plan, id, MapView.BORDER)
	var hero := _to_screen(_hero)
	var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
	draw_arc(hero, _unit * (4.0 + 8.0 * beat), 0.0, TAU, 32, Color(MapView.BORDER, 1.0 - beat), _unit)
	_marker(hero, WorldPreview.TEXT)
	_text("MAP", _safe.position + Vector2(_unit, _unit) * 3.0, _unit * 2.0, MapView.BORDER)
	if _warp:
		_text("TAP A PLACE TO GO THERE", Vector2(_safe.position.x + _unit * 3.0, _bottom - _unit * 12.0), _unit, WorldPreview.TEXT)


func _name(plan: WorldPlan, id: int, color: Color) -> void:
	var z := plan.zones[id]
	var words := z.name.split(" ")
	var at := _to_screen(Vector2(plan.tile_of(z.center)))
	for k: int in words.size():
		var wide := PixelText.width(_font, words[k]) * _unit
		_text(words[k], (at + Vector2(-wide / 2.0, (k - words.size() / 2.0) * 9.0 * _unit)).round(), _unit, color)


func _icon(icon: Texture2D, tile: Vector2i) -> void:
	if icon == null:
		return
	var size := icon.get_size() * _unit
	draw_texture_rect(icon, Rect2((_to_screen(Vector2(tile)) - size / 2.0).round(), size), false)


func _marker(at: Vector2, color: Color) -> void:
	var half := _unit * 1.5
	draw_rect(Rect2(at - Vector2.ONE * (half + _unit), Vector2.ONE * (half + _unit) * 2.0), MapView.BACK)
	draw_rect(Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0), color)


func _text(text: String, at: Vector2, px: float, color: Color) -> void:
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(self, _font, text, at + o * px, px, MapView.BACK)
	PixelText.draw(self, _font, text, at, px, color)
