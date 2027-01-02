class_name FortPainter
extends RefCounted
## Paints a fort ([FortPlan]) from the tiles in assets/sprites/fort: how it looks from outside,
## and what you see on each storey with the walls cut open. Everything is built from the same
## blocks, 16 px wide and deep; a storey is 48 px high, so whatever is higher up is painted that
## much further up the picture. Only images, no nodes: it can run on a worker thread.

const T := 16
## Pixels the two kinds of battlement are high, "merlon" and "crenel".
const MERLON := 29
const CRENEL := 21
## Pixels a storey is high.
const STOREY := 48
## Room in the picture (tiles) for what sticks out on top, and for the shadow to the right and below.
const ABOVE := 3
const SHADE := Vector2i(10, 5)
## The sun comes from the upper left: a shadow is this long (px of height per 8 px across).
const SHADE_DROP := 15.2
const ROOF_STEP := 9
const FLOORS: Array[String] = ["paving", "flagstone", "planks", "tiles", "cobble"]
const TILES: Array[String] = ["paving", "flagstone", "planks", "tiles", "cobble", "timber", "wall", "wall_top",
	"merlon", "crenel", "merlon_flat", "crenel_flat", "window", "window_lit", "slit", "door", "door_lit", "gate",
	"stairs_north_up", "stairs_north_down", "stairs_west_up", "stairs_west_down", "stairs_south_up", "stairs_south_down"]
## Homes have these of their own, and are about this high (px).
const HOME_TILES: Array[String] = ["wall", "wall_top", "planks", "stairs_north_up", "stairs_north_down"]
const HOME_HIGH := 84.0
const HOME_STOREY := 30.0
const FLIGHT_NAMES: Array[String] = ["north", "west", "south"]

const C_LINE := Color("2a2433")
const C_LIGHT := Color("d8d0bc")
const C_RAIL := Color("b98650")
const C_DARK := Color("5d5654")
const C_PANE := Color("eee8c8")
const C_BARS := Color("2a2f42")


## A painted fort. [member image]'s row [member ground] is the south edge of the fort's first row.
class Picture:
	extends RefCounted
	var image: Image
	var texture: ImageTexture = null
	var ground: int = 0
	## Its left edge, in px from that of the fort.
	var left: int = 0
	## Per tile of the picture: the fort's row (+1) of the wall or roof painted there last, 0 if
	## none. It hides who stands further north.
	var cover: PackedByteArray = PackedByteArray()
	var across: int = 0
	## Tiles that only the top of something reaches into, as the upper part of a battlement: its row (+1, 0 = none), and how
	## far up from the tile's lower edge it goes (px).
	var peaks: PackedByteArray = PackedByteArray()
	var peak_heights: PackedByteArray = PackedByteArray()
	## Tiles that a home's outline only touches, such as the edge of a tree's leaves. Too little to hide anyone, but it goes
	## when the rest does.
	var rims: Dictionary[Vector2i, bool] = {}

	func make_room(tiles: int) -> void:
		cover.resize(tiles)
		peaks.resize(tiles)
		peak_heights.resize(tiles)


	## The row of the fort whose top reaches into that tile; a large number if none does.
	func peak_of(tile: Vector2i) -> int:
		if tile.x < 0 or tile.y < 0 or tile.x >= across or tile.y * across + tile.x >= peaks.size():
			return 1000
		var row := peaks[tile.y * across + tile.x]
		return row - 1 if row > 0 else 1000


	func peak_height(tile: Vector2i) -> int:
		return peak_heights[tile.y * across + tile.x]


	## What hides the ground there (tiles of the picture), as a row of the fort; a large number
	## if nothing does.
	func hidden_by(tile: Vector2i) -> int:
		if tile.x < 0 or tile.y < 0 or tile.x >= across or tile.y * across + tile.x >= cover.size():
			return 1000
		var row := cover[tile.y * across + tile.x]
		return row - 1 if row > 0 else 1000


var _tiles: Dictionary = {}
var _pieces: Dictionary = {}
var _dark: Image
var _foot: Image

