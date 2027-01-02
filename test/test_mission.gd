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


## Smaller than a real world: that makes no difference around the start.
func _options() -> WorldPlanner.Options:
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = 2048
	return o


func _store(seed_value: int, kind: String = "farm", folder: String = "") -> LandStore:
	if folder == "" and _worlds.has(seed_value):
		return _worlds[seed_value]
	var r := _shared()
	var plan := LandStore.plan_for(folder, r.world, _options(), seed_value)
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
	var gear := Equipment.new(_shared().weapons, _shared().shields, _shared().arrows, _shared().armors)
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
	for s: int in range(3, 8):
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
		check(Vector2(home.ruins).distance_to(home.yard) >= Homestead.RUINS_LEAST - 30.0, "world %d: a trip away" % s)
		eq(store.plan.zone_at(home.ruins_area().get_center() / store.plan.cell_tiles), store.plan.zone_at(home.yard_area().get_center() / store.plan.cell_tiles), "in the same zone")
		check(not Homestead.way_on_foot(store, home.road[-1], home.arena(), 3.0).is_empty(), "world %d: one can walk to the ruins" % s)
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


## In the land itself, not only in the ground plan: rugs were as solid as tables once.
func test_nothing_but_furniture_is_in_the_way_at_home() -> void:
	var store := _store(911)
	var home := store.start_home()
	for race: String in RACES:
		var kind := str(Homestead.KINDS[race])
		store.home_kind = kind
		home.arrange(kind, store.scenery, store.homes)
		var layouts: Array[HomeDef.Layout] = store.homes.kinds[kind]
		for i: int in layouts.size():
			home.house = HomeSite.build(layouts[i], home.house.corner)
			home.house.kind = kind
			var w := _game(store, race)
			var free := home.house.plan.walkable(0)
			var corner := home.house.corner - w.map.origin
			for c: Vector2i in free:
				check(not w.map.is_solid(corner.x + c.x, corner.y + c.y), "%s %d: free at %s" % [kind, i, c])
			for t: FortPlan.Thing in home.house.plan.things:
				if not t.piece.id.contains("rug"):
					continue
				# The window may have moved along on the way over the last one.
				corner = home.house.corner - w.map.origin
				# Along its middle, from one side to the other.
				var from := (Vector2(corner + t.at) + Vector2(0.5, 1.5)) * GridPhysics.TILE
				w.player.x = from.x
				w.player.y = from.y
				w.has_move_target = true
				# In the world, since the window may move along.
				var start := w.map.origin.x * GridPhysics.TILE + w.player.x
				for _i: int in roundi(1.0 / DT):
					w.move_target = Vector2(w.player.x + 200.0, w.player.y)
					w.update(DT)
				check(w.map.origin.x * GridPhysics.TILE + w.player.x > start + 2.5 * GridPhysics.TILE, "%s %d: walks over %s" % [kind, i, t.piece.id])
	store.home_kind = "farm"
	home.kind = ""
	home.arrange("farm", store.scenery, store.homes)


func test_the_home_is_stored_with_its_world() -> void:
	_clear_folder()
	var home := _store(911, "farm", FOLDER).start_home()
	var again := _store(911, "camp", FOLDER).start_home()
	check(home != null and again != null, "there is one")
	eq([again.yard, again.ruins, again.post, again.road], [home.yard, home.ruins, home.post, home.road], "the same place")
	check(again.kind == "camp", "whoever lives there")
	DirAccess.remove_absolute(FOLDER.path_join("human_" + LandStore.HOME_FILE))
	var old := LandStore.new(LandStore.plan_for(FOLDER, _shared().world, _options(), 911), _shared().world, _shared().terrain, FOLDER)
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
					for called: String in ["", "Maximilianus"]:
						var text := Acquaintances.fill(str(line), called)
						check(not text.contains("{") and not text.contains("|") and text != "" and text.length() <= 165, "%s: %s" % [key, text])
						check(called != "" or key in ["met", "hero_name"] or Acquaintances.fill(str(line), "") == str(line) or str(line).contains("["), "%s names a stranger: %s" % [key, line])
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
	check(w.mission.talk == null and w.mission.quest.stage == "asked", "can come back")
	eq(w.mission.known_home(w).tile, w.map.home.person, "knows where they live")
	check(w.quests.known().is_empty(), "nothing promised yet")
	_tap(w)
	_read(w)
	check(w.mission.talk.ids.has("offer"), "the offer still stands")


func test_the_hero_introduces_themselves() -> void:
	var w := _game(_store(911))
	w.look["name"] = "Anna"
	w.play_log.on = true
	_tap(w)
	_read(w)
	eq(w.mission.talk.ids, ["storm", "all_right", "name"] as Array[String], "one more thing to say")
	check(w.mission.talk.answers[2].contains("Anna"), w.mission.talk.answers[2])
	_answer(w, "name")
	check(w.mission.talk.pages[0].contains("Anna"), w.mission.talk.pages[0])
	eq(w.mission.talk.ids, ["storm", "all_right"] as Array[String], "once is enough")
	check(_logged(w, "introduced first home"), "that is noted")
	check(not w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.what.contains("Anna")), "but not the name")
	w.mission.quest.words["child_hopes"] = ["Hello[, {hero}|]."]
	eq(w.mission.quest.next_line(w, "child_hopes"), "Hello, Anna.", "the child heard it, too")
	# In another game nobody knows them.
	var saved := SavedGame.from_bytes(SavedGame.of(w).to_bytes())
	eq([saved.hero_name(), saved.known_to], ["Anna", [Mission.HOUSEHOLD]], "saved")
	check(saved.place.ends_with("'s farm"), "where they are: " + saved.place)
	w.acquaintances.reset()
	eq(w.mission.quest.next_line(w, "child_hopes"), "Hello.", "a stranger")


func test_the_shield_comes_with_a_lesson() -> void:
	var w := _game(_store(911), "orc")
	_accept(w)
	eq(w.shield.id, Mission.SHIELD)
	check(w.has_shield() and w.gear_changed, "on the arm")
	check(w.mission.lesson, "the lesson")
	w.update(DT)
	var to := w.quests.mark(w)
	check(to != null and to.kind == "spot" and to.place.tile == w.map.home.hunter, "a cross on the map, at the hunter's camp")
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
	check(w.mission.talk.pages.has(w.mission.story["where_hunter"]), "and sent to the hunter once more")
	_read(w)
	eq(w.mission.quest.stage, "search")
	check(not w.mission.lesson, "the lesson is over")
	eq(w.mission.goal(w), "hunter")
	var kinds := w.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for row: String in ["talk offer", "mission shield old_shield", "mission marked hunter", "lesson blocked", "lesson missed"]:
		check(kinds.has(row), "logged: " + row)
	# And another one if they like.
	_tap(w)
	for id: String in ["more", "where", "practice"]:
		_answer(w, id)
	_read(w)
	check(w.mission.lesson, "the lesson")


