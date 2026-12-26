extends TestCase
## A boss of slime melting into its corpse (MeltLook).


func _look(id: String) -> MeltLook:
	var pictures: Array[Image] = []
	for part: String in ["core", "corpse"]:
		pictures.append(PixelAssets.make_image(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/%s_%s.json" % [id, part]))))
	return MeltLook.new(pictures[0], pictures[1])


func _filled(image: Image) -> Rect2i:
	return image.get_used_rect()


func test_melting_begins_as_the_body_and_ends_as_the_corpse() -> void:
	var m := _look("stone_boss")
	var ends: Array[Image] = []
	for part: String in ["core", "corpse"]:
		ends.append(PixelAssets.make_image(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/stone_boss_%s.json" % part))))
	eq(m.picture(0.0).get_data(), ends[0].get_data(), "the body")
	eq(m.picture(1.0).get_data(), ends[1].get_data(), "the corpse")


func test_nothing_jumps_while_it_melts() -> void:
	var m := _look("stone_boss")
	var was := m.picture(0.0)
	for i: int in range(1, MeltLook.STEPS + 1):
		var now := m.picture(float(i) / MeltLook.STEPS)
		var other := 0
		for y: int in m.size.y:
			for x: int in m.size.x:
				if (was.get_pixel(x, y).a >= 0.5) != (now.get_pixel(x, y).a >= 0.5):
					other += 1
		check(other < 110, "step %d: %d pixels came or went" % [i, other])
		check(_filled(now).end.y <= m.size.y and _filled(now).size.y > 10, "it never lies flat")
		was = now
