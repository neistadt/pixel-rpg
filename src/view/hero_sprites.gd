class_name HeroSprites
extends RefCounted
## Textures for one hero look, built once from the paper-doll data in assets/characters/:
## every direction and frame, plus white "got hit" silhouettes.

const PARTS_PATH := "res://assets/characters/parts.json"
const RAMPS_PATH := "res://assets/characters/ramps.json"
const HEROES_PATH := "res://assets/characters/heroes.json"

var look: PaperDoll.Look
var width: int = 0
var height: int = 0
## "down:0" -> ImageTexture.
var _textures: Dictionary = {}
var _white: Dictionary = {}


## Hero id -> Look, in file order.
static func looks() -> Dictionary:
	return PaperDoll.parse_looks(PixelAssets.read_text(HEROES_PATH))


## Falls back to the first hero if [param hero_id] is unknown.
func _init(hero_id: String) -> void:
	var all := looks()
	if all.is_empty():
		push_error("No heroes in " + HEROES_PATH)
		return
	look = all[hero_id] if all.has(hero_id) else all[all.keys()[0]]
	var part_set := PaperDoll.parse_parts(PixelAssets.read_text(PARTS_PATH))
	var ramps := PaperDoll.parse_ramps(PixelAssets.read_text(RAMPS_PATH))
	if part_set == null:
		push_error("Bad hero parts: " + PaperDoll.last_error)
		return
	width = part_set.width
	height = part_set.height
	for direction: String in PaperDoll.DIRECTIONS:
		for frame: int in PaperDoll.FRAME_COUNT:
			var sprite := PaperDoll.compose(part_set, ramps, look, direction, frame)
			if sprite == null:
				push_error("Hero %s %s %d: %s" % [look.id, direction, frame, PaperDoll.last_error])
				continue
			var key := "%s:%d" % [direction, frame]
			_textures[key] = PixelAssets.make_texture(sprite)
			_white[key] = PixelAssets.make_texture(sprite, {}, true)


func texture(direction: String, frame: int, white: bool = false) -> Texture2D:
	var source: Dictionary = _white if white else _textures
	return source.get("%s:%d" % [direction, frame], null)
