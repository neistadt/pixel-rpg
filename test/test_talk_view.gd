extends TestCase
## The box people speak in: long names and long pages.


func test_a_long_name_goes_on_below() -> void:
	eq(TalkView.title_lines("Rosamund, the Amber Mortar", 40), PackedStringArray(["Rosamund, the Amber Mortar"]), "one line where there is room")
	eq(TalkView.title_lines("Rosamund, the Amber Mortar", 17), PackedStringArray(["Rosamund,", "the Amber Mortar"]), "the shop below")
	for line: String in TalkView.title_lines("Rosamund, the Slightly Singed Eyebrow", 15):
		check(line.length() <= 15, "fits: " + line)


func test_a_long_page_comes_in_parts() -> void:
	var lines := PackedStringArray(["a", "b", "c", "d", "e", "f", "g"])
	eq(TalkView.parts_of(lines, 7).size(), 1, "all at once if it fits")
	var parts := TalkView.parts_of(lines, 6)
	eq(parts.size(), 2, "two parts")
	eq(parts[0].size(), 4, "about equally long")
	var all := PackedStringArray()
	for part: PackedStringArray in parts:
		all.append_array(part)
	eq(all, lines, "nothing is lost")
	eq(TalkView.parts_of(PackedStringArray(), 6).size(), 1, "nothing to say")


func test_a_tap_goes_through_every_part_before_the_talk_goes_on() -> void:
	var view := TalkView.new(PixelAssets.parse_font(FileAccess.get_file_as_string("res://assets/ui/font5x7.json")))
	view._talk = Quest.Talk.new()
	view._parts = TalkView.parts_of(PackedStringArray(["one", "two", "three", "four"]), 2)
	view._go_on()
	eq(view._part, 0, "first the rest of this part")
	check(view._is_read() and not view._is_whole(), "read, but there is more")
	view._go_on()
	eq(view._part, 1, "then the next")
	check(not view._is_read(), "which begins anew")
	view._go_on()
	check(view._is_whole(), "the last one")
	view.free()
