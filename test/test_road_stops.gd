extends TestCase
## The catches for whoever walks past the first mission: the hunter and the frozen cart on the road to town, and those who
## walk up to a hero in town.

const DT := 1.0 / 60.0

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
	store.towns = r.towns
	store.tales = r.tales
	if folder == "":
		_worlds[seed_value] = store
	return store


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
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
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


func _place(w: GameWorld, tile: Vector2i) -> void:
	var at := Mission._spot(w, tile)
	w.player.x = at.x
	w.player.y = at.y
	w.player.vx = 0.0
	w.player.vy = 0.0



# ------------------------------------------------------------------ on the road

func test_both_wait_beside_the_road_to_town() -> void:
	for s: int in [911, 7, 21]:
		var store := _store(s)
		var home := store.start_home()
		check(home.has_road_camp() and home.has_cart(), "world %d: a camp and a cart" % s)
		if not home.has_road_camp() or not home.has_cart():
			continue
		var road := store.roads()[store.plan.roads.find(store.plan.road_to(store.plan.first_town(store.plan.people)))]
		var begins := RoadSigns._nearest(road, Vector2(home.branch[-1] if not home.branch.is_empty() else home.road[-1]))
		var along: Array[float] = []
		for area: Rect2i in [Rect2i(home.road_camp, Homestead.CAMP), Rect2i(home.road_cart, Homestead.CART)]:
			var middle := Vector2(area.get_center())
			along.append(RoadSigns._nearest(road, middle))
			check(RoadSigns._along(road, along[-1]).distance_to(middle) < 15.0, "world %d: near the road" % s)
			check(not Homestead._has_road(store, area), "but not on it")
			check(Homestead.sees_from(road, along[-1], home.road_hunter if area.size == Homestead.CAMP else home.carter), "world %d: in view from it" % s)
			check(along[-1] > begins + 4.0 and along[-1] < RoadSigns._length(road) - Homestead.BEFORE_TOWN + 10.0, "after the first home, before the town")
			check(home.reserves(area) and home.is_quiet(area.get_center()), "nothing else settles there")
		check(along[0] < along[1], "world %d: the hunter comes first" % s)
		var kept := Homestead.from_bytes(home.to_bytes())
		check(kept.road_camp == home.road_camp and kept.road_cart == home.road_cart and kept.knows_road, "kept with the world")
		var old: Array = bytes_to_var(home.to_bytes())
		check(not Homestead.from_bytes(var_to_bytes(old.slice(0, 8))).knows_road, "a world from before looks for them")


## With the hero at [param tile] of the world, which the neighbor's talk was skipped for.
func _at(tile: Vector2i, off: Vector2i = Vector2i(0, -2), ready: Callable = Callable()) -> GameWorld:
	var store := _store(911)
	var w := _game(store, "human", tile + off - store.start_home().person)
	if ready.is_valid():
		ready.call(w)
	w.update(DT)
	return w


func _has_row(w: GameWorld, row: String) -> bool:
	return w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind + " " + r.what == row)


func test_the_hunter_waits_by_the_road_for_who_has_no_bow() -> void:
	var home := _store(911).start_home()
	# From far off, where nobody sees them move.
	var w := _at(home.road_hunter, Vector2i(0, -40))
	check(w.mission.hunter.by_road, "ahead on the road")
	_place(w, home.road_hunter + Vector2i(0, -2))
	w.update(DT)
	eq(w.mission.near(w), "hunter")
	_tap(w)
	_answer(w, "shoot")
	_read(w)
	check(w.gear.has_bow() and w.mission.hunter.waits, "gives the bow, though nobody asked them for help")
	w.gear.swap_set()
	w.gear.give_to(w)
	w.player.cooldown = 0.0
	_tap(w)
	_run(w, 2.0)
	check(w.mission.hunter.is_down, "the pack hangs here as well")
	_read(w)
	var kept := HunterCamp.new()
	kept.apply_dict(w.mission.hunter.to_dict())
	check(kept.by_road, "saved")
	_place(w, home.road_hunter + Vector2i(0, -40))
	w.update(DT)
	check(not w.mission.hunter.by_road, "back to the other camp")


