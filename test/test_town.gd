extends TestCase
## Towns: laid out from the world's seed, every house to walk into, their names and their people.

const DT := 1.0 / 60.0
const PEOPLES: Array[String] = ["human", "elf", "orc"]
const SEEDS := 40

var _rules: RunRules = null
var _store: LandStore = null
## Where it goes in the test world: on dry land by the start.
const AT := Vector2i(7, 11)


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _town(people: String, seed_value: int) -> TownSite:
	return TownSite.build(_shared().towns, _shared().tales, people, AT, seed_value)


func test_the_data_is_whole() -> void:
	check(_shared().towns != null, "towns: " + PixelAssets.last_error)
	check(_shared().tales != null, "tales: " + PixelAssets.last_error)
	for people: String in PEOPLES:
		check(_shared().towns.peoples.has(people), people + " have towns")


## From the south street every door, sign and corner of the square can be walked to.
func test_every_door_can_be_reached() -> void:
	for people: String in PEOPLES:
		for seed_value: int in SEEDS:
			var town := _town(people, seed_value)
			var name := "%s %d" % [people, seed_value]
			check(town.houses.size() in [7, 8], name + ": %d houses" % town.houses.size())
			var blocked: Dictionary[Vector2i, bool] = {}
			var house_area: Array[Rect2i] = []
			for h: HomeSite in town.houses:
				check(town.area().encloses(h.area()), "%s: %s is in town" % [name, h.kind])
				for other: Rect2i in house_area:
					check(not other.intersects(h.area()), "%s: %s stands by itself" % [name, h.kind])
				house_area.append(h.area())
				for other: HomeSite in town.houses:
					check(other == h or not other.behind().intersects(h.area()), "%s, %s: %s is not behind the roof of %s" % [name, town.layout, h.kind, other.kind])
				for c: Vector2i in FortPlan._of(h.area()):
					if h.covers(c - h.corner):
						blocked[c] = true
			for p: Scenery.Prop in town.props:
				for c: Vector2i in p.cells():
					check(not blocked.has(c) or p.def.id.contains("palisade") or p.def.id == "town_pole", "%s: %s at %s is in the way of something" % [name, p.def.id, c - town.corner])
					blocked[c] = true
			for c: Vector2i in town._trees:
				blocked[town.corner + c] = true
			var seen := _flood(town, blocked, town.corner + Vector2i(35, 0))
			for h: HomeSite in town.houses:
				for x: int in 2:
					var door := h.corner + Vector2i(h.plan.gate + x, -1)
					check(seen.has(door), "%s: the way to %s" % [name, h.kind])
			for way: Vector2i in [Vector2i(35, 63), Vector2i(0, 32), Vector2i(71, 32), Vector2i(36, 35)]:
				check(seen.has(town.corner + way), "%s: open at %s" % [name, way])
			for c: Vector2i in FortPlan._of(Rect2i(town.heart - Vector2i(2, 2), Vector2i(5, 5))):
				check(not blocked.has(c), name + ": room in the middle")
			for c: Vector2i in town.streets:
				check(seen.has(c), "%s: people get out of %s" % [name, c - town.corner])
			check(town.stash().has_area(), name + ": room in the inn")
			for i: int in range(1, town.props.size()):
				check(town.props[i].at.y <= town.props[i - 1].at.y, name + ": what stands behind is drawn first")
			for p: Scenery.Prop in town.props:
				if p.def.id == "town_sign_town":
					for post: Scenery.Prop in town.props:
						if post.def.id in ["town_gatepost", "town_pole"]:
							check(not Rect2(p.at, Vector2(3, 1)).grow(0.9).has_point(post.at + Vector2(0.5, 0.5)), "%s: a sign beside the post at %s" % [name, post.at - Vector2(town.corner)])
			eq(town.signs.size(), 9, name + ": a sign at every shop, the inn and every way in")


