extends TestCase
## Sword moves (tap, charge levels, spin, shockwave), dashes and the touch gestures for them.

const DT := 1.0 / 60.0


## A weapon from the data, with a fixed charge time so the timings below hold.
func _sword(weapon_id: String = "storm_sword") -> WeaponDef:
	var w := WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), weapon_id).duplicate_def()
	w.charge_time = 0.4
	return w


func _brute(world: GameWorld, dx: float) -> Actors.Enemy:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == "brute":
			var e := Actors.Enemy.new(d, world.player.x + dx, world.player.y)
			e.stun = 0.1
			world.enemies.append(e)
			return e
	return null


## Holds the attack long enough for every level, then lets go.
func _full_charge(world: GameWorld) -> void:
	world.press_attack()
	_run(world, 1.5)
	world.release_attack()


## An open 24x24 room, the player at (40, 40), no enemies unless a test adds them.
func _arena(t: Tuning = null) -> GameWorld:
	var tuning := t if t != null else defaults()
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	tuning.enemy_count = 0
	tuning.auto_aim = false
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, no_defs, 1)
	world.weapon = _sword()
	# Room to work in, away from the walls.
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


## A slime that holds still (stunned), so only hits move it.
func _slime(world: GameWorld, dx: float, dy: float) -> Actors.Enemy:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == "slime":
			var e := Actors.Enemy.new(d, world.player.x + dx, world.player.y + dy)
			e.stun = 10.0
			world.enemies.append(e)
			return e
	check(false, "no slime def")
	return null


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


# ---------------------------------------------------------------- data

## The TUNE and GEAR screens pause the game: nothing moves, charges or ticks while paused.
func test_paused_world_stands_still() -> void:
	var world := _arena()
	world.has_move_target = true
	world.move_target = Vector2(world.player.x + 100.0, world.player.y)
	world.press_attack()
	world.paused = true
	var x := world.player.x
	var t := world.time
	_run(world, 0.5)
	near(world.player.x, x, 0.0001, "hero stays put")
	near(world.player.charge_time, 0.0, 0.0001, "charge doesn't grow")
	near(world.time, t, 0.0001, "clock stopped")
	world.paused = false
	_run(world, 0.5)
	check(world.player.x > x, "moves again once unpaused")
	check(world.player.charge_time > 0.0, "charges again once unpaused")


func test_sword_data_has_three_charge_levels() -> void:
	var sword := _sword()
	eq(sword.id, "storm_sword", "found")
	eq(sword.element, "electric", "element")
	eq(sword.levels(), 3, "reaches 3")
	eq(sword.charged.size(), 3, "levels")
	eq(sword.charged[1].kind, WeaponDef.Kind.SPIN, "level 2 spins")
	eq(sword.charged[2].kind, WeaponDef.Kind.SHOCKWAVE, "level 3 shockwave")
	eq(sword.grip, Vector2i(2, 10), "grip")


func test_bad_weapon_data_is_rejected() -> void:
	var bad := '{"weapons": [{"id": "x", "charged": [{"kind": "laser"}]}]}'
	eq(WeaponDef.parse_all(bad).size(), 0, "unknown move kind")
	eq(WeaponDef.find([], "sword").id, "basic", "fallback")
	var bad_element := '{"weapons": [{"id": "x", "element": "poison"}]}'
	eq(WeaponDef.parse_all(bad_element).size(), 0, "unknown element")


func test_every_weapon_variant_parses() -> void:
	var weapons := WeaponDef.parse_all(asset("content/weapons.json"))
	eq(weapons.size(), 9, "variants, fists, staff and wand included")
	for w: WeaponDef in weapons:
		check(w.levels() >= 1 or w.unarmed or w.magic, "%s charges" % w.id)
		check(w.ranged or w.aoe_radius > 0.0, "%s aoe" % w.id)
	eq(WeaponDef.find(weapons, "short_sword").levels(), 2, "short sword stops at 2")


func test_duplicate_is_independent() -> void:
	var a := _sword()
	var b := a.duplicate_def()
	b.aoe_radius = 5.0
	b.element = "ice"
	check(a.aoe_radius != 5.0 and a.element == "electric", "original untouched")


# ---------------------------------------------------------------- charging

func test_holding_climbs_charge_levels_and_caps() -> void:
	var world := _arena()
	var t := world.player
	world.press_attack()
	eq(world.charge_level(), 0, "starts at 0")
	_run(world, 0.6)
	eq(world.charge_level(), 1, "level 1 after one step")
	_run(world, 0.4)
	eq(world.charge_level(), 2, "level 2")
	_run(world, 2.0)
	eq(world.charge_level(), 3, "capped at the sword's 3 levels")
	near(world.charge_progress(), 1.0, 0.001, "full")
	world.release_attack()
	check(not t.holding, "released")
	eq(world.charge_level(), 0, "reset")


func test_a_quick_tap_only_swings() -> void:
	var world := _arena()
	world.press_attack()
	_run(world, 0.1)
	world.release_attack()
	eq(world.slashes.size(), 1, "one swing")
	eq(world.waves.size(), 0, "no shockwave")


