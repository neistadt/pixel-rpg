extends TestCase
## The skill trees: points, tiers, learning, setting the level, saving, and what each skill does in a fight.

const STEP := 1.0 / 120.0


func _world(weapon_id: String = "sword", level: int = 20) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(BotRun.arena_map(), t, EnemyDef.parse_all(asset("content/enemies.json")), 1)
	w.stats.defs = StatDef.parse_all(asset("content/stats.json"))
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	var gear := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))
	gear.take(weapon_id)
	gear.give_to(w)
	w.leveling.restore(level, 0, 0)
	w.skills.apply(w)
	w.player.x = 200.0
	w.player.y = 200.0
	w.player.aim = Vector2.RIGHT
	return w


func _def(w: GameWorld, id: String) -> SkillDef:
	return w.skills.book.find(id)


func _can(w: GameWorld, id: String) -> bool:
	return w.skills.can_learn(_def(w, id), w.leveling.level, w.tuning())


func _learn(w: GameWorld, ids: Array[String]) -> void:
	for id: String in ids:
		check(w.skills.learn(w, id), "learns " + id)


func _foe(w: GameWorld, x: float, y: float = 0.0, hp: int = 100) -> Actors.Enemy:
	var e := Actors.Enemy.new(w.def_by_id("slime"), w.player.x + x, w.player.y + y)
	e.hp = hp
	e.stun = 60.0
	w.enemies.append(e)
	return e


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / STEP):
		w.update(STEP)


## What one tap does to [param e].
func _swing(w: GameWorld, e: Actors.Enemy) -> int:
	var before := e.hp
	e.x = w.player.x + 14.0
	e.y = w.player.y
	w.press_attack()
	w.release_attack()
	_run(w, 0.05)
	_run(w, maxf(0.0, w.player.cooldown) + STEP * 2.0)
	return before - e.hp


## Draws the bow for [param levels] charge levels and lets go.
func _shoot(w: GameWorld, levels: int, aim: Vector2 = Vector2.ZERO) -> void:
	w.press_attack()
	_run(w, w.charge_step() * levels + 0.05)
	w.aim_shot(aim)
	w.release_attack()


func _bow() -> GameWorld:
	var w := _world("bow")
	check(w.weapon.ranged, "a bow in hand")
	w.arrows_left = 20
	return w


func test_every_skill_is_data() -> void:
	var book := SkillDef.parse(asset("content/skills.json"))
	eq(book.trees.size(), 3, "three trees")
	var spells := SpellDef.parse_all(asset("content/spells.json")).map(func(d: SpellDef) -> String: return d.id)
	for t: SkillDef.SkillTree in book.trees:
		eq(t.skills.size(), 10, "ten skills in " + t.id)
		eq(t.passives.size(), 4, "four passives in " + t.id)
		var whole := 0
		for d: SkillDef in t.all():
			eq(d.later, d.tier >= 3, d.id + ": tiers 3 and up come later")
			check(FileAccess.file_exists("res://assets/" + d.icon_path), d.icon_path)
			check(d.spell == "" or spells.has(d.spell), d.id + "'s spell")
			check(d.needs == "" or book.find(d.needs).tree == t.id and book.find(d.needs).tier < d.tier, d.id + " needs one further down")
			whole += 6 if d.is_passive() else book.costs[d.tier - 1]
		check(t.basics.size() in [2, 3, 4], "and a few things everybody can do")
		for d: SkillDef in t.basics:
			check(FileAccess.file_exists("res://assets/" + d.icon_path), d.icon_path)
			check(book.find(d.id) == null and book.basic(d.id) == d, d.id + " is nothing to learn")
		check(whole > Leveling.MAX_LEVEL - 1, "nobody fills even the whole of one tree: %d" % whole)
	check(book.basic(SkillsView.WHEEL) != null, "the way to the spell slots")
	eq(SkillDef.parse("{}"), null, "no trees at all")


