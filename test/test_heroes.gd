extends TestCase
## Heroes and their names: what counts as a name, who knows it, the cards, and whose world is an older one.

const ROOT := "user://test_heroes"


func _clear() -> void:
	for folder: String in LandStore.worlds(ROOT):
		LandStore.remove_world(folder)
	DirAccess.remove_absolute(ROOT)


## A world with a hero in it, as far as the title looks.
func _put(folder: String, called: String, at: int, plan: WorldPlan = null, def: WorldDef = null) -> void:
	var path := ROOT.path_join(folder)
	DirAccess.make_dir_recursive_absolute(path)
	var g := SavedGame.new()
	g.look = {"sex": "female", "race": "elf", "seed": 7}
	if called != "":
		g.look["name"] = called
	g.saved_at = at
	g.level = 7
	for file: Array in [[LandStore.PLAN_FILE, plan.to_bytes(def) if plan != null else PackedByteArray([1])], [SavedGame.FILE, g.to_bytes()]]:
		var f := FileAccess.open(path.path_join(str(file[0])), FileAccess.WRITE)
		f.store_buffer(file[1])
		f.close()


func test_only_letters_the_game_has_make_a_name() -> void:
	for pair: Array in [["anna", "Anna"], ["  LEO ", "Leo"], ["Jürgen", "Jurgen"], ["anna-lena", "Anna-Lena"], ["o'neil", "O'neil"], ["x_X{hero}", "Xxhero"], ["--", ""], ["🙂", ""], ["a  b-", "A B"], ["Maximilianus Rex", "Maximilianus"], ["[a|b]", "Ab"]]:
		eq(Acquaintances.clean(str(pair[0])), pair[1], str(pair[0]))


func test_lines_have_a_version_for_strangers() -> void:
	eq(Acquaintances.fill("[Go, {hero}|Go]. Now[, {hero}|].", "Anna"), "Go, Anna. Now, Anna.")
	eq(Acquaintances.fill("[Go, {hero}|Go]. Now[, {hero}|].", ""), "Go. Now.")
	eq(Acquaintances.fill("I'm {hero}.", "Anna"), "I'm Anna.")


func test_suggested_names_are_names() -> void:
	var creation := HeroSprites.creation()
	var book: Dictionary = PixelAssets.parse_json(asset("content/first_mission.json"))
	var tales: Dictionary = PixelAssets.parse_json(asset("content/town_tales.json"))
	for race: String in creation.races:
		for sex: String in creation.sexes:
			var list: Array = creation.names[race][sex]
			check(list.size() >= 8, "enough for %s %s" % [race, sex])
			for called: String in list:
				eq(Acquaintances.clean(called), called, "as it would be typed")
				for others: Dictionary in [book["names"], book["child_names"], tales["people"]]:
					check(not (others[race][sex] as Array).has(called), "somebody is called %s already" % called)
			check(creation.suggest_name(sex, race, str(list[0])) != list[0], "another one")


func test_when_a_hero_was_played() -> void:
	const NOON := 1798718400
	eq(HeroesView.played(NOON - 3600, NOON, 0), "PLAYED TODAY")
	eq(HeroesView.played(NOON - 13 * 3600, NOON, 0), "PLAYED YESTERDAY")
	eq(HeroesView.played(NOON - 13 * 3600, NOON, 120), "PLAYED TODAY", "by the clock on the wall")
	eq(HeroesView.played(NOON - 5 * 86400, NOON, 0), "5 DAYS AGO")


func test_cards_go_on_or_are_deleted() -> void:
	_clear()
	_put("1-a", "Anna", 100)
	_put("2-a", "", 200)
	var view := HeroesView.new()
	view.root = ROOT
	view._read()
	var heard: Array[String] = []
	view.continue_requested.connect(func(g: SavedGame) -> void: heard.append(g.folder.get_file()))
	view.back_requested.connect(func() -> void: heard.append("back"))
	view._choose("go:1")
	eq(heard, ["1-a"] as Array[String], "the last one played comes first")
	view._choose("delete:0")
	eq(LandStore.worlds(ROOT).size(), 2, "asks first")
	view._choose("keep:0")
	view._choose("delete:1")
	view._choose("sure:1")
	eq(Array(LandStore.worlds(ROOT)), [ROOT + "/2-a"], "gone for good")
	view._choose("sure:0")
	eq(heard, ["1-a", "back"] as Array[String], "nobody left")
	view.free()
	_clear()


func test_a_new_game_says_whose_world_goes() -> void:
	_clear()
	for k: int in 5:
		_put("%d-a" % k, "Hero %s" % "ABCDE"[k], 100 + k)
	var view := HeroView.new()
	view._settings = Stores.Settings.new()
	view._settings.same_world = false
	check(view.notice(ROOT).begins_with("Only 5 heroes are kept. Starting deletes Hero "), view.notice(ROOT))
	view._settings.same_world = true
	view._settings.world_folder = ROOT + "/3-a"
	eq(view.notice(ROOT), "Hero D lives in this world and will be replaced.")
	LandStore.remove_world(ROOT + "/0-a")
	view._settings.same_world = false
	eq(view.notice(ROOT), "", "room for one more")
	view.free()
	_clear()


func test_older_worlds_are_known() -> void:
	_clear()
	var def := WorldDef.parse(asset("content/world.json"))
	var plan := LandStore.plan_for("", def, WorldPlanner.Options.from_tuning(defaults()), 911)
	check(WorldAge.has_old_roads(plan), "a new world has them")
	_put("911-a", "Anna", 100, plan, def)
	var folder := ROOT + "/911-a"
	eq(WorldAge.missing(folder, def).size(), WorldAge.changes().size() - 1, "made before worlds stored what they have")
	var towns: Array[int] = []
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO:
			towns.append(plan.index(f.cell))
	plan.roads = plan.roads.filter(func(road: PackedInt32Array) -> bool: return towns.has(road[-1]))
	_put("911-a", "Anna", 100, plan, def)
	eq(WorldAge.missing(folder, def).map(func(c: WorldAge.Change) -> String: return c.id).back(), WorldAge.OLD_ROADS, "from before those roads")
	_clear()
	var store := LandStore.new(plan, def, TerrainDef.parse(asset("content/terrain.json")), folder)
	check(store != null and WorldAge.missing(folder, def).is_empty(), "a new one says what it has")
	for c: WorldAge.Change in WorldAge.changes():
		check(c.text.length() <= 19, "fits on a card: " + c.text)
	_clear()