var _plan: FortPlan
var _out: Picture
var _limit: int = 0
var _tops: PackedFloat32Array = PackedFloat32Array()
var _highest: float = 0.0
## Cells of the steps to the basement, from its lower left, and those in front of them.
var _steps: Dictionary = {}
var _opened: Dictionary = {}
var _opened_for: FortPlan = null


func _init(def: FortDef) -> void:
	for tile: String in TILES:
		_tiles[tile] = _load("res://assets/sprites/fort/%s.json" % tile)
	for id: String in def.pieces:
		_pieces[id] = _load("res://assets/" + (def.pieces[id] as FortDef.Piece).sprite_path)
	_dark = Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	_dark.fill(Color(C_LINE, 0.38))
	# The shade at the foot of a wall.
	_foot = Image.create_empty(T, 5, false, Image.FORMAT_RGBA8)
	for y: int in 5:
		_foot.fill_rect(Rect2i(0, y, T, 1), Color(C_LINE, 0.42 - 0.08 * y))


static func _load(path: String, colors: Dictionary[int, Color] = {}) -> Image:
	var sprite := PixelAssets.parse_sprite(PixelAssets.read_text(path))
	if sprite == null:
		push_error("Bad sprite %s: %s" % [path, PixelAssets.last_error])
		return Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	var own: Dictionary = {}
	for key: String in sprite.palette if not colors.is_empty() else {}:
		var usual: Color = sprite.palette[key]
		if colors.has(usual.to_rgba32()):
			own[key] = colors[usual.to_rgba32()]
	var image := PixelAssets.make_image(sprite, own)
	image.convert(Image.FORMAT_RGBA8)
	return image


## The whole fort from outside. [param colors]: see [member HomeSite.colors].
func outside(plan: FortPlan, colors: Dictionary[int, Color] = {}) -> Picture:
	if plan.face != "":
		return _portrait(plan, colors)
	return _paint(plan, plan.levels())


## A home from outside: its picture, and its shadow on the land.
func _portrait(plan: FortPlan, colors: Dictionary[int, Color]) -> Picture:
	var path := "res://assets/" + plan.face
	# Not kept: every town has its own.
	var face: Image = _drawn(path) if colors.is_empty() else _load(path, colors)
	_plan = plan
	_limit = 1
	_out = Picture.new()
	_out.left = plan.face_left
	# Whole tiles, so that they fit those of the land.
	var margin := -plan.face_left / T
	_out.ground = ceili(face.get_height() / float(T)) * T
	_out.across = maxi(plan.size.x + margin + SHADE.x, ceili(face.get_width() / float(T)))
	_out.image = Image.create_empty(_out.across * T, _out.ground + SHADE.y * T, false, Image.FORMAT_RGBA8)
	_out.make_room(_out.across * (_out.ground / T + SHADE.y))
	_highest = HOME_HIGH + HOME_STOREY * (plan.levels() - 1)
	_tops.resize(plan.size.x * plan.size.y)
	for i: int in _tops.size():
		_tops[i] = 0.0 if plan.cells[0][i] == FortPlan.VOID else _highest
	for y: int in range(-SHADE.y, plan.size.y):
		for x: int in range(-margin, _out.across - margin):
			for dy: int in 2:
				for dx: int in 2:
					var half := Vector2i(x * 2 + dx, y * 2 + dy)
					if _is_shaded(half, 0.0):
						_out.image.blend_rect(_dark, Rect2i(0, 0, 8, 8), Vector2i((half.x + margin * 2) * 8, _base(y, 0) - (dy + 1) * 8))
	var top := _out.ground - face.get_height()
	_blend(face, 0, top)
	var outline := Rect2i(Vector2i.ZERO, face.get_size())
	# Whoever stands behind it is hidden by all of it.
	for y: int in _out.ground / T:
		for x: int in ceili(face.get_width() / float(T)):
			if face.get_pixel(clampi(x * T + T / 2, 0, face.get_width() - 1), clampi(y * T + T / 2 - top, 0, face.get_height() - 1)).a > 0.0 and y * T + T / 2 >= top:
				_out.cover[y * _out.across + x] = 1
				continue
			var part := Rect2i(x * T, y * T - top, T, T).intersection(outline)
			if part.has_area() and not face.get_region(part).is_invisible():
				_out.rims[Vector2i(x, y)] = true
			# The ridge, or the top of a chimney.
			var column := clampi(x * T + T / 2, 0, face.get_width() - 1)
			var high := 0
			while high < T / 2 and (y + 1) * T - 1 - high >= top and face.get_pixel(column, (y + 1) * T - 1 - high - top).a > 0.0:
				high += 1
			if high > 0:
				_out.peaks[y * _out.across + x] = 1
				_out.peak_heights[y * _out.across + x] = high
	return _out


