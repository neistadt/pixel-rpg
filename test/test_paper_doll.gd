extends TestCase

const PARTS := '{"width":2,"height":1,"parts":{' \
	+ '"body":{"directions":{"down":[["aa"],["ab"],["ba"]],"up":[["aa"]],"side":[["aa"]]}},' \
	+ '"hat":{"directions":{"down":[["h."]],"up":[["hh"]],"side":[[".h"]]}}}}'
const RAMPS := '{"base":{"b":"#000000"},"groups":{"skin":{"pale":{"a":"#ffffff"},"dark":{"a":"#333333"}},' \
	+ '"hair":{"red":{"h":"#ff0000"}}}}'


func _look(parts: Array[String], skin: String) -> PaperDoll.Look:
	var look := PaperDoll.Look.new()
	look.parts = PackedStringArray(parts)
	look.ramps = {"skin": skin, "hair": "red"}
	return look


func test_later_parts_cover_earlier_ones() -> void:
	var part_set := PaperDoll.parse_parts(PARTS)
	var sprite := PaperDoll.compose(part_set, PaperDoll.parse_ramps(RAMPS), _look(["body", "hat"], "pale"), "down", 0)
	eq(sprite.pixels[0], "ha", "hat over body")
	sprite = PaperDoll.compose(part_set, PaperDoll.parse_ramps(RAMPS), _look(["hat", "body"], "pale"), "down", 0)
	eq(sprite.pixels[0], "aa", "body over hat")


func test_single_frame_parts_serve_every_frame() -> void:
	var part_set := PaperDoll.parse_parts(PARTS)
	var sprite := PaperDoll.compose(part_set, PaperDoll.parse_ramps(RAMPS), _look(["body", "hat"], "pale"), "down", 2)
	eq(sprite.pixels[0], "ha", "walk frame of body, only hat frame")
	sprite = PaperDoll.compose(part_set, PaperDoll.parse_ramps(RAMPS), _look(["body"], "pale"), "up", 1)
	eq(sprite.pixels[0], "aa", "up has one frame")


func test_ramp_swap_recolors() -> void:
	var ramps := PaperDoll.parse_ramps(RAMPS)
	var pale := PaperDoll.compose(PaperDoll.parse_parts(PARTS), ramps, _look(["body"], "pale"), "down", 0)
	var dark := PaperDoll.compose(PaperDoll.parse_parts(PARTS), ramps, _look(["body"], "dark"), "down", 0)
	var pale_a: Color = pale.palette["a"]
	var dark_a: Color = dark.palette["a"]
	check(pale_a.is_equal_approx(Color.WHITE), "pale skin")
	check(dark_a.is_equal_approx(Color.html("#333333")), "dark skin")


func test_rejects_unknown_ramp_and_bad_frames() -> void:
	var part_set := PaperDoll.parse_parts(PARTS)
	check(PaperDoll.compose(part_set, PaperDoll.parse_ramps(RAMPS), _look(["body"], "green"), "down", 0) == null, "unknown ramp")
	check(PaperDoll.parse_parts(PARTS.replace('[["aa"],["ab"],["ba"]]', '[["aa"],["ab"]]')) == null, "two frames")
	check(PaperDoll.parse_parts(PARTS.replace('"up":[["aa"]]', '"up":[["aaa"]]')) == null, "wrong width")


func test_facing_from_aim() -> void:
	eq(PaperDoll.direction_for(Vector2(0.2, -1.0)), "down")
	eq(PaperDoll.direction_for(Vector2(0.2, 1.0)), "up")
	eq(PaperDoll.direction_for(Vector2(-1.0, 0.3)), "side")
	check(PaperDoll.faces_left(Vector2(-1.0, 0.3)), "left")
	check(not PaperDoll.faces_left(Vector2(1.0, 0.3)), "right")
	eq(PaperDoll.walk_frame(false, 3.3), 0, "idle")


func test_every_hero_composes_in_every_direction_and_frame() -> void:
	var part_set := PaperDoll.parse_parts(asset("characters/parts.json"))
	check(part_set != null, "parts parse (%s)" % PaperDoll.last_error)
	var ramps := PaperDoll.parse_ramps(asset("characters/ramps.json"))
	var looks := PaperDoll.parse_looks(asset("characters/heroes.json"))
	check(looks.has("male") and looks.has("female"), "male and female heroes")
	for id: String in looks.keys():
		var look: PaperDoll.Look = looks[id]
		for direction: String in PaperDoll.DIRECTIONS:
			for frame: int in PaperDoll.FRAME_COUNT:
				check(PaperDoll.compose(part_set, ramps, look, direction, frame) != null,
					"%s %s %d (%s)" % [id, direction, frame, PaperDoll.last_error])
