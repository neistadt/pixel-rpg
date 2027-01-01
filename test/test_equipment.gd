extends TestCase
## The gear screen's rules: slots, switching variants, tweaking and saving them.


func _equipment() -> Equipment:
	return Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")), ArmorDef.parse_all(asset("content/armors.json")))


func test_shield_data_parses() -> void:
	var shields := ShieldDef.parse_all(asset("content/shields.json"))
	eq(shields.size(), 4, "variants")
	eq(ShieldDef.parse_all('{"shields": [{"id": "x", "blockArcDegrees": 0}]}').size(), 0, "zero arc rejected")


func test_slots_show_what_is_held() -> void:
	var eq_ := _equipment()
	eq(eq_.slot_item("Right hand"), "Storm Sword", "sword")
	eq(eq_.slot_item("Left hand"), "Kite Shield", "shield")
	eq(eq_.slot_item("Helmet"), "(empty)", "no armor yet")


func test_switching_wraps_around() -> void:
	var eq_ := _equipment()
	eq_.cycle_weapon(-1)
	eq(eq_.weapon().id, "fists", "before the first there is none")
	eq_.cycle_weapon(1)
	eq(eq_.weapon().id, "storm_sword", "and forward again")
	eq_.cycle_shield(1)
	eq(eq_.shield().id, "buckler", "next shield")


func test_tweaks_step_and_clamp() -> void:
	var eq_ := _equipment()
	var w := eq_.weapon()
	var r := w.aoe_radius
	eq_.adjust_weapon("aoe_radius", 1)
	near(w.aoe_radius, r + 8.0, 0.001, "up one step")
	for _i: int in 50:
		eq_.adjust_weapon("aoe_radius", -1)
	near(w.aoe_radius, 16.0, 0.001, "floor")
	eq_.adjust_weapon("element", 1)
	eq(w.element, "fire", "electric -> fire")
	eq_.adjust_weapon("element", -2)
	eq(w.element, "none", "back past electric")
	eq_.adjust_weapon("charge_levels", 1)
	eq(w.levels(), 3, "can't go past the moves it has")
	eq_.adjust_weapon("charge_levels", -1)
	eq(w.levels(), 2, "fewer levels")
	eq_.adjust_weapon("charge_time", 1)
	near(w.charge_time, 0.75, 0.001, "slower")
	eq_.adjust_shield("arc_degrees", -1)
	near(eq_.shield().arc_degrees, 110.0, 0.001, "narrower")


func test_tweaks_leave_the_data_alone() -> void:
	var weapons := WeaponDef.parse_all(asset("content/weapons.json"))
	var eq_ := Equipment.new(weapons, ShieldDef.parse_all(asset("content/shields.json")))
	eq_.adjust_weapon("aoe_radius", 3)
	near(weapons[0].aoe_radius, 72.0, 0.001, "data untouched")
	eq_.reset()
	near(eq_.weapon().aoe_radius, 72.0, 0.001, "reset")


func test_saved_picks_and_tweaks_come_back() -> void:
	var a := _equipment()
	a.cycle_weapon(1)
	a.adjust_weapon("element", 1)
	a.cycle_shield(2)
	a.adjust_shield("bounce", -1)
	var saved := JSON.stringify(a.to_dict())
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(saved))
	eq(b.weapon().id, "flame_sword", "same sword")
	eq(b.weapon().element, "ice", "same tweak")
	eq(b.shield().id, "tower_shield", "same shield")
	near(b.shield().bounce, 0.4, 0.001, "same bounce")
	b.apply_dict({"weapon": "gone", "weapons": {"gone": {}}})
	eq(b.weapon().id, "flame_sword", "unknown ids are ignored")


func test_world_uses_the_equipped_shield() -> void:
	var eq_ := _equipment()
	var t := defaults()
	t.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.generate(32, 32, 3), t, no_defs, 3)
	world.player.aim = Vector2.RIGHT
	eq_.cycle_shield(1)
	world.shield = eq_.shield()
	check(not world.shield_blocks(Vector2(1, 1)), "buckler: 45 degrees off is outside 90")
	eq_.cycle_shield(1)
	world.shield = eq_.shield()
	check(world.shield_blocks(Vector2(1, 1)), "tower shield covers it")