## Pictures of homes and the tiles of their walls, by path.
var _images: Dictionary = {}


func _drawn(path: String) -> Image:
	if not _images.has(path):
		_images[path] = _load(path)
	return _images[path]


## The tile [param name], as homes like this one have it.
func _own_tile(name: String) -> Image:
	return _drawn("res://assets/sprites/home/%s_%s.json" % [_plan.style, name]) if _plan.style != "" and name in HOME_TILES else _tiles[name]


## Storey [param level] with its walls cut open, above what is lower.
func storey(plan: FortPlan, level: int) -> Picture:
	var out := _paint(plan, level)
	if level > 0:
		# What lies lower is further away.
		var veil := Image.create_empty(out.image.get_width(), out.image.get_height(), false, Image.FORMAT_RGBA8)
		veil.fill(Color(0.16, 0.19, 0.24, 0.4))
		out.image.blend_rect_mask(veil, out.image.duplicate(), Rect2i(Vector2i.ZERO, out.image.get_size()), Vector2i.ZERO)
	out.cover.fill(0)
	out.peaks.fill(0)
	_cut_open(level)
	return out


## Everything on the storeys below [param limit], from outside.
func _paint(plan: FortPlan, limit: int) -> Picture:
	_plan = plan
	_limit = limit
	_out = Picture.new()
	_out.ground = plan.levels() * STOREY + ABOVE * T + plan.size.y * T
	_out.across = plan.size.x + SHADE.x
	_out.image = Image.create_empty(_out.across * T, _out.ground + SHADE.y * T, false, Image.FORMAT_RGBA8)
	_out.make_room(_out.across * (_out.ground / T + SHADE.y))
	_measure()
	var by_row: Dictionary = {}
	for t: FortPlan.Thing in plan.things:
		if t.level >= 0 and t.level < limit and t.at.y >= 0 and plan.at(t.at, t.level) == FortPlan.OPEN:
			_at_row(by_row, t.at.y).append(t)
	for w: FortPlan.Pane in plan.windows:
		if w.level < limit and w.out.y < 0:
			_at_row(by_row, w.at.y).append(w)
	for o: FortPlan.Doorway in plan.openings:
		if o.level < limit:
			_at_row(by_row, o.rect.position.y).append(o)
	for f: FortFlight in plan.flights:
		if f.level + 1 < limit and plan.at(f.rect.position, f.level + 1) == FortPlan.OPEN:
			_at_row(by_row, f.rect.position.y).append(f)
	for y: int in range(plan.size.y - 1, -1, -1):
		for x: int in plan.size.x:
			var c := Vector2i(x, y)
			for level: int in limit:
				var kind := plan.at(c, level)
				if kind != FortPlan.VOID:
					_block(c, level, kind)
		for item: RefCounted in by_row.get(y, []):
			if item is FortPlan.Thing:
				_thing(item)
			elif item is FortPlan.Pane:
				_window(item)
			elif item is FortPlan.Doorway:
				_door(item)
			else:
				_way_down(item)
		if y == 0 and plan.has_well:
			var gate: Image = _tiles["gate"]
			_blend(gate, (plan.gate + 1) * T - gate.get_width() / 2, _base(0, 0) - gate.get_height())
	_shade_land()
	return _out


func _at_row(rows: Dictionary, y: int) -> Array:
	if not rows.has(y):
		rows[y] = []
	return rows[y]