func test_walking_off_ends_the_lesson() -> void:
	var w := _game(_store(911))
	_accept(w)
	w.player.y -= Mission.LEAVE
	_run(w, 0.1)
	eq(w.mission.quest.stage, "search")
	check(not w.mission.lesson, "the lesson is over")


## With a shield from somewhere else, up to the neighbor's question.
func _accept_armed(on_arm: bool) -> GameWorld:
	var w := _game(_store(911))
	w.gear.take_shield("tower_shield")
	w.gear.wear(w, "tower_shield", on_arm)
	w.gear.give_to(w)
	_accept(w)
	eq(w.mission.talk.ids, ["train", "no_training"] as Array[String], "asks if they want to train")
	check(not w.gear.items().has(Mission.SHIELD), "no shield as a gift")
	eq([w.mission.quest.stage, w.mission.goal(w)], ["search", "hunter"], "the quest goes on whatever they say")
	return w


func test_whoever_has_a_shield_is_asked_to_train() -> void:
	var w := _accept_armed(true)
	_answer(w, "train")
	_read(w)
	check(w.mission.lesson and w.shield.id == "tower_shield", "the lesson, with their own")
	w = _accept_armed(true)
	_answer(w, "no_training")
	_read(w)
	check(w.mission.talk == null and not w.mission.lesson, "no lesson")
	eq(w.mission.goal(w), "hunter")


func test_a_shield_in_the_bag_has_to_be_put_on_to_train() -> void:
	var w := _accept_armed(false)
	_answer(w, "train")
	check((w.mission.story["put_on"] as Array).has(w.mission.talk.text()), "says so")
	_read(w)
	check(w.mission.talk == null and not w.mission.lesson, "not yet")
	w.gear.wear(w, "tower_shield", true)
	w.gear.give_to(w)
	_tap(w)
	_answer(w, "practice")
	_read(w)
	check(w.mission.lesson, "now they do")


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
	# The child is right there, and speaks first.
	_follow(w)
	eq(w.mission.near(w), "sign")
	_tap(w)
	check(w.mission.talk.who == "sign" and w.mission.talk.text().contains(str(w.mission.story["npc"])), "says whose home it is")
	_read(w)
	check(w.mission.talk == null, "and that's it")


func test_the_mission_is_saved_with_the_game() -> void:
	var w := _game(_store(911))
	_accept(w)
	var saved := SavedGame.from_bytes(SavedGame.of(w).to_bytes())
	eq(saved.quests, w.quests.to_dict(), "what is tracked")
	var m := Mission.new()
	m.apply_dict(saved.mission)
	eq(m.story, w.mission.story, "the same words")
	eq(m.quest.stage, "search")
	check(not m.lesson, "the lesson is over")
	eq(m.quest.marked, w.mission.quest.marked)
	m.apply_snapshot(bytes_to_var(var_to_bytes(w.mission.to_snapshot())))
	check(m.lesson, "a recorded run goes on in the middle")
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


# ------------------------------------------------------------------ the ruins

## Beside the ruins' guardian, with nothing said yet.
func _in_ruins(armed: bool) -> GameWorld:
	var store := _store(911)
	var w := _game(store, "human", store.start_home().arena() + Vector2i(0, -4) - store.start_home().person)
	if armed:
		w.gear.take_shield(Mission.SHIELD)
		w.gear.give_to(w)
	return w


func _place(w: GameWorld, tile: Vector2i) -> void:
	var at := Mission._spot(w, tile)
	w.player.x = at.x
	w.player.y = at.y
	w.player.vx = 0.0
	w.player.vy = 0.0


func _guardian(w: GameWorld) -> Actors.Enemy:
	for e: Actors.Enemy in w.enemies:
		if e.def.id == Rescue.GUARDIAN:
			return e
	return null


## The guardian is beaten, the chest opened and the den unlocked.
func _unlock(w: GameWorld) -> void:
	var home := w.map.home
	_run(w, 0.1)
	_guardian(w).hp = 0
	_run(w, 12.0)
	var r := w.mission.rescue
	eq(r.step, Rescue.Step.BEATEN, "beaten")
	check(home.ruins_area().has_point(r.chest) and not home.den.holds(r.chest), "the chest stands in the open")
	_place(w, r.chest + Vector2i(0, -1))
	eq(w.mission.near(w), "chest")
	_tap(w)
	check(w.mission.chest != null and w.mission.talk == null, "open, and nobody talks")
	w.mission.chest.use(w, Chest.ALL)
	check(w.mission.chest == null and w.mission.near(w) == "", "empty: nothing more to open")
	eq(r.step, Rescue.Step.OPENED)
	check(w.gear.bag().has(Rescue.TUNIC) and w.gear.worn("Shirt") == "ragged_shirt", "something to wear, for the player to put on")
	w.gear.wear(w, Rescue.TUNIC, true)
	eq(w.player.max_hp, 5, "armor is no health")
	near(w.defense(), 10.0, 0.001, "but defense")
	check(w.keyring.has(Rescue.KEY) and not w.keyring.keys[0].used, "the key is on the ring")
	w.keyring.keys.clear()
	r._map = null
	w.update(0.01)
	check(w.keyring.has(Rescue.KEY), "also in a game from before there was one")
	var door := home.den.doorstep().position + Vector2i(0, 2) - w.map.origin
	check(w.map.is_solid(door.x, door.y), "still shut")
	r.ice.left = 0.0
	_place(w, home.den.doorstep().position + Vector2i(0, 1))
	_run(w, 0.1)
	check(not w.map.is_solid(door.x, door.y), "the key fits")


func test_the_guardian_sits_until_the_hero_is_near() -> void:
	var w := _in_ruins(true)
	var home := w.map.home
	# Into the ruins from the north, past the den.
	_place(w, home.ruins + Vector2i(3, 18))
	w.enemies.erase(_guardian(w))
	w.mission.rescue.reset()
	w.cues.clear()
	_run(w, 1.0)
	var e := _guardian(w)
	check(home.ruins_area().has_point(Rescue._tile(w, Vector2(w.player.x, w.player.y))), "in the ruins")
	check(e.sitting() and not e.woken and e.risen == 0.0, "a statue")
	check(not w.cues.has("boss:" + Rescue.GUARDIAN), "and nobody's name on the screen")
	# Right beside it.
	_place(w, home.arena() + Vector2i(0, -4))
	_run(w, 0.2)
	check(e.woken and e.sitting(), "it stirs")
	check(w.cues.has("boss:" + Rescue.GUARDIAN), "now it is introduced")
	var hp := e.hp
	w._hit(e, Vector2.UP, 3, 100.0)
	w.player.x = e.x
	w.player.y = e.y - 10.0
	_run(w, 0.3)
	eq([e.hp, w.player.hp], [hp, w.player.max_hp], "nobody is hurt before it is up")
	_place(w, home.arena() + Vector2i(0, -4))
	_run(w, e.def.sits.time)
	check(not e.sitting(), "up")
	w._hit(e, Vector2.UP, 3, 100.0)
	check(e.hp < hp, "a fight like any other")
	# Whoever leaves finds it sitting again.
	w.player.y -= 300.0
	_run(w, 12.0)
	check(e.sitting() and not e.woken and e.risen == 0.0, "sits down again")


