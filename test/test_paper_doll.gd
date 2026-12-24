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


const CREATION := '{"layers":["body","hat"],' \
	+ '"sexes":{"m":{"parts":{"body":["body"]}}},' \
	+ '"races":{"r":{"pools":{"hat":["hat","hat2"]},"ramps":{"skin":["pale","dark"]}}},' \
	+ '"pools":{"ramps":{"hair":["red"]}}}'


func test_roll_is_repeatable_and_uses_the_pools() -> void:
	var creation := PaperDoll.parse_creation(CREATION)
	check(creation != null, "creation parses")
	var a := PaperDoll.roll(creation, "m", "r", 42)
	var b := PaperDoll.roll(creation, "m", "r", 42)
	eq(a.parts, b.parts, "same seed, same parts")
	eq(a.ramps, b.ramps, "same seed, same ramps")
	eq(a.parts[0], "body", "fixed sex part first")
	check(a.parts[1] == "hat" or a.parts[1] == "hat2", "hat from the race pool")
	eq(a.ramps["hair"], "red", "shared ramp pool")
	var seen: Dictionary = {}
	for seed_value: int in 40:
		var look := PaperDoll.roll(creation, "m", "r", seed_value)
		seen[look.parts[1] + look.ramps["skin"]] = true
	eq(seen.size(), 4, "every combination shows up")
	check(PaperDoll.roll(creation, "m", "nope", 1) == null, "unknown race")


func test_every_sex_and_race_rolls_and_composes() -> void:
	var part_set := PaperDoll.parse_parts(asset("characters/parts.json"))
	check(part_set != null, "parts parse (%s)" % PaperDoll.last_error)
	var ramps := PaperDoll.parse_ramps(asset("characters/ramps.json"))
	var creation := PaperDoll.parse_creation(asset("characters/creation.json"))
	check(creation != null, "creation parses (%s)" % PaperDoll.last_error)
	for race: String in ["human", "elf", "orc"]:
		check(creation.races.has(race), "has race " + race)
	check(creation.sexes.has("male") and creation.sexes.has("female"), "male and female")
	# Nothing on, and everything there is to wear.
	var outfits: Dictionary = {"male": [{}], "female": [{}]}
	for a: ArmorDef in ArmorDef.parse_all(asset("content/armors.json")):
		for sex: String in outfits:
			(outfits[sex] as Array).append({a.slot: a.looks[sex]})
	for sex: String in creation.sexes.keys():
		for race: String in creation.races.keys():
			for seed_value: int in 12:
				var look := PaperDoll.roll(creation, sex, race, seed_value)
				for direction: String in PaperDoll.DIRECTIONS:
					for frame: int in PaperDoll.FRAME_COUNT:
						check(PaperDoll.compose(part_set, ramps, look, direction, frame) != null,
							"%s %s %d %s %d (%s)" % [sex, race, seed_value, direction, frame, PaperDoll.last_error])
						for worn: Dictionary in outfits[sex]:
							check(PaperDoll.compose(part_set, ramps, PaperDoll.dressed(creation, look, sex, worn), direction, frame) != null, "in %s (%s)" % [worn, PaperDoll.last_error])


func test_every_pool_entry_is_a_real_part_or_ramp() -> void:
	var part_set := PaperDoll.parse_parts(asset("characters/parts.json"))
	var ramps := PaperDoll.parse_ramps(asset("characters/ramps.json"))
	var creation := PaperDoll.parse_creation(asset("characters/creation.json"))
	var choices: Array = creation.sexes.values() + creation.races.values()
	for choice: PaperDoll.Choice in choices:
		for slot: String in choice.pools.keys():
			for id: String in choice.pools[slot]:
				check(part_set.parts.has(id), "%s %s: part %s" % [choice.id, slot, id])
		for group: String in choice.ramps.keys():
			var options: Dictionary = ramps.groups.get(group, {})
			for id: String in choice.ramps[group]:
				check(options.has(id), "%s: %s ramp %s" % [choice.id, group, id])


func test_arms_are_their_own_pieces() -> void:
	var parts := PaperDoll.parse_parts(asset("characters/parts.json"))
	check(parts != null, "parts parse (%s)" % PaperDoll.last_error)
	var down: Dictionary = parts.arms["down"]
	check(down.has("right") and down.has("left"), "both arms facing down")
	check((parts.arms["side"] as Dictionary).has("near"), "the near arm from the side")
	var arm: PaperDoll.Arm = down["right"]
	check(arm.rect.has_point(arm.shoulder), "the shoulder is on the arm")
	check(arm.rect.size.x > 0 and arm.rect.end.y <= parts.height, "inside the frame")


func test_lifting_an_arm_out_keeps_an_outline() -> void:
	var sprite := PixelAssets.IndexedSprite.new()
	sprite.width = 4
	sprite.height = 1
	sprite.palette = {"a": Color.WHITE, "o": Color.BLACK}
	sprite.pixels = PackedStringArray(["oaaa"])
	var rest := PaperDoll.without(sprite, Rect2i(0, 0, 2, 1))
	eq(rest.pixels[0], ".oaa", "the arm is gone and the body gets an edge where it touched")
	eq(sprite.pixels[0], "oaaa", "original untouched")
