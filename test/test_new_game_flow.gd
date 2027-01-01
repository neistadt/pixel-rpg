extends TestCase
## CONTINUE on the title goes to the heroes, NEW GAME to the hero step, and that is all there is to it.


func _game(world_seed: int) -> SavedGame:
	var g := SavedGame.new()
	g.world_seed = world_seed
	g.look = {"sex": "female", "race": "elf", "seed": 7}
	return g


func _title(games: Array[SavedGame], heard: Array[String]) -> TitleView:
	var title := TitleView.new()
	title._settings = Stores.Settings.new()
	title._settings.world_seed = 11
	title._games = games
	title.heroes_requested.connect(func() -> void: heard.append("heroes"))
	title.new_game_requested.connect(func() -> void: heard.append("hero"))
	return title


func test_title_buttons() -> void:
	var heard: Array[String] = []
	var title := _title([_game(42), _game(43)] as Array[SavedGame], heard)
	eq(title._main_buttons(), ["continue", "new"] as Array[String], "two, and CONTINUE first")
	title._choose("continue")
	title._choose("new")
	eq(heard, ["heroes", "hero"] as Array[String], "CONTINUE shows the heroes, NEW GAME makes one")
	heard.clear()
	title._tapped(Vector2(5.0, 5.0))
	eq(heard, [] as Array[String], "a tap beside them does nothing")
	title.free()
	var first := _title([] as Array[SavedGame], heard)
	eq(first._main_buttons(), ["new"] as Array[String], "nobody to go on with yet")
	first.free()


func test_the_update_button_is_there_only_when_it_is_of_use() -> void:
	var title := _title([] as Array[SavedGame], [] as Array[String])
	title._set_button("CHECKING...", false)
	check(not title._has_update_button(), "not while it looks")
	title._set_button("UP TO DATE", false)
	title._available = null
	check(not title._has_update_button(), "not when there is nothing")
	title._set_button("CHECK FAILED (R2) - RETRY", true)
	check(title._has_update_button(), "to try again")
	title.free()


func test_the_version_from_google_play_updates_through_it() -> void:
	TitleView.from_play = true
	var heard: Array[String] = []
	var title := _title([] as Array[SavedGame], heard)
	title._check_for_update()
	check(title._available == null and not title._button_enabled, "it never asks GitHub for a build")
	check(not title._has_update_button(), "no button while there is nothing newer")
	title._on_update_status("available:1460")
	check(title._has_update_button() and title._button_enabled, "a button for the build that Play has")
	eq(title._button_label, "UPDATE TO BUILD 1460", "which one")
	eq(title._note_lines(40).size(), 0, "and nothing else about it")
	title._on_update_status("none")
	check(not title._has_update_button(), "gone again")
	title.free()
	TitleView.from_play = false
