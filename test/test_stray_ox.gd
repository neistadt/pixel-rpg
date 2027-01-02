extends TestCase
## The side quest of the carter's ox: where it is, the slimes around it, and the way back to the cart.

const DT := 1.0 / 60.0

var _rules: RunRules = null
var _worlds: Dictionary[int, LandStore] = {}


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _store(seed_value: int) -> LandStore:
	if _worlds.has(seed_value):
		return _worlds[seed_value]
	var r := _shared()
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = 2048
	var store := LandStore.new(LandStore.plan_for("", r.world, o, seed_value), r.world, r.terrain, "")
	store.scenery = r.scenery
	store.homes = r.homes
	store.home_kind = "farm"
	store.towns = r.towns
	store.tales = r.tales
	_worlds[seed_value] = store
	return store


## The hero in front of the carter, whose cart was just freed, with a sword and nobody else around.
func _game() -> GameWorld:
	var store := _store(911)
	var t := defaults()
	t.animal_count = 0
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, _shared().enemies, 1)
	w.pickup_defs = _shared().pickups
	w.look = {"sex": "female", "race": "human", "seed": 5}
	w.mission.book = _shared().mission
	w.play_log.on = true
	var gear := Equipment.new(_shared().weapons, _shared().shields, _shared().arrows, _shared().armors)
	gear.apply_dict(Equipment.NOTHING)
	gear.take("short_sword")
	gear.give_to(w)
	var stream := LandStream.new(store)
	stream.in_step = true
	stream.home = store.plan.tile_of(store.plan.start)
	w.enter_land(stream, 1, store.start_home().carter + Vector2i(0, -2))
	while stream.loading:
		w.update(0.0)
	w.mission.cart.ice.left = 0.0
	w.mission.cart.ice.since_gone = 0.0
	return w


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


func _read(w: GameWorld) -> void:
	for _i: int in 20:
		if w.mission.talk == null or (w.mission.talk.is_last() and not w.mission.talk.ids.is_empty()):
			return
		w.mission.next(w)


func _answer(w: GameWorld, id: String) -> void:
	_read(w)
	var n := w.mission.talk.ids.find(id) if w.mission.talk != null else -1
	check(n >= 0, "can answer " + id)
	w.mission.choose(w, n)
	_read(w)


func _place(w: GameWorld, tile: Vector2i) -> void:
	var at := Mission._spot(w, tile)
	w.player.x = at.x
	w.player.y = at.y
	w.player.vx = 0.0
	w.player.vy = 0.0
	w.update(DT)


func _slimes(w: GameWorld) -> Array[Actors.Enemy]:
	return w.enemies.filter(func(e: Actors.Enemy) -> bool: return e.pest >= 0)


func _has_row(w: GameWorld, row: String) -> bool:
	return w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind + " " + r.what == row)


func _accepted() -> GameWorld:
	var w := _game()
	_run(w, 1.0)
	_answer(w, "help")
	return w


func test_the_grove_is_off_the_road_and_near_the_cart() -> void:
	for s: int in [911, 7, 21]:
		var store := _store(s)
		var home := store.start_home()
		check(home.has_ox(), "world %d: has a grove" % s)
		if not home.has_ox():
			continue
		var far := Vector2(home.ox).distance_to(home.carter)
		check(far > 16.0 and far < 60.0, "world %d: %.0f tiles from the cart" % [s, far])
		check(not Homestead._has_road(store, Rect2i(home.ox_grove, Homestead.GROVE)), "not on the road")
		check(not Homestead.way_on_foot(store, home.carter + Vector2i(0, -2), home.ox, 3.0).is_empty(), "can be walked to")
		check(home.reserves(Rect2i(home.ox, Vector2i.ONE)), "nothing else settles there")
		var kept := Homestead.from_bytes(home.to_bytes())
		check(kept.ox_grove == home.ox_grove and kept.knows_ox, "kept with the world")
		var old: Array = bytes_to_var(home.to_bytes())
		check(not Homestead.from_bytes(var_to_bytes(old.slice(0, 9))).knows_ox, "a world from before looks for one")


func test_the_carter_asks_right_after_the_cart_is_free() -> void:
	var w := _game()
	w.quests.tracked = "first_town"
	_run(w, 1.0)
	check(w.mission.talk != null and w.mission.talk.who == "carter", "thanks the hero")
	_read(w)
	check(w.mission.talk != null and w.mission.talk.ids.has("help"), "and asks")
	check(not w.mission.ox.is_here(w) and _slimes(w).is_empty(), "nothing out there yet")
	_answer(w, "help")
	w.update(DT)
	check(w.mission.talk == null and w.mission.errand.stage == "going", "on the way")
	eq(w.quests.tracked, "carters_ox", "the map turns to it")
	eq(w.quests.mark(w).place.tile, w.map.home.ox)
	check(_has_row(w, "ox stage going") and not _has_row(w, "mission stage going"), "logged apart from the other quests")


