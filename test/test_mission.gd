extends TestCase
## The first mission: the road to the first neighbor, what they say, the shield and the lesson.

const DT := 1.0 / 60.0
const FOLDER := "user://test_worlds/mission"
const RACES: Array[String] = ["human", "elf", "orc"]

var _rules: RunRules = null
## The same world for all games in it: its land is made only once.
var _worlds: Dictionary[int, LandStore] = {}


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _store(seed_value: int, kind: String = "farm", folder: String = "") -> LandStore:
	if folder == "" and _worlds.has(seed_value):
		return _worlds[seed_value]
	var r := _shared()
	var plan := LandStore.plan_for(folder, r.world, WorldPlanner.Options.from_tuning(defaults()), seed_value)
	var store := LandStore.new(plan, r.world, r.terrain, folder)
	store.scenery = r.scenery
	store.homes = r.homes
	store.home_kind = kind
	if folder == "":
		_worlds[seed_value] = store
	return store


func _clear_folder() -> void:
	for file: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))


## A game beside the neighbor of [param store], sword in hand and nobody else around.
func _game(store: LandStore, race: String = "human", off: Vector2i = Vector2i(0, -2)) -> GameWorld:
	var t := defaults()
	t.animal_count = 0
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, _shared().enemies, 1)
	w.pickup_defs = _shared().pickups
	w.look = {"sex": "female", "race": race, "seed": 5}
	w.mission.book = _shared().mission
	w.play_log.on = true
	var gear := Equipment.new(_shared().weapons, _shared().shields, _shared().arrows)
	gear.apply_dict(Equipment.NOTHING)
	gear.take("short_sword")
	gear.give_to(w)
	var stream := LandStream.new(store)
	stream.in_step = true
	stream.home = store.plan.tile_of(store.plan.start)
	w.enter_land(stream, 1, store.start_home().person + off)
	while stream.loading:
		w.update(0.0)
	w.player.aim = Vector2.DOWN
	return w


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


func _tap(w: GameWorld) -> void:
	w.press_attack()
	w.release_attack()


## Reads on to the answers, or to the end.
func _read(w: GameWorld) -> void:
	for _i: int in 20:
		if w.mission.talk == null or (w.mission.talk.is_last() and not w.mission.talk.ids.is_empty()):
			return
		w.mission.next(w)


func _answer(w: GameWorld, id: String) -> void:
	_read(w)
	var at := w.mission.talk.ids.find(id) if w.mission.talk != null else -1
	check(at >= 0, "can answer " + id)
	w.mission.choose(w, at)


## All the way to the lesson.
func _accept(w: GameWorld) -> void:
	_tap(w)
	for id: String in ["storm", "what_happened", "offer"]:
		_answer(w, id)
	_read(w)


func test_a_road_leads_from_the_first_beach_to_a_home() -> void:
	var made := 0
	for s: int in range(1, 6):
		var store := _store(s * 911)
		var home := store.start_home()
		if home == null:
			continue
		made += 1
		var cove := store.start_cove()
		check(home.road[0].distance_to(cove.exit) < 2.0, "starts where the valley opens")
		for i: int in range(1, home.road.size()):
			eq((home.road[i] - home.road[i - 1]).length_squared(), 1, "no gaps")
		check(home.yard_area().grow(1).has_point(home.road[-1]), "ends at the yard")
		check(home.post.distance_to(home.road[0]) < Homestead.SIGN_AT * 5.0, "the sign is near its start")
		check(not home.yard_area().intersects(home.ruins_area()), "the ruins are somewhere else")
		check(home.is_quiet(home.road[10]) and home.is_quiet(home.person), "a quiet road")
		# On foot all the way, past everything that stands about.
		var there := LandWindow.build(store, Vector2i((home.person - Vector2i.ONE * LandWindow.CELLS / 2) / LandChunk.SIZE))
		var from := home.road[-1] - there.origin
		var reached := {from: true}
		var queue: Array[Vector2i] = [from]
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			for d: Vector2i in Homestead.SIDES:
				if home.yard_area().grow(2).has_point(c + d + there.origin) and not reached.has(c + d) and not there.is_solid(c.x + d.x, c.y + d.y):
					reached[c + d] = true
					queue.append(c + d)
		check(reached.has(home.person + Vector2i(0, -2) - there.origin), "world %d: up to the neighbor" % s)
		check(there.is_solid(home.person.x - there.origin.x, home.person.y - there.origin.y), "nobody walks through them")
		check(reached.has(home.house.doorstep().position + Vector2i(0, 3) - there.origin), "world %d: in through the door" % s)
	check(made >= 4, "nearly every world has one (%d of 5)" % made)


