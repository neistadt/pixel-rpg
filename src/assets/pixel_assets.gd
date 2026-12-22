class_name PixelAssets
extends RefCounted
## Parses the JSON art formats in assets/. Pure: no nodes, so tests can call it directly.
## Invalid data returns null and sets [member last_error] instead of throwing.

static var last_error: String = ""


class PixelFont:
	extends RefCounted
	var width: int = 0
	var height: int = 0
	## Single-character String -> PackedStringArray of rows ('#' on, '.' off), top row first.
	var glyphs: Dictionary = {}


class IndexedSprite:
	extends RefCounted
	var width: int = 0
	var height: int = 0
	## Single-character String -> Color. '.' is transparent.
	var palette: Dictionary = {}
	var pixels: PackedStringArray = PackedStringArray()


## A sprite's outline as data, so effects can hug any enemy's shape and size: per column,
## the topmost and bottommost opaque row (-1 for an empty column), plus the opaque bounds.
class Outline:
	extends RefCounted
	var width: int = 0
	var height: int = 0
	var top: PackedInt32Array = PackedInt32Array()
	var bottom: PackedInt32Array = PackedInt32Array()
	## Opaque pixels' bounding box, rows counted from the top.
	var bounds: Rect2i = Rect2i()


static func read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func parse_json(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		last_error = "Not a JSON object"
		return {}
	return data


static func parse_font(text: String) -> PixelFont:
	var d: Dictionary = parse_json(text)
	var font := PixelFont.new()
	font.width = int(d.get("width", 0))
	font.height = int(d.get("height", 0))
	var glyphs: Dictionary = d.get("glyphs", {})
	for key: String in glyphs.keys():
		var rows_array: Array = glyphs[key]
		var rows := PackedStringArray(rows_array)
		if key.length() != 1 or rows.size() != font.height:
			last_error = "Glyph '%s' must be %dx%d" % [key, font.width, font.height]
			return null
		for row: String in rows:
			if row.length() != font.width:
				last_error = "Glyph '%s' must be %dx%d" % [key, font.width, font.height]
				return null
		font.glyphs[key] = rows
	return font


static func parse_sprite(text: String) -> IndexedSprite:
	var d: Dictionary = parse_json(text)
	var sprite := IndexedSprite.new()
	sprite.width = int(d.get("width", 0))
	sprite.height = int(d.get("height", 0))
	sprite.palette = parse_palette(d.get("palette", {}))
	var pixel_rows: Array = d.get("pixels", [])
	sprite.pixels = PackedStringArray(pixel_rows)
	if sprite.pixels.size() != sprite.height:
		last_error = "Sprite pixels must be %dx%d" % [sprite.width, sprite.height]
		return null
	for row: String in sprite.pixels:
		if row.length() != sprite.width:
			last_error = "Sprite pixels must be %dx%d" % [sprite.width, sprite.height]
			return null
		for i: int in row.length():
			var c: String = row[i]
			if c != "." and not sprite.palette.has(c):
				last_error = "Pixel '%s' has no palette entry" % c
				return null
	return sprite


## The other pictures of a sprite ("frames": name -> list of pixel rows, same size and palette):
## name -> Array[IndexedSprite]. Empty if it has none, or if one is broken (see [member last_error]).
static func parse_frames(text: String) -> Dictionary:
	var d: Dictionary = parse_json(text)
	var result: Dictionary = {}
	var frames: Dictionary = d.get("frames", {})
	for name: String in frames:
		var sprites: Array[IndexedSprite] = []
		for rows: Variant in frames[name]:
			var one := d.duplicate()
			one.erase("frames")
			one["pixels"] = rows
			var sprite := parse_sprite(JSON.stringify(one))
			if sprite == null:
				last_error = "Frame '%s': %s" % [name, last_error]
				return {}
			sprites.append(sprite)
		result[name] = sprites
	return result


static func parse_palette(value: Variant) -> Dictionary:
	var palette: Dictionary = {}
	if typeof(value) != TYPE_DICTIONARY:
		return palette
	var source: Dictionary = value
	for key: String in source.keys():
		if key.length() != 1 or key == ".":
			continue
		palette[key] = parse_color(str(source[key]))
	return palette


## "#RRGGBB" to an opaque Color.
static func parse_color(hex: String) -> Color:
	return Color.html(hex)


## Builds a texture from a sprite. With [param silhouette], every opaque pixel is white
## (the "got hit" flash).
static func make_texture(sprite: IndexedSprite, palette_override: Dictionary = {}, silhouette: bool = false) -> ImageTexture:
	return ImageTexture.create_from_image(make_image(sprite, palette_override, silhouette))


static func make_image(sprite: IndexedSprite, palette_override: Dictionary = {}, silhouette: bool = false) -> Image:
	var palette: Dictionary = sprite.palette.duplicate()
	palette.merge(palette_override, true)
	var image := Image.create_empty(sprite.width, sprite.height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y: int in sprite.height:
		var row: String = sprite.pixels[y]
		for x: int in sprite.width:
			var c: String = row[x]
			if palette.has(c):
				var color: Color = palette[c]
				image.set_pixel(x, y, Color.WHITE if silhouette else color)
	return image


static func outline(sprite: IndexedSprite) -> Outline:
	var o := Outline.new()
	o.width = sprite.width
	o.height = sprite.height
	o.top.resize(sprite.width)
	o.bottom.resize(sprite.width)
	o.top.fill(-1)
	o.bottom.fill(-1)
	var first := true
	for y: int in sprite.height:
		var row: String = sprite.pixels[y]
		for x: int in sprite.width:
			if row[x] == ".":
				continue
			if o.top[x] < 0:
				o.top[x] = y
			o.bottom[x] = y
			if first:
				o.bounds = Rect2i(x, y, 1, 1)
				first = false
			else:
				o.bounds = o.bounds.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
	return o
