class_name GroundBaker
extends RefCounted
## Paints a whole outdoor map's ground into one image, once per map (and again when a
## look setting changes), so a frame draws one texture instead of hundreds of tiles.
## Each cell gets its ground sprite (a variant per cell), then edges fray: where two ground types
## meet, the higher "layer" (data) spills a few ragged pixels over the lower one. Floors
## at the foot of a cliff face get a short shadow. Hill shading is separate
## ([method shade_map]), so changing it never repaints the ground.

const T := 16
const SUN := Vector2(-0.7071, 0.7071)

var _def: TerrainDef
## Ground index -> Array of variant Images.
var _images: Array = []


func _init(def: TerrainDef) -> void:
	_def = def
	for g: GroundDef in def.grounds:
		var variants: Array[Image] = []
		for path: String in g.sprites:
			var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + path))
			if sprite == null:
				push_error("Bad ground sprite %s: %s" % [path, PixelAssets.last_error])
				var blank := Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
				blank.fill(Color.MAGENTA)
				variants.append(blank)
			else:
				variants.append(PixelAssets.make_image(sprite))
		_images.append(variants)


## A stable per-cell number for picking sprite variants and effects.
static func cell_hash(tx: int, ty: int) -> int:
	var h := (tx * 73856093) ^ (ty * 19349663)
	return absi(h) % 65536


## Brightness change of a ground cell (0 = none): higher levels lighter, and with
## [param slope_strength] > 0 slopes facing the sun brighter and facing away darker.
static func brightness(map: DungeonMap, tx: int, ty: int, slope_strength: float) -> float:
	var g := map.ground_at(tx, ty)
	var level := float(mini(map.tiers[ty * map.width + tx], 8))
	var b := 0.05 * (level - 1.0)
	if slope_strength > 0.0 and g != null and g.walkable and not g.wade:
		# Uphill toward the sun means the slope faces it.
		b += clampf(map.slope_at(tx, ty).dot(SUN) * slope_strength, -0.25, 0.25)
	return b


## The baked ground, y down (row 0 is the map's top, world y = height - 1).
func bake(map: DungeonMap, cliff_shade: bool) -> Image:
	var w := map.width
	var h := map.height
	var img := Image.create_empty(w * T, h * T, false, Image.FORMAT_RGBA8)
	for ty: int in h:
		for tx: int in w:
			img.blit_rect(_cell_image(map, tx, ty), Rect2i(0, 0, T, T), _corner(map, tx, ty))
	for ty: int in h:
		for tx: int in w:
			var a := map.ground_at(tx, ty)
			if a.layer < 0:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var b := map.ground_at(tx + d.x, ty + d.y)
				if b != null and b.layer >= 0 and b.layer < a.layer:
					_fray(img, map, Vector2i(tx, ty), d, _cell_image(map, tx, ty))
	if cliff_shade:
		var face := _def.role("face")
		var door := _def.role("door")
		for ty: int in h - 1:
			for tx: int in w:
				var above: int = map.ground[(ty + 1) * w + tx]
				if map.ground_at(tx, ty).walkable and (above == face or above == door):
					_shade_top(img, _corner(map, tx, ty))
	return img


func _cell_image(map: DungeonMap, tx: int, ty: int) -> Image:
	var variants: Array = _images[map.ground[ty * map.width + tx]]
	return variants[cell_hash(tx, ty) % variants.size()]


## One brightness per cell, y down like [method bake], stored as value - 0.5 in red (so
## 0.5 is unchanged). [GroundLayer] blends it between cells and dithers it.
static func shade_map(map: DungeonMap, slope_strength: float) -> Image:
	var img := Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
	for ty: int in map.height:
		for tx: int in map.width:
			var b := 1.0 + brightness(map, tx, ty, slope_strength)
			img.set_pixel(tx, map.height - 1 - ty, Color(clampf(b - 0.5, 0.0, 1.0), 0.0, 0.0, 1.0))
	return img


## Top-left pixel of a cell in the baked image.
func _corner(map: DungeonMap, tx: int, ty: int) -> Vector2i:
	return Vector2i(tx * T, (map.height - 1 - ty) * T)


## Spills cell [param from]'s ground a ragged 1 to 3 pixels into its neighbor at
## [param d] (world y up), continuing its pattern so it reads as the same ground.
func _fray(img: Image, map: DungeonMap, from: Vector2i, d: Vector2i, src: Image) -> void:
	var corner := _corner(map, from.x + d.x, from.y + d.y)
	var hsh := cell_hash(from.x * 3 + d.x, from.y * 3 + d.y)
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


## A short shadow along a cell's top edge (the foot of a cliff face).
func _shade_top(img: Image, corner: Vector2i) -> void:
	var dark: Array[float] = [0.6, 0.75, 0.88]
	for j: int in dark.size():
		for x: int in T:
			var c := img.get_pixel(corner.x + x, corner.y + j)
			img.set_pixel(corner.x + x, corner.y + j, Color(c.r * dark[j], c.g * dark[j], c.b * dark[j], c.a))