func test_two_handed_weapons_fill_both_hands() -> void:
	var eq_ := _equipment()
	check(eq_.shield_free(), "sword leaves the left hand free")
	check(eq_.swap_set(), "swaps")
	eq(eq_.weapon().id, "bow", "bow")
	check(not eq_.shield_free(), "bow takes both hands")
	check(eq_.slot_item("Right hand").contains("both hands"), "says so: " + eq_.slot_item("Right hand"))
	eq(eq_.slot_item("Quiver"), "Arrows", "quiver holds arrows")


func test_quiver_cycles_tweaks_and_saves() -> void:
	var a := _equipment()
	a.cycle_arrows(1)
	eq(a.quiver().id, "storm_arrows", "next arrows")
	a.adjust_arrows("pierce", 1)
	eq(a.quiver().pierce, 1, "pierce up")
	for _i: int in 10:
		a.adjust_arrows("pierce", -1)
	eq(a.quiver().pierce, 0, "floor")
	a.adjust_arrows("element", 1)
	eq(a.quiver().element, "fire", "electric -> fire")
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(a.to_dict())))
	eq(b.quiver().id, "storm_arrows", "same arrows")
	eq(b.quiver().element, "fire", "same tweak")


func test_bow_props_are_the_bows() -> void:
	var eq_ := _equipment()
	eq_.swap_set()
	var props := eq_.weapon_props()
	check(props.has("momentum") and props.has("arrow_speed"), "bow props")
	check(not props.has("element"), "the arrows carry the element")
	eq_.adjust_weapon("charge_levels", 1)
	eq(eq_.weapon().levels(), 2, "bow tops out at 2")


func test_two_weapons_swap() -> void:
	var eq_ := _equipment()
	eq(eq_.in_use(), 0, "starts with the first")
	eq(eq_.other_weapon().id, "bow", "SWAP shows the bow")
	check(eq_.swap_set(), "swap")
	eq(eq_.weapon().id, "bow", "the bow in hand")
	eq(eq_.other_weapon().id, "storm_sword", "SWAP shows the sword")
	eq_.swap_set()
	eq(eq_.weapon().id, "storm_sword", "back to the same sword")


func test_any_two_weapons_go_together() -> void:
	var ids: Array[String] = ["short_sword", "longsword", "bow", "oak_staff", "willow_wand"]
	for a: String in ids:
		for b: String in ids:
			if a == b:
				continue
			var e := _after_mission()
			e.carry(a, b)
			var w := _hero_with(e)
			eq([w.weapon.id, e.other_weapon().id], [a, b], "%s and %s" % [a, b])
			for id: String in [a, b]:
				eq(w.weapon.id, id, "in hand")
				eq(w.has_shield(), id in ["short_sword", "willow_wand"], "the shield with the " + id)
				check(e.swap_set(), "swap")
				e.give_to(w)
			eq(e.shield_goes_with().size(), int(a in ["short_sword", "willow_wand"]) + int(b in ["short_sword", "willow_wand"]), "says so")
			eq(w.loot_need().max_arrows > 0, "bow" in [a, b], "arrows only for a bow")
			eq(w.uses_mana(), "oak_staff" in [a, b] or "willow_wand" in [a, b], "mana only for magic")
			var back := _equipment()
			e.swap_set()
			back.apply_dict(PixelAssets.parse_json(JSON.stringify(e.to_dict())))
			eq([back.weapon().id, back.other_weapon().id, back.worn("Weapon 1")], [b, a, a], "saved, with the one in hand")


func test_one_weapon_swaps_with_the_fists_only_if_it_can_run_dry() -> void:
	var e := _empty()
	for id: String in ["short_sword", "longsword"]:
		for second: bool in [false, true]:
			e.carry("" if second else id, id if second else "")
			check(not e.can_swap() and e.weapon().id == id and e.other_weapon() == null, id + " alone is in hand")
	for id: String in ["bow", "oak_staff", "willow_wand"]:
		e.carry("", id, true)
		eq(e.other_weapon().id, "fists", id + " alone")
		check(e.swap_set() and e.weapon().unarmed and e.other_weapon().id == id, "and back")