func test_pots_stand_about_the_ruins_and_are_whole_after_a_long_way() -> void:
	var w := _in_ruins(true)
	var area := w.map.home.ruins_area()
	var pots := w.map.pots.keys().filter(func(t: Vector2i) -> bool: return area.has_point(t))
	check(pots.size() >= 6, "%d pots" % pots.size())
	for t: Vector2i in pots:
		check(w.map.is_solid(t.x - w.map.origin.x, t.y - w.map.origin.y), "stands there")
		w.pots.smash(w, t)
	w.land.go_to(w.map.home.person)
	for _i: int in 2000:
		w.update(DT)
		if not w.land.loading:
			break
		OS.delay_msec(1)
	_run(w, 0.1)
	check(w.pots.broken.is_empty(), "far away from there: whole again")


func test_a_blow_wakes_the_statue() -> void:
	var w := _in_ruins(true)
	_place(w, w.map.home.ruins + Vector2i(3, 18))
	w.enemies.erase(_guardian(w))
	_run(w, 0.1)
	var e := _guardian(w)
	w._hit(e, Vector2.UP, 1, 100.0, "none", "arrow")
	check(e.woken and e.hp == e.def.hp, "it feels that, but takes no harm")


func test_the_pet_calls_until_the_den_is_open() -> void:
	var w := _in_ruins(true)
	var home := w.map.home
	_run(w, 6.0)
	eq(_said(w, "pet calls"), 0, "not while the guardian is there")
	var e := _guardian(w)
	w.enemies.erase(e)
	w.mission.rescue.beaten(w, e)
	_run(w, 3.0)
	eq(_said(w, "pet calls"), 1)
	eq(w.mission.barker, "pet")
	check(w.mission.barker_at(w).distance_to(w.mission.rescue.gate_at(w, home)) < 1.0, "from the gate")
	_run(w, 10.0)
	eq(_said(w, "pet calls"), 3, "again and again")
	w.player.y -= 200.0
	_run(w, 9.0)
	eq(_said(w, "pet calls"), 6, "more often when they walk away")
	w.mission.rescue.step = Rescue.Step.OPENED
	w.mission.rescue.ice.left = 0.0
	_place(w, home.den.doorstep().position + Vector2i(0, 1))
	_run(w, 12.0)
	check(not w.mission.rescue.is_locked(), "open")
	eq(_said(w, "pet calls"), 6, "then it is quiet")


func _said(w: GameWorld, row: String) -> int:
	return w.play_log.rows.filter(func(r: PlayLog.Row) -> bool: return r.kind + " " + r.what == row).size()


func test_a_guardian_waits_in_the_ruins_and_leaves_a_chest() -> void:
	var w := _in_ruins(true)
	_run(w, 0.1)
	var e := _guardian(w)
	check(e != null and e.guarding, "it sits there")
	check(w.cues.has("boss:" + Rescue.GUARDIAN), "and is introduced")
	_unlock(w)
	_run(w, 1.0)
	check(_guardian(w) == null, "it stays beaten")


func test_the_pet_bounces_off_the_shield_and_makes_a_friend() -> void:
	var w := _in_ruins(true)
	_unlock(w)
	var r := w.mission.rescue
	var home := w.map.home
	_place(w, home.den.corner + Vector2i(5, 3))
	var moods: Dictionary = {}
	var hp := w.player.hp
	for _i: int in roundi(25.0 / DT):
		w.player.aim = (Vector2(r.x, r.y) - Vector2(w.player.x, w.player.y)).normalized()
		w.update(DT)
		moods[r.mood] = true
	for mood: Rescue.Mood in [Rescue.Mood.WARNING, Rescue.Mood.CHARGING, Rescue.Mood.DAZED, Rescue.Mood.CLOSER, Rescue.Mood.SNIFFING, Rescue.Mood.HAPPY, Rescue.Mood.WITH_HERO]:
		check(moods.has(mood), "it goes through " + str(Rescue.Mood.find_key(mood)))
	eq(w.player.hp, hp, "nobody is hurt")
	check(r.is_friend(), "friends")
	# Out of the den and off, with the pet behind.
	for tile: Vector2i in [home.den.doorstep().position + Vector2i(0, 2), home.den.doorstep().position, home.arena()]:
		w.has_move_target = true
		w.move_target = Mission._spot(w, tile)
		_run(w, 2.5)
	var far := Vector2(r.x - w.player.x, r.y - w.player.y).length()
	check(far > 10.0 and far < 60.0, "it follows (%d px)" % far)
	check(not w.map.is_solid(floori(r.x / GridPhysics.TILE), floori(r.y / GridPhysics.TILE)), "not through walls")
	# Saved on the way: it is with the hero again.
	var again := Mission.new()
	again.apply_dict(w.mission.to_dict())
	check(again.rescue.is_friend() and not again.rescue.is_here(), "comes back beside them")


func test_without_a_shield_the_pet_tires_out() -> void:
	var w := _in_ruins(false)
	_unlock(w)
	var r := w.mission.rescue
	var hp := w.player.hp
	for _i: int in roundi(45.0 / DT):
		if w.player.stagger <= 0.0 and r.mood == Rescue.Mood.WARNING:
			_place(w, w.map.home.den.corner + Vector2i(5, 3))
		elif r.mood == Rescue.Mood.HIDING:
			_place(w, w.map.home.den.corner + Vector2i(5, 3))
		w.update(DT)
	check(r.is_friend(), "friends all the same")
	eq(r._runs, Rescue.TRIES, "after running them over a few times")
	eq(w.player.hp, hp, "nobody is hurt")


