extends TestCase
## XP and hero levels: what enemies are worth, the pace, the moment, and saving them.


func _defs() -> Array[EnemyDef]:
	var all := EnemyDef.parse_all(asset("content/enemies.json"))
	all.append_array(EnemyDef.parse_all(asset("content/animals.json")))
	return all


func _world(t: Tuning = null) -> GameWorld:
	if t == null:
		t = defaults()
	t.enemy_count = 0
	return GameWorld.new(DungeonMap.generate(48, 48, 3), t, _defs(), 3)


## Puts a beaten [param id] next to the hero and runs one step.
func _beat(w: GameWorld, id: String) -> Actors.Enemy:
	var e := Actors.Enemy.new(w.def_by_id(id), w.player.x + 30.0, w.player.y)
	e.hp = 0
	w.enemies.append(e)
	w.update(0.01)
	return e


func test_every_enemy_gives_xp() -> void:
	for d: EnemyDef in _defs():
		check(d.xp > 0, d.id + " gives XP")


func test_each_level_takes_more_than_the_last() -> void:
	var t := defaults()
	for level: int in range(1, Leveling.MAX_LEVEL - 1):
		check(Leveling.cost(level + 1, t) > Leveling.cost(level, t), "level %d" % level)
	t.xp_curve = 0.0
	eq(Leveling.cost(20, t), Leveling.cost(1, t), "no curve: all the same")


func test_xp_carries_over_and_can_be_worth_several_levels() -> void:
	var t := defaults()
	var lv := Leveling.new()
	eq(lv.gain(Leveling.cost(1, t) - 1, t), 0, "not yet")
	eq(lv.gain(3, t), 1, "level 2")
	eq(lv.xp, 2, "the rest counts toward the next")
	eq(lv.gain(Leveling.cost(2, t) + Leveling.cost(3, t), t), 2, "two at once")
	eq(lv.level, 4, "level 4")
	eq(lv.total, Leveling.cost(1, t) + 2 + Leveling.cost(2, t) + Leveling.cost(3, t), "all of it")


func test_stops_at_the_highest_level() -> void:
	var t := defaults()
	var lv := Leveling.new()
	lv.gain(100000000, t)
	eq(lv.level, Leveling.MAX_LEVEL, "highest")
	eq(lv.gain(50, t), 0, "no further")
	near(lv.fraction(t), 1.0, 0.001, "bar stays full")


func test_beaten_enemies_give_xp() -> void:
	var w := _world()
	_beat(w, "slime")
	eq(w.leveling.total, w.def_by_id("slime").xp, "a slime")
	check(w.gains.size() == 1 and w.gains[0].kind == Actors.Gain.Kind.XP, "its number floats up")


func test_exploding_enemies_give_xp_once() -> void:
	var w := _world()
	_beat(w, "boomling")
	eq(w.leveling.total, 0, "not while the fuse burns")
	for _i: int in 200:
		w.update(0.01)
	eq(w.leveling.total, w.def_by_id("boomling").xp, "once it burst")


func test_a_bee_dying_of_its_sting_gives_nothing() -> void:
	var w := _world()
	var bee := Actors.Enemy.new(w.def_by_id("bee"), w.player.x + 30.0, w.player.y)
	w.enemies.append(bee)
	Wildlife.touched(w, bee, Vector2.LEFT, false, true)
	w.update(0.01)
	check(not w.enemies.has(bee), "gone")
	eq(w.leveling.total, 0, "nothing for being stung")


func test_animals_that_only_run_can_be_worth_nothing() -> void:
	var t := defaults()
	var w := _world(t)
	t.shy_animals_xp = false
	eq(Leveling.worth(w.def_by_id("rabbit"), t), 0, "rabbit")
	check(Leveling.worth(w.def_by_id("wolf"), t) > 0, "wolf")


func test_a_new_level_is_celebrated_and_heals() -> void:
	var w := _world()
	w.cues.clear()
	w.player.hp = 1
	w.leveling.skip_ahead(w)
	w.update(0.01)
	check(w.cues.has("level:2"), "cued")
	eq(w.player.hp, Actors.Player.MAX_HP, "healed")
	check(w.save_wanted, "saved at once")
	check(w.leveling.glow >= 0.0, "glows")
	var t := defaults()
	t.level_up_heals = false
	w = _world(t)
	w.player.hp = 1
	w.leveling.skip_ahead(w)
	w.update(0.01)
	eq(w.player.hp, 1, "TUNE: not healed")


func test_a_boss_gives_xp_at_once_but_the_moment_waits_for_its_death() -> void:
	var w := _world()
	w.cues.clear()
	_beat(w, "stone_boss")
	check(w.boss_fall != null, "the ceremony runs")
	check(w.leveling.level > 1, "XP is safe already")
	check(not w.cues.has("level:%d" % w.leveling.level), "but nothing shows yet")
	for _i: int in 2000:
		w.update(0.01)
	check(w.boss_fall == null and w.cues.has("level:%d" % w.leveling.level), "then it does")


func test_dying_keeps_level_and_a_new_world_starts_over() -> void:
	var w := _world()
	w.leveling.gain(50, w.tuning())
	w.respawn.revive(w)
	eq(w.leveling.total, 50, "kept")
	w.regenerate(DungeonMap.generate(48, 48, 4), 4)
	eq([w.leveling.level, w.leveling.xp, w.leveling.total], [1, 0, 0], "a new hero")


func test_saved_with_the_game_and_older_saves_start_at_level_1() -> void:
	var g := SavedGame.new()
	g.level = 7
	g.xp = 33
	g.xp_total = 1234
	var back := SavedGame.from_bytes(g.to_bytes())
	eq([back.level, back.xp, back.xp_total], [7, 33, 1234], "back")
	var old: Dictionary = bytes_to_var(g.to_bytes())
	for key: String in ["level", "xp", "xpTotal"]:
		old.erase(key)
	back = SavedGame.from_bytes(var_to_bytes(old))
	eq([back.level, back.xp, back.xp_total], [1, 0, 0], "an older save")
