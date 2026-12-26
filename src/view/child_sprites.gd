class_name ChildSprites
extends RefCounted
## Pictures of a small child who takes after a grown-up: the paper doll with some rows and columns left out
## (assets/characters/child.json), with the parent's skin and hair.

const PATH := "res://assets/characters/child.json"

## "down:0" -> ImageTexture.
var _textures: Dictionary[String, ImageTexture] = {}


## [param happy]: smiles.
func _init(parent: PaperDoll.Look, race: String, sex: String, seed_value: int, happy: bool) -> void:
	var images := frames(parent, race, sex, seed_value, happy)
	for key: String in images:
		_textures[key] = ImageTexture.create_from_image(images[key])


## Its pictures by "down:0". Can be done on another thread.
static func frames(parent: PaperDoll.Look, race: String, sex: String, seed_value: int, happy: bool) -> Dictionary[String, Image]:
	var out: Dictionary[String, Image] = {}
	var data := PixelAssets.parse_json(PixelAssets.read_text(PATH))
	var look := HeroSprites.roll(sex, race, seed_value)
	look.ramps["skin"] = parent.ramps["skin"]
	var hair := str(parent.ramps["hair"])
	look.ramps["hair"] = (data["never"] as Dictionary).get(hair, hair)
	var swap: Dictionary = (data["swap"] as Dictionary).duplicate()
	if happy:
		swap.merge(data["gladly"], true)
	for i: int in look.parts.size():
		for start: String in swap:
			if look.parts[i].begins_with(start):
				look.parts[i] = str(swap[start])
	var grown := HeroSprites.frames(look)
	for direction: String in PaperDoll.DIRECTIONS:
		var columns: Dictionary = (data["columns"] as Dictionary)[direction]
		for frame: int in PaperDoll.FRAME_COUNT:
			var key := "%s:%d" % [direction, frame]
			if grown.has(key):
				out[key] = _shrink(grown[key], int(data["neck"]), data["rows"], columns)
	return out


## [param from] without those rows and columns, standing on the same line, in a picture as big as before.
static func _shrink(from: Image, neck: int, rows: Array, columns: Dictionary) -> Image:
	var out := Image.create_empty(from.get_width(), from.get_height(), false, from.get_format())
	var y := rows.size()
	for row: int in from.get_height():
		if rows.has(float(row)):
			continue
		var without: Array = columns["head" if row < neck else "body"]
		var x := without.size() / 2
		for column: int in from.get_width():
			if not without.has(float(column)):
				out.set_pixel(x, y, from.get_pixel(column, row))
				x += 1
		y += 1
	return out


func texture(direction: String, frame: int) -> Texture2D:
	return _textures.get("%s:%d" % [direction, frame], null)