## The picture's row of the south edge of row [param y] on [param level].
func _base(y: int, level: int) -> int:
	return _out.ground - y * T - level * STOREY


static func _is_box(kind: int) -> bool:
	return kind in [FortPlan.ROOM, FortPlan.WALL, FortPlan.DOOR, FortPlan.PILLAR, FortPlan.STAIRS]


# ------------------------------------------------------------------ from outside

func _block(c: Vector2i, level: int, kind: int) -> void:
	var base := _base(c.y, level)
	if _is_box(kind):
		if c.y == 0 or not _is_box(_plan.at(c + Vector2i(0, -1), level)):
			_wall(c, base, STOREY)
			_hides(c, base - STOREY, 3)
		if level == _limit - 1 or _plan.at(c, level + 1) == FortPlan.VOID:
			_tile("paving", c, base - STOREY)
			_hides(c, base - STOREY - T, 1)
		return
	if level > 0 and not _is_box(_plan.at(c, level - 1)):
		# Built out over what is below: a slab on brackets.
		_wall(c, base + T, T)
		_hides(c, base, 1)
		if c.x % 2 == 0:
			_rect(c.x * T + 5, base + T, 6, 5, C_DARK)
			_rect(c.x * T + 6, base + T, 4, 4, C_LIGHT.darkened(0.25))
	_tile(FLOORS[_plan.floor_at(c, level)], c, base)
	if level > 0:
		_hides(c, base - T, 1)
	_shade(Vector2i(c.x * 2, c.y * 2), base, level * STOREY)
	if _is_box(_plan.at(c + Vector2i(0, 1), level)):
		_out.image.blend_rect(_foot, Rect2i(0, 0, T, 5), Vector2i(c.x * T, base - T))
	match kind:
		FortPlan.PARAPET:
			var merlon := (c.x + c.y) % 2 == 0
			var image: Image = _tiles["merlon" if merlon else "crenel"]
			_blend(image, c.x * T, base - image.get_height())
			_shade(Vector2i(c.x * 2, c.y * 2), base - (13 if merlon else 5), level * STOREY + 13)
			var above := (base / T - 2) * _out.across + c.x
			_out.peaks[above] = c.y + 1
			_out.peak_heights[above] = image.get_height() - T
		FortPlan.TIMBER, FortPlan.CHIMNEY:
			_upright(c, level, kind, base)


## A chimney or a step of a timber roof.
func _upright(c: Vector2i, level: int, kind: int, base: int) -> void:
	if kind == FortPlan.CHIMNEY:
		_wall(c, base, 2 * T)
		_rect(c.x * T, base - 2 * T - T, T, T, C_LIGHT.darkened(0.08))
		_rect(c.x * T + 3, base - 2 * T - T + 4, T - 6, T - 8, C_LINE)
		_hides(c, base - 3 * T, 3)
		return
	var up := (_edge(c, level) + 1) * ROOF_STEP
	var timber: Image = _tiles["timber"]
	var from := Vector2i(posmod(c.x, 4) * T, 0)
	_out.image.blit_rect(timber, Rect2i(from, Vector2i(T, mini(up, 64))), Vector2i(c.x * T, base - up))
	_out.image.blend_rect(_dark, Rect2i(0, 0, T, T), Vector2i(c.x * T, base - mini(up, T)))
	_rect(c.x * T, base - 1, T, 1, C_LINE)
	_out.image.blit_rect(timber, Rect2i(from + Vector2i(0, posmod(-c.y, 4) * T), Vector2i(T, T)), Vector2i(c.x * T, base - up - T))
	_rect(c.x * T, base - up, T, 1, Color("b8763f"))
	_hides(c, base - (up / T) * T - T, up / T + 1)


## How many cells [param c] is from the edge of the timber roof it is part of.
func _edge(c: Vector2i, level: int) -> int:
	var n := 0
	while n < 8:
		for d: Vector2i in [Vector2i(n + 1, 0), Vector2i(-n - 1, 0), Vector2i(0, n + 1), Vector2i(0, -n - 1)]:
			if _plan.at(c + d, level) != FortPlan.TIMBER:
				return n
		n += 1
	return n


