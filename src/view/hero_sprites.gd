class_name HeroSprites
extends RefCounted
## Textures for one hero look, built once from the paper-doll data in assets/characters/:
## every direction and frame, plus white "got hit" silhouettes.

const PARTS_PATH := "res://assets/characters/parts.json"
const RAMPS_PATH := "res://assets/characters/ramps.json"
const CREATION_PATH := "res://assets/characters/creation.json"

var look: PaperDoll.Look
var width: int = 0
var height: int = 0
## The hero's skin ramp (light, shade), for anything drawn as their bare hands.
var skin_light: Color = Color.html("#ffcd75")
var skin_shade: Color = Color.html("#ef7d57")
## "down:0" -> ImageTexture.
var _textures: Dictionary = {}
var _white: Dictionary = {}


static func creation() -> PaperDoll.Creation:
	return PaperDoll.parse_creation(PixelAssets.read_text(CREATION_PATH))


## The look a sex, race and seed roll to. Falls back to the first sex and race.
static func roll(sex: String, race: String, seed_value: int) -> PaperDoll.Look:
	var c := creation()
	if c == null:
		push_error("Bad creation data: " + PaperDoll.last_error)
		return null
	var s: String = sex if c.sexes.has(sex) else str(c.sexes.keys()[0])
	var r: String = race if c.races.has(race) else str(c.races.keys()[0])
	return PaperDoll.roll(c, s, r, seed_value)


func _init(hero_look: PaperDoll.Look) -> void:
	look = hero_look
	var part_set := PaperDoll.parse_parts(PixelAssets.read_text(PARTS_PATH))
	var ramps := PaperDoll.parse_ramps(PixelAssets.read_text(RAMPS_PATH))
	if part_set == null or look == null:
		push_error("Bad hero data: " + PaperDoll.last_error)
		return
	var skins: Dictionary = ramps.groups.get("skin", {})
	var skin: Dictionary = skins.get(str(look.ramps.get("skin", "")), {})
	if skin.has("a"):
		skin_light = skin["a"]
	if skin.has("b"):
		skin_shade = skin["b"]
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