func test_with_the_pet_home_the_neighbor_tells_everything() -> void:
	var store := _store(911)
	var w := _game(store)
	var m := w.mission
	m.quest.stage = "search"
	m.quest.marked.assign(["home", "ruins"])
	eq(m.goal(w), "ruins")
	m.rescue.apply_dict({"step": Rescue.Step.FRIEND, "chest": [0, 0]})
	eq(m.goal(w), "home", "now back with it")
	w.update(DT)
	var to := w.quests.mark(w)
	check(to != null and to.kind == "turn_in" and to.place.tile == store.start_home().person, "the ruins are off the map, their home is on it")
	_run(w, 3.0)
	eq(m.rescue.step, Rescue.Step.HOME, "it knows the way from here")
	check(m.has_news(w) and m.can_turn_in(w), "somebody is glad")
	var before := w.leveling.total
	_tap(w)
	_answer(w, "truth")
	_read(w)
	eq(m.quest.stage, "done")
	w.update(DT)
	check(w.quests.tracked == "" and w.quests.mark(w) == null, "off the map")
	check(m.quest.is_known() and m.quest.outcome().contains(str(m.story["name"])), "still in the list")
	check(w.leveling.total > before, "it was worth it")
	check(w.shield_equipped, "whoever came without a shield gets one now")
	_tap(w)
	_answer(w, "practice")
	_read(w)
	check(m.lesson, "another lesson")
	eq(m.to_dict()["stage"], "done", "it stays done")


func test_nobody_looks_for_a_pet_that_is_home() -> void:
	var w := _game(_store(911))
	w.mission.quest.stage = "done"
	w.mission.rescue.step = Rescue.Step.HOME
	# As in games from before there were goodbyes for this.
	w.mission.story.erase("farewell")
	w.mission.story["lines"] = 0
	w.mission.settle(w)
	var goodbyes := (w.mission.story["farewell"] as Array).map(func(l: String) -> String: return Acquaintances.fill(l, ""))
	for i: int in 6:
		_tap(w)
		_read(w)
		_answer(w, "bye")
		check(goodbyes.has(w.mission.talk.text()), w.mission.talk.text())
		_read(w)


func test_the_chest_flies_clear_of_the_rubble() -> void:
	for off: Vector2 in [Vector2(-40, 0), Vector2(40, 0), Vector2(0, -40)]:
		var w := _in_ruins(true)
		_run(w, 0.05)
		var e := _guardian(w)
		var fell := Vector2(e.x, e.y)
		w.player.x = e.x + off.x
		w.player.y = e.y + off.y
		w.enemies.erase(e)
		w.mission.rescue.beaten(w, e)
		var r := w.mission.rescue
		var there := Mission._spot(w, r.chest)
		check(absf(there.x - fell.x) >= 40.0 or absf(there.y - fell.y) >= 48.0, "%s lands clear of %s" % [there, fell])
		check(there.distance_to(Vector2(w.player.x, w.player.y)) > 24.0, "not on the hero")
		check(r.chest_at(w).distance_to(Vector3(fell.x, fell.y, 0.0)) < 1.0, "comes out of the rubble")
		_run(w, 1.0)
		eq(r.chest_at(w), Vector3(there.x, there.y, 0.0), "landed")


func test_a_boss_of_stone_falls_into_its_rubble() -> void:
	var body := Image.create_empty(40, 48, false, Image.FORMAT_RGBA8)
	body.fill_rect(Rect2i(4, 0, 32, 48), Color.GRAY)
	var rubble := Image.create_empty(48, 20, false, Image.FORMAT_RGBA8)
	rubble.fill(Color.GRAY)
	var look := CrumbleLook.new(body, Vector2(20, 24), rubble, 48.0)
	var shown: Dictionary[Rect2, bool] = {}
	for p: CrumbleLook.Piece in look.pieces:
		check(look.above(p, 1.0) <= 0.0, "everything is down in the end")
		shown[p.rubble] = true
	eq(shown.size(), 18, "all of the rubble is there: 6 x 3 blocks")
	check(look.pieces.any(func(p: CrumbleLook.Piece) -> bool: return look.above(p, 0.5) > 0.0), "but not at once")


func test_the_storm_came_some_years_ago_and_older_games_hear_so_too() -> void:
	for race: String in RACES:
		for s: int in 60:
			var told := " ".join(_shared().mission.roll(race, str(Homestead.KINDS[race]), hash([race, s]))["storm"] as Array)
			check(told.to_lower().contains("years") and not told.to_lower().contains("two years"), told)
	var w := _game(_store(911))
	var now := w.mission.story.duplicate(true)
	w.mission.story["storm"] = ["An old legend."]
	w.mission.story["lines"] = 0
	w.mission.settle(w)
	eq(w.mission.story, now, "same people, new words")


# ------------------------------------------------------------------ the child

## The hero as they come from the beach, a few steps from the signpost.
func _at_the_road(race: String = "human") -> GameWorld:
	var store := _store(911)
	return _game(store, race, store.start_home().road[0] - store.start_home().person)


## Until [param done] says so, at most [param seconds]; steering [param at] px on the map if it gives one.
func _until(w: GameWorld, seconds: float, done: Callable, steer: Callable = Callable()) -> bool:
	for _i: int in roundi(seconds / DT):
		if bool(done.call()):
			return true
		w.has_move_target = steer.is_valid()
		if steer.is_valid():
			w.move_target = steer.call()
		w.update(DT)
	return false


func _follow(w: GameWorld) -> void:
	check(_until(w, 8.0, func() -> bool: return w.mission.near(w) == "child"), "the child comes")
	_tap(w)
	_answer(w, "lead")
	_read(w)


func _logged(w: GameWorld, row: String) -> bool:
	return w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return (r.kind + " " + r.what) == row)


func test_a_child_leads_the_hero_home() -> void:
	var w := _at_the_road()
	check(_until(w, 8.0, func() -> bool: return w.mission.near(w) == "child"), "comes by itself")
	_run(w, 3.0)
	check(w.mission.talk == null and w.mission.bark_left > 0.0, "but waits to be spoken to")
	_tap(w)
	check(w.slashes.is_empty(), "talks instead of swinging")
	eq(w.mission.talk.who, "child")
	_answer(w, "tell")
	eq(w.mission.talk.ids, ["lead"] as Array[String], "nobody says no to a child")
	_answer(w, "lead")
	_read(w)
	eq(w.mission.child.step, MissionChild.Step.LEADING)
	var kid := w.mission.child
	check(_until(w, 60.0, func() -> bool: return w.mission.talk != null, func() -> Vector2: return kid.on_map(w)), "all the way home")
	check(not _logged(w, "child called back"), "whoever follows isn't called")
	eq(w.mission.talk.id, "lead", "tells them at home")
	_read(w)
	check(_until(w, 1.0, func() -> bool: return w.mission.talk != null), "then the neighbor speaks")
	eq(w.mission.talk.node, "hello_led", "to the child first")
	eq(kid.step, MissionChild.Step.HOME)
	check(_logged(w, "child met") and _logged(w, "child home") and _logged(w, "mission child home"), "logged")
	check(kid.on_map(w).distance_to(w.mission.person_at(w)) < 40.0, "beside the neighbor")