## [param high] px of masonry standing on the picture's row [param base], a course along its top.
func _wall(c: Vector2i, base: int, high: int) -> void:
	var x := posmod(c.x, 4) * T
	_out.image.blit_rect(_own_tile("wall"), Rect2i(x, STOREY - high, T, high), Vector2i(c.x * T, base - high))
	_rect(c.x * T, base - high, T, 2, C_LIGHT)
	_rect(c.x * T, base - high + 2, T, 1, C_DARK)


func _tile(name: String, c: Vector2i, base: int) -> void:
	_out.image.blit_rect(_own_tile(name), Rect2i(posmod(c.x, 4) * T, posmod(-c.y, 4) * T, T, T), Vector2i(c.x * T, base - T))


func _blend(image: Image, x: int, y: int) -> void:
	_out.image.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(x, y))


func _rect(x: int, y: int, wide: int, high: int, color: Color) -> void:
	_out.image.fill_rect(Rect2i(x, y, wide, high), color)


## The block in row [param c].y is painted on [param rows] tiles from the picture's row [param top] down.
func _hides(c: Vector2i, top: int, rows: int) -> void:
	for k: int in rows:
		_out.cover[(top / T + k) * _out.across + c.x] = c.y + 1
		_out.peaks[(top / T + k) * _out.across + c.x] = 0


func _thing(t: FortPlan.Thing) -> void:
	var image: Image = _pieces[t.piece.id]
	var left := t.at.x * T + roundi((t.piece.size.x * T - image.get_width()) / 2.0)
	_blend(image, left, _base(t.at.y, t.level) - image.get_height())


func _window(w: FortPlan.Pane) -> void:
	var image: Image = _tiles["slit" if w.slit else ("window_lit" if w.level > 0 and w.at.y > 0 else "window")]
	_blend(image, w.at.x * T + (T - image.get_width()) / 2, _base(w.at.y, w.level) - (25 if w.slit else 28))


func _door(o: FortPlan.Doorway) -> void:
	var at := o.rect.position
	var base := _base(at.y, o.level)
	var south := _plan.at(at + Vector2i(0, -1), o.level)
	if south == FortPlan.OPEN:
		var image: Image = _tiles["door_lit" if o.level > 0 else "door"]
		_blend(image, at.x * T + (o.rect.size.x * T - image.get_width()) / 2, base - image.get_height())
		return
	# Its opening can't be seen from here: a doorstep shows where it is.
	for side: int in [-1, 1]:
		var x := at.x - 1 if side < 0 else o.rect.end.x
		if _plan.at(Vector2i(x, at.y), o.level) != FortPlan.OPEN:
			continue
		var high := o.rect.size.y * T
		var top := base - high
		var left := x * T + (T - 9 if side < 0 else 0)
		_rect(left, top, 9, high, C_LINE)
		_rect(left + 1, top + 1, 7, high - 2, C_LIGHT)
		_rect(left + 1, top + high - 3, 7, 2, C_DARK)
		_rect(left + (6 if side < 0 else 0), top + 1, 3, high - 2, C_LINE)


## The opening in a roof that stairs come up through.
func _way_down(f: FortFlight) -> void:
	var image: Image = _own_tile("stairs_%s_down" % FLIGHT_NAMES[f.way])
	var x := f.rect.position.x * T
	var bottom := _base(f.rect.position.y, f.level + 1)
	var size := f.rect.size * T
	_blend(image, x, bottom - size.y)
	# A kerb on the sides you can't step over.
	var light := C_LIGHT if _plan.style == "" else C_RAIL
	var open := -FortFlight.TOWARD[f.way] * -1
	for side: Vector2i in Terrain.N4:
		if side == open:
			continue
		if side.x != 0:
			var edge := x - 3 if side.x < 0 else x + size.x
			_rect(edge, bottom - size.y - 2, 3, size.y + 4, C_LINE)
			_rect(edge + 1, bottom - size.y - 1, 1, size.y + 2, light)
		else:
			var edge := bottom - size.y - 3 if side.y > 0 else bottom
			_rect(x - 2, edge, size.x + 4, 3, C_LINE)
			_rect(x - 1, edge + 1, size.x + 2, 1, light)


