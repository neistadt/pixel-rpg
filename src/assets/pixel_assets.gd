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
	return ImageTexture.create_from_image(image)