func test_spin_hits_behind_the_hero() -> void:
	var world := _arena()
	var behind := _slime(world, -14.0, 0.0)
	world.press_attack()
	_run(world, 0.2)
	eq(behind.hp, 3, "the opening swing goes forward only")
	_run(world, 0.7)
	eq(world.charge_level(), 2, "charged to spin")
	world.release_attack()
	eq(behind.hp, 1, "spin does 2 damage all around")
	near(world.slashes[world.slashes.size() - 1].arc_degrees, 360.0, 0.01, "full circle")


func test_shockwave_throws_enemies_outward() -> void:
	var world := _arena()
	var left := _slime(world, -40.0, 0.0)
	var right := _slime(world, 40.0, 0.0)
	world.press_attack()
	_run(world, 1.5)
	world.release_attack()
	eq(world.waves.size(), 1, "wave released")
	_run(world, 0.5)
	eq(left.hp, 0, "left hit for 3")
	eq(right.hp, 0, "right hit for 3")
	eq(world.waves.size(), 0, "wave finished")


func test_shockwave_pushes_survivors_away() -> void:
	var world := _arena()
	var brute: Actors.Enemy = null
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == "brute":
			brute = Actors.Enemy.new(d, world.player.x + 45.0, world.player.y)
			brute.stun = 10.0
			world.enemies.append(brute)
	world.press_attack()
	_run(world, 1.5)
	world.release_attack()
	_run(world, 0.1)
	check(brute.hp > 0, "brute survives")
	check(brute.vx > 0.0, "pushed away from the hero (vx %.1f)" % brute.vx)


## Enemies at different distances meet the growing wave on different frames. Each used to
## restart the hitstop, so a wave through a few grunts froze the game again and again.
func test_wave_freezes_the_game_once() -> void:
	var world := _arena()
	var grunt_def: EnemyDef = null
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == "shield_grunt":
			grunt_def = d
	for i: int in 4:
		var a := TAU * i / 4.0
		var e := Actors.Enemy.new(grunt_def, world.player.x + cos(a) * (14.0 + 7.0 * i), world.player.y + sin(a) * (14.0 + 7.0 * i))
		e.stun = 10.0
		world.enemies.append(e)
	world.press_attack()
	_run(world, 1.5)
	world.hitstop = 0.0
	world.release_attack()
	var freezes := 0
	var frozen := false
	for _i: int in roundi(1.0 / DT):
		world.update(DT)
		if world.hitstop > 0.0 and not frozen:
			freezes += 1
		frozen = world.hitstop > 0.0
	eq(freezes, 1, "one hitstop for the whole wave")


func test_charging_slows_the_hero() -> void:
	var world := _arena()
	world.has_move_target = true
	world.move_target = Vector2(world.player.x + 200.0, world.player.y)
	_run(world, 0.3)
	var full := world.player.vx
	world.press_attack()
	_run(world, 0.5)
	near(world.player.vx, full * 0.5, 2.0, "half speed while charging")


# ---------------------------------------------------------------- dashes

func test_dash_is_fast_and_has_a_cooldown() -> void:
	var world := _arena()
	var x0 := world.player.x
	check(world.dash(Vector2.RIGHT, false), "dashes")
	check(not world.dash(Vector2.RIGHT, false), "not again right away")
	check(world.is_dashing(), "dashing")
	_run(world, 0.2)
	check(not world.is_dashing(), "done")
	check(world.player.x - x0 > 35.0, "covers ground (%.1f)" % (world.player.x - x0))
	_run(world, 0.5)
	check(world.dash(Vector2.LEFT, false), "ready again")


func test_dash_cancels_a_charge() -> void:
	var world := _arena()
	world.press_attack()
	_run(world, 0.5)
	world.dash(Vector2.UP, false)
	check(not world.player.holding, "charge dropped")


func test_dash_attack_hits_what_it_passes_once() -> void:
	var world := _arena()
	var e := _slime(world, 25.0, 0.0)
	world.dash(Vector2.RIGHT, true)
	_run(world, 0.3)
	eq(e.hp, 1, "hit once for 2")


func test_plain_dash_does_not_hit() -> void:
	var world := _arena()
	var e := _slime(world, 25.0, 0.0)
	world.dash(Vector2.RIGHT, false)
	_run(world, 0.3)
	eq(e.hp, 3, "no damage")


func test_dash_attack_bends_toward_a_nearby_enemy_with_auto_aim() -> void:
	var t := defaults()
	var world := _arena(t)
	t.auto_aim = true
	var e := _slime(world, 30.0, 15.0)
	var dir := world.dash_aim(Vector2.RIGHT)
	near(dir.angle(), Vector2(30.0, 15.0).angle(), 0.01, "toward the enemy")
	near(world.dash_aim(Vector2.LEFT).x, -1.0, 0.001, "nothing that way: straight")
	check(e != null, "enemy")


func test_dashing_through_an_attack_does_not_hurt() -> void:
	var world := _arena()
	world.player.aim = Vector2.LEFT
	var e := _slime(world, 8.0, 0.0)
	e.vx = -200.0
	world.dash(Vector2.UP, false)
	world.update(DT)
	eq(world.player.hp, Actors.Player.MAX_HP, "untouched while dashing")


