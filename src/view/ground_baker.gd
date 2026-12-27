class_name GroundBaker
extends RefCounted
## Paints an outdoor map's ground into images, a chunk at a time ([method bake_region]),
## so a frame draws a few textures instead of hundreds of tiles.
## Each cell gets its ground sprite (a variant per cell), then edges fray: where two ground types
## meet, the higher "layer" (data) spills a few ragged pixels over the lower one. Floors
## at the foot of a cliff face get a short shadow. Hill shading is separate
## ([method shade_map]), so changing it never repaints the ground.

const T := 16
const SUN := Vector2(-0.7071, 0.7071)

var _def: TerrainDef
## Ground index -> Array of variant Images.
var _images: Array = []
## Cliff looks made for a style, by kind.
var _styled: Dictionary = {}
## This bake's base image per cell (its sprite variant, or a styled cliff).
var _base: Array[Image] = []
## Edge color for cliffs: the cliff face sprite's darkest color.
var _rock_dark: Color = Color.BLACK
## The cliff face sprite's colors, dark to light (connected cliffs paint with them).
var _rock_ramp: Array[Color] = []
## Tiling textures for natural rock faces (the "crag" ground): stone and earth.
var _crag: Image = Image.new()
var _dirt: Image = Image.new()
## The cave door's darkest colors, darkest first (the inside of an arched cave mouth).
var _cave_dark: Array[Color] = []
## Connected cliff pieces and ground edges already worked out, by neighbor arrangement.
var _pieces: Dictionary = {}
var _edges: Dictionary = {}
var _banks: Dictionary = {}
## Where the image being baked starts (pixels from the map's top-left), for region bakes.
var _off: Vector2i = Vector2i.ZERO
## The shadow each look of each tree casts (made when first needed).
var _tree_shadows: Array[Array] = []
## How dark they are, and how far (cells) a tree can stand from where its shadow falls.
const TREE_SHADE := 0.3
const SHADOW_REACH := 4

## Cells painted around a region so spills from outside it match (see [method bake_region]).
const APRON := 2
## Levels above this light up only a quarter step each ([method brightness]).
const MOUNTAIN_FROM := 2


## Ground index -> how many tiles wide its pattern is (0 = its variants are picked at random).
var _patterns: PackedInt32Array = []


func _init(def: TerrainDef) -> void:
	_def = def
	for g: GroundDef in def.grounds:
		var variants: Array[Image] = []
		_patterns.append(0)
		for path: String in g.sprites:
			var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + path))
			if sprite == null:
				push_error("Bad ground sprite %s: %s" % [path, PixelAssets.last_error])
				var blank := Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
				blank.fill(Color.MAGENTA)
				variants.append(blank)
			else:
				_patterns[-1] = sprite.width / T if sprite.width > T else 0
				variants.append_array(_tiles_of(PixelAssets.make_image(sprite)))
		_images.append(variants)
	var face := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + def.grounds[def.role("face")].sprites[0]))
	if face != null:
		var colors: Array = face.palette.values()
		colors.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
		_rock_dark = colors[0]
		for c: Color in colors:
			_rock_ramp.append(c)
	var crag_sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + def.grounds[def.role("crag")].sprites[0]))
	if crag_sprite != null and _rock_ramp.size() >= 3:
		var greys: Array[Color] = []
		for c: Variant in crag_sprite.palette.values():
			greys.append(c as Color)
		greys.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
		_crag = _make_crag(greys)
		_dirt = _make_dirt(_rock_ramp)
	var door := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + def.grounds[def.role("door")].sprites[0]))
	if door != null:
		var dark: Array = door.palette.values()
		dark.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
		for c: Color in dark.slice(0, 3):
			_cave_dark.append(c)


## A stable per-cell number for picking sprite variants and effects.
static func cell_hash(tx: int, ty: int) -> int:
	var h := (tx * 73856093) ^ (ty * 19349663)
	return absi(h) % 65536


## The same for a cell of [param map]: a window on a larger world gives a place the same
## number whichever window it is seen through.
static func map_hash(map: DungeonMap, tx: int, ty: int) -> int:
	return cell_hash(tx + map.origin.x, ty + map.origin.y)


## Brightness change of a ground cell (0 = none): higher levels lighter, and with
## [param slope_strength] > 0 slopes facing the sun brighter and facing away darker.
## With [param pieces] (hills in half steps) raised land is half a level brighter and banks
## a quarter, and smooth slopes aren't shaded (banks are, per pixel, in [method bake]).
static func brightness(map: DungeonMap, tx: int, ty: int, slope_strength: float, level_step: float = 0.05, pieces: bool = false) -> float:
	var g := map.ground_at(tx, ty)
	var tier := int(map.tiers[ty * map.width + tx])
	if g != null and not g.walkable:
		# A rim is lit like the land above it; the border rock like the top level.
		for d: Vector2i in Terrain.N8:
			var n := map.ground_at(tx + d.x, ty + d.y)
			if n != null and n.walkable:
				tier = maxi(tier, map.tiers[(ty + d.y) * map.width + tx + d.x])
	# Above the outdoors' own levels (the mountain's ledges) each step up lightens less, so
	# a tall mountain doesn't wash out.
	var level := 4.0 if tier == Terrain.HIGH else float(tier)
	# A larger world climbs higher, so there it starts a level sooner.
	var full := MOUNTAIN_FROM - (1 if map.windowed else 0)
	if tier != Terrain.HIGH and tier > full:
		level = full + (tier - full) * 0.25
	var b := level_step * (level - 1.0)
	if pieces and not map.rise.is_empty():
		var i := ty * map.width + tx
		b += level_step * (0.5 * map.rise[i] + 0.25 * map.banks[i])
	elif slope_strength > 0.0 and g != null and g.walkable and not g.wade:
		# Uphill toward the sun means the slope faces it.
		b += clampf(map.slope_at(tx, ty).dot(SUN) * slope_strength, -0.25, 0.25)
	return b


## The baked ground, y down (row 0 is the map's top, world y = height - 1).
## Cliff looks to compare (TUNE "Cliff style"): the cliff sprites per tile; one seamless
## rock (every cliff cell the same rock, rims a lighter top of it, so pieces join); or
## grassy banks (no rock: the ground above darkens down the slope like an earth bank).
## Connected (David, Dec 20): one rock piece per cell chosen by its neighbors, so cliffs
## join with no seams ([CliffTiles]).
enum CliffStyle { ROCK_TILES, SEAMLESS_ROCK, GRASSY_BANKS, CONNECTED }