# ------------------------------------------------------------------ shadows

## Per half tile, how high the fort stands (px).
func _measure() -> void:
	_tops.resize(_plan.size.x * _plan.size.y)
	_highest = 0.0
	for y: int in _plan.size.y:
		for x: int in _plan.size.x:
			var c := Vector2i(x, y)
			var top := 0.0
			for level: int in _limit:
				var kind := _plan.at(c, level)
				if _is_box(kind):
					top = (level + 1.0) * STOREY
				elif kind == FortPlan.PARAPET:
					top = level * STOREY + 9.0
				elif kind == FortPlan.CHIMNEY:
					top = level * STOREY + 32.0
				elif kind == FortPlan.TIMBER:
					top = level * STOREY + (_edge(c, level) + 1.0) * ROOF_STEP
				elif kind == FortPlan.OPEN and level > 0:
					top = level * STOREY
			_tops[y * _plan.size.x + x] = top
			_highest = maxf(_highest, top)


## Darkens the parts of a tile at height [param high] that are in the fort's shadow. [param at]
## is its lower left corner in half tiles, [param base] the picture's row of its south edge.
func _shade(at: Vector2i, base: int, high: float) -> void:
	for dy: int in 2:
		for dx: int in 2:
			if _is_shaded(at + Vector2i(dx, dy), high):
				_out.image.blend_rect(_dark, Rect2i(0, 0, 8, 8), Vector2i((at.x + dx) * 8, base - (dy + 1) * 8))


func _is_shaded(at: Vector2i, high: float) -> bool:
	var d := 1
	while high + d * SHADE_DROP + 2.0 < _highest:
		var x := (at.x - d) >> 1
		var y := (at.y + (d >> 1)) >> 1
		if x < 0 or y >= _plan.size.y:
			return false
		if x < _plan.size.x and y >= 0 and _tops[y * _plan.size.x + x] > high + d * SHADE_DROP + 2.0:
			return true
		d += 1
	return false


## Its shadow on the land beside it, under everything painted so far.
func _shade_land() -> void:
	for y: int in range(-SHADE.y, _plan.size.y):
		for x: int in _plan.size.x + SHADE.x:
			if y < 0 or x >= _plan.size.x or _plan.at(Vector2i(x, y), 0) == FortPlan.VOID:
				if _out.cover[(_base(y, 0) / T - 1) * _out.across + x] == 0:
					_shade(Vector2i(x * 2, y * 2), _base(y, 0), 0.0)


# ------------------------------------------------------------------ cut open

func _cut_open(level: int) -> void:
	var walls: Array[Vector2i] = []
	_steps = Stairwell.steps(_plan.well_flip) if _plan.has_well else {}
	for y: int in range(_plan.size.y - 1, -1, -1):
		for x: int in _plan.size.x:
			var c := Vector2i(x, y)
			var kind := _cut_kind(c, level)
			var base := _base(y, level)
			match kind:
				FortPlan.VOID:
					continue
				FortPlan.WALL:
					walls.append(c)
					continue
				FortPlan.PARAPET:
					_out.image.blit_rect(_tiles["merlon_flat" if (x + y) % 2 == 0 else "crenel_flat"], Rect2i(0, 0, T, T), Vector2i(x * T, base - T))
					continue
				FortPlan.TIMBER, FortPlan.CHIMNEY:
					_tile("paving", c, base)
					_upright(c, level, kind, base)
					continue
			_tile(FLOORS[_plan.floor_at(c, level)], c, base)
	_out.cover.fill(0)
	for f: FortFlight in _plan.flights:
		if f.level == level - 1:
			_way_down(f)
	for c: Vector2i in walls:
		_cut_wall(c, level)
	for f: FortFlight in _plan.flights:
		if f.level == level:
			var image: Image = _own_tile("stairs_%s_up" % FLIGHT_NAMES[f.way])
			_blend(image, f.rect.end.x * T - image.get_width(), _base(f.rect.position.y, level) - image.get_height())
	for w: FortPlan.Pane in _plan.windows:
		if w.level == level:
			_cut_window(w)
	for at: Vector2i in _steps if level == 0 and _plan.has_well else {}:
		# The stairs to the basement are drawn as in any dungeon.
		_rect((_plan.well.x + at.x) * T, _base(_plan.well.y + at.y, 0) - T, T, T, Color.TRANSPARENT)


