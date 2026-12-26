class_name HeroSprites
extends RefCounted
## Textures for one hero look, built once from the paper-doll data in assets/characters/:
## every direction and frame, plus white "got hit" silhouettes.

const PARTS_PATH := "res://assets/characters/parts.json"
const RAMPS_PATH := "res://assets/characters/ramps.json"
const CREATION_PATH := "res://assets/characters/creation.json"
const POSES_PATH := "res://assets/characters/poses.json"

var look: PaperDoll.Look
var width: int = 0
var height: int = 0
## The hero's skin ramp (light, shade), for anything drawn as their bare hands.
var skin_light: Color = Color.html("#ffcd75")
var skin_shade: Color = Color.html("#ef7d57")
## The sleeve and outline colors, for an arm drawn on its own (a punch).
var sleeve: Color = Color.html("#3b5dc9")
var outline: Color = Color.html("#1a1c2c")
## Every color of the look, by letter (see ramps.json).
var palette: Dictionary = {}
## Direction -> arm name -> [PaperDoll.Arm] (see parts.json "arms").
var arms: Dictionary = {}
## "down:0" -> ImageTexture.
var _textures: Dictionary = {}
var _white: Dictionary = {}
## Name -> [HeroPoses.Pose].
var _poses: Dictionary = {}


static func creation() -> PaperDoll.Creation:
	return PaperDoll.parse_creation(PixelAssets.read_text(CREATION_PATH))


## The look a sex, race and seed roll to. Falls back to the first sex and race.
## [param worn]: the parts they wear by slot ([method Equipment.looks]); null = the whole clothes they were rolled with.
static func roll(sex: String, race: String, seed_value: int, worn: Variant = null) -> PaperDoll.Look:
	var c := creation()
	if c == null:
		push_error("Bad creation data: " + PaperDoll.last_error)
		return null
	var s: String = sex if c.sexes.has(sex) else str(c.sexes.keys()[0])
	var r: String = race if c.races.has(race) else str(c.races.keys()[0])
	var rolled := PaperDoll.roll(c, s, r, seed_value)
	return PaperDoll.dressed(c, rolled, s, worn) if worn is Dictionary and rolled != null else rolled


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
			# The same frame with each arm lifted out, for when that arm moves on its own.
			var by_name: Dictionary = part_set.arms.get(direction, {})
			for arm_name: String in by_name.keys():
				var arm: PaperDoll.Arm = by_name[arm_name]
				var rest := PaperDoll.without(sprite, arm.rect)
				_textures[key + ":-" + arm_name] = PixelAssets.make_texture(rest)
				_white[key + ":-" + arm_name] = PixelAssets.make_texture(rest, {}, true)
			palette = sprite.palette
			if sprite.palette.has(look.arms):
				sleeve = sprite.palette[look.arms]
			if sprite.palette.has("o"):
				outline = sprite.palette["o"]
	arms = part_set.arms
	_poses = HeroPoses.parse(PixelAssets.read_text(POSES_PATH))
	if _poses.is_empty():
		push_error("Bad hero poses: " + PaperDoll.last_error)
	for id: String in _poses:
		var posed := HeroPoses.compose(part_set, ramps, look, _poses[id])
		if posed != null:
			_textures["pose:" + id] = PixelAssets.make_texture(posed)


## Only the pictures of [param of] standing and walking, by "down:0": far less work than all of it, and it can be done
## on another thread.
static func frames(of: PaperDoll.Look) -> Dictionary[String, Image]:
	var out: Dictionary[String, Image] = {}
	var part_set := PaperDoll.parse_parts(PixelAssets.read_text(PARTS_PATH))
	var ramps := PaperDoll.parse_ramps(PixelAssets.read_text(RAMPS_PATH))
	if part_set == null or of == null:
		push_error("Bad hero data: " + PaperDoll.last_error)
		return out
	for direction: String in PaperDoll.DIRECTIONS:
		for frame: int in PaperDoll.FRAME_COUNT:
			var sprite := PaperDoll.compose(part_set, ramps, of, direction, frame)
			if sprite != null:
				out["%s:%d" % [direction, frame]] = PixelAssets.make_image(sprite)
	return out


## [param without_arm]: the frame with that arm lifted out ("" = whole).
func texture(direction: String, frame: int, white: bool = false, without_arm: String = "") -> Texture2D:
	var source: Dictionary = _white if white else _textures
	var key := "%s:%d" % [direction, frame]
	if without_arm != "" and source.has(key + ":-" + without_arm):
		key += ":-" + without_arm
	return source.get(key, null)


## The hero in a pose of assets/characters/poses.json ("lie", "sit"...); null if unknown.
func pose(id: String) -> Texture2D:
	return _textures.get("pose:" + id, null)


## The pixel of that texture that sits where the hero stands.
func pose_feet(id: String) -> Vector2i:
	var p: HeroPoses.Pose = _poses.get(id, null)
	return p.feet if p != null else Vector2i.ZERO