func test_the_gear_screen_goes_through_all_weapons_in_both_places() -> void:
	var e := _equipment()
	var seen: Array[String] = []
	for _i: int in 7:
		seen.append(e.worn("Weapon 2"))
		check(e.worn("Weapon 2") != "storm_sword", "never the one in the other place")
		e.cycle_place(1, 1)
	eq(seen, ["bow", "", "flame_sword", "frost_sword", "short_sword", "longsword", "oak_staff"] as Array[String], "all of them, and none")
	eq(e.weapon().id, "storm_sword", "in hand all along")
	e.adjust_weapon("aoe_radius", 1, e.weapon_at(0))
	near(e.weapon_at(0).aoe_radius, 80.0, 0.001, "tweaks either")


func test_games_from_when_there_was_a_sword_and_a_bow() -> void:
	var e := _equipment()
	e.apply_dict({"weapon": "bow", "melee": "oak_staff", "ranged": "bow", "rangedActive": true, "found": ["short_sword", "oak_staff", "bow"]})
	eq([e.worn("Weapon 1"), e.worn("Weapon 2"), e.weapon().id], ["oak_staff", "bow", "bow"], "both, and the one in hand")
	eq(e.bag(), ["short_sword"] as Array[String], "the sword in the bag")
	e.apply_dict({"weapon": "fists", "melee": "fists", "ranged": "", "rangedActive": false})
	check(e.weapon().unarmed and not e.can_swap(), "nothing")
	e.apply_dict({"weapon": "fists", "melee": "fists", "ranged": "bow", "rangedActive": false})
	check(e.weapon().unarmed and e.other_weapon().id == "bow", "fists, the bow behind SWAP")
	e.apply_dict({"weapon": "short_sword", "melee": "short_sword", "ranged": "", "rangedActive": false})
	eq([e.weapon().id, e.worn("Weapon 2")], ["short_sword", ""], "a sword")
	var old := _equipment()
	old.apply_dict({"weapon": "bow"})
	eq([old.weapon().id, old.other_weapon().id], ["bow", "storm_sword"], "older still: only the one in use")


func test_no_ranged_weapon_means_no_swap() -> void:
	var swords := WeaponDef.parse_all(asset("content/weapons.json")).filter(func(w: WeaponDef) -> bool: return not w.ranged)
	var only: Array[WeaponDef] = []
	only.assign(swords)
	var eq_ := Equipment.new(only, ShieldDef.parse_all(asset("content/shields.json")))
	check(not eq_.can_swap(), "nothing to swap to")
	check(not eq_.swap_set(), "swap refused")
	check(eq_.other_weapon() == null, "no icon")


func test_slots_can_be_empty() -> void:
	var eq_ := _equipment()
	eq_.cycle_shield(-1)
	check(not eq_.shield_equipped(), "no shield")
	eq(eq_.slot_item("Left hand"), "(empty)", "says so")
	eq_.cycle_shield(1)
	eq(eq_.shield().id, "kite_shield", "back to the first shield")
	eq_.cycle_arrows(-1)
	check(not eq_.arrows_equipped(), "no arrows")
	eq_.cycle_place(1, 1)
	check(not eq_.has_bow() and not eq_.can_swap(), "no bow: no swap")
	eq_.cycle_shield(-1)
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(eq_.to_dict())))
	check(not b.shield_equipped() and not b.arrows_equipped() and b.worn("Weapon 2") == "", "empty slots are saved")


func test_fists_are_the_empty_hand() -> void:
	var eq_ := _equipment()
	eq_.carry("", "bow")
	var fists := eq_.weapon()
	check(fists.unarmed, "fists")
	eq(fists.levels(), 0, "a punch can't charge")
	check(fists.icon_path != "", "fist icon for the SWAP button")
	eq_.swap_set()
	eq(eq_.other_weapon().id, "fists", "SWAP shows the fist while the bow is out")


func test_a_new_game_starts_in_ragged_clothes() -> void:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	eq([e.worn("Shirt"), e.worn("Leggings"), e.worn("Weapon 1")], ["ragged_shirt", "ragged_leggings", ""], "rags")
	eq(e.items().size(), 2, "and nothing else")
	near(e.defense(), 0.0, 0.001, "only for their looks")
	eq(e.looks("female"), {"Shirt": "ragged_shirt_female", "Leggings": "ragged_leggings"}, "seen")
	var w := _hero_with(e)
	check(e.wear(w, "ragged_shirt", false) and e.wear(w, "ragged_leggings", false), "off")
	eq(e.looks("male"), {}, "underwear")
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(e.to_dict())))
	check(b.clothes.is_empty() and b.bag().size() == 2, "saved that way")