## What a cell is once the walls are cut: the stairs to the basement have walls of their own.
func _cut_kind(c: Vector2i, level: int) -> int:
	var kind := _plan.at(c, level)
	if kind != FortPlan.STAIRS or _steps.has(c - _plan.well):
		return kind
	return FortPlan.WALL if not _openings().has(c) else FortPlan.ROOM


func _openings() -> Dictionary:
	if _opened_for != _plan:
		_opened_for = _plan
		_opened.clear()
		var s := Stairwell.new()
		s.flip = _plan.well_flip
		s.upper = _plan.well
		for c: Vector2i in s.opening(false):
			_opened[c] = true
	return _opened


func _cut_wall(c: Vector2i, level: int) -> void:
	var x := c.x * T
	var base := _base(c.y, level)
	# Its face shows where the floor lies south of it: two blocks high, on two cells.
	var face := -1
	if _is_floor(c + Vector2i(0, -1), level):
		face = 0
	elif _cut_kind(c + Vector2i(0, -1), level) == FortPlan.WALL and _is_floor(c + Vector2i(0, -2), level):
		face = 1
	if face < 0:
		_tile("wall_top", c, base)
		# Dark lines around it.
		for d: Vector2i in Terrain.N4:
			var n := _cut_kind(c + d, level)
			if n == FortPlan.WALL and not (d.y == 0 and (_is_floor(c + d + Vector2i(0, -1), level))):
				continue
			match d:
				Vector2i(1, 0):
					_rect(x + T - 1, base - T, 1, T, C_LINE)
				Vector2i(-1, 0):
					_rect(x, base - T, 1, T, C_LINE)
				Vector2i(0, 1):
					_rect(x, base - T, T, 1, C_LINE)
				_:
					_rect(x, base - 1, T, 1, C_LINE)
		return
	_out.image.blit_rect(_own_tile("wall"), Rect2i(posmod(c.x, 4) * T, STOREY - T - face * T, T, T), Vector2i(x, base - T))
	if _plan.style != "":
		# Their top edge is in the tiles.
		pass
	elif face == 1 or _cut_kind(c + Vector2i(0, 1), level) != FortPlan.WALL:
		_rect(x, base - T, T, 1, C_LIGHT)
		_rect(x, base - T + 1, T, 1, C_DARK)
	if face == 0:
		_rect(x, base - 1, T, 1, C_LINE)
		_out.image.blend_rect(_foot, Rect2i(0, 0, T, 5), Vector2i(x, base))


func _is_floor(c: Vector2i, level: int) -> bool:
	return _cut_kind(c, level) in [FortPlan.ROOM, FortPlan.OPEN, FortPlan.DOOR, FortPlan.STAIRS, FortPlan.PILLAR]


## Daylight through a gap in the cut wall.
func _cut_window(w: FortPlan.Pane) -> void:
	var x := w.at.x * T + T / 2
	var y := _base(w.at.y, w.level) - T / 2
	var half := 2 if w.slit else 6
	if w.out.x != 0:
		_rect(x - 8, y - half - 2, T, half * 2 + 4, C_LIGHT.darkened(0.2))
		_rect(x - 8, y - half, T, half * 2, C_PANE)
		return
	_rect(x - half - 2, y - 8, half * 2 + 4, T, C_LIGHT.darkened(0.2))
	_rect(x - half, y - 8, half * 2, T, C_PANE)
	if not w.slit:
		for bar: int in ([-4, 0, 3] if _plan.style == "" else [0]):
			_rect(x + bar, y - 8, 1, T, C_BARS)
		_rect(x - half, y, half * 2, 1, C_BARS)