static func _flood(town: TownSite, blocked: Dictionary[Vector2i, bool], from: Vector2i) -> Dictionary[Vector2i, bool]:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
	var room := town.area()
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in Terrain.N4:
			if room.has_point(c + d) and not blocked.has(c + d) and not seen.has(c + d):
				seen[c + d] = true
				queue.append(c + d)
	return seen


func test_the_same_world_has_the_same_town() -> void:
	for people: String in PEOPLES:
		var a := _town(people, 3)
		var b := _town(people, 3)
		eq(a.story.name + a.story.known + str(a.story.shops), b.story.name + b.story.known + str(b.story.shops), "same tales")
		eq(a.props.map(func(p: Scenery.Prop) -> Vector2: return p.at), b.props.map(func(p: Scenery.Prop) -> Vector2: return p.at), "same place")
		var kinds: Dictionary = {}
		for k: int in SEEDS:
			var t := _town(people, k)
			kinds[str(t.houses.map(func(h: HomeSite) -> String: return h.kind))] = true
		check(kinds.size() > 5, "%s: not all alike (%d)" % [people, kinds.size()])


func test_no_two_towns_of_a_people_look_alike() -> void:
	for people: String in _shared().towns.peoples:
		var looks: Array[TownDef.People] = _shared().towns.peoples[people].looks
		# Five towns and a capital.
		check(looks.size() >= 6, "%s have %d looks" % [people, looks.size()])
		var plans: Dictionary[String, bool] = {}
		var seen: Dictionary[String, bool] = {}
		for nth: int in looks.size():
			var t := TownSite.build(_shared().towns, _shared().tales, people, AT, 7, "", nth)
			check(not seen.has(t.look), "%s twice: %s" % [people, t.look])
			seen[t.look] = true
			check(not plans.has(t.layout), "%s twice: %s" % [people, t.layout])
			plans[t.layout] = true
			# They have room for nearly all of what is on their square.
			var wanted := looks.filter(func(l: TownDef.People) -> bool: return l.look == t.look)[0] as TownDef.People
			var there := 0
			for item: TownDef.Item in wanted.square:
				var at := Vector2(t.corner) + TownSite.SQUARE.floor() + item.at
				if t.props.any(func(p: Scenery.Prop) -> bool: return p.def == item.prop and p.at.is_equal_approx(at)):
					there += 1
			check(there >= wanted.square.size() - 3, "%s, %s: %d of %d things on the square" % [people, t.look, there, wanted.square.size()])


func test_town_houses_can_be_lived_in() -> void:
	for kind: String in _shared().homes.kinds:
		if kind.get_slice("_", 0) not in PEOPLES:
			continue
		for layout: HomeDef.Layout in _shared().homes.kinds[kind]:
			var plan := layout.plan
			var beds := 0
			var taken: Dictionary[Vector3i, String] = {}
			for t: FortPlan.Thing in plan.things:
				beds += 1 if t.piece.id.contains("bed") else 0
				for c: Vector2i in t.piece.blocks:
					var at := t.at + c
					eq(plan.at(at, t.level), FortPlan.ROOM, "%s: %s is on the floor" % [kind, t.piece.id])
					if t.piece.hangs:
						continue
					var here := Vector3i(at.x, at.y, t.level)
					check(not taken.has(here), "%s: %s stands in %s" % [kind, t.piece.id, taken.get(here, "")])
					taken[here] = t.piece.id
					for f: FortFlight in plan.flights:
						check(not f.rect.has_point(at) and not (f.foot() if t.level == 0 else f.top()).has_point(at), "%s: %s is on the stairs" % [kind, t.piece.id])
				if t.piece.lift > 0:
					eq(plan.at(t.at + Vector2i(0, 1), t.level), FortPlan.WALL, "%s: %s hangs on a wall" % [kind, t.piece.id])
			check(beds >= (3 if kind.ends_with("inn") and not kind.begins_with("orc") else 1), kind + ": somewhere to sleep")
			for at: Vector3i in plan.torches:
				check(plan.at(Vector2i(at.x, at.y), at.z) == FortPlan.WALL and plan.at(Vector2i(at.x, at.y - 1), at.z) == FortPlan.ROOM, "%s: light on a wall at %s" % [kind, at])
			var reached := plan.reached()
			for level: int in plan.levels():
				for c: Vector2i in plan.walkable(level):
					check(reached.has(Vector3i(c.x, c.y, level)), "%s: %s on storey %d is shut off" % [kind, c, level])
			for d: FortPlan.Dweller in plan.people:
				check(plan.walkable(d.level).has(d.at), "%s: the %s stands somewhere" % [kind, d.who])


