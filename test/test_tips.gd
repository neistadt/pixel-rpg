extends TestCase
## The tutorial: when each tip comes up, and that its scene shows what it says.

const DT := 1.0 / 120.0

var _rules: RunRules = null


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _gear(bare: bool) -> Equipment:
	var gear := Equipment.new(_shared().weapons, _shared().shields, _shared().arrows, _shared().armors)
	gear.apply_dict(Equipment.NOTHING)
	if not bare:
		gear.take("short_sword")
	return gear


## On the sand of the scenes, with nobody there.
func _game(bare: bool, mud: Vector2 = Vector2.ZERO) -> GameWorld:
	var t := defaults()
	t.copy_from(Tuning.from_dict(TipPlayer.TUNING, t))
	var w := GameWorld.new(TipPlayer.beach(_shared().terrain, mud), t, _shared().enemies, 1)
	w.pickup_defs = _shared().pickups
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	_gear(bare).give_to(w)
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	w.tips.book = _shared().tips
	w.tips.restart(true)
	w.play_log.on = true
	_run(w, 0.2)
	return w


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


## As [method GameView.swap_sets] does it.
func _swap(w: GameWorld) -> void:
	if w.gear.swap_set():
		w.gear.give_to(w)
		w.start_swap()


func _foe(w: GameWorld, id: String, off: Vector2) -> Actors.Enemy:
	var at := Vector2(w.player.x, w.player.y) + off * GridPhysics.TILE
	var e := Actors.Enemy.new(w.def_by_id(id), at.x, at.y)
	e.post = w.enemies.size()
	e.strike_cooldown = 1000.0
	w.enemies.append(e)
	return e


func test_the_tips_are_valid_data() -> void:
	check(_shared().tips != null, PixelAssets.last_error)
	for t: TipDef in _shared().tips.tips:
		for f: TipDef.Thing in t.scene.foes:
			check(_shared().enemy(f.id) != null, "%s: %s" % [t.id, f.id])
	check(TipDef.parse('{"tips": [{"id": "x", "title": "X", "text": "x"}]}') == null, "one without a scene is rejected")
	# What can be learned, and what everybody can do, has its video; stats and passives explain themselves.
	var skills := SkillDef.parse(asset("content/skills.json"))
	for tree: SkillDef.SkillTree in skills.trees:
		for d: SkillDef in tree.basics + tree.skills:
			check(d.later or _shared().tips.showing(d.id) != null, "a video of " + d.id)
	for d: SpellDef in SpellDef.parse_all(asset("content/spells.json")):
		check(_shared().tips.showing(d.id) != null, "a video of the spell " + d.id)
	for t: TipDef in _shared().tips.tips:
		check(t.when != TipDef.ASKED or t.of != "", t.id + " can be asked for")
		for id: String in t.scene.learned:
			check(skills.find(id) != null and not skills.find(id).later, "%s: %s" % [t.id, id])


func test_each_scene_shows_the_move_it_teaches() -> void:
	for t: TipDef in _shared().tips.tips:
		var player := TipPlayer.new(_gear(false).to_dict(), defaults(), {})
		var w := _game(false, t.scene.mud)
		w.tips.restart(false)
		player.show(w, t)
		w.tips.restart(true)
		for round_no: int in 2:
			w.play_log.rows.clear()
			w.tips.done.clear()
			while player.age < t.scene.length - DT:
				player.before_step(w, false, _swap.bind(w))
				w.update(DT)
				player.after_step(w)
			check(w.tips.done.has(t.id), "%s, time %d: the move is made" % [t.id, round_no + 1])
			if not t.scene.foes.is_empty():
				var hit := w.enemies.size() < t.scene.foes.size() or w.enemies.any(func(e: Actors.Enemy) -> bool: return e.mood == Actors.Enemy.Mood.FLEE or e.hp < e.def.hp or e.stun > 0.0)
				# Wind hurts nobody, it throws them back.
				var blown := w.enemies.filter(func(e: Actors.Enemy) -> bool: return Vector2(e.x - w.player.x, e.y - w.player.y).length() > 2.5 * GridPhysics.TILE)
				if t.id == "gale":
					hit = blown.size() == t.scene.foes.size()
				# A vortex hurts nobody either: they end up beside each other.
				if t.id == "vortex":
					hit = w.enemies.all(func(e: Actors.Enemy) -> bool: return Vector2(e.x, e.y).distance_to(Vector2(w.enemies[0].x, w.enemies[0].y)) < 1.7 * GridPhysics.TILE)
				check(hit, "%s, time %d: and it works" % [t.id, round_no + 1])
			eq(w.player.hp, w.player.max_hp, t.id + ": nobody gets hurt")
			# Starts over.
			player.before_step(w, false, _swap.bind(w))
			w.update(DT)
			player.after_step(w)
			while player.age >= t.scene.length - DT:
				player.before_step(w, false, _swap.bind(w))
				w.update(DT)
				player.after_step(w)


