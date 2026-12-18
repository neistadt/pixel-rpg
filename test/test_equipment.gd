extends TestCase
## The gear screen's rules: slots, switching variants, tweaking and saving them.


func _equipment() -> Equipment:
	return Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))


func test_shield_data_parses() -> void:
	var shields := ShieldDef.parse_all(asset("content/shields.json"))
	eq(shields.size(), 3, "variants")
	eq(ShieldDef.parse_all('{"shields": [{"id": "x", "blockArcDegrees": 0}]}').size(), 0, "zero arc rejected")


func test_slots_show_what_is_held() -> void:
	var eq_ := _equipment()
	eq(eq_.slot_item("Right hand"), "Storm Sword", "sword")
	eq(eq_.slot_item("Left hand"), "Kite Shield", "shield")
	eq(eq_.slot_item("Head"), "(empty)", "no armor yet")


func test_switching_wraps_around() -> void:
	var eq_ := _equipment()
	eq_.cycle_weapon(-1)
	eq(eq_.weapon().id, "bow", "back from the first is the last")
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
	eq_.cycle_weapon(-1)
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
	eq_.cycle_weapon(-1)
	var props := eq_.weapon_props()
	check(props.has("momentum") and props.has("arrow_speed"), "bow props")
	check(not props.has("element"), "the arrows carry the element")
	eq_.adjust_weapon("charge_levels", 1)
	eq(eq_.weapon().levels(), 2, "bow tops out at 2")