func test_the_hunter_is_ahead_of_who_said_no_before_they_leave() -> void:
	var home := _store(911).start_home()
	var w := _at(_store(911).plan.tile_of(_store(911).plan.start), Vector2i.ZERO)
	check(w.mission.hunter.by_road, "nobody has asked them for help yet")
	w.mission.quest.stage = "search"
	_place(w, home.hunter + Vector2i((Vector2(home.hunter - home.road_hunter).normalized() * 30.0).round()))
	w.update(DT)
	check(not w.mission.hunter.by_road, "on the way to the ruins for who helps")


func test_without_room_halfway_the_hunter_by_the_road_comes_first() -> void:
	# Worlds like that are rare: this one is made into one.
	var store := _store(911)
	_worlds.erase(911)
	var home := store.start_home()
	home.camp = Vector2i.MAX
	var w := _game(store)
	w.mission.quest.stage = "search"
	w.mission.quest.mark(w, "hunter")
	w.mission._do_as_told(w)
	check(not w.mission.quest.marked.has("ruins"), "the ruins are for the hunter to mark")
	eq(w.mission.goal(w), "hunter")
	w.update(DT)
	eq(w.quests.mark(w).place.tile, home.road_hunter, "the mark is where they are")
	_place(w, home.road_hunter + Vector2i(0, -2))
	w.update(DT)
	eq(w.mission.near(w), "hunter")
	# Without any camp there is still somewhere to go.
	home.road_camp = Vector2i.MAX
	w.mission._do_as_told(w)
	eq(w.mission.goal(w), "ruins")


func test_they_call_out_to_who_walks_by() -> void:
	var home := _store(911).start_home()
	for who: String in ["hunter", "carter"]:
		var w := _at(home.road_hunter if who == "hunter" else home.carter, Vector2i(0, -40))
		_place(w, (home.road_hunter if who == "hunter" else home.carter) + Vector2i(-11, 0))
		_run(w, 2.0)
		eq(w.mission.barker, who, "from farther than the screen is high")


func test_who_has_a_bow_meets_no_hunter_on_the_road() -> void:
	var home := _store(911).start_home()
	var w := _at(home.road_hunter, Vector2i(0, -40), func(a: GameWorld) -> void: a.gear.find(a, "bow"))
	check(not w.mission.hunter.by_road, "no need to")


func test_the_carter_gives_a_wand_and_fire_frees_the_cart() -> void:
	var home := _store(911).start_home()
	var w := _at(home.carter)
	eq(w.mission.near(w), "carter")
	check(w.mission.has_news_from(w, "carter"), "has something to say")
	_tap(w)
	_answer(w, "melt")
	_read(w)
	check(w.gear.magic_weapon() != null and w.weapon.id == "short_sword", "beside the sword")
	check(_has_row(w, "gift willow_wand"), "logged")
	_run(w, 8.0)
	check((w.mission.story["carter_swap"] as Array).has(w.mission.bark) and w.mission.barker == "carter", "says to take it in hand")
	w.gear.swap_set()
	w.gear.give_to(w)
	for _i: int in 3:
		check(w.mission.cart.ice.is_there(w), "still ice")
		eq(w.mission.near(w), "", "the button casts instead of talking")
		w.queue_attack()
		_run(w, 1.2)
	check(not w.mission.cart.ice.is_there(w), "three bolts")
	_run(w, 1.0)
	check(w.mission.talk != null and w.mission.talk.who == "carter", "thanks the hero")
	_read(w)
	# Then it is about their ox (test_stray_ox.gd).
	_answer(w, "not_yet")
	_read(w)
	check(w.mission.talk == null and not w.mission.has_news_from(w, "carter"), "that was it")
	_run(w, 2.0)
	check(w.mission.talk == null, "only once")
	var again := Mission.new()
	again.book = _shared().mission
	again.apply_dict(w.mission.to_dict())
	check(again.cart.is_done and again.cart.ice.left <= 0.0 and again._has_happened("cart_free"), "saved")
	check(_has_row(w, "cart gone"), "logged")