func test_names_and_words_come_out_whole() -> void:
	var tales := _shared().tales
	var names: Dictionary = {}
	var known: Dictionary = {}
	for people: String in PEOPLES:
		var roles: Array[String] = ["inn"]
		roles.append_array(_shared().towns.peoples[people].shops.keys())
		for k: int in 200:
			var s := tales.roll(people, roles, k * 77 + 1)
			known[s.fact_id] = true
			check(s.known.length() <= 40, "short enough for a sign: " + s.known)
			for role: String in roles:
				names[s.shops[role]] = true
				check(s.shops[role].length() <= 34, "short enough for a sign: " + s.shops[role])
			for who: String in ["keeper", "folk", "guest", "family", "child"]:
				for line: String in tales.lines(s, who, s.known_by if s.known_by != "folk" else "inn", "Tam", k, true):
					for called: String in ["", "Maximilianus"]:
						var said := Acquaintances.fill(line, called)
						check(not (said + s.known + s.name).contains("{") and not said.contains("?}"), "whole: " + said)
						check(said.length() <= 165, "%d letters: %s" % [said.length(), said])
				check(who == "keeper" or not tales.lines(s, who, "inn", "Tam", k, true).any(func(l: String) -> bool: return l.contains("[")), "only shopkeepers get to know the hero")
	check(names.size() > 1200, "%d names of shops" % names.size())
	eq(known.size(), 12, "every town is known for something else")


## Whose trade it is always says so.
## On a phone held upright (David, Dec 24: "runs off the edge of the screen").
func test_signs_fit_on_a_narrow_screen() -> void:
	const NARROW := 150.0
	var font := PixelAssets.parse_font(FileAccess.get_file_as_string("res://assets/ui/font5x7.json"))
	for people: String in PEOPLES:
		for seed_value: int in SEEDS:
			for sign: TownSite.Sign in _town(people, seed_value).signs:
				for text: String in [sign.title, sign.below]:
					var lines := TownView.lines_for(font, text, NARROW)
					eq(" ".join(lines), text, "all of it, no word cut")
					for line: String in lines:
						check(PixelText.width(font, line) <= NARROW, "fits: " + line)
	eq(TownView.lines_for(font, "The best medlar fritters in the land", 400.0).size(), 1, "one line where there is room")
	eq(TownView.lines_for(font, "The best medlar fritters in the land", 200.0), PackedStringArray(["The best medlar", "fritters in the land"]), "two about as long")


func test_the_innkeeper_mentions_the_drink() -> void:
	var tales := _shared().tales
	for k: int in 300:
		var s := tales.roll("human", ["inn", "smith", "food", "cloth", "herbs"] as Array[String], k)
		if s.fact_id != "drink":
			continue
		check(s.known.contains(s.words["brew"]), "on the sign: " + s.known)
		check(tales.lines(s, "keeper", "inn", "Tam", 1, false)[0].contains(s.words["brew"]), "the innkeeper starts with it")
		return
	check(false, "no town has a drink of its own")


# ------------------------------------------------------------------ in play