func test_points_and_tiers() -> void:
	var w := _world("sword", 1)
	check(not w.skills.any_to_learn(1, w.tuning()), "nothing at level 1")
	w.leveling.restore(5, 0, 0)
	eq(w.skills.left(5, w.tuning()), 4, "one for each level, also for heroes from before")
	check(not _can(w, "shockwave"), "the second tier is closed")
	eq(w.skills.short_of(_def(w, "shockwave")), 3, "three points short")
	_learn(w, ["third_strike", "riposte", "heavy_hands"])
	eq(w.skills.short_of(_def(w, "shockwave")), 0, "passives open tiers too")
	eq(w.skills.short_of(_def(w, "frost_ring")), 3, "but only in their own tree")
	check(not w.skills.learn(w, "shockwave"), "one point left, it costs two")
	check(not w.skills.learn(w, "heavy_hands"), "so does the second upgrade")
	w.leveling.restore(6, 0, 0)
	_learn(w, ["shockwave"])
	eq(w.skills.left(6, w.tuning()), 0, "all spent")
	check(not w.skills.learn(w, "shockwave"), "once is enough")


func test_higher_tiers_come_later() -> void:
	var w := _world("sword", 50)
	_learn(w, ["third_strike", "riposte", "heavy_hands", "blade_rush", "shockwave", "heavy_hands", "heavy_hands"])
	eq(w.skills.short_of(_def(w, "whirlwind")), 0, "its tier is open")
	check(not w.skills.learn(w, "whirlwind"), "but it isn't there yet")
	check(not w.skills.learn(w, "heavy_hands"), "three upgrades at most")


func test_undo_and_clear() -> void:
	var w := _world("oak_staff", 10)
	_learn(w, ["lightning", "mana_hunger", "mana_hunger"])
	check(w.magic.equipped().has("lightning"), "a new spell goes on the wheel")
	w.skills.unlearn(w, "mana_hunger")
	eq(w.skills.rank("mana_hunger"), 1, "one upgrade back")
	w.skills.clear(w)
	eq(w.skills.left(10, w.tuning()), 9, "every point back")
	check(not w.magic.equipped().has("lightning"), "off the wheel again")
	check(w.magic.equipped().has("fire_bolt"), "Fire Bolt is everybody's")


func test_anything_can_be_taken_back_that_nothing_stands_on() -> void:
	var w := _world("sword", 20)
	_learn(w, ["quick_charge", "quick_charge", "third_strike", "riposte", "blade_rush"])
	check(w.skills.can_unlearn("blade_rush") and w.skills.can_unlearn("riposte"), "a skill of tier 2, and a spare point below it")
	w.skills.unlearn(w, "riposte")
	check(w.skills.can_unlearn("third_strike"), "the passive's three points still hold tier 2")
	w.skills.unlearn(w, "third_strike")
	check(not w.skills.can_unlearn("quick_charge"), "now it does not")
	w.skills.unlearn(w, "blade_rush")
	check(w.skills.can_unlearn("quick_charge") and not w.skills.can_unlearn("riposte"), "what isn't learned can't be")
	w.skills.is_settled = true
	check(not w.skills.can_unlearn("quick_charge"), "not after the first town")
	var again := _world("sword", 20)
	again.skills.apply_dict(w.skills.to_dict())
	check(again.skills.is_settled, "kept")


func test_the_weapons_that_were_used_are_known() -> void:
	var w := _world("sword")
	eq(w.skills.missing(), "a sword")
	w.queue_attack()
	_run(w, 0.5)
	check(w.skills.used == (["sword"] as Array[String]) and w.skills.missing() == "a bow", "swung it")
	w.skills.use(w, "bow")
	w.skills.use(w, "magic")
	eq(w.skills.missing(), "", "all of them")
	var again := _world("sword")
	again.skills.apply_dict(w.skills.to_dict())
	eq(again.skills.used, w.skills.used, "kept")


