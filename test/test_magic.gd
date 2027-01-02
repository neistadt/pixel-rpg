extends TestCase
## Spells, the staff and the wand, the wheel's flicks, and what of it is kept.


func _gear() -> Equipment:
	return Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))


func _world(weapon_id: String = "oak_staff") -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(BotRun.arena_map(), t, [], 1)
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	var gear := _gear()
	gear.take(weapon_id)
	gear.give_to(w)
	w.player.x = 200.0
	w.player.y = 200.0
	return w


func _foe(w: GameWorld, x: float, y: float, hp: int = 50) -> Actors.Enemy:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	for d: EnemyDef in defs:
		if d.id == "slime":
			var e := Actors.Enemy.new(d, w.player.x + x, w.player.y + y)
			e.hp = hp
			w.enemies.append(e)
			return e
	return null


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds * 120.0):
		w.update(1.0 / 120.0)


func test_spell_data() -> void:
	eq(SpellDef.parse_all(asset("content/spells.json")).size(), 9, "nine spells")
	eq(SpellDef.parse_all('{"spells": [{"id": "x", "kind": "bolt"}]}').size(), 0, "a bolt that goes nowhere is rejected")
	eq(SpellDef.parse_all('{"spells": [{"id": "x", "kind": "song"}]}').size(), 0, "no such kind")


func test_staff_and_wand_go_with_any_weapon() -> void:
	var gear := _gear()
	gear.take("oak_staff")
	check(gear.weapon().magic and not gear.shield_free(), "in hand, both hands")
	gear.swap_set()
	eq(gear.weapon().id, "bow", "SWAP goes to the bow")
	gear.swap_set()
	eq(gear.weapon().id, "oak_staff", "and back to the staff")
	gear.take("willow_wand")
	check(gear.shield_free(), "a wand leaves a hand for the shield")
	eq(gear.weapon().spell_slots, 2, "two slots")
	gear.carry("short_sword", "willow_wand")
	eq(gear.magic_weapon().id, "willow_wand", "found behind SWAP too")
	gear.swap_set()
	var again := _gear()
	again.apply_dict(gear.to_dict())
	eq(again.weapon().id, "willow_wand", "kept")


func test_flicks() -> void:
	var f := Gestures.SpellFlick.new(Vector2(100, 100), 20.0, 4, -1.0)
	eq(f.release(Vector2(104, 98), 0.1), Gestures.SpellFlick.LAST, "a tap repeats")
	eq(f.release(Vector2(104, 98), 0.6), Gestures.SpellFlick.NONE, "held and let go in the middle: nothing")
	eq(f.release(Vector2(50, 110), 0.1), 0, "left")
	eq(f.release(Vector2(60, 65), 0.5), 1, "up and left")
	eq(f.release(Vector2(105, 50), 0.5), 2, "up")
	eq(f.release(Vector2(145, 60), 0.5), 3, "up and right")
	eq(f.release(Vector2(110, 150), 0.5), Gestures.SpellFlick.NONE, "down, under the thumb: nothing")
	var wand := Gestures.SpellFlick.new(Vector2(100, 100), 20.0, 2, 1.0)
	eq(wand.release(Vector2(150, 90), 0.1), 0, "inward is right for a left thumb")
	eq(wand.release(Vector2(95, 40), 0.1), 1, "up")
	eq(wand.release(Vector2(90, 160), 0.1), Gestures.SpellFlick.NONE, "a wand has nothing below")


func test_fire_bolt_flies_bursts_and_burns() -> void:
	var w := _world()
	var hit := _foe(w, 60.0, 0.0)
	var near := _foe(w, 78.0, 16.0)
	var far := _foe(w, 60.0, 140.0)
	w.press_attack()
	w.cast(0)
	w.release_attack()
	eq(w.arrows.size(), 1, "on its way")
	_run(w, 0.8)
	check(hit.hp < 50 and hit.burn > 0.0, "the one it hit burns")
	check(near.hp < 50 and near.burn > 0.0, "and who is beside it")
	eq(far.hp, 50, "nobody else")