## Height cues (TUNE): [param bevel] shades cliff rock from light at the top to dark at its
## foot, so you see which way it drops; [param shadows] makes higher ground cast a shadow
## down and right (away from the sun) onto lower ground. [param layered]: ground edges
## overhang as a thin layer by each ground's "overhang" ([method CliffTiles.make_edge])
## instead of fraying.
## [param pieces]: draw hill banks ([method CliffTiles.make_bank]).
func bake(map: DungeonMap, cliff_shade: bool, style: int = CliffStyle.ROCK_TILES, bevel: bool = false, shadows: bool = false, layered: bool = false, pieces: bool = false) -> Image:
	return bake_region(map, Rect2i(0, 0, map.width, map.height), cliff_shade, style, bevel, shadows, layered, pieces)


## Bakes only the cells in [param region] (x right, y up), for one chunk of a big map. It
## paints a few cells around it too, so edges spilling in from neighbors match the chunk
## next door exactly, then cuts the region out (row 0 = the region's top).
func bake_region(map: DungeonMap, region: Rect2i, cliff_shade: bool, style: int = CliffStyle.ROCK_TILES, bevel: bool = false, shadows: bool = false, layered: bool = false, pieces: bool = false, tree_shadows: bool = false) -> Image:
	var w := map.width
	var h := map.height
	var full := Rect2i(0, 0, w, h)
	# Cells painted (their spill reaches one cell out) and cells whose base image is known.
	var work := region.grow(APRON).intersection(full)
	var known := region.grow(APRON + 1).intersection(full)
	var x0 := work.position.x
	var x1 := work.end.x
	var y0 := work.position.y
	var y1 := work.end.y
	_off = Vector2i(known.position.x * T, (h - known.end.y) * T)
	var img := Image.create_empty(known.size.x * T, known.size.y * T, false, Image.FORMAT_RGBA8)
	_base.clear()
	_base.resize(w * h)
	for ty: int in range(known.position.y, known.end.y):
		for tx: int in range(known.position.x, known.end.x):
			_base[ty * w + tx] = _cell_image(map, tx, ty)
	if style != CliffStyle.ROCK_TILES and style != CliffStyle.CONNECTED:
		for ty: int in range(known.position.y, known.end.y):
			for tx: int in range(known.position.x, known.end.x):
				if _is_cliff(map, tx, ty) and ty >= Terrain.BORDER and ty < h - Terrain.BORDER and tx >= Terrain.BORDER and tx < w - Terrain.BORDER:
					_base[ty * w + tx] = _styled_cliff(map, tx, ty, style)
	for ty: int in range(known.position.y, known.end.y):
		for tx: int in range(known.position.x, known.end.x):
			img.blit_rect(_base[ty * w + tx], Rect2i(0, 0, T, T), _corner(map, tx, ty))
	if layered:
		for ty: int in range(y0, y1):
			for tx: int in range(x0, x1):
				_layer_edge(img, map, tx, ty)
	else:
		for ty: int in range(y0, y1):
			for tx: int in range(x0, x1):
				var a := map.ground_at(tx, ty)
				if a.layer < 0:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var b := map.ground_at(tx + d.x, ty + d.y)
					if b != null and b.layer >= 0 and b.layer < a.layer:
						_fray(img, map, Vector2i(tx, ty), d, _base[ty * w + tx])
	if pieces and not map.banks.is_empty():
		for ty: int in range(y0, y1):
			for tx: int in range(x0, x1):
				if map.banks[ty * w + tx] == 1:
					_bank(img, map, tx, ty)
	for ty: int in range(y0, y1):
		for tx: int in range(x0, x1):
			if style == CliffStyle.CONNECTED and _is_inner(map, tx, ty) and _is_cliff(map, tx, ty):
				_connected_cliff(img, map, tx, ty, bevel)
			elif _is_cliff(map, tx, ty):
				if bevel:
					_bevel(img, map, tx, ty)
				_dress_cliff(img, map, tx, ty)
			else:
				_dress_stairs(img, map, tx, ty)
				_dress_slope(img, map, tx, ty)
	# Cave mouths cut into a rock face (the stepped mountain): an arch over each door, or a
	# raw hole in the rock.
	var scan := region.grow(ARCH.y).intersection(full)
	for ty: int in range(scan.position.y, scan.end.y):
		for tx: int in range(scan.position.x, scan.end.x):
			if _is_arch_door(map, tx, ty):
				_arch(img, map, tx, ty)
			elif map.ground[ty * w + tx] == _def.role("cave"):
				_raw_cave(img, map, tx, ty)
	for ty: int in range(y0, y1):
		for tx: int in range(x0, x1):
			if _is_bridge(map, tx, ty):
				_raise_bridge(img, map, tx, ty)
	if shadows:
		for ty: int in range(y0, y1):
			for tx: int in range(x0, x1):
				if map.ground_at(tx, ty).walkable and not _is_cliff(map, tx, ty):
					_cast_shadow(img, map, tx, ty)
	elif cliff_shade:
		var face := _def.role("face")
		for ty: int in range(y0, mini(y1, h - 1)):
			for tx: int in range(x0, x1):
				var above: int = map.ground[(ty + 1) * w + tx]
				if map.ground_at(tx, ty).walkable and (above == face or _is_door(above)):
					_shade_top(img, _corner(map, tx, ty))
	if tree_shadows and not map.trees.is_empty():
		_shade_trees(img, map, region.grow(SHADOW_REACH).intersection(full))
	_base.clear()
	_off = Vector2i.ZERO
	if known == region:
		return img
	var cut := Rect2i((region.position.x - known.position.x) * T, (known.end.y - region.end.y) * T, region.size.x * T, region.size.y * T)
	return img.get_region(cut)


## The shadows of the trees in [param area], cast down and to the right like all others.
func _shade_trees(img: Image, map: DungeonMap, area: Rect2i) -> void:
	if _tree_shadows.is_empty():
		for looks: Array in TreeLook.images_of(_def):
			var shadows: Array[Image] = []
			for look: Image in looks:
				shadows.append(_tree_shadow(look.get_width()))
			_tree_shadows.append(shadows)
	for ty: int in range(area.position.y, area.end.y):
		for tx: int in range(area.position.x, area.end.x):
			var kind := int(map.trees[ty * map.width + tx])
			# The ground is painted once, and branches can be cleared away.
			if kind == 0 or _def.trees[kind - 1].breakable:
				continue
			var shadows: Array = _tree_shadows[kind - 1]
			var look := TreeLook.look_of(map, tx, ty, shadows.size())
			var shadow: Image = shadows[look.x]
			var foot := _corner(map, tx, ty) + Vector2i(T / 2 + look.y, T / 2 + TreeLook.FOOT)
			img.blend_rect(shadow, Rect2i(Vector2i.ZERO, shadow.get_size()), foot - Vector2i(shadow.get_width() * 2 / 5, shadow.get_height() / 2))