func test_setting_the_level() -> void:
	var w := _world("sword", 1)
	w.leveling.jump_to(w, 11)
	eq(w.leveling.level, 11, "there at once")
	eq(w.skills.left(11, w.tuning()), 10, "with its skill points")
	eq(w.stats.left(11, w.tuning()), 10 * w.tuning().points_per_level, "and its stat points")
	_learn(w, ["third_strike", "riposte"])
	check(w.stats.place(w, "melee"), "a stat point")
	w.leveling.jump_to(w, 21)
	eq(w.skills.spent(), 2, "going up keeps what was learned")
	eq(w.stats.points("melee"), 1, "and placed")
	w.leveling.jump_to(w, 2)
	eq(w.skills.spent(), 0, "going down to fewer points than were spent gives them all back")
	eq(w.stats.points("melee"), 1, "those that still fit stay")
	w.leveling.jump_to(w, 99)
	eq(w.leveling.level, Leveling.MAX_LEVEL, "not past the end")
	w.leveling.jump_to(w, -5)
	eq(w.leveling.level, 1, "nor below the start")
	eq(w.stats.points("melee"), 0, "no points there")


func test_what_was_learned_is_kept() -> void:
	var w := _world("oak_staff", 10)
	_learn(w, ["ward", "mana_hunger", "mana_hunger"])
	var stored: Dictionary = JSON.parse_string(JSON.stringify(w.skills.to_dict()))
	var again := _world("oak_staff", 10)
	again.skills.apply_dict(stored)
	again.skills.apply(again)
	eq(again.skills.spent(), 4, "the same points")
	eq(again.magic.most_mana, w.magic.most_mana, "and what they do")
	again.skills.apply_dict({})
	eq(again.skills.left(10, again.tuning()), 9, "a hero from before has every point to spend")
	again.skills.apply_dict({"learned": {"whirlwind": 1, "juggling": 2, "ward": 7}})
	eq(again.skills.learned, {"ward": 1}, "only what there is")
	w.skills.riposte = 0.5
	var copy := _world("oak_staff", 10)
	copy.skills.apply_snapshot(w.skills.to_snapshot())
	eq(copy.skills.riposte, 0.5, "a snapshot also has the moment")


func test_third_strike() -> void:
	var w := _world()
	var e := _foe(w, 14.0)
	var once := _swing(w, e)
	check(once > 0, "it hits")
	eq([_swing(w, e), _swing(w, e)], [once, once], "always the same without it")
	_learn(w, ["third_strike"])
	_run(w, 2.0)
	eq([_swing(w, e), _swing(w, e), _swing(w, e), _swing(w, e)], [once, once, once * 2, once], "every third one")
	_swing(w, e)
	_run(w, w.tuning().combo_time + 0.2)
	eq(_swing(w, e), once, "a rest starts over")


func test_riposte() -> void:
	var w := _world()
	var e := _foe(w, 14.0)
	var once := _swing(w, e)
	w.shield_hit("slime")
	eq(_swing(w, e), once, "not learned")
	_run(w, 2.0)
	_learn(w, ["riposte"])
	w.shield_hit("slime")
	eq(_swing(w, e), once * 2, "strikes back")
	eq(_swing(w, e), once, "once")
	_run(w, 2.0)
	w.shield_hit("slime")
	_run(w, w.tuning().riposte_time + 0.1)
	eq(_swing(w, e), once, "not too late")


func test_blade_rush() -> void:
	for learned: bool in [false, true]:
		var w := _world()
		if learned:
			_learn(w, ["third_strike", "riposte", "heavy_hands", "blade_rush"])
		_foe(w, 24.0, 0.0, 1)
		check(w.dash(Vector2.RIGHT, true), "dashes")
		_run(w, w.tuning().dash_time + 0.02)
		eq(w.player.dash_cooldown <= 0.0, learned, "a kill readies the next dash")


func test_shockwave_is_for_every_sword() -> void:
	var w := _world("sword")
	eq(w.charge_levels(), 2, "up to the spin")
	_learn(w, ["third_strike", "riposte", "heavy_hands", "shockwave"])
	eq(w.charge_levels(), WeaponDef.MAX_LEVELS, "the third charge")
	w.press_attack()
	_run(w, w.charge_step() * 3.0 + 0.1)
	w.release_attack()
	eq(w.waves.size(), 1, "a wave")
	w.skills.book = null
	eq(w.charge_levels(), w.weapon.levels(), "without trees, as it was")


