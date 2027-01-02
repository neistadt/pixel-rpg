extends TestCase
## Scrolls that teach spells: finding, learning, keeping them.


func _world(level: int = 1, magic: bool = true) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(BotRun.arena_map(), t, [], 1)
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	w.pickup_defs = PickupDef.parse_all(asset("content/pickups.json"))
	var gear := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))
	gear.take("willow_wand" if magic else "short_sword")
	gear.give_to(w)
	w.leveling.jump_to(w, level)
	w.skills.apply(w)
	return w


func _enemy(boss: bool) -> EnemyDef:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.boss == boss and d.drop_rolls > 0 and d.drop_only == "":
			return d
	return null


func test_every_scroll_has_its_skills_its_pickup_and_pictures() -> void:
	var w := _world()
	var scrolls := w.magic.book.filter(func(d: SpellDef) -> bool: return d.from_scroll)
	check(scrolls.size() >= 4, "there are some")
	for d: SpellDef in scrolls:
		for id: String in d.skills:
			check(w.skills.book.find(id) != null, "%s asks for %s" % [d.id, id])
		eq(w.pickup_defs.filter(func(p: PickupDef) -> bool: return p.scroll == d.id).size(), 1, d.id)
		check(asset("sprites/spells/scroll_%s.json" % d.id) != "", "its picture")
	for p: PickupDef in w.pickup_defs:
		check(p.scroll == "" or w.magic.find(p.scroll) != null, "%s teaches something" % p.id)


func test_learning_takes_the_level_and_the_skills() -> void:
	var w := _world(2)
	var s := w.magic.scrolls
	check(not s.find(w, "lightning"), "no scroll teaches what is in the trees")
	check(s.find(w, "vortex") and not s.find(w, "vortex"), "once")
	check(not s.learn(w, "vortex") and s.ready(w) == 0, "too early")
	w.leveling.jump_to(w, 9)
	check(not s.learn(w, "vortex"), "without Gale")
	for id: String in ["lightning", "ward", "far_reach", "frost_ring", "gale"]:
		w.skills.learn(w, id)
	check(not w.magic.knows(w.skills, "vortex") and not w.magic.equip(w, 0, "vortex"), "not before it is learned")
	eq(s.ready(w), 1, "now")
	var left := w.skills.left(9, w.tuning())
	check(s.learn(w, "vortex"), "learned")
	eq(w.skills.left(9, w.tuning()), left, "for no points")
	check(w.magic.knows(w.skills, "vortex") and s.found.is_empty() and not s.find(w, "vortex"), "the scroll is used up")
	check(w.magic.equip(w, 0, "vortex"), "on the wheel")


func test_a_learned_spell_fills_an_empty_slot_and_is_kept() -> void:
	var w := _world(3)
	w.magic.scrolls.find(w, "ice_lance")
	w.magic.scrolls.find(w, "flame_ring")
	w.magic.scrolls.learn(w, "ice_lance")
	eq(w.magic.usable(w.weapon), ["fire_bolt", "ice_lance"] as Array[String], "both slots of the wand")
	var again := _world(3)
	again.magic.apply_dict(w.magic.to_dict())
	again.skills.apply(again)
	eq(again.magic.scrolls.learned, ["ice_lance"] as Array[String], "learned")
	eq(again.magic.scrolls.found, ["flame_ring"] as Array[String], "found")
	eq(again.magic.usable(again.weapon), ["fire_bolt", "ice_lance"] as Array[String], "still on the wheel")
	again.magic.apply_dict({"slots": ["fire_bolt", "", "", ""]})
	check(again.magic.scrolls.learned.is_empty(), "a game saved before there were scrolls")


func test_bosses_leave_scrolls_and_others_seldom() -> void:
	var w := _world(4)
	var boss := _enemy(true)
	for _i: int in 9:
		w.pickups.clear()
		Drops.drop(w, boss, Vector2(w.player.x + 60.0, w.player.y))
		for k: Actors.Pickup in w.pickups:
			if k.def.scroll != "":
				w.magic.scrolls.find(w, k.def.scroll)
	eq(w.magic.scrolls.found.size(), 4, "one each time, until there are no new ones up to level 9")
	var early := _world(1)
	for _i: int in 9:
		var id := early.magic.scrolls.dropped_by(early, boss)
		check(id == "ice_lance" or id == "flame_ring", "none far too high: " + id)
	var many := 0
	for _i: int in 2000:
		many += int(early.magic.scrolls.dropped_by(early, _enemy(false)) != "")
	check(many > 5 and many < 80, "seldom: %d of 2000" % many)
	eq(_world(9, false).magic.scrolls.dropped_by(_world(9, false), boss), "", "nothing for a hero without magic")


func test_a_scroll_waits_to_be_picked_up() -> void:
	var w := _world(4)
	Drops.drop(w, _enemy(true), Vector2(w.player.x + 90.0, w.player.y))
	w.pickups = w.pickups.filter(func(k: Actors.Pickup) -> bool: return k.def.scroll != "")
	eq(w.pickups.size(), 1, "one")
	for _i: int in 60 * 40:
		Drops.update(w, 1.0 / 60.0)
	eq(w.pickups.size(), 1, "it doesn't fade")
	w.pickups[0].x = w.player.x
	w.pickups[0].y = w.player.y
	Drops.update(w, 1.0 / 60.0)
	check(w.pickups.is_empty() and w.magic.scrolls.found.size() == 1, "the hero has it")
