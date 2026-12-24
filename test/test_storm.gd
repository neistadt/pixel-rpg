extends TestCase
## The storm at sea before the beach (assets/ui/storm.json).


func _storm() -> Storm:
	var s := Storm.parse(asset("ui/storm.json"))
	check(s != null, "data: " + PixelAssets.last_error)
	return s


func test_the_storm_fades_in_and_cuts_to_black() -> void:
	var s := _storm()
	eq(s.darkness(), 1.0, "black at first")
	s.advance(s.fade_in)
	eq(s.darkness(), 0.0, "then the sea shows")
	while s.age + 0.05 < s.cut:
		s.advance(0.05)
		eq(s.darkness(), 0.0, "all the way to the cut")
	near(s.swallow(), 1.0, 0.1, "the last wave is over the boat")
	s.advance(0.1)
	eq(s.darkness(), 1.0, "black at once")
	check(not s.playing() and not s.done(), "and stays black a moment")
	s.advance(s.black)
	check(s.done(), "then the beach")


func test_the_storm_grows() -> void:
	var s := _storm()
	eq(s.magic(), 0.0, "no magic at first")
	var swell := s.swell()
	var closeness := s.closeness()
	s.advance(s.cut - 0.1)
	eq(s.magic(), 1.0, "all of it at the end")
	check(s.swell() > swell, "rougher")
	check(s.closeness() > closeness, "closer")


func test_flashes_die_away_and_never_flicker() -> void:
	var s := _storm()
	eq(s.flash(), 0.0, "dark")
	s.advance(s.lightning[0])
	eq(s.flash(), 1.0, "lightning")
	eq(s.count(s.lightning), 1, "the first")
	s.advance(Storm.FLASH)
	eq(s.flash(), 0.0, "gone")
	var fast: Dictionary = PixelAssets.parse_json(asset("ui/storm.json"))
	fast["lightning"] = [1.0, 1.2]
	check(Storm.parse(JSON.stringify(fast)) == null, "flashes too close together are refused")


func test_every_sound_of_the_storm_plays_once() -> void:
	var known: Dictionary = PixelAssets.parse_json(asset("audio/storm.json"))
	var s := _storm()
	var played := 0
	while not s.done():
		for id: String in s.take_sounds():
			check(known.has(id), id + " is in storm.json")
			played += 1
		s.advance(0.05)
	eq(played, s._sounds.size(), "all of them")


func test_skipping_the_storm_goes_to_the_black_before_the_beach() -> void:
	var s := _storm()
	s.advance(2.0)
	s.skip()
	check(not s.playing() and not s.done(), "a moment of black")
	eq(s.take_sounds().size(), 0, "no thunder late")


func test_the_boat_has_as_many_pictures_front_and_back() -> void:
	var counts: Array[int] = []
	for path: String in [StormView.BOAT_BACK, StormView.BOAT_FRONT]:
		var frames := PixelAssets.parse_frames(PixelAssets.read_text(path))
		var pitch: Array = frames.get("pitch", [])
		counts.append(pitch.size())
	check(counts[0] % 2 == 1, "one of them level")
	eq(counts[0], counts[1], "as many")