func test_the_home_fits_the_race() -> void:
	eq(Homestead.kind_for("elf", true), "grove")
	eq(Homestead.kind_for("orc", true), "camp")
	eq(Homestead.kind_for("orc", false), "farm")
	for kind: String in ["home_farm", "home_grove", "home_camp", "ruins"]:
		var scene: SceneryDef.Scene = _shared().scenery.scenes[kind]
		eq(scene.size, Homestead.YARD, kind)
		var stood: Dictionary[Vector2i, String] = {}
		for item: SceneryDef.Item in scene.items:
			for c: Vector2i in item.prop.blocks:
				var at := Vector2i(item.at.floor()) + c
				check(Rect2i(Vector2i.ONE, Homestead.YARD - Vector2i.ONE * 2).has_point(at), "%s: %s is off the edge" % [kind, item.prop.id])
				check(not stood.has(at), "%s: %s stands in %s" % [kind, item.prop.id, stood.get(at, "")])
				stood[at] = item.prop.id
		for d: Vector2i in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(0, -2), Vector2i.LEFT, Vector2i.RIGHT]:
			check(not stood.has(scene.hero + d), kind + ": room to talk")
		for layout: HomeDef.Layout in _shared().homes.kinds.get(kind.trim_prefix("home_"), [] as Array[HomeDef.Layout]):
			var house := HomeSite.build(layout, scene.house)
			check(Rect2i(Vector2i.ONE, Homestead.YARD - Vector2i.ONE * 2).encloses(house.area()), kind + ": the house is in the yard")
			check(not house.area().has_point(scene.hero) and not house.doorstep().has_point(scene.hero), kind + ": nobody stands in the door")
			for at: Vector2i in stood:
				check(not house.area().has_point(at) and not house.doorstep().has_point(at), "%s: %s is in the way" % [kind, stood[at]])


func test_homes_can_be_lived_in() -> void:
	for kind: String in Homestead.KINDS.values():
		var layouts: Array[HomeDef.Layout] = _shared().homes.kinds[kind]
		check(layouts.size() >= 3, kind + ": not all alike")
		for n: int in layouts.size():
			var plan := layouts[n].plan
			var name := "%s %d" % [kind, n]
			eq(plan.size, layouts[0].plan.size, name + ": fits the picture")
			eq(plan.gate, layouts[0].plan.gate, name + ": the door of the picture")
			var beds := 0
			var taken: Dictionary[Vector2i, String] = {}
			for t: FortPlan.Thing in plan.things:
				beds += 1 if t.piece.id.contains("bed") else 0
				for c: Vector2i in t.piece.blocks:
					eq(plan.at(t.at + c, 0), FortPlan.ROOM, "%s: %s is on the floor" % [name, t.piece.id])
					if not t.piece.hangs:
						check(not taken.has(t.at + c), "%s: %s stands in %s" % [name, t.piece.id, taken.get(t.at + c, "")])
						taken[t.at + c] = t.piece.id
				if t.piece.lift > 0:
					eq(plan.at(t.at + Vector2i(0, 1), 0), FortPlan.WALL, "%s: %s hangs on a wall" % [name, t.piece.id])
			check(beds >= 1, name + ": somewhere to sleep")
			for at: Vector3i in plan.torches:
				check(plan.at(Vector2i(at.x, at.y), 0) == FortPlan.WALL and plan.at(Vector2i(at.x, at.y - 1), 0) == FortPlan.ROOM, name + ": light on a wall")
			# Every free bit of floor can be walked to, and there is a lot of it.
			var free := plan.walkable(0)
			var reached := {Vector2i(plan.gate, 0): true}
			var queue: Array[Vector2i] = [Vector2i(plan.gate, 0)]
			while not queue.is_empty():
				var c: Vector2i = queue.pop_back()
				for d: Vector2i in Homestead.SIDES:
					if free.has(c + d) and not reached.has(c + d):
						reached[c + d] = true
						queue.append(c + d)
			eq(reached.size(), free.size(), name + ": no corner is shut off")
			check(reached.size() >= 50, name + ": room to move (%d)" % reached.size())