func test_split_shot() -> void:
	var w := _bow()
	_shoot(w, 1)
	eq(w.arrows.size(), 1, "one arrow")
	w.arrows.clear()
	_learn(w, ["split_shot"])
	_run(w, 1.0)
	_shoot(w, 1)
	eq(w.arrows.size(), 3, "three")
	eq(w.arrows_left, 18, "for the price of one")
	check(w.arrows[1].damage < w.arrows[0].damage, "those at the sides are weaker")
	w.arrows.clear()
	_run(w, 1.0)
	_shoot(w, 0)
	eq(w.arrows.size(), 1, "not a quick shot")


func test_rolling_shot() -> void:
	var w := _bow()
	_learn(w, ["rolling_shot"])
	w.dash(Vector2.LEFT, false)
	_run(w, w.tuning().dash_time + 0.1)
	_shoot(w, 0)
	eq(w.arrows[-1].level, w.charge_levels(), "fully drawn right after a dash")
	_run(w, 1.0)
	_shoot(w, 0)
	eq(w.arrows[-1].level, 0, "the next one isn't")


func test_pinning_shot() -> void:
	var w := _bow()
	_learn(w, ["split_shot", "rolling_shot", "steady_hand", "pinning_shot"])
	var e := _foe(w, 50.0)
	_shoot(w, 0)
	_run(w, 0.6)
	check(e.pinned <= 0.0, "not a plain shot")
	_shoot(w, 0, Vector2.RIGHT)
	_run(w, 0.5)
	check(e.pinned > 0.0, "a flicked one nails it")
	e.stun = 0.0
	e.vx = 0.0
	var at := Vector2(e.x, e.y)
	_run(w, 0.5)
	near(Vector2(e.x, e.y).distance_to(at), 0.0, 0.5, "it stays")
	_run(w, w.tuning().pin_time)
	check(e.pinned <= 0.0, "then it gets loose")
	w.pin(e)
	check(e.pinned <= 0.0, "and can't be pinned right again")


func test_piercing_shot() -> void:
	var w := _bow()
	w.player.x = 120.0
	_learn(w, ["split_shot", "rolling_shot", "steady_hand", "piercing_shot"])
	var foes: Array[Actors.Enemy] = [_foe(w, 30.0), _foe(w, 50.0), _foe(w, 70.0)]
	_shoot(w, 2)
	_run(w, 0.8)
	for e: Actors.Enemy in foes:
		check(e.hp < 100, "through everybody")


func test_gale_blows_away() -> void:
	var w := _world("oak_staff")
	check(not w.magic.cast(w, "gale"), "not learned")
	_learn(w, ["lightning", "ward", "far_reach", "gale"])
	var e := _foe(w, 25.0)
	check(w.magic.cast(w, "gale"), "cast")
	_run(w, 0.5)
	check(e.x - w.player.x > 35.0, "pushed off")
	eq(e.hp, 100, "unharmed")


func test_passives() -> void:
	var w := _world("sword", 50)
	var step := w.charge_step()
	var arc := w.shield_arc()
	var quiver := w.quiver_size()
	_learn(w, ["quick_charge", "wide_guard", "battle_hunger", "deep_quiver", "far_reach", "lingering_magic", "wellspring", "scavenger"])
	check(w.charge_step() < step, "charges sooner")
	check(w.shield_arc() > arc, "a wider shield")
	check(w.quiver_size() > quiver, "more arrows")
	w.stamina.value = 10.0
	w.skills.beaten(w)
	check(w.stamina.value > 10.0, "a kill gives stamina")
	w = _world("oak_staff", 10)
	_learn(w, ["lightning", "mana_hunger"])
	w.magic.mana = 10.0
	w.skills.beaten(w)
	eq(w.magic.mana, 13.0, "and mana")
	var bow := _bow()
	var far := bow.shot_range()
	_learn(bow, ["long_eye", "steady_hand"])
	check(bow.shot_range() > far, "farther")


func test_bots_learn_what_there_is() -> void:
	var w := _world()
	var book := BotSkill.parse(asset("content/bots.json"))
	for style: BotSkill.Style in book.styles:
		w.skills.clear(w)
		w.leveling.restore(20, 0, 0)
		var n := 0
		while Bot.next_skill(w, style) != "" and n < 60:
			check(w.skills.learn(w, Bot.next_skill(w, style)), "%s learns" % style.id)
			n += 1
		check(n >= 5, "%s learns enough by level 20: %s" % [style.id, w.skills.summary()])