func test_a_tunic_is_worn_weighs_and_is_saved() -> void:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	var before := e.weight()
	check(not e.take_armor("nothing_like_it"), "no such armor")
	check(e.take_armor("padded_tunic") and e.bag() == (["ragged_shirt"] as Array[String]), "worn instead of the ragged shirt")
	eq(e.slot_item("Shirt"), "Padded tunic (+10 defense)", "slot")
	near(e.weight() - before, 2.0, 0.001, "weighs, and the bag does too")
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(e.to_dict())))
	eq(b.worn("Shirt"), "padded_tunic", "saved")
	b.apply_dict(Equipment.NOTHING)
	eq(b.worn("Shirt"), "ragged_shirt", "a new game starts without it")


func test_games_from_before_the_rags_were_items() -> void:
	var e := _equipment()
	e.apply_dict({"found": ["short_sword"], "rags": true, "clothes": {}, "weapon": "short_sword", "melee": "short_sword"})
	eq([e.worn("Shirt"), e.worn("Leggings")], ["ragged_shirt", "ragged_leggings"], "still in them")
	e.apply_dict({"found": ["padded_coat"], "pockets": [], "rags": false, "clothes": {"Coat": "padded_coat"}})
	eq([e.worn("Shirt"), e.worn("Coat"), e.worn("Leggings")], ["padded_tunic", "", "ragged_leggings"], "the coat is a tunic now")
	check(e.bag().has("ragged_shirt"), "the rags under it are in the bag")
	e.apply_dict({"found": ["padded_coat"], "pockets": ["", "padded_coat"], "rags": true, "clothes": {}})
	eq(e.pocketed(), ["", "padded_tunic"] as Array[String], "in its pocket")


## Nothing at all, not even the ragged clothes.
func _empty() -> Equipment:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	e.clothes.clear()
	e.found.clear()
	return e


func _hero_with(e: Equipment) -> GameWorld:
	var solid := PackedByteArray()
	solid.resize(400)
	var no_defs: Array[EnemyDef] = []
	var w := GameWorld.new(DungeonMap.new(20, 20, solid, 10, 10), defaults(), no_defs, 1)
	e.give_to(w)
	w.stats.apply(w)
	w.player.hp = w.player.max_hp
	return w


## A hero after the first mission: sword, shield and coat.
func _after_mission() -> Equipment:
	var e := _empty()
	e.take("short_sword")
	e.take_shield("old_shield")
	e.take_armor("padded_tunic")
	return e


func test_every_item_has_its_own_id_and_a_place() -> void:
	var e := _equipment()
	var seen: Dictionary = {}
	for all: Array in [e.weapons, e.shields, e.arrows, ArmorDef.parse_all(asset("content/armors.json"))]:
		for def: RefCounted in all:
			var id := str(def.get("id"))
			check(not seen.has(id), id + " only once")
			seen[id] = true
			if id != "fists":
				check(Equipment.PLACES.has(e.place_of(id)) and e.item(id) != null and not e.details(id).is_empty(), id + " has a place")
	eq(e.place_of("fists"), "", "bare hands are no item")


func test_the_inventory_has_only_what_was_found() -> void:
	var e := _empty()
	eq(e.items(), [] as Array[String], "nothing at first")
	eq(_after_mission().items(), ["short_sword", "old_shield", "padded_tunic"] as Array[String], "in the order found")


func test_the_coat_comes_off_and_goes_back_on() -> void:
	var e := _after_mission()
	var w := _hero_with(e)
	var weight := w.carried_weight()
	near(w.defense(), 10.0, 0.001, "with the coat")
	w.gear_changed = false
	check(e.wear(w, "padded_tunic", false), "off")
	eq(e.bag(), ["padded_tunic"] as Array[String], "in the bag")
	near(w.defense(), 0.0, 0.001, "without its defense")
	near(w.carried_weight(), weight, 0.001, "still carried")
	check(w.gear_changed and w.save_wanted, "shown and saved")
	check(not e.wear(w, "padded_tunic", false), "only once")
	check(e.wear(w, "padded_tunic", true) and e.bag().is_empty(), "on")
	near(w.defense(), 10.0, 0.001, "defense again")
	eq([w.player.hp, w.player.max_hp], [5, 5], "health has nothing to do with it")
	check(not e.wear(w, "tower_shield", true), "not what was never found")