## In a world with a town around the hero, who stands [param off] from its middle.
func _game(people: String, to: Callable) -> GameWorld:
	var t := defaults()
	t.animal_count = 0
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, _shared().enemies, 1)
	w.play_log.on = true
	var r := _shared()
	if _store == null:
		var plan := LandStore.plan_for("", r.world, WorldPlanner.Options.from_tuning(t), 911)
		_store = LandStore.new(plan, r.world, r.terrain)
	_store.towns = r.towns
	_store.tales = r.tales
	_store.foods = []
	var at := _store.plan.tile_of(_store.plan.start) + Vector2i(20, 10)
	_store.extra_towns = [[people, at]]
	_store._towns.clear()
	var town := _store.towns_in(Rect2i(at, Vector2i.ONE))[0]
	var stream := LandStream.new(_store)
	stream.in_step = true
	stream.home = _store.plan.tile_of(_store.plan.start)
	var tile: Vector2i = to.call(town)
	w.enter_land(stream, 1, tile)
	while stream.loading:
		w.update(0.0)
	_put(w, tile)
	return w


func _put(w: GameWorld, tile: Vector2i) -> void:
	w.player.x = (tile.x - w.map.origin.x + 0.5) * GridPhysics.TILE
	w.player.y = (tile.y - w.map.origin.y + 0.5) * GridPhysics.TILE


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


func test_you_can_talk_to_the_innkeeper() -> void:
	for people: String in PEOPLES:
		var w := _game(people, func(town: TownSite) -> Vector2i: return town.house_of("inn").corner + town.house_of("inn").plan.people[0].at + Vector2i(0, -2))
		_run(w, 0.1)
		var town := w.map.towns[0]
		check(w._in_fort == town.house_of("inn"), people + ": in the inn")
		eq(w.mission.near(w), "folk", people + ": somebody to talk to")
		check(w.mission.start(w), "they answer")
		check(w.mission.talk.title.contains(town.story.shops["inn"]), "%s of %s" % [w.mission.talk.title, w.townsfolk.speaker.who])
		check(w.land.atlas.knows_owners, "a stranger hears whose land is whose")
		eq(w.mission.talk.pages.size(), 1 + _shared().tales.lands(people).size(), "in a few words")
		while w.mission.talk != null:
			w.mission.next(w)
		check(w.mission.start(w), "they go on")
		eq(w.mission.talk.pages.size(), 1, "but tell it once")
		w.mission.next(w)
		check(w.mission.talk == null, "one thing at a time")
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "lands" and r.what == people), "that is noted")
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "town"), "coming to a town is noted")
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "place" and r.what == "inn"), "and the inn")
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "folk" and r.what == "inn"), "and who they spoke to")


func test_a_shopkeeper_learns_the_name() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.house_of("inn").corner + town.house_of("inn").plan.people[0].at + Vector2i(0, -2))
	w.look["name"] = "Anna"
	_run(w, 0.1)
	eq(SavedGame.place_of(w), w.map.towns[0].story.name, "where they are")
	check(w.mission.start(w), "they talk")
	while not w.mission.talk.is_last():
		w.mission.next(w)
	eq(w.mission.talk.ids, ["name", "bye"] as Array[String])
	w.mission.choose(w, 1)
	check(w.mission.talk == null, "goodbye")
	w.mission.start(w)
	w.mission.choose(w, 0)
	check(w.mission.talk.pages[0].contains("Anna"), w.mission.talk.pages[0])
	w.mission.next(w)
	check(w.mission.talk == null, "that was it")
	w.townsfolk.speaker.lines = ["[Hello, {hero}|Good day]."]
	w.mission.start(w)
	eq(w.mission.talk.pages, ["Hello, Anna."] as Array[String], "they remember")
	check(w.mission.talk.ids.is_empty(), "and don't ask again")
	check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "introduced" and r.what == "inn"), "noted")