func test_whoever_strays_from_the_child_turns_back() -> void:
	var w := _at_the_road()
	_follow(w)
	var kid := w.mission.child
	# Away from the road, back to the sea.
	var way := (Vector2(w.map.home.road[0]) - Vector2(w.map.home.road[12])).normalized() * 400.0
	var off := func() -> Vector2: return Vector2(w.player.x, w.player.y) + way
	check(_until(w, 12.0, func() -> bool: return kid.is_calling, off), "is called")
	check(w.mission.bark_left > 0.0 and w.mission.barker == "child", "calls out loud")
	var far := kid.on_map(w).distance_to(Vector2(w.player.x, w.player.y))
	w.press_attack()
	check(not w.player.holding and not w.dash(Vector2.RIGHT, false), "nothing else to do now")
	check(_until(w, 4.0, func() -> bool: return not kid.is_calling, off), "and let go again")
	check(kid.on_map(w).distance_to(Vector2(w.player.x, w.player.y)) < far - 30.0, "closer to the child")
	check(_logged(w, "child called back"), "logged")


func test_nobody_walks_away_from_the_child() -> void:
	var w := _at_the_road()
	var kid := w.mission.child
	check(_until(w, 8.0, func() -> bool: return w.mission.near(w) == "child"), "it comes")
	for _k: int in 3:
		var off := func() -> Vector2: return Vector2(w.player.x, w.player.y) + Vector2(300.0, -100.0)
		check(_until(w, 5.0, func() -> bool: return kid.is_calling, off), "calls whoever leaves")
		check(_until(w, 8.0, func() -> bool: return w.mission.near(w) == "child"), "and they are face to face again")
	check(w.mission.talk == null, "still up to them")
	_tap(w)
	eq(w.mission.talk.who, "child")


func test_the_child_fetches_a_hero_who_is_stuck() -> void:
	var w := _at_the_road()
	_follow(w)
	var kid := w.mission.child
	var place := w.map.home.post - w.map.origin
	check(_until(w, 20.0, func() -> bool: return kid._errand == MissionChild.Errand.FETCHING or kid.is_calling, func() -> Vector2: return (Vector2(place) + Vector2(-20.0, -20.0)) * GridPhysics.TILE), "called")
	for _i: int in 200:
		# Something holds them.
		var held := Vector2(w.player.x, w.player.y)
		w.update(DT)
		w.player.x = held.x
		w.player.y = held.y
		if not kid.is_calling:
			break
	eq(kid._errand, MissionChild.Errand.FETCHING, "comes itself")
	check(_until(w, 5.0, func() -> bool: return kid._errand == MissionChild.Errand.NONE), "back to the road")


func test_the_child_is_saved_where_it_was() -> void:
	var w := _at_the_road()
	_follow(w)
	var kid := w.mission.child
	_until(w, 4.0, func() -> bool: return false, func() -> Vector2: return kid.on_map(w))
	var other := MissionChild.new()
	other.apply_dict(JSON.parse_string(JSON.stringify(kid.to_dict())), false)
	eq(other.step, MissionChild.Step.LEADING)
	near(other._along, kid._along, 0.01)
	other.apply_dict({}, true)
	eq(other.step, MissionChild.Step.HOME, "at home in games that are further")
	other.apply_dict({}, false)
	eq(other.step, MissionChild.Step.WAITING)


func test_the_child_plays_with_the_pet() -> void:
	var w := _game(_store(911))
	_accept(w)
	w.mission.lesson = false
	w.mission.rescue.step = Rescue.Step.HOME
	var r := w.mission.rescue
	var kid := w.mission.child
	var pet_places: Dictionary = {}
	var met := 0
	for i: int in roundi(60.0 / DT):
		w.update(DT)
		if i % 30 == 0:
			pet_places[Vector2i((Vector2(r.x, r.y) / 40.0).round())] = true
			met += 1 if kid.on_map(w).distance_to(Vector2(r.x, r.y)) < MissionChild.BESIDE + 6.0 else 0
			check(kid.on_map(w).distance_to(w.mission.person_at(w)) < 150.0, "stays near home")
	check(pet_places.size() >= 5, "runs about: %d places" % pet_places.size())
	check(met > 20, "together: %d" % met)


func test_nobody_is_childless() -> void:
	for race: String in RACES:
		for s: int in 20:
			var story := _shared().mission.roll(race, str(Homestead.KINDS[race]), hash([race, s]))
			check(str(story["led"]).contains(str(story["child"])), "calls the child by its name")
			check(story["sign"] is String and not str(story["sign"]).contains(str(story["name"])), "the sign only points the way")


# ------------------------------------------------------------------ after a death

## The hero of [param w] is killed where they are, and the land around where they wake is there.
func _die(w: GameWorld) -> void:
	w.player.hp = 1
	w.player.invulnerable = 0.0
	w._hurt_player(5, "a test")
	while w.land.loading:
		w.update(0.0)


func test_the_neighbor_brings_a_fallen_hero_home() -> void:
	for kind: Array in [["human", "farm"], ["elf", "grove"], ["orc", "camp"]]:
		var store := _store(911, str(kind[1]))
		var w := _game(store, str(kind[0]))
		w.mission.quest.stage = "search"
		w.mission.quest.mark(w, "home")
		_place(w, store.start_home().person + Vector2i(0, -6))
		_die(w)
		var home := w.map.home
		var m := w.mission
		var hero := Vector2i(floori(w.player.x / 16.0), floori(w.player.y / 16.0)) + w.map.origin
		check(home.house.holds(hero), "%s: wakes up in the house" % kind[1])
		check(home.house.holds(m._person_tile(home)), "the neighbor is there")
		check(m._person_tile(home) != hero, "beside them")
		eq(w.player.hp, w.player.max_hp, "healed")
		check(_logged(w, "woke home"), "logged")
		w.has_move_target = true
		w.move_target = Vector2(w.player.x + 60.0, w.player.y)
		var x := w.player.x
		_run(w, 1.0)
		check(not w.dash(Vector2.RIGHT, false) and w.player.x == x, "in bed nobody walks")
		_run(w, 2.0)
		check(m.talk != null and m.talk.id == "woken" and m.talk.node == "found", "is told what happened")
		var said := m.talk.pages[0]
		_read(w)
		w.has_move_target = false
		_run(w, 0.2)
		check(m.talk == null and not m.recovery.in_bed, "gets up")
		check(m.recovery.nursing, "the neighbor stays a while")
		_die(w)
		_run(w, 3.0)
		check(m.talk.pages[0] != said, "other words the next time")
		_read(w)
		_place(w, home.person + Vector2i(0, -32))
		_run(w, 0.2)
		check(not m.recovery.nursing, "then goes back to the yard")
		eq(m.person_at(w), Mission._spot(w, w.map.home.person), "to their usual place")
		check(w.map.is_solid(home.person.x - w.map.origin.x, home.person.y - w.map.origin.y), "where nobody walks through them")