func test_sword_and_shield_can_be_put_away() -> void:
	var e := _after_mission()
	var w := _hero_with(e)
	check(e.wear(w, "short_sword", false) and w.weapon.unarmed, "bare hands")
	check(e.wear(w, "old_shield", false) and not w.has_shield(), "no shield")
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(e.to_dict())))
	eq(b.bag(), ["short_sword", "old_shield"] as Array[String], "the bag is saved")
	check(b.has_any("Shield") and b.has_any("Weapon") and not b.has_any("Quiver"), "still theirs")
	check(e.wear(w, "short_sword", true) and w.weapon.id == "short_sword", "in hand again")


func test_a_new_find_puts_the_old_one_in_the_bag() -> void:
	var e := _after_mission()
	e.take("bow")
	e.take("longsword")
	eq(e.bag(), ["short_sword"] as Array[String], "the sword before")
	var w := _hero_with(e)
	eq([w.weapon.id, e.other_weapon().id], ["longsword", "bow"], "a sword takes the sword's place")
	check(e.wear(w, "longsword", false), "the one in hand is put away")
	eq(w.weapon.id, "bow", "the other one is in hand")
	e.reset()
	check(e.items().has("short_sword") and e.items().has("padded_tunic"), "resetting the test gear loses nothing")


func test_games_from_before_the_bag_have_what_was_worn() -> void:
	var d := _after_mission().to_dict()
	d.erase("found")
	d.erase("clothes")
	d["body"] = "padded_tunic"
	var e := _equipment()
	e.apply_dict(d)
	var w := _hero_with(e)
	eq(e.items().size(), 5, "sword, shield, tunic, and the rags")
	check(e.wear(w, "padded_tunic", false) and e.items().has("padded_tunic"), "not lost when taken off")


func test_there_is_a_place_for_every_kind_of_armor() -> void:
	var data: Array[String] = []
	for slot: String in Equipment.ARMOR_SLOTS:
		data.append('{"id": "%s", "slot": "%s", "icon": "x", "defense": 3, "weight": 1}' % [slot.to_lower(), slot])
	var armors := ArmorDef.parse_all('{"armors": [%s]}' % ", ".join(data))
	eq(armors.size(), 8, "coat, shirt, helmet, leggings, boots, amulet, gloves, belt")
	eq(ArmorDef.parse_all('{"armors": [{"id": "a", "slot": "Tail", "icon": "x"}]}').size(), 0, "nowhere else")
	var e := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")), armors)
	e.apply_dict(Equipment.NOTHING)
	for a: ArmorDef in armors:
		check(e.take_armor(a.id) and e.worn(a.slot) == a.id, a.id + " on")
	near(e.defense(), 24.0, 0.001, "all of it adds up")
	near(e.weight(), 8.0, 0.001, "and weighs")
	var w := _hero_with(e)
	e.wear(w, "coat", false)
	e.wear(w, "shirt", false)
	e.wear(w, "boots", false)
	near(w.defense(), 15.0, 0.001, "without coat, shirt and boots")
	for places: Array[Array] in [InventoryView.UPRIGHT, InventoryView.SIDEWAYS]:
		var shown: Array = []
		for row: Array in places:
			shown.append_array(row.filter(func(p: String) -> bool: return p != ""))
		shown.sort()
		var all: Array = Equipment.PLACES.duplicate()
		all.sort()
		eq(shown, all, "every place is on the screen once")


## Health lost to [param hits] hits of 1 by something [param attack] strong.
func _lost(w: GameWorld, hits: int, attack: float) -> int:
	w.player.max_hp = 100
	w.player.hp = 100
	w.player.spared = 0.0
	for _i: int in hits:
		w.player.invulnerable = 0.0
		w._hurt_player(1, "slime#1 bump", attack)
		check(w.player.invulnerable > 0.0, "a moment of safety, armor or not")
	return 100 - w.player.hp