func test_walking_off_without_the_sword_brings_a_reminder_once() -> void:
	var w := _game(true)
	var at := Vector2(w.player.x, w.player.y)
	for k: PickupDef in _shared().pickups:
		if k.weapon != "":
			var sword := Actors.Pickup.new(k, at.x + 3.0 * GridPhysics.TILE, at.y, Vector2.ZERO, 0.0, 0.0)
			sword.landed = true
			w.pickups.append(sword)
	_run(w, 0.3)
	eq(w.tips.wanted, "", "it is right there")
	w.player.x -= 5.0 * GridPhysics.TILE
	_run(w, 0.3)
	eq(w.tips.wanted, "sword", "too far")
	w.tips.read(w)
	_run(w, 6.0)
	eq(w.tips.wanted, "", "only once")
	w.player.x = at.x + 3.0 * GridPhysics.TILE
	_run(w, 0.3)
	check(w.tips.done.has("sword") and w.tips.done.has("fists"), "taken: nothing left to say about it")


func test_waking_up_far_from_the_sword_is_not_wandering_off() -> void:
	var w := _game(true)
	for k: PickupDef in _shared().pickups:
		if k.weapon != "":
			var sword := Actors.Pickup.new(k, w.player.x + 7.0 * GridPhysics.TILE, w.player.y, Vector2.ZERO, 0.0, 0.0)
			sword.landed = true
			w.pickups.append(sword)
	_run(w, 1.0)
	eq(w.tips.wanted, "", "just woke up")
	w.player.x -= 3.5 * GridPhysics.TILE
	_run(w, 0.3)
	eq(w.tips.wanted, "sword", "the wrong way")


func test_fighting_tips_come_one_after_the_other() -> void:
	var w := _game(false)
	_foe(w, "stubborn_crab", Vector2(2.5, 0.0))
	_foe(w, "stubborn_crab", Vector2(-2.0, 0.0))
	_foe(w, "stubborn_crab", Vector2(0.0, 2.0))
	_run(w, 0.3)
	eq(w.tips.wanted, "swing", "first things first")
	w.tips.read(w)
	_run(w, 1.0)
	eq(w.tips.wanted, "", "a moment to try it")
	_run(w, 5.0)
	eq(w.tips.wanted, "dash", "many of them")
	w.tips.read(w)
	_run(w, 6.0)
	eq(w.tips.wanted, "spin", "all around")


func test_who_knows_a_move_is_not_told() -> void:
	var w := _game(false)
	w.queue_attack()
	w.dash(Vector2.RIGHT, true)
	_run(w, 1.0)
	check(w.tips.done.has("swing") and w.tips.done.has("dash"), "both were made")
	_foe(w, "stubborn_crab", Vector2(2.0, 0.0))
	_run(w, 0.5)
	eq(w.tips.wanted, "", "one is not a crowd")
	_foe(w, "stubborn_crab", Vector2(-2.0, 0.0))
	_run(w, 0.5)
	eq(w.tips.wanted, "spin", "not made yet")


func test_mud_is_explained_in_it_and_after_it() -> void:
	# Columns 7 to 9 of the sand, right beside the hero.
	var w := _game(false, Vector2(7.5, 10.5))
	w.has_move_target = true
	for _i: int in 2000:
		w.move_target = Vector2(w.player.x + 200.0, w.player.y)
		w.update(DT)
		if w.tips.wanted != "":
			break
	eq(w.tips.wanted, "mud", "swimming in it")
	w.tips.read(w)
	for _i: int in 4000:
		w.move_target = Vector2(w.player.x + 200.0, w.player.y)
		w.update(DT)
		if w.tips.wanted != "":
			break
	eq(w.tips.wanted, "mud_off", "covered in it")
	check(not w.swim.active and w.mud.coat > 0.0, "out of it")


func test_the_tutorial_can_be_off_and_starts_over_when_switched_on() -> void:
	var w := _game(false)
	w.tips.restart(false)
	_foe(w, "stubborn_crab", Vector2(2.0, 0.0))
	_run(w, 1.0)
	eq(w.tips.wanted, "", "off")
	var saved := Tips.new()
	saved.restart(true)
	saved.seen["swing"] = true
	w.tips.apply_dict(saved.to_dict())
	_run(w, 1.0)
	eq(w.tips.wanted, "", "seen before the game was saved")
	w.tips.restart(true)
	_run(w, 0.5)
	eq(w.tips.wanted, "swing", "once more")
	w.tips.apply_dict({})
	check(not w.tips.on, "older games go on without it")