## A flat oval for a tree [param wide] px across, its edge dithered.
static func _tree_shadow(wide: int) -> Image:
	var size := Vector2i(wide, maxi(6, wide * 2 / 5))
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			var far := ((Vector2(x + 0.5, y + 0.5) / Vector2(size)) * 2.0 - Vector2.ONE).length()
			if far < 0.86 or (far < 1.0 and (x + y) % 2 == 0):
				img.set_pixel(x, y, Color(0.04, 0.08, 0.12, TREE_SHADE))
	return img


## An arched cave mouth's size in cells: two door cells wide plus a cell of rock each side,
## the door row plus the rock face above it.
const ARCH := Vector2i(4, 3)


## True for the west cell of a cave door that opens into a rock face (the face is drawn
## with an arch in it rather than an open hole).
func _is_arch_door(map: DungeonMap, tx: int, ty: int) -> bool:
	var door := _def.role("door")
	if map.ground[ty * map.width + tx] != door or ty + 1 >= map.height:
		return false
	if tx > 0 and map.ground[ty * map.width + tx - 1] == door:
		return false
	return _is_cliff(map, tx, ty + 1) and _is_cliff(map, tx + 1, ty + 1)


## Paints an arched cave mouth over the door at ([param tx], [param ty]) (its west cell)
## and the rock face above it: a round-topped opening of dark that deepens upward, ringed
## by a band of fitted stones with a keystone, and the last light on the threshold.
func _arch(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	if _cave_dark.size() < 3 or _rock_ramp.size() < 3:
		return
	var origin := _corner(map, tx - 1, ty + ARCH.y - 1)
	var size := ARCH * T
	var mid := size.x / 2.0 - 0.5
	var half := 15.0
	var spring := 22.0
	var ring := 4.5
	var light: Color = _rock_ramp[_rock_ramp.size() - 1]
	var stone: Color = _rock_ramp[_rock_ramp.size() / 2]
	var joint: Color = _rock_dark
	var bounds := Rect2i(Vector2i.ZERO, img.get_size())
	for v: int in size.y:
		for u: int in size.x:
			var at := origin + Vector2i(u, v)
			if not bounds.has_point(at):
				continue
			var du := u - mid
			var dist := 0.0
			var along := 0.0
			if v >= spring:
				dist = absf(du) - half
				along = v - spring + PI * half / 2.0
			else:
				var r := Vector2(du, v - spring)
				dist = r.length() - half
				along = absf(atan2(r.x, -r.y)) * half
			if dist <= 0.0:
				# Inside: darkest deep under the arch, a little light reaching the threshold.
				var c: Color = _cave_dark[0]
				if v >= size.y - 4:
					c = _cave_dark[2]
				elif v >= size.y - 9:
					c = _cave_dark[1]
				elif dist > -2.0 and v < size.y - 9:
					c = _cave_dark[0].darkened(0.3)
				img.set_pixelv(at, c)
			elif dist <= ring:
				# Stones: joints every few pixels along the ring and across its middle.
				var key := absf(du) < 4.0 and v < spring
				var seam := int(along) % 7 == 0 and not key
				var c := stone
				if seam or dist > ring - 1.0:
					c = joint
				elif key or dist < 1.5 or (du < 0.0 and dist < 3.0):
					c = light
				img.set_pixelv(at, c)
			elif dist <= ring + 1.5 and v > 2:
				# A soft shadow of the stones on the rock around them.
				img.set_pixelv(at, img.get_pixelv(at).darkened(0.25))


## A way into the rock, of either kind.
func _is_door(ground: int) -> bool:
	return ground == _def.role("door") or ground == _def.role("cave")


## Paints a natural cave mouth if ([param tx], [param ty]) is the lower left of its two door
## cells: a ragged dark hole with a lit lip on the sun's side and fallen stones beside it. In a
## side of the mountain you see it from the edge: as dark and as ragged, one cell deep.
func _raw_cave(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	if _cave_dark.size() < 3 or _rock_ramp.size() < 3:
		return
	var cave := _def.role("cave")
	var is_cave := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < map.width and y < map.height and map.ground[y * map.width + x] == cave
	if is_cave.call(tx - 1, ty) or is_cave.call(tx, ty - 1):
		return
	# Pixels of the larger world, so it looks the same from every window.
	var at := Vector2i(tx + map.origin.x, map.height - 1 - ty - map.origin.y) * T
	var to_img := _corner(map, tx, ty) - at
	if is_cave.call(tx + 1, ty):
		_front_cave(img, to_img, at + Vector2i(T, T - 1))
	elif is_cave.call(tx, ty + 1):
		var east := _is_cliff(map, tx - 1, ty)
		_side_cave(img, to_img, at + Vector2i(T - 1 if east else 0, T - 1), -1 if east else 1)


## Half as wide and as high as a cave in a south face is (pixels), and how deep one in a side.
const CAVE := Vector2i(17, 38)
const CAVE_DEEP := 25


## [param foot] is the middle of its threshold (world pixels, y down).
func _front_cave(img: Image, to_img: Vector2i, foot: Vector2i) -> void:
	for v: int in range(-CAVE.y - 4, 1):
		var up := float(-v) / CAVE.y
		var round_off := maxf(0.0, (up - 0.45) / 0.55)
		var half := CAVE.x * sqrt(maxf(0.0, 1.0 - round_off * round_off))
		for u: int in range(-CAVE.x - 5, CAVE.x + 6):
			var ragged := (_h01(floori((foot.y + v) / 4.0), foot.x + (1 if u > 0 else 0)) - 0.5) * 5.0
			var top := CAVE.y - 3.0 * _h01(floori((foot.x + u) / 4.0), foot.y)
			var dist := maxf(absf(u) - half - ragged, -v - top)
			_cave_pixel(img, to_img, foot + Vector2i(u, v), dist, -v, u < 0 or -v > CAVE.y - 2)
	for k: int in 8:
		var side := -1 if k % 2 == 0 else 1
		_stone(img, to_img, foot + Vector2i(side * (CAVE.x + 1 + int(_h01(k, foot.x + 6) * 8.0)), int(_h01(k, foot.x + 7) * 5.0)), 1 + int(_h01(k, foot.x + 8) * 3.0))


## [param foot] is the lower corner of its threshold, at the mountain's edge; [param into] the
## way in (1 = east).
func _side_cave(img: Image, to_img: Vector2i, foot: Vector2i, into: int) -> void:
	# From well over its upper cell, like the others, down to the lower one's foot.
	var middle := -T - 2.5
	var half := T + 3.0
	for v: int in range(-2 * T - 10, 5):
		var off := absf(v - middle) / half
		for deep: int in CAVE_DEEP + 6:
			var ragged := (_h01(floori((foot.y + v) / 4.0), foot.x) - 0.5) * 4.0
			var end := CAVE_DEEP * sqrt(maxf(0.0, 1.0 - pow(minf(off, 1.0), 2.4))) + ragged
			var edge := (absf(v - middle) - half) + (_h01(floori((foot.x + deep) / 4.0), foot.y + (1 if v > middle else 0)) - 0.5) * 3.0
			_cave_pixel(img, to_img, foot + Vector2i(into * deep, v), maxf(deep - end, edge), deep + 3, v < middle)
	for k: int in 6:
		var y := 1 + int(_h01(k, foot.x + 7) * 5.0) if k % 2 == 0 else -2 * T - 7 - int(_h01(k, foot.x + 7) * 4.0)
		_stone(img, to_img, foot + Vector2i(-into * (1 + int(_h01(k, foot.x + 6) * 7.0)), y), 1 + int(_h01(k, foot.x + 8) * 2.0))


## One pixel of a cave mouth: [param dist] outside its edge (0 or less = the hole),
## [param deep] pixels past its threshold.
func _cave_pixel(img: Image, to_img: Vector2i, at: Vector2i, dist: float, deep: int, lit: bool) -> void:
	var p := at + to_img
	if dist > 3.5 or not Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
		return
	if dist > 1.2:
		img.set_pixelv(p, img.get_pixelv(p).lightened(0.25) if lit else img.get_pixelv(p).darkened(0.3))
	elif dist > 0.0:
		img.set_pixelv(p, _rock_dark)
	else:
		var c := _cave_dark[0] if deep >= 11 else (_cave_dark[1] if deep >= 5 else _cave_dark[2])
		if deep < 13 and _h01(at.x, at.y + 5) > 0.8:
			c = c.lightened(0.06)
		img.set_pixelv(p, c)


## A stone lying on the ground, [param size] pixels in radius, with a little shadow.
func _stone(img: Image, to_img: Vector2i, at: Vector2i, size: int) -> void:
	var bounds := Rect2i(Vector2i.ZERO, img.get_size())
	for v: int in range(-size, size + 2):
		for u: int in range(-size - 1, size + 2):
			var p := at + to_img + Vector2i(u, v)
			if not bounds.has_point(p):
				continue
			if Vector2(float(u) / (size + 1), float(v) / size).length() <= 1.0:
				img.set_pixelv(p, _rock_ramp[_rock_ramp.size() - 2] if u + v < 0 else _rock_ramp[1])
			elif v == size + 1:
				img.set_pixelv(p, img.get_pixelv(p).darkened(0.35))


func _is_inner(map: DungeonMap, tx: int, ty: int) -> bool:
	return tx >= Terrain.BORDER and ty >= Terrain.BORDER and tx < map.width - Terrain.BORDER and ty < map.height - Terrain.BORDER


## What neighbor ([param nx], [param ny]) is to a cliff cell on level [param tier].
func _side(map: DungeonMap, nx: int, ny: int, tier: int) -> int:
	if nx < 0 or ny < 0 or nx >= map.width or ny >= map.height:
		return CliffTiles.Side.SAME
	var t: int = map.tiers[ny * map.width + nx]
	if t == Terrain.HIGH:
		return CliffTiles.Side.HIGH_GROUND
	var gi: int = map.ground[ny * map.width + nx]
	if _is_door(gi) or gi == _def.role("rampNS") or gi == _def.role("rampEW"):
		return CliffTiles.Side.SAME
	if _is_cliff(map, nx, ny):
		if t > tier:
			return CliffTiles.Side.HIGH_ROCK
		return CliffTiles.Side.LOW if t < tier else CliffTiles.Side.SAME
	return CliffTiles.Side.HIGH_GROUND if t > tier else CliffTiles.Side.LOW


## Paints a cliff cell as one piece of a connected wall (see [CliffTiles]).
func _connected_cliff(img: Image, map: DungeonMap, tx: int, ty: int, bevel: bool) -> void:
	var tier: int = map.tiers[ty * map.width + tx]
	var sides: Array[int] = []
	var overhangs: Array[int] = []
	var variant := map_hash(map, tx, ty) % 3
	var crag := map.ground[ty * map.width + tx] == _def.role("crag") and not _crag.is_empty()
	var key := "%d:%s:%s:" % [variant, bevel, crag]
	for d: Vector2i in Terrain.N8:
		var side := _side(map, tx + d.x, ty + d.y, tier)
		var over := 0
		if side == CliffTiles.Side.HIGH_GROUND:
			over = map.ground_at(tx + d.x, ty + d.y).overhang
		sides.append(side)
		overhangs.append(over)
		key += "%d%d" % [side, over]
	if not _pieces.has(key):
		_pieces[key] = CliffTiles.make_piece(sides, overhangs, _rock_ramp, bevel, variant, crag)
	var piece: CliffTiles.Piece = _pieces[key]
	var corner := _corner(map, tx, ty)
	var rect := Rect2i(0, 0, T, T)
	for i: int in piece.masks:
		var d: Vector2i = Terrain.N8[i]
		img.blit_rect_mask(_base[(ty + d.y) * map.width + tx + d.x], piece.masks[i], rect, corner)
	if not crag:
		img.blend_rect(piece.rock, rect, corner)
		return
	# Natural rock: craggy stone and earth, shaded by the piece's light.
	var gx := (tx + map.origin.x) * T
	var gy := (map.height - 1 - ty - map.origin.y) * T
	for y: int in T:
		for x: int in T:
			var lit := piece.rock.get_pixel(x, y)
			if lit.a < 0.5:
				continue
			var c := _rock_dark
			if lit.r > 0.0:
				c = _crag_color(gx + x, gy + y, lit.r)
			img.set_pixelv(corner + Vector2i(x, y), c)


## Size of the tiling craggy rock and earth textures (pixels).
const CRAG := 96


## A natural rock face's color at map pixel ([param px], [param py]) (y down) with light
## [param lit] (0..1, from the cliff piece): broken, faceted stone with patches of earth.
func _crag_color(px: int, py: int, lit: float) -> Color:
	var u := posmod(px, CRAG)
	var v := posmod(py, CRAG)
	var earth := _value_noise(px / 26.0, py / 18.0) + 0.3 * (lit - 0.5)
	var c: Color
	if earth > 0.6:
		c = _dirt.get_pixel(u, v)
	elif earth > 0.56 and (px + py) % 2 == 0:
		c = _dirt.get_pixel(u, v)
	else:
		c = _crag.get_pixel(posmod(px + 37 * (py / CRAG), CRAG), v)
	var f := lerpf(0.55, 1.05, lit)
	return Color(minf(1.0, c.r * f), minf(1.0, c.g * f), minf(1.0, c.b * f))


## Smooth 0..1 noise over map pixels.
static func _value_noise(x: float, y: float) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_h01(ix, iy), _h01(ix + 1, iy), fx)
	var b := lerpf(_h01(ix, iy + 1), _h01(ix + 1, iy + 1), fx)
	return lerpf(a, b, fy)


static func _h01(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h >> 8) & 1023) / 1023.0