# ---------------------------------------------------------------- gestures

func test_swipe_fires_once_past_the_threshold() -> void:
	var s := Gestures.AttackSwipe.new(Vector2(100, 100), 40.0)
	eq(s.move(Vector2(120, 100)), Vector2.ZERO, "too short")
	eq(s.move(Vector2(100, 50)), Vector2(0, -1), "up the screen")
	eq(s.move(Vector2(100, 0)), Vector2.ZERO, "only once")


func test_double_tap_detection() -> void:
	var d := Gestures.DoubleTap.new()
	check(not d.down(1.0), "first touch")
	d.up(1.1)
	check(d.down(1.3), "second quick tap dashes")
	d.up(1.35)
	check(not d.down(1.5), "a third tap doesn't dash again")
	d.up(1.55)
	# Steering (a long touch) then a quick touch is not a double tap.
	check(not d.down(3.0), "steer")
	d.up(4.0)
	check(not d.down(4.1), "after a long touch")
	d.up(4.15)
	check(not d.down(5.0), "too slow")


# ---------------------------------------------------------------- elements

func test_plain_two_level_sword_spins_without_a_wave() -> void:
	var world := _arena()
	world.weapon = _sword("short_sword")
	_full_charge(world)
	near(world.slashes[world.slashes.size() - 1].arc_degrees, 360.0, 0.01, "spin at its top level")
	eq(world.waves.size(), 0, "no element, no wave")


func test_elemental_top_level_also_sends_out_its_area_attack() -> void:
	var world := _arena()
	var w := _sword("short_sword")
	w.element = "fire"
	world.weapon = w
	_full_charge(world)
	eq(world.waves.size(), 1, "fire wave")
	eq(world.waves[0].element, "fire", "its element")
	near(world.waves[0].max_radius, w.aoe_radius, 0.01, "weapon's aoe radius")


func test_lower_levels_send_no_wave() -> void:
	var world := _arena()
	world.press_attack()
	_run(world, 0.5)
	world.release_attack()
	eq(world.waves.size(), 0, "level 1 of 3")


func test_fire_burns_for_extra_damage() -> void:
	var world := _arena()
	world.weapon = _sword("flame_sword")
	var brute := _brute(world, 40.0)
	_full_charge(world)
	_run(world, 0.5)
	eq(brute.hp, 8 - 3 - GameWorld.FIRE_DAMAGE, "shockwave plus burn")
	eq(brute.element, "fire", "burning")
	check(brute.burn > 0.0, "still burning")


func test_fire_keeps_burning_for_its_burn_time() -> void:
	var t := defaults()
	t.burn_time = 3.0
	var world := _arena(t)
	var brute := _brute(world, 40.0)
	brute.stun = 10.0
	world.apply_element(brute, "fire")
	eq(brute.hp, 8 - GameWorld.FIRE_DAMAGE, "burns on the hit")
	_run(world, 2.5)
	eq(brute.hp, 8 - 3 * GameWorld.FIRE_DAMAGE, "a tick each second")
	_run(world, 1.0)
	eq(brute.hp, 8 - 4 * GameWorld.FIRE_DAMAGE, "last tick at 3 s")
	eq(brute.burn, 0.0, "burnt out")
	_run(world, 2.0)
	eq(brute.hp, 8 - 4 * GameWorld.FIRE_DAMAGE, "no more damage")


func test_ice_puts_out_fire() -> void:
	var world := _arena()
	var brute := _brute(world, 40.0)
	world.apply_element(brute, "fire")
	world.apply_element(brute, "ice")
	eq(brute.burn, 0.0, "extinguished")
	eq(brute.element, "ice", "frozen")
	near(brute.stun, world._tuning.freeze_time, 0.01, "frozen for the tuned time")


func test_ice_freezes_longer_than_electric_stuns() -> void:
	var world := _arena()
	world.weapon = _sword("frost_sword")
	var frozen := _brute(world, 40.0)
	_full_charge(world)
	_run(world, 0.3)
	check(frozen.stun > 1.0, "frozen (%.2f)" % frozen.stun)
	var world2 := _arena()
	var shocked := _brute(world2, 40.0)
	_full_charge(world2)
	_run(world2, 0.3)
	eq(shocked.element, "electric", "shocked")
	check(shocked.stun > 0.2 and shocked.stun < frozen.stun, "shorter stun (%.2f)" % shocked.stun)


func test_shield_does_not_block_while_charging() -> void:
	var world := _arena()
	world.player.aim = Vector2.RIGHT
	check(world.shield_blocks(Vector2.RIGHT), "blocks the front")
	world.press_attack()
	_run(world, 0.05)
	check(world.shield_blocks(Vector2.RIGHT), "a quick tap keeps it up")
	_run(world, 0.3)
	check(not world.shield_blocks(Vector2.RIGHT), "lowered while charging")
	world.release_attack()
	check(world.shield_blocks(Vector2.RIGHT), "back up after release")