func test_you_can_walk_into_the_house() -> void:
	var store := _store(911)
	var w := _game(store)
	var home := store.start_home()
	var door := (Vector2(home.house.doorstep().position - w.map.origin) + Vector2(1.0, 0.5)) * GridPhysics.TILE
	w.player.x = door.x
	w.player.y = door.y
	_run(w, 0.1)
	check(w._in_fort == null, "outside")
	w.has_move_target = true
	w.move_target = door + Vector2(0.0, 80.0)
	_run(w, 1.2)
	check(w._in_fort == home.house, "inside")
	w.move_target = door - Vector2(0.0, 40.0)
	_run(w, 2.0)
	check(w._in_fort == null, "and out again")


func test_the_home_is_stored_with_its_world() -> void:
	_clear_folder()
	var home := _store(911, "farm", FOLDER).start_home()
	var again := _store(911, "camp", FOLDER).start_home()
	check(home != null and again != null, "there is one")
	eq([again.yard, again.ruins, again.post, again.road], [home.yard, home.ruins, home.post, home.road], "the same place")
	check(again.kind == "camp", "whoever lives there")
	DirAccess.remove_absolute(FOLDER.path_join(LandStore.HOME_FILE))
	var old := LandStore.new(LandStore.plan_for(FOLDER, _shared().world, WorldPlanner.Options.from_tuning(defaults()), 911), _shared().world, _shared().terrain, FOLDER)
	old.scenery = _shared().scenery
	old.homes = _shared().homes
	old._new_world = false
	check(old.start_home() == null, "worlds from before stay as they were")
	_clear_folder()


func test_every_story_is_whole_and_no_two_are_alike() -> void:
	var font := PixelAssets.parse_font(FileAccess.get_file_as_string("res://assets/ui/font5x7.json"))
	var told: Dictionary = {}
	var beliefs: Dictionary = {}
	var tempers: Dictionary = {}
	for race: String in RACES:
		for s: int in 150:
			var story := _shared().mission.roll(race, str(Homestead.KINDS[race]), hash([race, s]))
			told[str([story["storm"], story["loss"], story["hello"]])] = true
			beliefs[story["belief"]] = true
			tempers[story["temper"]] = true
			for key: String in story:
				var lines: Array = story[key] if story[key] is Array else [story[key]]
				for line: Variant in lines:
					var text := str(line)
					check(not text.contains("{") and text != "" and text.length() <= 165, "%s: %s" % [key, text])
					for ch: String in text.to_upper():
						check(ch == " " or font.glyphs.has(ch) or key == "belief", "%s: no letter %s" % [key, ch])
	check(told.size() >= 445, "%d of 450 told differently" % told.size())
	check(beliefs.size() >= 20 and tempers.size() == 8, "%d beliefs, %d tempers" % [beliefs.size(), tempers.size()])
	eq(_shared().mission.roll("elf", "grove", 7), _shared().mission.roll("elf", "grove", 7), "the same game tells the same")
	check(MissionBook.parse("{}") == null, "a book without lines is rejected")


func test_talking_waits_for_a_tap_and_stops_the_world() -> void:
	var w := _game(_store(911))
	eq(w.mission.near(w), "person", "beside them")
	check(w.mission.talk == null, "not by itself")
	w.has_move_target = true
	_tap(w)
	check(w.mission.talk != null and w.slashes.is_empty(), "talks instead of swinging")
	var time := w.time
	_run(w, 0.5)
	eq(w.time, time, "nothing moves meanwhile")
	eq(w.mission.talk.ids, ["storm", "all_right"] as Array[String], "the hero asks about the storm")
	_answer(w, "all_right")
	eq(w.mission.talk.ids, ["storm"] as Array[String], "back to the storm")
	_answer(w, "storm")
	check(not w.has_shield(), "no shield yet")
	_answer(w, "what_happened")
	_answer(w, "ruins")
	_answer(w, "not_now")
	_read(w)
	check(w.mission.talk == null and w.mission.stage == Mission.Stage.ASKED, "can come back")
	eq(w.mission.marks(w).keys(), ["home"], "knows where they live")
	_tap(w)
	_read(w)
	check(w.mission.talk.ids.has("offer"), "the offer still stands")