## Craggy stone that tiles every [constant CRAG] pixels: broken into angular facets of
## different tones (lit on their upper left, shaded lower right) with dark cracks between.
static func _make_crag(ramp: Array[Color]) -> Image:
	var img := Image.create_empty(CRAG, CRAG, false, Image.FORMAT_RGBA8)
	var cell := 6
	var n := CRAG / cell
	var points: Array[Vector2] = []
	for j: int in n:
		for i: int in n:
			points.append(Vector2(i * cell + 1.0 + _h01(i, j + 300) * (cell - 2), j * cell + 1.0 + _h01(i + 300, j) * (cell - 2)))
	var top := ramp.size() - 1
	for y: int in CRAG:
		for x: int in CRAG:
			var p := Vector2(x + 0.5, y + 0.5)
			var d1 := INF
			var d2 := INF
			var best := 0
			var at := Vector2.ZERO
			var ci := x / cell
			var cj := y / cell
			for dj: int in [-1, 0, 1]:
				for di: int in [-1, 0, 1]:
					var i := posmod(ci + di, n)
					var j := posmod(cj + dj, n)
					# The neighbor's point, shifted a whole tile when it wraps around.
					var q := points[j * n + i] + Vector2(ci + di - i, cj + dj - j) * cell
					# Squeezed sideways: the face breaks in tall, angular shards.
					var dv := (p - q) * Vector2(1.3, 0.75)
					var d := dv.length()
					if d < d1:
						d2 = d1
						d1 = d
						best = j * n + i
						at = q
					elif d < d2:
						d2 = d
			var tone := 2.0 + floorf(_h01(best, 77) * 1.99)
			var side := (p - at).normalized().dot(Vector2(-0.7071, -0.7071))
			tone += 1.0 if side > 0.6 else (-1.0 if side < -0.3 else 0.0)
			if d2 - d1 < 0.7:
				tone = 0.0
			elif d2 - d1 < 1.6 and side < 0.2:
				tone = minf(tone, 1.0)
			img.set_pixel(x, y, ramp[clampi(int(tone), 0, top)])
	return img