func test_a_bot_learns_from_a_tip() -> void:
	var skill := _shared().bots.skill("average")
	var l := BotLearning.new(skill, _shared().bots.style("sword"), _shared().bots.pace)
	check(l.told(BotLearning.DASH, 3.0) and l.knows(BotLearning.DASH), "told is known")
	check(not l.told(BotLearning.DASH, 4.0), "no news")
	check(not l.told(BotLearning.SWAP, 4.0), "nothing to swap")


func test_the_first_shield_from_anywhere_brings_the_tip_about_blocking() -> void:
	var w := _game(false)
	_run(w, 1.0)
	eq(w.tips.wanted, "", "no shield, no tip")
	var foe := _foe(w, "boar" if w.def_by_id("boar") != null else "wild_boar", Vector2(4.0, 0.0))
	w.tips.seen["dash"] = true
	w.tips.seen["swing"] = true
	check(w.gear.find(w, "tower_shield") and w.has_shield(), "found, on the arm")
	_run(w, 0.3)
	check(w.tips.wanted != "block", "not in a fight")
	w.tips.read(w)
	w.enemies.erase(foe)
	_run(w, 6.0)
	eq(w.tips.wanted, "block")
	w.tips.read(w)
	_run(w, 6.0)
	w.gear.find(w, "old_shield")
	_run(w, 6.0)
	check(w.tips.wanted != "block", "only once")


func test_the_second_weapon_from_anywhere_brings_the_tip_about_swapping() -> void:
	var w := _game(false)
	_run(w, 1.0)
	eq(w.tips.wanted, "", "one weapon, nothing to swap")
	var foe := _foe(w, "wild_boar", Vector2(4.0, 0.0))
	w.tips.seen["dash"] = true
	w.tips.seen["swing"] = true
	check(w.gear.find(w, "bow") and w.gear.has_two_weapons(), "found, in the empty place")
	_run(w, 0.3)
	eq(w.tips.wanted, "", "not in a fight")
	w.enemies.erase(foe)
	_run(w, 0.3)
	eq(w.tips.wanted, "swap")
	w.tips.read(w)
	_run(w, 6.0)
	check(w.tips.wanted != "swap", "only once")


func test_who_swapped_already_is_not_told() -> void:
	var w := _game(false)
	w.gear.find(w, "bow")
	_swap(w)
	_run(w, 6.0)
	check(w.tips.done.has("swap") and w.tips.wanted != "swap", "they know")


func test_the_skill_trees_open_once_all_weapons_were_used() -> void:
	var w := _game(false)
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	w.leveling.restore(2, 0, 0)
	for id: String in ["swing", "dash", "spin", "block", "swap", "shoot", "cast"]:
		w.tips.seen[id] = true
	w.skills.use(w, "sword")
	w.skills.use(w, "bow")
	_run(w, 1.0)
	check(w.tips.wanted == "" and w.tips.waits_for_skills(w), "not yet, and nothing points there")
	w.skills.use(w, "magic")
	var foe := _foe(w, "pip", Vector2(3.0, 0.0))
	_run(w, 1.0)
	check(w.tips.wanted != Tips.SKILL, "not in a fight")
	w.enemies.erase(foe)
	_run(w, 6.0)
	eq(w.tips.wanted, Tips.SKILL, "then")
	w.tips.read(w)
	_run(w, 8.0)
	check(w.tips.wanted != Tips.SKILL and not w.tips.waits_for_skills(w), "once")


func test_the_skill_trees_open_at_the_latest_at_level_4() -> void:
	var w := _game(false)
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	w.leveling.restore(Tips.SKILL_LATEST, 0, 0)
	_run(w, 1.0)
	eq(w.tips.wanted, Tips.SKILL, "with two weapons never used")
	var late := GearLesson.about_skills(PixelAssets.read_text(GearLesson.SKILLS_PATH), w.skills.missing())
	check(late.steps.any(func(s: GearLesson.Step) -> bool: return s.say.contains("a sword")), "says which")
	var all := GearLesson.about_skills(PixelAssets.read_text(GearLesson.SKILLS_PATH), "")
	check(all.steps.size() == late.steps.size() - 1 and all.about == Tips.SKILL, "unless all were used")
	w.tips.restart(true)
	w.tips.on = false
	_run(w, 1.0)
	check(w.tips.wanted == "" and not w.tips.waits_for_skills(w), "without the tutorial it is up to the player")