func test_cooldown_and_tap() -> void:
	var w := _world()
	w.tuning().magic_mana = false
	_foe(w, 60.0, 0.0)
	check(w.magic.cast(w, "frost_ring"), "cast")
	check(w.enemies[0].stun <= 0.3, "not yet there")
	_run(w, 0.4)
	check(w.enemies[0].element == "ice", "frozen")
	check(not w.magic.cast(w, "frost_ring"), "has to recharge")
	eq(w.magic.on_tap(w.weapon), "frost_ring", "a tap asks for the last one")
	w.tuning().spell_cooldown = 0.0
	w.magic.cooling.clear()
	w.player.cooldown = 0.0
	check(w.magic.cast(w, "frost_ring"), "TUNE: no cooldowns")


func test_mana() -> void:
	var w := _world()
	_foe(w, 60.0, 0.0)
	w.tuning().mana_refill = 10.0
	var casts := 0
	for _i: int in 6:
		w.player.cooldown = 0.0
		if w.magic.cast(w, "frost_ring"):
			casts += 1
	eq(casts, 2, "35 of 100 each")
	check(not w.magic.is_ready("frost_ring", w.tuning()) and w.magic.is_ready("fire_bolt", w.tuning()), "30 left are enough for a fire bolt only")
	_run(w, 1.0)
	near(w.magic.mana, 40.0, 1.0, "comes back")


func test_mana_bottles() -> void:
	var w := _world()
	w.pickup_defs = PickupDef.parse_all(asset("content/pickups.json"))
	w.tuning().mana_refill = 0.0
	w.magic.mana = 10.0
	var foe := _foe(w, 300.0, 0.0).def
	var rng := w.rng()
	var bottles := 0
	for _i: int in 400:
		for p: PickupDef in Loot.roll(foe, w.loot_need(), w.pickup_defs, 1.0, 1.0, rng):
			check(p.mana == 0, "not among the others")
		bottles += Loot.roll_mana(foe, w.loot_need(), w.pickup_defs, 3.0, 1.0, 1.0, rng).size()
	check(bottles > 400 * foe.drop_chance * 3.0, "bottles, oftener with little left: %d" % bottles)
	var bottle: PickupDef = w.pickup_defs.filter(func(p: PickupDef) -> bool: return p.mana > 0)[0]
	var lies := Actors.Pickup.new(bottle, w.player.x, w.player.y, Vector2.ZERO, 0.0, 0.0)
	lies.age = 1.0
	w.pickups.append(lies)
	_run(w, 0.1)
	near(w.magic.mana, 35.0, 0.1, "drunk")
	eq(w.pickups.size(), 0, "gone")
	w.magic.mana = Magic.MOST_MANA
	check(w.loot_need().of(bottle) <= 0.0, "none with plenty")
	var sword := _world("short_sword")
	sword.magic.mana = 0.0
	check(sword.loot_need().of(bottle) <= 0.0, "none for who has no staff")


func test_lightning_jumps() -> void:
	var w := _world()
	w.tuning().magic_mana = false
	for i: int in 5:
		_foe(w, 50.0 + i * 40.0, 0.0)
	check(w.magic.cast(w, "lightning"), "cast")
	var struck := w.enemies.filter(func(e: Actors.Enemy) -> bool: return e.hp < 50).size()
	eq(struck, 4, "one and three more")
	check(not w.magic.is_ready("lightning", w.tuning()), "recharging")
	w.magic.rest()
	w.enemies.clear()
	w.player.cooldown = 0.0
	w.magic.cast(w, "lightning")
	check(w.magic.is_ready("lightning", w.tuning()), "nobody there: it costs nothing")


func test_ward_shatters() -> void:
	var w := _world()
	w.tuning().magic_mana = false
	var hp := w.player.hp
	w.magic.cast(w, "ward")
	eq(w.magic.ward, 3, "TUNE's hits")
	check(not w.magic.is_ready("ward", w.tuning()), "one at a time")
	for i: int in 3:
		w.player.invulnerable = 0.0
		w._hurt_player(1, "slime#1 bump")
	eq(w.player.hp, hp, "three blows for nothing")
	eq(w.magic.ward, 0, "gone")
	check(not w.magic.is_ready("ward", w.tuning()), "recharges from now on")
	w.player.invulnerable = 0.0
	w._hurt_player(1, "slime#1 bump")
	eq(w.player.hp, hp - 1, "the fourth one hurts")
	eq(w.magic.on_tap(w.weapon), "fire_bolt", "a tap never repeats the ward")