## Packed earth with grit and a few stones, tiling every [constant CRAG] pixels.
static func _make_dirt(ramp: Array[Color]) -> Image:
	var img := Image.create_empty(CRAG, CRAG, false, Image.FORMAT_RGBA8)
	var top := ramp.size() - 1
	var mid := top / 2
	for y: int in CRAG:
		for x: int in CRAG:
			var t := mid
			var r := _h01(x, y + 911)
			if r > 0.86:
				t = mid + 1
			elif r < 0.12:
				t = mid - 1
			img.set_pixel(x, y, ramp[clampi(t, 0, top)])
	for k: int in 40:
		var x := int(_h01(k, 5) * CRAG)
		var y := int(_h01(k, 9) * CRAG)
		img.set_pixel(x, y, ramp[top])
		img.set_pixel((x + 1) % CRAG, y, ramp[mini(top, mid + 1)])
		img.set_pixel(x, (y + 1) % CRAG, ramp[maxi(0, mid - 2)])
	return img


## Shades a bank cell as one piece of a connected bank (see [method CliffTiles.make_bank]).
func _bank(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var tier: int = map.tiers[ty * map.width + tx]
	var sides: Array[int] = []
	var key := ""
	for d: Vector2i in Terrain.N8:
		var nx := tx + d.x
		var ny := ty + d.y
		var side := CliffTiles.Side.SAME
		if nx >= 0 and ny >= 0 and nx < map.width and ny < map.height:
			var j := ny * map.width + nx
			var g := map.grounds[map.ground[j]]
			if map.rise[j] == 1 and map.tiers[j] == tier:
				side = CliffTiles.Side.HIGH_GROUND
			elif map.banks[j] == 0 and not _is_cliff(map, nx, ny) and g.layer >= 0:
				side = CliffTiles.Side.LOW
		sides.append(side)
		key += str(side)
	if not _banks.has(key):
		_banks[key] = CliffTiles.make_bank(sides)
	img.blend_rect(_banks[key], Rect2i(0, 0, T, T), _corner(map, tx, ty))


## Lays the edges of higher-layer neighbors over a ground cell (see [CliffTiles]).
func _layer_edge(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var mine := map.ground_at(tx, ty)
	if mine.layer < 0 or _is_cliff(map, tx, ty):
		return
	var layers: Array[int] = []
	var overhangs: Array[int] = []
	var any := false
	for d: Vector2i in Terrain.N8:
		var n := map.ground_at(tx + d.x, ty + d.y)
		var layer := -1
		var over := 0
		if n != null and not _is_cliff(map, tx + d.x, ty + d.y):
			layer = n.layer
			over = n.overhang
		if layer > mine.layer and over > 0:
			any = true
		else:
			# Neighbors that don't overhang this cell don't change its look.
			layer = -1
			over = 0
		layers.append(layer)
		overhangs.append(over)
	if not any:
		return
	# Only the order of the overhanging layers matters: rank them (1 = lowest).
	var ranks: Array[int] = []
	for layer: int in layers:
		var rank := 0
		if layer >= 0:
			var below: Dictionary = {}
			for other: int in layers:
				if other >= 0 and other <= layer:
					below[other] = true
			rank = below.size()
		ranks.append(rank)
	# A corner neighbor hidden behind the two side neighbors next to it changes nothing.
	for c: Array[int] in [[0, 1, 3], [2, 1, 4], [5, 3, 6], [7, 4, 6]] as Array[Array]:
		if ranks[c[0]] > 0 and ranks[c[1]] >= ranks[c[0]] and ranks[c[2]] >= ranks[c[0]] and overhangs[c[1]] >= overhangs[c[0]] and overhangs[c[2]] >= overhangs[c[0]]:
			ranks[c[0]] = 0
			overhangs[c[0]] = 0
	var variant := map_hash(map, tx, ty) % 2
	var key := "%d:%s:%s" % [variant, ranks, overhangs]
	if not _edges.has(key):
		_edges[key] = CliffTiles.make_edge(ranks, overhangs, 0, variant)
	var edge: CliffTiles.Edge = _edges[key]
	var corner := _corner(map, tx, ty)
	var rect := Rect2i(0, 0, T, T)
	if edge.shadow != null:
		img.blend_rect(edge.shadow, rect, corner)
	for i: int in edge.masks:
		var d: Vector2i = Terrain.N8[i]
		img.blit_rect_mask(_base[(ty + d.y) * map.width + tx + d.x], edge.masks[i], rect, corner)


## A sprite as tiles, the upper row first: a larger one is a pattern that goes on from tile to tile.
static func _tiles_of(image: Image) -> Array[Image]:
	var out: Array[Image] = []
	for y: int in image.get_height() / T:
		for x: int in image.get_width() / T:
			out.append(image.get_region(Rect2i(x * T, y * T, T, T)))
	return out


func _cell_image(map: DungeonMap, tx: int, ty: int) -> Image:
	var ground := map.ground[ty * map.width + tx]
	var variants: Array = _images[ground]
	var wide := _patterns[ground]
	if wide > 0:
		return variants[posmod(-ty - map.origin.y, wide) * wide + posmod(tx + map.origin.x, wide)]
	return variants[map_hash(map, tx, ty) % variants.size()]


## A cliff cell's look in the seamless-rock or grassy-bank style (see [enum CliffStyle]).
func _styled_cliff(map: DungeonMap, tx: int, ty: int, style: int) -> Image:
	var face := map.ground[ty * map.width + tx] == _def.role("face")
	var key := ""
	var src: Image
	if style == CliffStyle.SEAMLESS_ROCK:
		var rock: Array = _images[_def.role("face")]
		src = rock[0]
		key = "rock:%s" % face
	else:
		var high := _high_neighbor(map, tx, ty)
		src = _cell_image(map, high.x, high.y) if high.x >= 0 else _cell_image(map, tx, ty)
		key = "bank:%d:%s" % [src.get_instance_id(), face]
	if not _styled.has(key):
		var out := src.duplicate() as Image
		for y: int in T:
			for x: int in T:
				var c := out.get_pixel(x, y)
				var f := 1.0
				if style == CliffStyle.SEAMLESS_ROCK:
					f = 1.0 if face else 1.2
				elif face:
					# An earth bank: darker toward its foot, with vertical runnels.
					f = 0.72 - 0.18 * y / T
					if (x * 7 + y / 4) % 5 == 0:
						f *= 0.8
				else:
					f = 0.82
				out.set_pixel(x, y, Color(minf(1.0, c.r * f), minf(1.0, c.g * f), minf(1.0, c.b * f), c.a))
		_styled[key] = out
	return _styled[key]


## The open, higher neighbor a cliff cell belongs to (highest level among its 8
## neighbors), or (-1, -1).
func _high_neighbor(map: DungeonMap, tx: int, ty: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_tier: int = map.tiers[ty * map.width + tx]
	for d: Vector2i in Terrain.N8:
		var at := Vector2i(tx + d.x, ty + d.y)
		var g := map.ground_at(at.x, at.y)
		if g == null or not g.walkable or g.wade or g.layer < 0:
			continue
		var t: int = map.tiers[at.y * map.width + at.x]
		if t > best_tier:
			best_tier = t
			best = at
	return best


func _is_cliff(map: DungeonMap, tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map.width or ty >= map.height:
		return false
	var gi: int = map.ground[ty * map.width + tx]
	return gi == _def.role("face") or gi == _def.role("top") or gi == _def.role("crag")


## Lower open ground (or water) next to a cliff, where the cliff shows an edge.
func _is_low(map: DungeonMap, tx: int, ty: int) -> bool:
	var g := map.ground_at(tx, ty)
	if g == null or _is_cliff(map, tx, ty):
		return false
	var gi: int = map.ground[ty * map.width + tx]
	return gi != _def.role("rampNS") and gi != _def.role("rampEW") and not _is_door(gi)


## Ties a cliff cell into the land: on each side that touches higher ground, that ground
## hangs over the rock in a ragged lip with a dark line under it; on each side that drops
## to lower ground, the rock ends in a dark edge and the lower ground creeps up over it.
## Outer corners toward lower ground are cut on a diagonal (showing that ground), so ridges
## run smooth instead of in square steps.
func _dress_cliff(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var corner := _corner(map, tx, ty)
	var hsh := map_hash(map, tx, ty)
	var tier: int = map.tiers[ty * map.width + tx]
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx := tx + d.x
		var ny := ty + d.y
		var n := map.ground_at(nx, ny)
		if n == null:
			continue
		var side: Image = _base[ny * map.width + nx]
		if n.walkable and n.layer >= 0 and map.tiers[ny * map.width + nx] > tier:
			_edge(img, corner, d, hsh, side, 2, _rock_dark)
		elif _is_low(map, nx, ny):
			_edge(img, corner, d, hsh + 7, side, 0, _rock_dark)
	for dx: int in [-1, 1]:
		for dy: int in [-1, 1]:
			if _is_low(map, tx + dx, ty) and _is_low(map, tx, ty + dy) and _is_low(map, tx + dx, ty + dy):
				_cut_corner(img, map, Vector2i(tx, ty), Vector2i(dx, dy))


## Stairs get a low rock wall on each side that isn't more stairs, so a two-wide flight
## reads as one.
func _dress_stairs(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var gi: int = map.ground[ty * map.width + tx]
	var sides: Array[Vector2i] = []
	if gi == _def.role("rampNS"):
		sides = [Vector2i(1, 0), Vector2i(-1, 0)]
	elif gi == _def.role("rampEW"):
		sides = [Vector2i(0, 1), Vector2i(0, -1)]
	for d: Vector2i in sides:
		var n := Vector2i(tx + d.x, ty + d.y)
		if n.x >= 0 and n.y >= 0 and n.x < map.width and n.y < map.height and map.ground[n.y * map.width + n.x] == gi:
			continue
		var corner := _corner(map, tx, ty)
		for k: int in T:
			img.set_pixelv(corner + _edge_pixel(d, k, 0), _rock_dark)
			var c := img.get_pixelv(corner + _edge_pixel(d, k, 1))
			img.set_pixelv(corner + _edge_pixel(d, k, 1), c.darkened(0.35))


## A road goes up a level on a slope: over so many cells to either side of where the levels meet, lighter the closer if
## it faces the sun and darker if it faces away.
const SLOPE_CELLS := 2

func _dress_slope(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	if not _is_road(map, tx, ty):
		return
	var tier: int = map.tiers[ty * map.width + tx]
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		# How many cells on the levels meet; [param d] goes up from here, or down.
		for k: int in SLOPE_CELLS:
			var on := Vector2i(tx, ty) + d * (k + 1)
			if not _is_road(map, on.x, on.y):
				break
			var other: int = map.tiers[on.y * map.width + on.x]
			if other == tier:
				continue
			var up := d if other > tier else -d
			# The sun is up and to the left.
			var tone := 0.24 if up == Vector2i(0, -1) or up == Vector2i(1, 0) else -0.3
			var corner := _corner(map, tx, ty)
			for across: int in T:
				for j: int in T:
					var at := corner + _edge_pixel(d, across, j)
					var near := 1.0 - (k * T + j) / float(SLOPE_CELLS * T)
					# In a few flat tones, their edges dithered.
					var step := clampf(floorf(near * 4.0 + 0.5 * ((across + j) % 2)) / 4.0, 0.0, 1.0)
					var c := img.get_pixelv(at)
					img.set_pixelv(at, c.lightened(tone * step) if tone > 0.0 else c.darkened(-tone * step))
			break


func _is_road(map: DungeonMap, tx: int, ty: int) -> bool:
	return tx >= 0 and ty >= 0 and tx < map.width and ty < map.height and map.ground_at(tx, ty) != null and map.ground_at(tx, ty).id.begins_with("road")


## Along the side of a cliff cell facing world direction [param d]: the neighbor's ground
## ([param side]) spills [param base] + 0..2 ragged pixels over the rock, then a line of
## [param line] color.
func _edge(img: Image, corner: Vector2i, d: Vector2i, hsh: int, side: Image, base: int, line: Color) -> void:
	for k: int in T:
		var depth := base + ((hsh >> (k % 11)) & 1) + (1 if (k * 5 + hsh) % 7 == 0 else 0)
		for j: int in depth:
			var local := _edge_pixel(d, k, j)
			img.set_pixelv(corner + local, side.get_pixelv(local))
		img.set_pixelv(corner + _edge_pixel(d, k, depth), line)


## Pixel [param j] in from the side facing world direction [param d], [param k] along it.
func _edge_pixel(d: Vector2i, k: int, j: int) -> Vector2i:
	if d.x == 1:
		return Vector2i(T - 1 - j, k)
	if d.x == -1:
		return Vector2i(j, k)
	if d.y == 1:
		return Vector2i(k, j)
	return Vector2i(k, T - 1 - j)


## Cuts the corner of a cliff cell toward world direction [param d] (diagonal) on a slant,
## filling it with the lower ground next to it and edging the cut in dark rock.
func _cut_corner(img: Image, map: DungeonMap, cell: Vector2i, d: Vector2i) -> void:
	const CUT := 7
	var corner := _corner(map, cell.x, cell.y)
	var fill: Image = _base[cell.y * map.width + cell.x + d.x]
	for a: int in CUT + 1:
		for b: int in CUT + 1 - a:
			# a across from the corner's side, b up/down from its other side (image y down).
			var x := T - 1 - a if d.x == 1 else a
			var y := b if d.y == 1 else T - 1 - b
			var edge := a + b >= CUT - 1
			img.set_pixel(corner.x + x, corner.y + y, _rock_dark if edge else fill.get_pixel(x, y))


## One brightness per cell, y down like [method bake], stored as value - 0.5 in red (so
## 0.5 is unchanged). [GroundLayer] blends it between cells and dithers it.
static func shade_map(map: DungeonMap, slope_strength: float, level_step: float = 0.05, pieces: bool = false) -> Image:
	var img := Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
	for ty: int in map.height:
		for tx: int in map.width:
			var b := 1.0 + brightness(map, tx, ty, slope_strength, level_step, pieces)
			img.set_pixel(tx, map.height - 1 - ty, Color(clampf(b - 0.5, 0.0, 1.0), 0.0, 0.0, 1.0))
	return img


## Top-left pixel of a cell in the baked image.
func _corner(map: DungeonMap, tx: int, ty: int) -> Vector2i:
	return Vector2i(tx * T, (map.height - 1 - ty) * T) - _off


## How opaque a bridge's pixels are: this tells [GroundLayer] to draw no waves over them.
const DRY := 0.95
## How high (px) a bridge's deck is over the water, and how far its shadow falls beside it.
const DECK_HIGH := 11
const DECK_SHADOW := 9
const WOOD_FACE: Array[Color] = [Color("#2b1d16"), Color("#4a3324"), Color("#6b4b31"), Color("#8a6440")]
const STONE_FACE: Array[Color] = [Color("#4a443b"), Color("#5e564b"), Color("#80786b"), Color("#a39b8c")]


static func _is_bridge(map: DungeonMap, tx: int, ty: int) -> bool:
	return tx >= 0 and ty >= 0 and tx < map.width and ty < map.height and map.grounds[map.ground[ty * map.width + tx]].id.begins_with("bridge")


## How many tiles (up to [constant LandMaker.RAMP]) of the bridge at ([param tx], [param ty]) are left before its end on land toward
## [param d]. Where it has fallen in it is as high as in the middle.
static func _to_ramp_end(map: DungeonMap, tx: int, ty: int, d: Vector2i) -> int:
	for k: int in LandMaker.RAMP:
		var c := Vector2i(tx, ty) + d * (k + 1)
		if _is_bridge(map, c.x, c.y):
			continue
		if c.x < 0 or c.y < 0 or c.x >= map.width or c.y >= map.height:
			break
		var g := map.ground_at(c.x, c.y)
		return LandMaker.RAMP if g.wade or g.swim else k
	return LandMaker.RAMP


## Makes a bridge stand over what it crosses (David, Dec 26): it climbs a ramp at each end, its south side shows
## what holds it up, and its shadow falls beside it.
func _raise_bridge(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var id := map.ground_at(tx, ty).id
	var ew := id.contains("_ew")
	var face := STONE_FACE if id.begins_with("bridge_stone") else WOOD_FACE
	var stone := face == STONE_FACE
	var corner := _corner(map, tx, ty)
	var bounds := Rect2i(Vector2i.ZERO, img.get_size())
	# Toward the sun (west or north) and away from it.
	var sunny := _to_ramp_end(map, tx, ty, Vector2i(-1, 0) if ew else Vector2i(0, 1))
	var shady := _to_ramp_end(map, tx, ty, Vector2i(1, 0) if ew else Vector2i(0, -1))
	var high: Array[float] = []
	for u: int in T:
		var up := minf((sunny * T + u + 0.5) / (LandMaker.RAMP * T), (shady * T + T - u - 0.5) / (LandMaker.RAMP * T))
		high.append(minf(up, 1.0))
	for v: int in T:
		for u: int in T:
			var along := u if ew else v
			var light := 1.0
			if sunny < LandMaker.RAMP:
				light = 1.16
				if sunny == LandMaker.RAMP - 1 and along == T - 1:
					light = 1.4
			elif shady < LandMaker.RAMP:
				light = 0.76
				if shady == LandMaker.RAMP - 1 and along == 0:
					light = 1.3
			var c := img.get_pixelv(corner + Vector2i(u, v)) * light
			img.set_pixelv(corner + Vector2i(u, v), Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), DRY))
	var gx := posmod(tx + map.origin.x, 2) * T
	if not _is_bridge(map, tx, ty - 1) and (ew or shady == LandMaker.RAMP):
		for u: int in T:
			var tall := roundi(DECK_HIGH * (high[u] if ew else 1.0))
			# A pillar every two tiles, a post every tile.
			var x := gx + u
			var post := (x < 5 or x >= 27) if stone else x % T < 3
			for v: int in tall + 5:
				var at := corner + Vector2i(u, T + v)
				if not bounds.has_point(at):
					continue
				var under := img.get_pixelv(at)
				var c := Color(under.r * 0.5, under.g * 0.52, under.b * 0.6)
				if v < 3 or (stone and not post and v < 3 + int(absf(x - 15.5) / 3.0)):
					c = face[[2, 1, 0, 1, 1, 1, 1][mini(v, 6)]]
				elif post and v < tall:
					c = face[2 if x % T in [0, 11] else 1] if v < tall - 1 else face[0]
				elif v >= tall:
					c = Color(under.r * 0.7, under.g * 0.72, under.b * 0.78)
				img.set_pixelv(at, Color(c, DRY))
	if not ew:
		for side: int in [-1, 1]:
			if _is_bridge(map, tx + side, ty):
				continue
			for v: int in T:
				var tall := high[v]
				# What holds it up sticks out a little on both sides; the shadow is only on the one away from the sun.
				var post := v % 8 < 3 and tall > 0.4 and not stone or stone and v < 6 and tall > 0.4
				for u: int in roundi(DECK_SHADOW * tall) if side > 0 else 3 if post else 0:
					var at := corner + Vector2i(T + u if side > 0 else -1 - u, v)
					if not bounds.has_point(at):
						continue
					var c := img.get_pixelv(at)
					c = Color(c.r * 0.58, c.g * 0.6, c.b * 0.68)
					if post and u < 3:
						c = face[[2, 1, 0][u]]
					img.set_pixelv(at, Color(c, DRY))


## Spills cell [param from]'s ground a ragged 1 to 3 pixels into its neighbor at
## [param d] (world y up), continuing its pattern so it reads as the same ground.
func _fray(img: Image, map: DungeonMap, from: Vector2i, d: Vector2i, src: Image) -> void:
	var corner := _corner(map, from.x + d.x, from.y + d.y)
	var hsh := cell_hash((from.x + map.origin.x) * 3 + d.x, (from.y + map.origin.y) * 3 + d.y)
	for k: int in T:
		var depth := 1 + ((hsh >> (k % 13)) & 1) + (1 if (k * 7 + hsh) % 5 == 0 else 0)
		# Fewer pixels near the corners, so frays don't form hard squares.
		if k == 0 or k == T - 1:
			depth -= 1
		for j: int in depth:
			var local := Vector2i.ZERO
			if d.x == 1:
				local = Vector2i(j, k)
			elif d.x == -1:
				local = Vector2i(T - 1 - j, k)
			elif d.y == 1:
				local = Vector2i(k, T - 1 - j)
			else:
				local = Vector2i(k, j)
			img.set_pixelv(corner + local, src.get_pixelv(local))


## Rock is lit at the top of a drop and dark at its foot: a rim fades from the side
## touching higher ground to the side dropping to lower ground; a face darkens downward.
## Stepped bands, like the rest of the pixel art.
func _bevel(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var corner := _corner(map, tx, ty)
	var tier: int = map.tiers[ty * map.width + tx]
	var face := map.ground[ty * map.width + tx] == _def.role("face")
	var lows: Array[Vector2i] = []
	var highs: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx := tx + d.x
		var ny := ty + d.y
		if nx < 0 or ny < 0 or nx >= map.width or ny >= map.height:
			continue
		if _is_low(map, nx, ny):
			lows.append(d)
		elif map.tiers[ny * map.width + nx] > tier:
			highs.append(d)
	if lows.is_empty() and not face:
		return
	for y: int in T:
		for x: int in T:
			var t := 0.0
			if face:
				t = float(y) / (T - 1)
			else:
				var dl := T
				for d: Vector2i in lows:
					dl = mini(dl, _edge_distance(d, x, y))
				var dh := T
				for d: Vector2i in highs:
					dh = mini(dh, _edge_distance(d, x, y))
				t = float(dh) / float(dh + dl) if not highs.is_empty() else 1.0 - float(dl) / T
			var f := snappedf(lerpf(1.2, 0.62, t), 0.08)
			var c := img.get_pixel(corner.x + x, corner.y + y)
			img.set_pixel(corner.x + x, corner.y + y, Color(minf(1.0, c.r * f), minf(1.0, c.g * f), minf(1.0, c.b * f), c.a))


## Pixels from local (x, y) (image y down) to the cell's side facing world direction [param d].
func _edge_distance(d: Vector2i, x: int, y: int) -> int:
	if d.x == 1:
		return T - 1 - x
	if d.x == -1:
		return x
	if d.y == 1:
		return y
	return T - 1 - y


## Higher ground north or west of an open cell (a cliff, or a higher level) throws a
## shadow onto it from that side, the sun being up and to the left.
func _cast_shadow(img: Image, map: DungeonMap, tx: int, ty: int) -> void:
	var corner := _corner(map, tx, ty)
	var tier: int = map.tiers[ty * map.width + tx]
	# A road comes down on a slope: no edge there to cast one.
	var road := _is_road(map, tx, ty)
	var from_north := _casts(map, tx, ty + 1, tier) and not (road and _is_road(map, tx, ty + 1))
	var from_west := _casts(map, tx - 1, ty, tier) and not (road and _is_road(map, tx - 1, ty))
	var from_corner := not from_north and not from_west and _casts(map, tx - 1, ty + 1, tier) and not (road and _is_road(map, tx - 1, ty + 1))
	if not (from_north or from_west or from_corner):
		return
	const REACH := 6
	for y: int in REACH:
		for x: int in T:
			var dist := T
			if from_north:
				dist = mini(dist, y)
			if from_west:
				dist = mini(dist, x)
			if from_corner:
				dist = mini(dist, maxi(x, y))
			if dist >= REACH:
				continue
			var f := 0.55 + 0.07 * dist
			var c := img.get_pixel(corner.x + x, corner.y + y)
			img.set_pixel(corner.x + x, corner.y + y, Color(c.r * f, c.g * f, c.b * f, c.a))
	if from_west:
		for y: int in range(REACH, T):
			for x: int in REACH:
				var f := 0.55 + 0.07 * x
				var c := img.get_pixel(corner.x + x, corner.y + y)
				img.set_pixel(corner.x + x, corner.y + y, Color(c.r * f, c.g * f, c.b * f, c.a))


func _casts(map: DungeonMap, tx: int, ty: int, tier: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map.width or ty >= map.height:
		return false
	# A cliff cell sits on the lower level of its drop: it rises from my level (casting
	# onto me) unless it is below me.
	if _is_cliff(map, tx, ty):
		return map.tiers[ty * map.width + tx] >= tier
	return map.tiers[ty * map.width + tx] > tier and map.ground_at(tx, ty).walkable


## A short shadow along a cell's top edge (the foot of a cliff face).
func _shade_top(img: Image, corner: Vector2i) -> void:
	var dark: Array[float] = [0.6, 0.75, 0.88]
	for j: int in dark.size():
		for x: int in T:
			var c := img.get_pixel(corner.x + x, corner.y + j)
			img.set_pixel(corner.x + x, corner.y + j, Color(c.r * dark[j], c.g * dark[j], c.b * dark[j], c.a))