func test_defense_is_held_against_the_strength_of_an_attack() -> void:
	near(GameWorld.softened(10.0, 10.0), 0.25, 0.001, "as strong as the armor")
	near(GameWorld.softened(10.0, 5.0), 0.75, 0.001, "half as strong")
	near(GameWorld.softened(100.0, 5.0), 0.75, 0.001, "never all of it")
	near(GameWorld.softened(10.0, 20.0), 0.0, 0.001, "twice as strong: right through")
	near(GameWorld.softened(10.0, 80.0), 0.0, 0.001, "and beyond")
	near(GameWorld.softened(20.0, 20.0), 0.25, 0.001, "better armor helps again")
	near(GameWorld.softened(0.0, 5.0), 0.0, 0.001, "nothing on")
	near(GameWorld.softened(10.0, INF), 0.0, 0.001, "a blast")


func test_armor_takes_harm_away_from_hits() -> void:
	var w := _hero_with(_after_mission())
	w.play_log.on = true
	eq(_lost(w, 3, 10.0), 3, "it adds up")
	eq(_lost(w, 8, 10.0), 6, "every fourth hit does nothing")
	eq(_lost(w, 8, 5.0), 2, "weak enemies hardly get through")
	eq(_lost(w, 8, 20.0), 8, "strong ones don't notice it")
	check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "spared" and r.what == "slime bump"), "noted")
	w.tuning().armor_strength = 2.0
	eq(_lost(w, 8, 20.0), 6, "TUNE: twice the defense")
	w.gear.wear(w, "padded_tunic", false)
	eq(_lost(w, 8, 5.0), 8, "none without the coat")


func test_the_first_coat_helps_against_common_enemies_and_not_against_the_strongest() -> void:
	var by_id: Dictionary = {}
	for def: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")) + EnemyDef.parse_all(asset("content/animals.json")):
		by_id[def.id] = GameWorld.softened(10.0, def.attack)
	for id: String in ["slime", "red_slime", "beach_crab", "wolf"]:
		check(float(by_id[id]) > 0.15, "helps against " + id)
	for id: String in ["stone_boss", "bear"]:
		near(float(by_id[id]), 0.0, 0.001, "no help against " + id)


func test_a_full_bag_gets_another_line() -> void:
	var pockets: Array[String] = []
	eq(InventoryView.lines_of(pockets, 2, 6), 6, "empty")
	for i: int in 11:
		pockets.append("item%d" % i)
	eq(InventoryView.lines_of(pockets, 2, 6), 6, "one free")
	pockets.append("item11")
	eq(InventoryView.lines_of(pockets, 2, 6), 7, "full: it scrolls")
	pockets[3] = ""
	eq(InventoryView.lines_of(pockets, 2, 6), 6, "a gap is room too")
	pockets.append("item12")
	eq(InventoryView.lines_of(pockets, 2, 6), 7, "one further on")


## The staff is the second weapon, so the swords change places with each other.
func _swords(e: Equipment) -> void:
	e.carry("", "oak_staff")
	for id: String in ["short_sword", "longsword", "flame_sword", "frost_sword"]:
		e.take(id)
	e.take_armor("padded_tunic")


func test_items_keep_their_pocket_and_change_places() -> void:
	var e := _empty()
	_swords(e)
	var w := _hero_with(e)
	eq(e.pocketed(), ["short_sword", "longsword", "flame_sword"] as Array[String], "one after the other")
	check(e.put_in(w, "short_sword", 2), "onto another")
	eq(e.pocketed(), ["flame_sword", "longsword", "short_sword"] as Array[String], "swapped")
	check(e.put_in(w, "longsword", 5), "to an empty pocket")
	eq(e.pocketed(), ["flame_sword", "", "short_sword", "", "", "longsword"] as Array[String], "the gap stays")
	check(not e.put_in(w, "longsword", 5) and not e.put_in(w, "bow", 0) and not e.put_in(w, "longsword", -1), "nothing to do")
	var b := _equipment()
	b.apply_dict(PixelAssets.parse_json(JSON.stringify(e.to_dict())))
	eq(b.pocketed(), e.pocketed(), "saved")
	check(e.wear(w, "short_sword", true), "put on")
	eq(e.pocketed(), ["flame_sword", "", "frost_sword", "", "", "longsword"] as Array[String], "the one before is in its pocket")
	e.take_shield("old_shield")
	e.wear(w, "old_shield", false)
	eq(e.pocketed()[1], "old_shield", "the first gap is filled")