func test_no_is_an_answer() -> void:
	var w := _game()
	_run(w, 1.0)
	_answer(w, "not_yet")
	check(w.mission.talk == null and w.mission.carter_offers(w), "still has it to give")
	check(not w.mission.errand.is_known() and w.mission.known_cart(w) != null, "the map remembers where")
	_run(w, 1.0)
	check(w.mission.talk == null, "doesn't ask by itself again")
	check(w.mission.start(w), "but when spoken to")
	check(w.mission.talk.ids.has("not_yet") or not w.mission.talk.is_last(), "the same again")


func test_slimes_keep_to_the_ox_until_the_hero_comes() -> void:
	var w := _accepted()
	var home := w.map.home
	_place(w, home.ox + Vector2i(0, -9))
	_run(w, 3.0)
	var ox := w.mission.ox.on_map(w)
	eq(_slimes(w).size(), home.ox_foes.size())
	for e: Actors.Enemy in _slimes(w):
		check(Vector2(e.x, e.y).distance_to(ox) < 50.0, "%s stays around it" % e.def.id)
	check(not w.mission.ox.roused, "the hero is too far off")
	check(w.mission.barker == "ox" and w.mission.bark != "", "its bell is heard")
	w.player.invulnerable = 99.0
	_place(w, home.ox + Vector2i(0, -4))
	_run(w, 0.2)
	check(w.mission.ox.roused and _has_row(w, "ox slimes turn"), "they turn on the hero")
	var hero := Vector2(w.player.x, w.player.y)
	var before := _slimes(w).map(func(e: Actors.Enemy) -> float: return Vector2(e.x, e.y).distance_to(hero))
	_run(w, 0.5)
	var after := _slimes(w).map(func(e: Actors.Enemy) -> float: return Vector2(e.x, e.y).distance_to(hero))
	check((after.min() as float) < (before.min() as float), "and come closer")
	var coming := func() -> int: return _slimes(w).filter(func(e: Actors.Enemy) -> bool: return w.mission.ox._is_next(e)).size()
	eq(coming.call(), StrayOx.AT_ONCE, "not all at once")
	_slimes(w)[-1].hp -= 1
	eq(coming.call(), StrayOx.AT_ONCE + 1, "but also who was hit")


func test_beaten_slimes_stay_beaten_and_the_ox_follows_home() -> void:
	var w := _accepted()
	var home := w.map.home
	_place(w, home.ox + Vector2i(0, -5))
	w.player.invulnerable = 999.0
	_slimes(w)[0].hp = 0
	_run(w, 0.1)
	eq(w.mission.ox.beaten.size(), 1)
	var again := Mission.new()
	again.book = _shared().mission
	again.apply_dict(JSON.parse_string(JSON.stringify(w.mission.to_dict())))
	check(again.ox.beaten == w.mission.ox.beaten and again.errand.stage == "going", "saved")
	eq(_slimes(w).size(), home.ox_foes.size() - 1, "nobody takes its place")
	for e: Actors.Enemy in _slimes(w):
		e.hp = 0
	_run(w, 0.1)
	check(w.mission.ox.step == StrayOx.Step.FREE and _has_row(w, "ox free"), "free")
	eq(w.mission.errand.goal(w), "cart")
	_run(w, StrayOx.JOY + 0.2)
	# Along the way a player could take.
	var way := Homestead.way_on_foot(w.land.store, home.ox + Vector2i(0, -5), home.carter + Vector2i(0, -2), 3.0)
	check(not way.is_empty(), "there is a way back")
	for t: Vector2i in way:
		var at := Mission._spot(w, t)
		w.player.x = at.x
		w.player.y = at.y
		_run(w, 0.15)
	check(w.mission.ox.step == StrayOx.Step.HOME and _has_row(w, "ox home"), "back at the cart")
	_run(w, 8.0)
	check(w.mission.ox.at.distance_to(StrayOx._beside_cart(home)) < 3.0, "stands beside it")
	check(w.mission.has_news_from(w, "carter"), "the carter has something to say")
	eq(w.quests.mark(w).kind, "turn_in")
	_place(w, home.carter + Vector2i(0, -1))
	w.player.hp = 1
	check(w.mission.start(w), "can be spoken to")
	_read(w)
	check(w.mission.errand.is_over() and w.player.hp == w.player.max_hp and _has_row(w, "ox xp"), "thanks and a reward")
	check(not w.mission.has_news_from(w, "carter") and not w.mission.carter_offers(w), "that was it")
	check(w.mission.start(w) and w.mission.talk.who == "carter", "still talks")


func test_a_snapshot_keeps_what_is_going_on() -> void:
	var w := _accepted()
	_place(w, w.map.home.ox + Vector2i(0, -5))
	_run(w, 0.5)
	var again := Mission.new()
	again.book = _shared().mission
	again.apply_snapshot(w.mission.to_snapshot())
	check(again.ox.at == w.mission.ox.at and again.ox.roused == w.mission.ox.roused, "the ox")


func test_without_a_grove_the_carter_waits_as_before() -> void:
	var w := _game()
	var home := w.map.home
	var grove := home.ox_grove
	home.ox_grove = Vector2i.MAX
	_run(w, 1.0)
	_read(w)
	check(w.mission.talk == null and not w.mission.carter_offers(w), "asks for nothing")
	home.ox_grove = grove
