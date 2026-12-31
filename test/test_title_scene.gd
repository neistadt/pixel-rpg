extends TestCase
## The beach and the storm behind the title (assets/ui/title_scene.json).


func _scene() -> TitleScene:
	var s := TitleScene.parse(asset("ui/title_scene.json"))
	check(s != null, "data: " + PixelAssets.last_error)
	return s


func test_it_fades_in_and_out_when_a_game_starts() -> void:
	var s := _scene()
	eq(s.darkness(), 1.0, "black at first")
	s.advance(s.fade_in)
	eq(s.darkness(), 0.0, "then the beach shows")
	s.advance(60.0)
	check(not s.gone(), "it stays until a game starts")
	s.leave()
	eq(s.darkness(), 0.0, "no jump when it starts to fade")
	s.advance(s.fade_out / 2.0)
	check(s.darkness() > 0.2 and s.darkness() < 0.8 and not s.gone(), "half dark")
	s.leave()
	s.advance(s.fade_out / 2.0 + 0.01)
	eq(s.darkness(), 1.0, "black")
	check(s.gone(), "then the game comes, also after a second tap")


func test_a_tap_brings_the_menu_at_once() -> void:
	var s := _scene()
	s.advance(s.title.x + s.title.y)
	eq(s.menu_shown(), 0.0, "the name comes first")
	var hurried := _scene()
	hurried.hurry()
	eq(hurried.darkness(), 0.0, "the beach is there")
	eq(hurried.title_shown(), 1.0, "and the name")
	hurried.advance(hurried.menu.y)
	eq(hurried.menu_shown(), 1.0, "and the menu right after")
	var age := hurried.age
	hurried.hurry()
	eq(hurried.age, age, "another tap doesn't turn the scene back")


func test_every_wave_and_flash_is_heard_for_as_long_as_it_shows() -> void:
	var s := _scene()
	var heard: Dictionary = {}
	var loops := 2
	while s.age < s.loop * loops + s.thunder_after - 0.05:
		for id: String in s.advance(0.05):
			heard[id] = int(heard.get(id, 0)) + 1
	var waves := roundi(s.loop / s.wave_every) * loops
	eq(int(heard["surfIn"]), waves + 1, "each wave washes in, the next one too")
	eq(int(heard["surfOut"]), waves, "and draws back")
	eq(int(heard["thunderFar"]), s.lightning.size() * loops, "thunder after each flash")


func test_the_water_moves_without_jumps() -> void:
	var s := _scene()
	var last := s.reach()
	var most := 0.0
	while s.age < s.wave_every * 3.0:
		s.advance(0.02)
		check(absf(s.reach() - last) < 0.05, "no jump at %.2f" % s.age)
		last = s.reach()
		most = maxf(most, last)
	near(most, 1.0, 0.02, "all the way up")


func test_flashes_never_flicker() -> void:
	var s := _scene()
	eq(s.flash(), 0.0, "dark at first")
	var starts := PackedFloat32Array()
	var last := 0.0
	while s.age < s.loop * 2.0:
		s.advance(0.01)
		if s.flash() > last + 0.1:
			starts.append(s.age)
		last = s.flash()
	eq(starts.size(), s.lightning.size() * 2, "each flash once, the loop repeats")
	for i: int in range(1, starts.size()):
		check(starts[i] - starts[i - 1] >= TitleScene.FLASH_GAP, "far enough apart at %.2f" % starts[i])
	var close := asset("ui/title_scene.json").replace("[4.5, 0.45]", "[3.8, 0.45]")
	check(TitleScene.parse(close) == null, "flashes too close together are refused")


func test_pictures_and_sounds_are_there() -> void:
	eq((PixelAssets.parse_frames(asset("sprites/storm/far_rowboat.json")).get("pitch", []) as Array).size(), 7, "the boat's tilts")
	check(PixelAssets.parse_sprite(asset("ui/faethorne.json")) != null, "the name")
	for id: String in TitleSceneView.SOUNDS:
		check((PixelAssets.parse_json(asset("audio/%s.json" % TitleSceneView.SOUNDS[id])) as Dictionary).has(id), id)
