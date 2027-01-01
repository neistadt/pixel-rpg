extends TestCase
## NEW GAME and REPLAY on the title go to the hero step; CONTINUE goes straight to its game, HEROES to all of them.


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
	title.continue_requested.connect(func(g: SavedGame) -> void: heard.append("continue %d" % g.world_seed))
	title.heroes_requested.connect(func() -> void: heard.append("heroes"))
	title.new_game_requested.connect(func() -> void: heard.append("hero"))
	return title


func test_title_buttons() -> void:
	# The buttons save the settings: put the device's own back afterwards.
	var path := Stores.Settings.PATH
	var kept := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var heard: Array[String] = []
	var games: Array[SavedGame] = [_game(42), _game(43)]
	var title := _title(games, heard)
	title._tapped(Vector2(5.0, 5.0))
	title._choose("heroes")
	title._choose("continue")
	check(heard == ["continue 42", "heroes", "continue 42"], "CONTINUE should go straight to the last game, got %s" % [heard])
	heard.clear()
	title._choose("replay")
	check(heard == ["hero"] and title._settings.same_world and title._settings.world_seed == 42, "REPLAY should make a hero for the world shown")
	title._choose("new")
	check(heard == ["hero", "hero"] and not title._settings.same_world, "NEW GAME should make a hero for a new world")
	title.free()

	heard.clear()
	var none: Array[SavedGame] = []
	var first := _title(none, heard)
	first._tapped(Vector2(5.0, 5.0))
	check(heard == ["hero"], "The very first tap should make a hero")
	first.free()
	if kept.is_empty():
		DirAccess.remove_absolute(path)
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(kept)
		f.close()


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
