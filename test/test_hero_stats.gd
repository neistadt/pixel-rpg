extends TestCase
## The points from levels: how many there are, what they do, taking them back, saving them.


func _world(level: int = 11, t: Tuning = null) -> GameWorld:
	if t == null:
		t = defaults()
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(48, 48, 3), t, EnemyDef.parse_all(asset("content/enemies.json")), 3)
	w.stats.defs = StatDef.parse_all(asset("content/stats.json"))
	w.leveling.restore(level, 0, 0)
	return w


func _place(w: GameWorld, id: String, count: int) -> void:
	for _i: int in count:
		check(w.stats.place(w, id), "point in " + id)


## An enemy that takes hits without dying.
func _target(w: GameWorld) -> Actors.Enemy:
	var e := Actors.Enemy.new(w.def_by_id("slime"), w.player.x + 12.0, w.player.y)
	e.hp = 1000
	w.enemies.append(e)
	return e


func test_every_stat_is_data() -> void:
	var defs := StatDef.parse_all(asset("content/stats.json"))
	eq(defs.size(), HeroStats.IDS.size(), "all of them")
	for d: StatDef in defs:
		check(d.group != "" and d.does != "" and FileAccess.file_exists("res://assets/" + d.icon_path), d.id + " can be shown")
	eq(StatsView.groups_of(defs).size(), 2, "under two headings")
	var w := _world()
	eq([w.stats.text("health", w.tuning()), w.stats.text_after("health", w.tuning())], ["5 HP", "6 HP"], "now and with one more")
	eq(w.stats.points("health"), 0, "without placing it")
	eq(StatDef.parse_all('{"stats": [{"id": "luck", "each": 1, "most": 5}]}').size(), 0, "nothing the rules don't know")


func test_each_level_gives_points() -> void:
	var w := _world(1)
	var t := w.tuning()
	eq(w.stats.left(1, t), 0, "none at the start")
	check(not w.stats.place(w, "health"), "so none to place")
	eq(w.stats.left(4, t), 3 * t.points_per_level, "level 4, also from before there were points")
	w.leveling.restore(2, 0, 0)
	_place(w, "speed", t.points_per_level)
	check(not w.stats.place(w, "speed"), "all placed")
	eq(w.stats.left(2, t), 0, "none left")


func test_a_stat_takes_only_so_many() -> void:
	var w := _world(50)
	var most := w.stats.find("crit").most
	_place(w, "crit", most)
	check(not w.stats.place(w, "crit"), "full")


func test_health_and_stamina_grow_at_once() -> void:
	var w := _world()
	w.player.hp = 3
	_place(w, "health", 2)
	eq([w.player.hp, w.player.max_hp], [5, 7], "two more, and two more now")
	_place(w, "stamina", 1)
	near(w.stamina.value, 110.0, 0.001, "stamina")
	near(w.stamina.fraction(), 1.0, 0.001, "a full bar")
	w.respawn.revive(w)
	eq(w.player.hp, 7, "back with all of it")


func test_placing_and_taking_back_never_heals() -> void:
	var w := _world()
	w.player.hp = 2
	_place(w, "health", 1)
	check(w.stats.take_back(w, "health"), "taken back")
	eq([w.player.hp, w.player.max_hp], [2, 5], "as before")
	check(not w.stats.take_back(w, "health"), "none in it")
	_place(w, "melee", 3)
	w.stats.take_all_back(w)
	eq(w.stats.left(11, w.tuning()), 10 * w.tuning().points_per_level, "all free again")


func test_damage_adds_up_in_fractions() -> void:
	var w := _world()
	var e := _target(w)
	for _i: int in 10:
		w._hit(e, Vector2.RIGHT, 1, 0.0)
	eq(e.hp, 990, "without points")
	_place(w, "melee", 5)
	for _i: int in 10:
		w._hit(e, Vector2.RIGHT, 1, 0.0)
	eq(e.hp, 975, "half more")
	w._hit(e, Vector2.RIGHT, 10, 0.0, "none", "blast", false)
	eq(e.hp, 965, "an enemy's blast stays the same")