func test_who_has_magic_gets_no_second_wand_from_the_carter() -> void:
	var w := _at(_store(911).start_home().carter, Vector2i(0, -2), func(a: GameWorld) -> void: a.gear.find(a, "oak_staff"))
	_tap(w)
	_answer(w, "melt_own")
	_read(w)
	check(not w.gear.items().has(Rescue.WAND) and w.mission.cart.is_asked(w), "uses their own")


func test_steel_never_frees_the_cart() -> void:
	var w := _at(_store(911).start_home().cart.position, Vector2i(1, -1))
	for _i: int in 24:
		w.player.aim = Vector2(0.0, 1.0)
		w.queue_attack()
		_run(w, 0.4)
	check(w.mission.cart.ice.is_there(w) and w.mission.cart.ice.left >= DenIce.CORE - 0.01, "%.2f" % w.mission.cart.ice.left)
	check(_has_row(w, "cart chipped"), "but it was hit")


# ------------------------------------------------------------------ in town

## In the first big town, [param ready] beforehand.
func _in_town(ready: Callable = Callable()) -> GameWorld:
	var store := _store(911)
	var site := store.plan.site_of(store.plan.first_town(store.plan.people))
	var town := store.towns_in(site)[0]
	return _at(Vector2i(town.heart), Vector2i(0, -4), ready)


## Until whoever comes can be spoken to, or so long (s).
func _wait_for(w: GameWorld, who: String, most: float) -> bool:
	for _i: int in roundi(most / DT):
		if w.mission.near(w) == who and w.mission.caller.is_it(who):
			return true
		w.update(DT)
	return false


func test_the_hunter_and_the_carter_come_to_who_has_nothing() -> void:
	var w := _in_town()
	check(w.townsfolk.town() != null, "in town")
	check(_wait_for(w, "hunter", 15.0), "the hunter comes: %s" % [w.mission.caller.to_snapshot()])
	_run(w, 0.5)
	check((w.mission.story["hunter_seeks"] as Array).has(w.mission.bark), "and calls")
	_tap(w)
	_answer(w, "take")
	_read(w)
	check(w.gear.owns_bow() and w.mission.caller.is_done, "the bow")
	eq(w.mission.near(w) if w.mission.near(w) != "folk" else "", "", "nothing more to say")
	w.player.x += TownCaller.GONE + 40.0
	_run(w, 0.1)
	check(_wait_for(w, "carter", 20.0), "then the carter: %s" % [w.mission.caller.to_snapshot()])
	_tap(w)
	_answer(w, "take")
	_read(w)
	check(w.gear.has_magic(), "the wand")
	for row: String in ["caller hunter comes", "caller hunter gave", "caller carter gave"]:
		check(_has_row(w, row), "logged: " + row)
	check(w.mission.caller.bagged(w) == Rescue.WAND, "the lesson is about it: two are carried already")
	w.player.x -= TownCaller.GONE + 40.0
	_run(w, 6.0)
	eq(w.mission.caller.who, "", "nobody else")


func test_no_is_an_answer_until_the_next_visit() -> void:
	var w := _in_town(func(a: GameWorld) -> void: a.gear.find(a, "oak_staff"))
	check(_wait_for(w, "hunter", 15.0), "comes")
	_tap(w)
	_answer(w, "not_yet")
	_read(w)
	check(w.mission.caller.is_done and not w.gear.owns_bow(), "refused")
	w.player.x += TownCaller.GONE + 40.0
	_run(w, 6.0)
	eq(w.mission.caller.who, "", "left alone")


func test_nobody_comes_to_who_has_both() -> void:
	var w := _in_town(func(a: GameWorld) -> void:
		a.gear.find(a, "bow")
		a.gear.find(a, "willow_wand"))
	_run(w, 6.0)
	eq(w.mission.caller.who, "")