func test_worn_items_can_be_dropped_on_a_pocket() -> void:
	var e := _empty()
	_swords(e)
	var w := _hero_with(e)
	check(e.put_in(w, "frost_sword", 1), "a sword on a sword")
	eq([e.worn("Weapon 1"), e.pocketed()[1]], ["longsword", "frost_sword"], "swapped")
	check(e.put_in(w, "padded_tunic", 0), "a coat on a sword")
	eq(e.pocketed(), ["padded_tunic", "frost_sword", "flame_sword", "short_sword"] as Array[String], "the sword moves over")
	eq([e.worn("Shirt"), e.worn("Weapon 1")], ["", "longsword"], "and is not put on")
	check(e.put_in(w, "longsword", 8) and w.weapon.id == "oak_staff", "far on in the bag")
	eq(e.pocketed()[8], "longsword", "there")
	eq(e.items().size(), 6, "nothing lost")


func test_games_from_before_the_pockets() -> void:
	var e := _empty()
	_swords(e)
	var d := e.to_dict()
	d.erase("pockets")
	var b := _equipment()
	b.apply_dict(d)
	eq(b.pocketed(), ["short_sword", "longsword", "flame_sword"] as Array[String], "in the order found")
	d["pockets"] = ["nothing_like_it", "longsword", "longsword"]
	b.apply_dict(d)
	eq(b.pocketed(), ["short_sword", "longsword", "flame_sword"] as Array[String], "nonsense is left out")


func test_a_find_goes_on_only_if_it_replaces_nothing() -> void:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	var w := _hero_with(e)
	check(e.find(w, "short_sword") and w.weapon.id == "short_sword", "into the empty hand")
	check(e.find(w, "old_shield") and w.has_shield(), "on the empty arm")
	check(e.find(w, "bow") and w.weapon.id == "short_sword" and e.other_weapon().id == "bow", "in the empty place, the sword stays in hand")
	check(e.find(w, "longsword") and w.weapon.id == "short_sword" and e.bag() == (["longsword"] as Array[String]), "better or not: in the bag")
	eq(w.gains.size(), 1, "says so")
	check(e.find(w, "padded_tunic") and e.worn("Shirt") == "ragged_shirt", "even instead of rags")
	check(not e.find(w, "nothing_like_it"), "no such thing")
	e = _empty()
	w = _hero_with(e)
	check(e.find(w, "padded_tunic") and e.worn("Shirt") == "padded_tunic", "nothing on")
	near(w.defense(), 10.0, 0.001, "and at once of use")


func test_the_first_armor_waits_in_the_bag_for_its_lesson() -> void:
	var e := _empty()
	var w := _hero_with(e)
	w.tips.book = TipDef.parse(asset("content/tips.json"))
	w.tips.restart(true)
	e.find(w, "short_sword")
	w.tips.update(w)
	eq(w.tips.wanted, "", "a sword needs none")
	e.find(w, "padded_tunic")
	eq([e.worn("Weapon 1"), e.worn("Shirt")], ["short_sword", ""], "waits, though they wear nothing")
	w.time += 10.0
	w.tips.update(w)
	eq(w.tips.wanted, Tips.GEAR, "the lesson")
	w.tips.read(w)
	w.time += 10.0
	w.tips.update(w)
	check(w.tips.wanted != Tips.GEAR and not w.tips.waits_for_gear(), "once")


func test_comparing_with_what_is_worn() -> void:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	e.found.append_array(["padded_tunic", "short_sword"] as Array[String])
	eq(e.compare("padded_tunic"), [["Defense", "+0", "+10", 1], ["Weight", "0.2 kg", "2.0 kg", -1]] as Array[Array], "better, but heavier")
	eq(e.compare("short_sword"), [] as Array[Array], "nothing in hand")
	eq(e.compare("ragged_shirt"), [] as Array[Array], "not with itself")
	e.take("flame_sword")
	var rows := e.compare("short_sword")
	check(rows.any(func(r: Array) -> bool: return r == ["Element", "Fire", "-", 0]), "what only one has")


func test_the_lesson_fits_what_is_worn() -> void:
	var text := asset("content/gear_lesson.json")
	var ids: Array[Array] = [[], []]
	var sword := GearLesson.parse(text, "longsword", "Longsword", false, false)
	check(sword.steps.size() == 8 and not sword.steps[3].say.contains("Defense"), "about a sword")
	for bare: int in 2:
		var l := GearLesson.parse(text, "padded_tunic", "Padded tunic", bare == 1, true)
		check(l != null and l.step().say.contains("padded tunic"), "names it")
		while l.step() != null:
			check(not l.step().say.contains("{"), l.step().say)
			ids[bare].append(l.step().id)
			l.go_on()
	eq(ids[0], ["menu", "inventory", "pick", "stats", "compare", "compared", "equip", "done"])
	eq(ids[1], ["menu", "inventory", "pick", "stats", "nothing_to_compare", "equip", "done"], "only told about it")