func test_wheel_slows_the_world_for_a_while() -> void:
	var w := _world()
	w.press_attack()
	near(w.time_scale(), 1.0, 0.001, "a tap slows nothing")
	_run(w, 0.3)
	near(w.time_scale(), w.tuning().wheel_slow_motion, 0.001, "slow")
	_run(w, 2.0)
	near(w.time_scale(), 1.0, 0.001, "not forever")
	w.start_swap()
	check(not w.magic.open, "swapping closes it")


func test_slots() -> void:
	var w := _world("willow_wand")
	eq(w.magic.usable(w.weapon), ["fire_bolt", "lightning"] as Array[String], "the first two")
	check(w.magic.equip(w, 0, "ward"), "another one")
	eq(w.magic.equipped(), ["ward", "lightning", "frost_ring", "fire_bolt"] as Array[String], "they change places")
	var kept := Magic.new()
	kept.book = w.magic.book
	kept.apply_dict(w.magic.to_dict())
	eq(kept.equipped(), w.magic.equipped(), "kept")
	kept.apply_dict({"slots": ["gone", "ward", "", "fire_bolt"]})
	eq(kept.equipped(), ["", "ward", "", "fire_bolt"] as Array[String], "a spell that is no more leaves its slot empty")
	var bare := Magic.new()
	bare.apply_dict(w.magic.to_dict())
	eq(bare.equipped(), ["", "", "", ""] as Array[String], "no spells at all: no slots to fill")


func test_thumbs_cast_the_same() -> void:
	var a := _world()
	var b := _world()
	for w: GameWorld in [a, b]:
		w.tuning().magic_mana = false
		_foe(w, 60.0, 0.0)
		_foe(w, 90.0, 10.0)
	a.press_attack()
	a.cast(1)
	a.release_attack()
	var c := HeroControls.new()
	c.acts = HeroControls.PRESS | HeroControls.CAST | HeroControls.RELEASE
	c.stat = 1
	c.apply(b, func() -> void: pass)
	_run(a, 0.5)
	_run(b, 0.5)
	eq(a.enemies.map(func(e: Actors.Enemy) -> int: return e.hp), b.enemies.map(func(e: Actors.Enemy) -> int: return e.hp), "a recording plays the same")
	c.acts = HeroControls.CAST
	c.stat = 2
	b.player.cooldown = 0.0
	c.apply(b, func() -> void: pass)
	eq(b.waves.size(), 0, "not without the button")
	a.press_attack()
	var s := WorldSnapshot.take(a, false)
	a.magic.reset()
	WorldSnapshot.put(a, s)
	check(a.magic.open and not a.magic.is_ready("lightning", a.tuning()), "a snapshot has it all")


func test_ice_lance_freezes() -> void:
	var w := _world()
	w.magic.scrolls.learned.assign(["ice_lance"])
	var hit := _foe(w, 70.0, 0.0)
	var beside := _foe(w, 70.0, 30.0)
	check(w.magic.cast(w, "ice_lance"), "cast")
	_run(w, 0.4)
	check(hit.hp <= 46 and hit.element == "ice" and hit.stun > 0.0, "a hard hit, frozen: %d left" % hit.hp)
	eq(beside.hp, 50, "one enemy only")


func test_vortex_pulls_them_together() -> void:
	var w := _world()
	w.magic.scrolls.learned.assign(["vortex"])
	var near: Array[Actors.Enemy] = [_foe(w, 90.0, 0.0), _foe(w, 120.0, 40.0), _foe(w, 120.0, -40.0)]
	var alone := _foe(w, -60.0, 0.0)
	var was := alone.x
	check(w.magic.cast(w, "vortex"), "cast")
	_run(w, 0.5)
	var middle := Vector2(near[0].x, near[0].y)
	for e: Actors.Enemy in near.slice(1):
		check(Vector2(e.x, e.y).distance_to(middle) < 30.0, "close: %s" % Vector2(e.x, e.y).distance_to(middle))
		eq(e.hp, 50, "unharmed")
	check(absf(alone.x - was) < 20.0, "where the crowd is, not the nearest one")
	var empty := _world()
	empty.magic.scrolls.learned.assign(["vortex"])
	empty.magic.cast(empty, "vortex")
	check(empty.magic.is_ready("vortex", empty.tuning()), "nobody there: it costs nothing")