func test_an_awake_waypoint_goes_before_the_neighbor() -> void:
	var store := _store(911)
	var w := _game(store)
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "home")
	w.waypoints.awake["zone:0"] = store.start_home().person + Vector2i(0, 12)
	_die(w)
	check(not w.mission.recovery.in_bed, "not in bed")
	eq(w.waypoints.step, Waypoints.Step.ARRIVING, "at the waypoint")
	check(_logged(w, "woke waypoint"), "logged")


func test_only_a_hero_on_the_errand_is_brought_home() -> void:
	for stage: String in ["new", "done"]:
		var w := _game(_store(911))
		w.mission.quest.stage = stage
		if stage == "done":
			w.mission.quest.mark(w, "home")
		_die(w)
		check(not w.mission.recovery.nursing and not w.mission.recovery.in_bed, stage + ": wakes up on the beach")


func test_the_pet_comes_home_with_a_fallen_hero() -> void:
	var w := _in_ruins(true)
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "home")
	_unlock(w)
	w.mission.rescue.step = Rescue.Step.FRIEND
	_run(w, 0.1)
	_die(w)
	_run(w, 3.0)
	eq(w.mission.talk.node, "both", "found together")
	_read(w)
	_run(w, 1.0)
	var pet := w.mission.rescue
	check(Vector2(pet.x, pet.y).distance_to(Vector2(w.player.x, w.player.y)) < 300.0, "it is here")


func test_a_run_can_start_in_the_bed() -> void:
	var w := _game(_store(911))
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "home")
	_die(w)
	_run(w, 0.5)
	var kept := w.mission.to_snapshot()
	var other := _game(_store(911))
	other.mission.apply_snapshot(kept)
	check(other.mission.recovery.in_bed and other.mission.recovery.nursing, "still in bed")
	other.mission.apply_dict(w.mission.to_dict())
	check(not other.mission.recovery.in_bed and other.mission.recovery.nursing, "a saved game begins beside it")


# ------------------------------------------------------------------ the way to town

## Beside the neighbor, with the pet home again, in a land with towns.
func _pet_is_home() -> GameWorld:
	var store := _store(911)
	store.towns = _shared().towns
	store.tales = _shared().tales
	var w := _game(store)
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "home")
	w.mission.rescue.step = Rescue.Step.HOME
	return w


func _to_town(w: GameWorld) -> WorldPlan.Placed:
	var plan := w.land.atlas.plan
	var town := plan.first_town(plan.people)
	w.land.go_to(plan.site_of(town).get_center())
	while w.land.loading:
		w.update(0.0)
	return town


func test_the_neighbor_sends_the_hero_to_town() -> void:
	var w := _pet_is_home()
	var m := w.mission
	check(not m.offers(w), "not before the pet is home and thanked for")
	_tap(w)
	_answer(w, "truth")
	_read(w)
	check(m.quest.is_over() and m.trip.talk != null and m.talk == m.trip.talk, "goes on in the same breath")
	_answer(w, "about")
	_answer(w, "go")
	_read(w)
	eq(m.trip.stage, "going")
	_run(w, 0.1)
	eq(w.quests.tracked, "first_town", "the map shows the way")
	var plan := w.land.atlas.plan
	var town := plan.first_town(plan.people)
	check(plan.site_of(town).has_point(w.quests.mark(w).place.tile), "to the town")
	eq(w.quests.mark(w).place.name, town.name)
	check(m.trip.title().contains(town.name), m.trip.title())
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	# They take turns.
	_tap(w)
	check(m.quest.talk != null, "about everything else")
	_answer(w, "bye")
	_read(w)
	_tap(w)
	check(m.trip.talk != null and m.trip.talk.node == "way", "about the way")
	_read(w)
	check(m.talk == null, "no more")
	var before := w.leveling.total
	_to_town(w)
	_run(w, 1.0)
	check(m.trip.is_over(), "found")
	check(w.leveling.total >= before + 25, "a little experience")
	eq(w.quests.tracked, "", "nothing left to do")
	for row: String in ["mission marked town", "mission town found", "mission stage going", "mission stage arrived", "quest tracks first_town"]:
		check(_logged(w, row), "logged: " + row)
	var again := Mission.new()
	again.book = _shared().mission
	again.apply_dict(kept)
	eq([again.trip.stage, again.trip.words], ["going", m.trip.words], "saved")


func test_a_game_from_before_gets_the_quest_too() -> void:
	var w := _pet_is_home()
	w.mission.quest.stage = "done"
	check(w.mission.offers(w) and not w.mission.has_news(w), "a question mark")
	_tap(w)
	eq(w.mission.talk.node, "offer")
	_answer(w, "go")
	_read(w)
	check(not w.mission.offers(w), "taken")


func test_whoever_knows_the_town_is_not_sent_there() -> void:
	var w := _pet_is_home()
	w.mission.quest.stage = "done"
	var plan := w.land.atlas.plan
	w.discoveries.places[plan.first_town(plan.people).cell] = true
	check(w.mission.offers(w), "they don't know yet")
	_run(w, 0.1)
	check(not w.mission.offers(w) and w.mission.has_news(w), "something else to say")
	_tap(w)
	eq(w.mission.talk.node, "been_already")
	_read(w)
	check(w.mission.trip.is_over(), "done")


func test_without_a_town_nobody_speaks_of_one() -> void:
	var store := _store(911)
	store.towns = null
	var w := _game(store)
	w.mission.quest.stage = "done"
	check(not w.mission.offers(w), "no town stands there")
	_tap(w)
	check(w.mission.quest.talk != null, "the usual")


func test_ways_have_names() -> void:
	eq([Mission.way_to(Vector2i.ZERO, Vector2i(9, 1)), Mission.way_to(Vector2i.ZERO, Vector2i(-5, 5)), Mission.way_to(Vector2i.ZERO, Vector2i(0, -5)), Mission.way_to(Vector2i.ZERO, Vector2i(6, -5))],
		["east", "north-west", "south", "south-east"])


# ------------------------------------------------------------------ the hunter

func test_there_is_room_for_the_hunter_on_the_way() -> void:
	for s: int in [911, 3, 21, 50]:
		var store := _store(s)
		var home := store.start_home()
		check(home.has_camp(), "world %d: a camp" % s)
		if not home.has_camp():
			continue
		var whole := Vector2(home.person).distance_to(home.arena())
		var far := maxf(Vector2(home.person).distance_to(home.hunter), Vector2(home.arena()).distance_to(home.hunter))
		check(far < whole * 0.85, "world %d: about halfway (%d of %d)" % [s, far, whole])
		check(not Homestead.way_on_foot(store, home.road[-1], home.hunter + Vector2i(0, -2), 3.0).is_empty(), "world %d: one can walk there" % s)
		check(not home.camp_area().grow(2).intersects(home.yard_area()) and not home.camp_area().grow(2).intersects(home.ruins_area()), "apart")
		check(home.is_quiet(home.hunter) and home.reserves(home.camp_area()), "nothing else settles there")
		var bytes := Homestead.from_bytes(home.to_bytes())
		eq(bytes.camp, home.camp, "kept with the world")
		# One from before there was a hunter gets the same.
		var old: Array = bytes_to_var(home.to_bytes())
		var before := Homestead.from_bytes(var_to_bytes(old.slice(0, 7)))
		check(not before.knows_camp, "not looked for yet")