func test_the_innkeeper_hands_out_a_drink() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.house_of("inn").corner + town.house_of("inn").plan.people[0].at + Vector2i(0, -2))
	w.land.store.foods = _shared().foods
	_run(w, 0.1)
	for k: int in 4:
		check(w.mission.start(w), "a word")
		var given := w.mission.talk.pages[-1].to_lower().contains(w.provisions.held[0].name)
		eq(given, k < Provisions.SAME, "the %dth time" % (k + 1))
		while w.mission.talk != null:
			w.mission.next(w)
	eq(w.provisions.held[0].def.id, "brew", "their drink")
	eq(w.provisions.portions(), Provisions.SAME, "not more than that")


func test_you_can_climb_to_the_guest_rooms() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.house_of("inn").corner + town.house_of("inn").plan.flights[0].foot().position)
	var inn := w.map.towns[0].house_of("inn")
	_run(w, 0.1)
	w.has_move_target = true
	w.move_target = Vector2(w.player.x + 8.0, w.player.y + 90.0)
	_run(w, 1.6)
	eq(w.map.storey, 1, "upstairs")
	check(w.map.fort == inn, "in the same house")
	eq(PlayLog.place_of(w), "inn", "still the inn")
	w.move_target = Vector2(w.player.x, w.player.y - 90.0)
	_run(w, 2.0)
	eq(w.map.storey, 0, "and down again")


func test_the_middle_of_the_square_stays_free() -> void:
	for people: String in PEOPLES:
		var town := _town(people, 5)
		var room := Rect2i(town.heart, Vector2i.ONE).grow(TownSite.HEART_FREE)
		for c: Vector2i in town.streets:
			check(not room.has_point(c), "%s: nobody strolls at %s" % [people, c - town.heart])
		for p: Scenery.Prop in town.props:
			for c: Vector2i in p.def.blocks:
				check(not room.has_point(Vector2i(p.at.floor()) + c), "%s: %s stands in the middle" % [people, p.def.id])


func test_no_two_keepers_share_a_name() -> void:
	var tales := _shared().tales
	for k: int in 200:
		var names: Dictionary[String, bool] = {}
		var s := tales.roll("human", ["inn", "smith", "food", "cloth", "herbs"] as Array[String], k)
		for role: String in s.owners:
			names[str(s.owners[role][0])] = true
		eq(names.size(), 5, "in town %d" % k)


func test_the_map_upstairs_is_the_one_of_the_storey() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.house_of("inn").corner + town.house_of("inn").plan.flights[0].foot().position)
	_run(w, 0.1)
	w.has_move_target = true
	w.move_target = Vector2(w.player.x + 8.0, w.player.y + 90.0)
	_run(w, 1.6)
	eq(w.map.storey, 1, "upstairs")
	check(w.chart_of(w.dungeon_here()) == w.chart, "what is seen up there")


func test_the_map_shows_the_house_the_hero_is_in() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.house_of("inn").hearth_side())
	_run(w, 0.1)
	var inn := w.map.towns[0].house_of("inn")
	var view := MapView.new(null, w.map.terrain, null, 1.0)
	var look := func() -> void: view.refresh(w, w.tuning(), Vector2(400, 800), Rect2(0, 0, 400, 800), 2.0)
	look.call()
	view.show_full()
	look.call()
	eq([view.site, view.level, view.land.visible], [inn, 0, false], "opens on the inn")
	var sheet := view._sheet(0)
	check(sheet != null and sheet.area().size.x > 6, "its rooms are painted")
	check(sheet.has_near(view._hero_cell(), 0.1), "with the hero in them")
	eq(view._doors().size(), 1, "and the way out")
	view.show_level(MapView.SURFACE)
	check(view.land.visible, "LEVEL UP leads to the land")
	view.show_level(0)
	eq(view._sheet(0), sheet, "and back in")
	view.close()
	w.resume_storey(inn, 1, (Vector2(inn.corner + inn.plan.flights[0].top().position - w.map.origin) + Vector2(1.0, 0.5)) * GridPhysics.TILE)
	view.show_full()
	look.call()
	eq(view.site, inn, "upstairs too")
	check(view._sheet(0) != sheet and view._sheet(0).has_near(view._hero_cell(), 0.1), "it is the upper storey")
	view.free()