func test_the_shield_comes_with_a_lesson() -> void:
	var w := _game(_store(911), "orc")
	_accept(w)
	eq(w.shield.id, Mission.SHIELD)
	check(w.has_shield() and w.gear_changed, "on the arm")
	eq(w.mission.stage, Mission.Stage.PRACTICE)
	var marks := w.mission.marks(w)
	eq(marks["ruins"], w.map.home.ruins_area().get_center(), "marked on the map")
	# Looking away: they are told off, and nothing is hurt.
	w.player.aim = Vector2.UP
	_run(w, 3.0)
	check(w.mission.blocked == 0 and w.mission.bark_left > 0.0, "missed")
	eq(w.player.hp, w.player.max_hp, "soft things")
	w.player.aim = Vector2.DOWN
	for _i: int in 1200:
		w.update(DT)
		if w.mission.talk != null:
			break
	check(w.mission.blocked == Mission.THROWS and w.mission.talk != null, "three blocked, and praised")
	_read(w)
	eq(w.mission.stage, Mission.Stage.SEARCH)
	eq(w.mission.goal(), "ruins")
	var kinds := w.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for row: String in ["talk offer", "mission shield old_shield", "mission marked ruins", "lesson blocked", "lesson missed"]:
		check(kinds.has(row), "logged: " + row)
	# And another one if they like.
	_tap(w)
	for id: String in ["more", "where", "practice"]:
		_answer(w, id)
	_read(w)
	eq(w.mission.stage, Mission.Stage.PRACTICE)


func test_walking_off_ends_the_lesson() -> void:
	var w := _game(_store(911))
	_accept(w)
	w.player.y -= Mission.LEAVE
	_run(w, 0.1)
	eq(w.mission.stage, Mission.Stage.SEARCH)


func test_a_better_shield_stays_on_the_arm() -> void:
	var w := _game(_store(911))
	w.gear.take_shield("tower_shield")
	w.gear.give_to(w)
	_accept(w)
	eq(w.shield.id, "tower_shield")


func test_nobody_chats_in_a_fight() -> void:
	var w := _game(_store(911))
	var e := Actors.Enemy.new(w.def_by_id("red_slime") if w.def_by_id("red_slime") != null else _shared().common_enemies()[0], w.player.x + 40.0, w.player.y)
	w.enemies.append(e)
	eq(w.mission.near(w), "")
	w.press_attack()
	check(w.mission.talk == null and w.player.holding, "swings")


func test_the_sign_can_be_read() -> void:
	var store := _store(911)
	var w := _game(store, "human", store.start_home().post - store.start_home().person + Vector2i(1, 0))
	eq(w.mission.near(w), "sign")
	_tap(w)
	check(w.mission.talk.who == "sign" and w.mission.talk.text().contains(str(w.mission.story["npc"])), "says whose home it is")
	_read(w)
	check(w.mission.talk == null, "and that's it")


func test_the_mission_is_saved_with_the_game() -> void:
	var w := _game(_store(911))
	_accept(w)
	var saved := SavedGame.from_bytes(SavedGame.of(w).to_bytes())
	var m := Mission.new()
	m.apply_dict(saved.mission)
	eq(m.story, w.mission.story, "the same words")
	eq(m.stage, Mission.Stage.SEARCH, "the lesson is over")
	eq(m.marked, w.mission.marked)
	m.apply_snapshot(bytes_to_var(var_to_bytes(w.mission.to_snapshot())))
	eq(m.stage, Mission.Stage.PRACTICE, "a recorded run goes on in the middle")
	m.apply_dict({})
	check(m.story.is_empty(), "older games have none")


func test_nothing_fierce_settles_on_the_road() -> void:
	var w := _game(_store(911))
	w.tuning().animal_count = 150
	w.tuning().enemy_count = 40
	w._fill(DungeonMap.ZONE_OUTDOORS, 250)
	check(w.enemies.size() > 30, "%d around" % w.enemies.size())
	for e: Actors.Enemy in w.enemies:
		if e.def.wild == null or e.def.wild.temper == WildDef.Temper.FIERCE:
			# Its pack may stand a little nearer than the first of them.
			var tile := Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE)) + w.map.origin
			check(not w.map.home.yard_area().has_point(tile), e.def.id + " at the neighbor's")