## With the hero beside the hunter, sent there by the neighbor.
func _at_camp(stage: String = "search", bow: bool = false) -> GameWorld:
	var store := _store(911)
	var home := store.start_home()
	var w := _game(store, "human", home.hunter + Vector2i(0, -2) - home.person)
	if bow:
		w.gear.find(w, "bow")
	w.mission.quest.stage = stage
	if stage == "search":
		w.mission.quest.marked.append("hunter")
	w.update(DT)
	return w


func _shoot_pack(w: GameWorld) -> void:
	if not w.weapon.ranged:
		w.gear.swap_set()
		w.gear.give_to(w)
	w.player.cooldown = 0.0
	_tap(w)
	_run(w, 2.0)


func test_the_hunter_gives_the_bow_and_marks_the_ruins() -> void:
	var w := _at_camp()
	eq(w.mission.goal(w), "hunter")
	check(w.mission.near(w) == "hunter" and w.mission.has_news_from(w, "hunter"), "has something to say")
	_tap(w)
	_answer(w, "shoot")
	_read(w)
	check(w.mission.talk == null and w.mission.hunter.waits, "waits for the shot")
	check(w.weapon.id == "short_sword" and w.gear.has_bow() and w.arrows_equipped, "the sword stays in hand, the bow is carried, with arrows")
	_run(w, HunterCamp.REMINDS + 0.5)
	check((w.mission.story["hunter_swap"] as Array).has(w.mission.bark), "says to take the bow")
	# Looking elsewhere: the shot finds it all the same.
	w.player.aim = Vector2.DOWN
	_shoot_pack(w)
	check(w.mission.hunter.is_down and w.mission.talk != null and w.mission.talk.who == "hunter", "down it comes")
	_read(w)
	eq(w.mission.goal(w), "ruins")
	eq(w.quests.mark(w).place.tile, w.map.home.arena())
	check(not w.mission.has_news_from(w, "hunter"), "nothing new")
	var kinds := w.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for row: String in ["hunter met search", "gift bow", "hunter asks", "hunter pack down", "mission marked ruins"]:
		check(kinds.has(row), "logged: " + row)
	var again := _at_camp()
	again.mission.apply_dict(w.mission.to_dict())
	check(again.mission.hunter.is_down and again.mission.goal(again) == "ruins", "saved")


func test_whoever_has_a_bow_gets_none_from_the_hunter() -> void:
	var w := _at_camp("search", true)
	_tap(w)
	_answer(w, "shoot_own")
	_read(w)
	eq(w.gear.items().count("bow"), 1)
	check(w.arrows_equipped and w.mission.hunter.waits, "arrows, to shoot with")


func test_a_sword_does_not_reach_the_pack() -> void:
	var w := _at_camp()
	var pack := w.mission.hunter.pack_at(w)
	w.player.x = pack.x
	w.player.y = pack.y - 26.0
	_tap(w)
	_run(w, 0.5)
	check(not w.mission.hunter.is_down, "too high")


func test_whoever_leaves_the_hunter_keeps_the_bow() -> void:
	var w := _at_camp()
	_tap(w)
	_answer(w, "shoot")
	_read(w)
	w.player.y -= HunterCamp.LEAVES
	_run(w, 0.1)
	check(not w.mission.hunter.waits and w.gear.has_bow(), "gone, with the bow")
	eq(w.mission.goal(w), "hunter", "still to do")
	w.player.y += HunterCamp.LEAVES
	_run(w, 0.1)
	_tap(w)
	check((w.mission.story["hunter_again"] as Array).has(w.mission.talk.text()), "asks again")
	_read(w)
	check(w.mission.hunter.waits, "waits again")


func test_the_hunter_can_be_met_before_the_neighbor() -> void:
	var w := _at_camp("new")
	_tap(w)
	_answer(w, "shoot")
	_read(w)
	_shoot_pack(w)
	_read(w)
	check(w.mission.hunter.is_down and not w.mission.quest.marked.has("ruins"), "no errand, no cross")
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "hunter")
	check(w.mission.goal(w) == "hunter" and w.mission.has_news_from(w, "hunter"), "but now they can tell")
	w.player.cooldown = 0.0
	_tap(w)
	_read(w)
	eq(w.mission.goal(w), "ruins")


func test_games_from_before_the_hunter_go_on_to_the_ruins() -> void:
	var w := _at_camp()
	w.mission.quest.marked.assign(["home", "ruins"])
	eq(w.mission.goal(w), "ruins")
	w.mission.quest.marked.assign(["home", "hunter"])
	w.player.x += (w.map.home.arena().x - w.map.home.hunter.x) * GridPhysics.TILE
	w.player.y += (w.map.home.arena().y - w.map.home.hunter.y) * GridPhysics.TILE
	_run(w, 1.0)
	eq(w.mission.goal(w), "ruins", "also for those who find them alone")


# ------------------------------------------------------------------ the wand and the ice

## To the gate from before it (y up).
const TOWARD := Vector2(0, 1)


## Before the den's gate, with the chest opened.
func _at_ice(gear: Callable = Callable()) -> GameWorld:
	var w := _in_ruins(true)
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	w.gear.carry("short_sword", "bow")
	if gear.is_valid():
		gear.call(w)
	w.gear.give_to(w)
	_run(w, 0.1)
	w.enemies.clear()
	w.mission.rescue.step = Rescue.Step.BEATEN
	w.mission.rescue.open_chest(w)
	w.mission.chest.use(w, Chest.ALL)
	_place(w, w.map.home.den.doorstep().position)
	w.player.aim = -TOWARD
	return w


func test_the_chest_holds_a_wand_for_who_has_no_magic() -> void:
	var w := _at_ice()
	check(w.gear.bag().has(Rescue.WAND) and w.weapon.id == "short_sword", "in the bag: two are carried")
	eq(w.gear.to_try(), Rescue.WAND, "the lesson is about it")
	var alone := _at_ice(func(a: GameWorld) -> void: a.gear.carry("short_sword"))
	check(alone.gear.magic_weapon() != null and alone.weapon.id == "short_sword", "into an empty hand's place")
	var own := _at_ice(func(a: GameWorld) -> void: a.gear.carry("short_sword", "oak_staff"))
	check(not own.gear.items().has(Rescue.WAND), "none for who has a staff")