func test_people_stroll_and_keep_to_the_streets() -> void:
	var w := _game("elf", func(town: TownSite) -> Vector2i: return town.corner + Vector2i(36, 28))
	_run(w, 0.1)
	var before: Array[Vector2] = []
	var out: Array[Townsfolk.Person] = []
	for p: Townsfolk.Person in w.townsfolk.people:
		if p.home == null:
			out.append(p)
			before.append(p.at)
	eq(out.size(), Townsfolk.OUTSIDE, "people about")
	var moved := 0
	_run(w, 12.0)
	for i: int in out.size():
		moved += 1 if out[i].at.distance_to(before[i]) > 8.0 else 0
		check(w.map.towns[0].streets.has(Vector2i((out[i].at / GridPhysics.TILE).floor())), "in the street")
	check(moved > 5, "%d of them went somewhere" % moved)


func test_nothing_fierce_lives_in_town() -> void:
	var w := _game("orc", func(town: TownSite) -> Vector2i: return town.heart)
	var town := w.map.towns[0]
	w.tuning().enemy_count = 60
	w.tuning().animal_count = 20
	_run(w, 2.0)
	for e: Actors.Enemy in w.enemies:
		check(not town.is_inside(Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE)) + w.map.origin), e.def.id + " is in town")


func test_a_town_is_on_the_map_once_the_hero_was_there() -> void:
	var w := _game("human", func(town: TownSite) -> Vector2i: return town.heart)
	_run(w, 0.1)
	eq(w.land.atlas.towns, {}, "one that isn't planned has no place there")
	var plan := _store.plan
	var town := plan.first_town(plan.people)
	_store.extra_towns = []
	_store._towns.clear()
	var stream := LandStream.new(_store)
	stream.in_step = true
	stream.home = plan.tile_of(plan.start)
	var at := _store.towns_in(plan.site_of(town))[0].heart
	w.enter_land(stream, 1, at + Vector2i(0, 60))
	while stream.loading:
		w.update(0.0)
	_run(w, 0.1)
	eq(w.land.atlas.towns, {}, "not from afar")
	_put(w, at)
	_run(w, 0.1)
	eq(w.land.atlas.towns.keys(), [town.cell], "the one they walked into")
	var again := WorldAtlas.new(plan)
	again.restore(WorldAtlas.pack(w.land.atlas.snapshot()))
	eq(again.towns.keys(), [town.cell], "and stored")


func test_townspeople_get_their_looks_without_holding_up_the_game() -> void:
	var folk := Townsfolk.Person.new()
	var child := Townsfolk.Person.new()
	child.who = "child"
	for p: Townsfolk.Person in [folk, child]:
		p.sex = "female"
		p.race = "elf"
		p.look = 7
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), defaults(), [] as Array[EnemyDef], 1)
	w.townsfolk.people.assign([folk, child])
	var view := TownView.new()
	eq(view.texture(folk, "down", 0), null, "nothing yet")
	for _i: int in 3:
		view.refresh(w)
		view.close()
	for p: Townsfolk.Person in [folk, child]:
		for direction: String in PaperDoll.DIRECTIONS:
			for frame: int in PaperDoll.FRAME_COUNT:
				check(view.texture(p, direction, frame) != null, "%s %s %d" % [p.who, direction, frame])
	# The same as when all of a look is made at once.
	var whole := HeroSprites.new(HeroSprites.roll("female", "elf", 7))
	eq(view.texture(folk, "side", 1).get_image().get_data(), whole.texture("side", 1).get_image().get_data(), "the same picture")
	w.townsfolk.people.clear()
	view.refresh(w)
	eq(view.texture(folk, "down", 0), null, "gone with the town")