func test_the_words_of_the_lesson_stay_beside_the_thing() -> void:
	var safe := Rect2(0, 0, 1000, 600)
	var size := Vector2(400, 200)
	for thing: Rect2 in [Rect2(10, 10, 50, 50), Rect2(900, 500, 50, 50), Rect2(100, 250, 100, 300), Rect2(500, 20, 300, 560)] as Array[Rect2]:
		var box := Rect2(LessonView.box_beside(thing, size, safe), size)
		check(safe.encloses(box) and not box.intersects(thing), str(thing))


func test_the_lesson_comes_with_the_first_thing_to_swap() -> void:
	var e := _equipment()
	e.apply_dict(Equipment.NOTHING)
	var w := _hero_with(e)
	w.tips.book = TipDef.parse(asset("content/tips.json"))
	w.tips.restart(true)
	e.find(w, "short_sword")
	e.wear(w, "ragged_shirt", false)
	e.wear(w, "short_sword", false)
	eq(e.to_try(), "", "their own things, and rags, are nothing to swap")
	e.wear(w, "short_sword", true)
	e.find(w, "bow")
	eq(e.to_try(), "", "the second weapon replaces nothing")
	e.find(w, "longsword")
	eq(e.to_try(), "longsword", "a third weapon, long before any quest")
	var def := EnemyDef.parse_all(asset("content/enemies.json"))[0]
	var foe := Actors.Enemy.new(def, w.player.x + 30.0, w.player.y)
	w.enemies.append(foe)
	w.tips.on = false
	w.update(0.01)
	w.tips.on = true
	w.time += 10.0
	w.tips.update(w)
	check(w.tips.wanted != Tips.GEAR, "not in a fight")
	w.enemies.clear()
	w.tips.wanted = ""
	w.time += 10.0
	w.tips.update(w)
	eq(w.tips.wanted, Tips.GEAR, "then")


func test_the_player_says_which_weapon_makes_room() -> void:
	var e := _after_mission()
	e.carry("short_sword", "bow")
	e.found.append("willow_wand")
	var w := _hero_with(e)
	w.play_log.on = true
	eq(e.place_of("willow_wand"), "Weapon 1", "by itself: the one in hand")
	check(e.wear(w, "willow_wand", true, "Weapon 2"), "instead of the bow")
	eq([w.weapon.id, e.other_weapon().id, e.bag()], ["short_sword", "willow_wand", ["bow"] as Array[String]], "the bow in the bag")
	check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "gear" and r.what == "pair short_sword willow_wand"), "noted")
	e.trade_places(w)
	eq([e.worn("Weapon 1"), e.worn("Weapon 2"), w.weapon.id], ["willow_wand", "short_sword", "short_sword"], "the same sword in hand")
	check(e.put_in(w, "willow_wand", e.pocketed().find("bow")), "dropped on the bow")
	eq([e.worn("Weapon 1"), e.bag()], ["bow", ["willow_wand"] as Array[String]], "they change places")


func test_comparing_different_weapons() -> void:
	var e := _after_mission()
	e.carry("short_sword", "bow")
	e.found.append("longsword")
	var reach := e.compare("longsword").filter(func(row: Array) -> bool: return row[0] == "Reach")
	eq(int(reach[0][3]), 1, "sword and sword: farther is better")
	for row: Array in e.compare("longsword", "Weapon 2"):
		if row[0] in ["Reach", "Range"]:
			eq(int(row[3]), 0, "a sword's reach and a bow's range are no better or worse")


func test_the_lesson_lets_one_of_two_make_room() -> void:
	var json := asset("content/gear_lesson.json")
	var rooms := func(two: bool) -> int: return GearLesson.parse(json, "x", "X", false, false, two).steps.filter(func(s: GearLesson.Step) -> bool: return s.at == "room").size()
	eq([rooms.call(false), rooms.call(true)], [0, 1], "only with two weapons")