## Before the chest the guardian left.
func _at_chest() -> GameWorld:
	var w := _in_ruins(true)
	w.gear.stories = _shared().stories
	_run(w, 0.1)
	w.enemies.clear()
	var r := w.mission.rescue
	r.step = Rescue.Step.BEATEN
	r.chest = w.map.home.arena()
	_place(w, r.chest + Vector2i(0, -1))
	return w


func test_a_chest_is_emptied_thing_by_thing() -> void:
	var w := _at_chest()
	_tap(w)
	var box := w.mission.chest
	eq(box.things, [Rescue.TUNIC, Rescue.WAND, Rescue.KEY] as Array[String], "all to be seen")
	check(w.gear.bag().is_empty() and w.keyring.keys.is_empty(), "nothing is taken by itself")
	var time := w.time
	_run(w, 0.5)
	eq(w.time, time, "the world stands still")
	box.use(w, 1)
	check(w.gear.items().has(Rescue.WAND) and box.is_open, "only that one")
	check(w.gains.is_empty(), "no words over the hero")
	check(not box.must_empty, "without the tutorial nobody has to take anything")
	box.use(w, Chest.LEAVE)
	check(w.mission.chest == null, "closed with things in it")
	_run(w, 0.1)
	check(w.keyring.keys.is_empty(), "the key stays there")
	var kept := Rescue.new()
	kept.apply_dict(w.mission.rescue.to_dict())
	eq(kept.box.things, [Rescue.TUNIC, Rescue.KEY] as Array[String], "saved")
	check(not kept.box.is_open, "a saved game begins with it closed")
	w.mission.rescue.ice.left = 0.0
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, 1))
	_run(w, 0.1)
	eq(w.mission.rescue.step, Rescue.Step.OPENED, "no key, no way in")
	_place(w, w.mission.rescue.chest + Vector2i(0, -1))
	eq(w.mission.near(w), "chest", "there is something left")
	_tap(w)
	box.use(w, 0)
	box.use(w, 0)
	check(w.mission.chest == null and w.keyring.has(Rescue.KEY), "the last thing closes it")
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, 1))
	_run(w, 0.1)
	eq(w.mission.rescue.step, Rescue.Step.UNLOCKED, "the key opens the den")


func test_the_tutorial_empties_the_first_chest() -> void:
	var w := _at_chest()
	w.tips.book = TipDef.parse(asset("content/tips.json"))
	w.tips.restart(true)
	_tap(w)
	var box := w.mission.chest
	box.use(w, 0)
	box.use(w, Chest.LEAVE)
	check(box.is_open and box.must_empty, "not before it is empty")
	var data := w.mission.to_snapshot()
	w.mission.apply_snapshot(data)
	check(w.mission.chest != null and w.mission.chest.must_empty and w.mission.chest.things.size() == 2, "a recorded run goes on with it open")
	box.use(w, Chest.ALL)
	check(w.mission.chest == null and not w.tips.waits_for_chest(), "only the first one")


func test_thumbs_and_bots_take_what_is_in_a_chest() -> void:
	var w := _at_chest()
	_tap(w)
	var thumbs := HeroControls.new()
	thumbs.acts = HeroControls.TALK
	thumbs.stat = 2
	thumbs.apply(w, Callable())
	check(w.keyring.has(Rescue.KEY) and w.mission.chest != null, "the third thing")
	thumbs.stat = Chest.ALL
	thumbs.apply(w, Callable())
	check(w.mission.chest == null, "and the rest")


func test_fire_melts_the_ice_and_the_key_fits() -> void:
	var w := _at_ice()
	var r := w.mission.rescue
	_run(w, 1.0)
	eq(r.step, Rescue.Step.OPENED, "the key is no use yet")
	w.gear.wear(w, Rescue.WAND, true, Equipment.WEAPON_PLACES[0])
	check(w.weapon.magic, "in hand")
	for _i: int in 3:
		check(r.ice.is_there(w), "still ice")
		w.queue_attack()
		_run(w, 1.2)
	check(not r.ice.is_there(w), "three bolts, though the hero looks away")
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, 1))
	_run(w, 0.1)
	eq(r.step, Rescue.Step.UNLOCKED, "the gate opens")
	check(w.play_log.rows.any(func(row: PlayLog.Row) -> bool: return row.kind == "ice" and row.what == "gone" and row.amount < 30), "logged")


func test_a_sword_and_arrows_only_chip_the_ice() -> void:
	var w := _at_ice()
	var r := w.mission.rescue
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, 1))
	for _i: int in 12:
		w.player.aim = TOWARD
		w.queue_attack()
		_run(w, 0.5)
	check(r.ice.left < DenIce.THICK and r.ice.left >= DenIce.CORE - 0.01, "chipped: %.2f" % r.ice.left)
	w.gear.second_active = true
	w.gear.give_to(w)
	check(r.ice.struck(w, r.gate_at(w, w.map.home) + Vector2(0.0, 2.0), "none"), "stops an arrow")
	_run(w, 5.0)
	near(r.ice.left, DenIce.THICK, 0.01, "grown back")
	eq(r.step, Rescue.Step.OPENED)


func test_the_lesson_comes_again_before_the_ice() -> void:
	var w := _at_ice()
	w.tips.book = TipDef.parse(asset("content/tips.json"))
	w.tips.restart(true)
	w.tips.seen[Tips.GEAR] = true
	w.gear.found.append("longsword")
	_run(w, 0.3)
	check(w.tips.wanted == Tips.GEAR and w.tips.about == Rescue.WAND, "about the wand, not the newest thing")
	w.tips.read(w)
	_run(w, 8.0)
	check(w.tips.wanted != Tips.GEAR, "once a visit")
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, -18))
	_run(w, 0.2)
	_place(w, w.map.home.den.doorstep().position)
	w.tips.wanted = ""
	_run(w, 6.0)
	eq(w.tips.about, Rescue.WAND, "and on the next")


func test_ice_is_saved_and_old_games_go_on() -> void:
	var w := _at_ice()
	w.mission.rescue.ice.left = 2.0
	var kept := Rescue.new()
	kept.apply_dict(w.mission.rescue.to_dict())
	eq(kept.ice.left, 2.0, "saved")
	kept.apply_dict({"step": Rescue.Step.OPENED, "chest": [0, 0]})
	eq(kept.ice.left, 0.0, "the key was found before there was ice")
	kept.apply_dict({"step": Rescue.Step.GUARDED, "chest": [0, 0]})
	eq(kept.ice.left, DenIce.THICK, "still ahead")


func test_nobody_is_stuck_before_the_ice() -> void:
	var w := _at_ice()
	w.gear.found.erase(Rescue.WAND)
	_place(w, w.map.home.den.doorstep().position + Vector2i(0, 1))
	for _i: int in 24:
		w.player.aim = TOWARD
		w.queue_attack()
		_run(w, 0.5)
	check(not w.mission.rescue.ice.is_there(w), "without any magic, steel gets through")