func test_critical_hits_do_double() -> void:
	var t := defaults()
	t.point_strength = 100.0
	var w := _world(11, t)
	var e := _target(w)
	_place(w, "crit", 1)
	w._hit(e, Vector2.RIGHT, 3, 0.0)
	eq(e.hp, 994, "twice 3")
	check(w.gains.size() == 1 and w.gains[0].kind == Actors.Gain.Kind.CRIT, "it shows")


func test_speed() -> void:
	var w := _world()
	near(w.stats.speed(w.tuning()), 1.0, 0.0001, "as ever")
	_place(w, "speed", 5)
	near(w.stats.speed(w.tuning()), 1.1, 0.0001, "faster")


## Each way to fight has its own, and only its own gets better.
func test_melee_ranged_and_magic_grow_apart() -> void:
	for kind: String in [HeroStats.MELEE, HeroStats.RANGED, HeroStats.MAGIC]:
		var w := _world()
		_place(w, kind, 5)
		for with: String in [HeroStats.MELEE, HeroStats.RANGED, HeroStats.MAGIC]:
			var e := _target(w)
			w._hit(e, Vector2.RIGHT, 10, 0.0, "none", "test", true, with)
			eq(1000 - e.hp, 15 if with == kind else 10, "%s with points in %s" % [with, kind])


func test_magic_does_more_to_the_burning_and_for_the_ward() -> void:
	var w := _world()
	var e := _target(w)
	e.burn = 100.0
	e.burn_tick = GameWorld.BURN_TICK
	_place(w, "magic", 10)
	for _i: int in 5 * 120:
		w._update_burn(e, 1.0 / 120.0)
	eq(1000 - e.hp, 10, "5 seconds, and twice as much")
	eq(w.stats.ward_hits(w.tuning()), w.tuning().ward_hits + 1, "one hit more")


func test_mana_grows_at_once() -> void:
	var w := _world()
	w.magic.mana = 40.0
	_place(w, "mana", 2)
	eq([w.magic.mana, w.magic.most_mana], [50.0, Magic.MOST_MANA + 10.0], "ten more")
	w.stats.take_all_back(w)
	eq([w.magic.mana, w.magic.most_mana], [50.0, Magic.MOST_MANA], "and back")


func test_the_screen_shows_values() -> void:
	var w := _world()
	eq(w.stats.text("health", w.tuning()), "5 HP", "health")
	eq(w.stats.text("magic", w.tuning()), "0%", "no plus in front of nothing")
	_place(w, "crit", 2)
	eq(w.stats.text("crit", w.tuning()), "6%", "crit")


func test_saved_and_a_new_world_starts_over() -> void:
	var g := SavedGame.new()
	g.points = {"health": 3}
	eq(SavedGame.from_bytes(g.to_bytes()).points, {"health": 3}, "back")
	var w := _world()
	_place(w, "health", 3)
	w.regenerate(DungeonMap.generate(48, 48, 4), 4)
	eq([w.player.hp, w.player.max_hp, w.stats.placed.size()], [5, 5, 0], "a new hero")


func test_who_was_saved_with_other_stats_gets_all_points_back_once() -> void:
	var d: Dictionary = bytes_to_var(SavedGame.new().to_bytes())
	d["level"] = 5
	d["points"] = {"health": 2, "damage": 4}
	d.erase("pointsEdition")
	var w := _world(1)
	SavedGame.from_bytes(var_to_bytes(d)).put(w)
	eq(w.stats.left(5, w.tuning()), 4 * w.tuning().points_per_level, "all free")
	_place(w, "magic", 2)
	var g := SavedGame.new()
	g.level = 5
	g.points = w.stats.placed.duplicate()
	var again := _world(1)
	SavedGame.from_bytes(g.to_bytes()).put(again)
	eq(again.stats.points("magic"), 2, "and from then on they stay")


func test_a_saved_hero_comes_back_with_all_their_health() -> void:
	var w := _world(1)
	var g := SavedGame.new()
	g.level = 5
	g.points = {"health": 3, "stamina": 2}
	g.hp = 8
	g.stamina = 120.0
	g.put(w)
	eq([w.player.hp, w.player.max_hp], [8, 8], "health")
	near(w.stamina.value, 120.0, 0.001, "stamina")
