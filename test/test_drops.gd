extends TestCase
## The quiver's limited arrows, weapon set swaps, and what beaten enemies drop (hearts and
## arrows: rare, need-based, never what the hero has no room for).

const DT := 1.0 / 60.0


func _pickups() -> Array[PickupDef]:
	return PickupDef.parse_all(asset("content/pickups.json"))


func _def(id: String) -> EnemyDef:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == id:
			return d
	check(false, "no enemy " + id)
	return EnemyDef.new()


## An enemy that always drops, [param rolls] times.
func _generous(rolls: int) -> EnemyDef:
	var d := _def("slime")
	d.drop_chance = 1.0
	d.drop_rolls = rolls
	return d


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


## An open 24x24 room, the player at (190, 190) with a bow, no enemies.
func _arena() -> GameWorld:
	var tuning := defaults()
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
	world.weapon = WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "bow").duplicate_def()
	world.pickup_defs = _pickups()
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


# ---------------------------------------------------------------- data

func test_pickups_and_drop_rates_are_data() -> void:
	var pickups := _pickups()
	eq(pickups.filter(func(p: PickupDef) -> bool: return p.scroll == "").size(), 4, "heart, arrows, mana and the first sword")
	eq(pickups[0].heal, 1, "a heart heals 1")
	check(pickups[1].arrows > 0, "a bundle holds arrows")
	for p: PickupDef in pickups:
		check(PixelAssets.parse_sprite(asset(p.sprite_path)) != null, "%s sprite (%s)" % [p.id, PixelAssets.last_error])
	eq(PickupDef.parse_all('{"pickups": [{"id": "x", "sprite": "s.json"}]}').size(), 0, "a pickup that gives nothing is rejected")
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		check(d.drop_chance > 0.0 and d.drop_chance <= 1.0, "%s has a drop chance" % d.id)
	check(_def("brute").drop_rolls > 1, "big enemies can drop more than one")
	check(_def("pip").drop_chance < _def("slime").drop_chance, "swarming pips drop less often")
	eq(EnemyDef.parse_all('{"enemies": [{"id": "x", "hp": 1, "drops": {"chance": 2}}]}').size(), 0, "chance above 1 rejected")


# ---------------------------------------------------------------- rolls

func test_nothing_drops_when_the_hero_has_everything() -> void:
	var rng := _rng()
	for _i: int in 200:
		var got := Loot.roll(_generous(3), Loot.Need.new(5, 5, 20, 20), _pickups(), 1.0, 1.0, rng)
		eq(got.size(), 0, "full health, full quiver")


func test_full_health_drops_only_arrows() -> void:
	var rng := _rng()
	var hearts := 0
	var bundles := 0
	for _i: int in 200:
		for p: PickupDef in Loot.roll(_generous(1), Loot.Need.new(5, 5, 3, 20), _pickups(), 1.0, 1.0, rng):
			hearts += p.heal
			bundles += 1 if p.arrows > 0 else 0
	eq(hearts, 0, "no hearts at full health")
	eq(bundles, 200, "always arrows")


func test_full_quiver_drops_only_hearts() -> void:
	var rng := _rng()
	for _i: int in 100:
		for p: PickupDef in Loot.roll(_generous(1), Loot.Need.new(2, 5, 20, 20), _pickups(), 1.0, 1.0, rng):
			eq(p.id, "heart", "no arrows with a full quiver")


func test_a_big_drop_never_overfills() -> void:
	var got := Loot.roll(_generous(6), Loot.Need.new(4, 5, 20, 20), _pickups(), 1.0, 1.0, _rng())
	eq(got.size(), 1, "one heart fills the last hit point, the other rolls stop")


func test_need_raises_the_chance() -> void:
	near(Loot.chance(0.1, 1.0, 1.0, 0.0), 0.1, 0.0001, "base")
	near(Loot.chance(0.1, 1.0, 1.0, 1.0), 0.2, 0.0001, "boost 1 doubles it when nearly out")
	near(Loot.chance(0.1, 0.5, 0.0, 1.0), 0.05, 0.0001, "rate scales, no boost")
	near(Loot.chance(0.8, 2.0, 1.0, 1.0), 1.0, 0.0001, "capped at 1")
	# Measured: low on both drops more often than barely scratched.
	var rng := _rng()
	var def := _def("slime")
	var low := 0
	var high := 0
	for _i: int in 4000:
		low += Loot.roll(def, Loot.Need.new(1, 5, 0, 20), _pickups(), 1.0, 1.0, rng).size()
		high += Loot.roll(def, Loot.Need.new(5, 5, 19, 20), _pickups(), 1.0, 1.0, rng).size()
	check(low > high * 1.5, "needy hero gets more (%d vs %d)" % [low, high])


func test_the_kind_needed_more_is_likelier() -> void:
	var rng := _rng()
	var hearts := 0
	for _i: int in 2000:
		for p: PickupDef in Loot.roll(_generous(1), Loot.Need.new(1, 5, 18, 20), _pickups(), 1.0, 1.0, rng):
			hearts += 1 if p.heal > 0 else 0
	check(hearts > 1100, "1 HP and a nearly full quiver: mostly hearts (%d of 2000)" % hearts)


# ---------------------------------------------------------------- quiver

func test_shots_spend_arrows_and_an_empty_quiver_cannot_shoot() -> void:
	var world := _arena()
	world.arrows_left = 2
	for _i: int in 3:
		world.press_attack()
		world.release_attack()
		_run(world, 0.5)
	eq(world.arrows_left, 0, "two arrows spent")
	world.arrows.clear()
	world.press_attack()
	check(not world.player.holding, "an empty bow doesn't draw")
	world.release_attack()
	eq(world.arrows.size(), 0, "nothing flies")
	check(world.quiver_flash > 0.0, "the count blinks")
	check(world.events.any(func(line: String) -> bool: return line.contains("quiver empty")), "logged")


func test_quiver_starts_full_and_refills_on_respawn() -> void:
	var world := _arena()
	eq(world.arrows_left, world.quiver_size(), "starts full")
	world.arrows_left = 0
	world._hurt_player(Actors.Player.MAX_HP)
	eq(world.arrows_left, world.quiver_size(), "full again after dying")


func test_empty_quiver_can_ask_for_the_melee_set() -> void:
	var world := _arena()
	world.arrows_left = 0
	world.press_attack()
	check(not world.swap_requested, "off by default")
	world._tuning.empty_quiver_swaps = true
	world.press_attack()
	check(world.swap_requested, "asks the view to swap")


func test_swapping_waits_before_the_next_attack() -> void:
	var world := _arena()
	world.press_attack()
	_run(world, 0.2)
	world.start_swap()
	check(not world.player.holding, "the draw is dropped")
	near(world.player.cooldown, world._tuning.weapon_swap_time, 0.001, "swap time")
	world.release_attack()
	eq(world.arrows.size(), 0, "no shot during the swap")


# ---------------------------------------------------------------- pickups

func test_a_drop_pops_out_lands_and_heals_when_walked_over() -> void:
	var world := _arena()
	world.player.hp = 3
	world.drop_loot(_generous(1), Vector2(world.player.x + 40.0, world.player.y))
	# Room for both, so either kind can come; make sure it's a heart.
	world.pickups[0].def = _pickups()[0]
	var k := world.pickups[0]
	check(k.z > 0.0 and not k.landed, "pops up out of the body")
	_run(world, 0.1)
	check(Vector2(k.vx, k.vy).length() > 0.0, "flies outward")
	_run(world, 1.5)
	check(k.landed and k.z == 0.0, "settles on the floor")
	world.player.x = k.x
	world.player.y = k.y
	_run(world, 0.05)
	eq(world.player.hp, 4, "healed")
	eq(world.pickups.size(), 0, "collected")
	eq(world.gains.size(), 1, "+1 floats up")


func test_pickups_wait_when_there_is_no_room() -> void:
	var world := _arena()
	world.player.hp = 4
	world.drop_loot(_generous(1), Vector2(world.player.x + 90.0, world.player.y + 90.0))
	var k := world.pickups[0]
	k.def = _pickups()[0]
	_run(world, 1.5)
	world.player.hp = Actors.Player.MAX_HP
	world.player.x = k.x
	world.player.y = k.y
	_run(world, 0.1)
	eq(world.pickups.size(), 1, "full health leaves the heart on the floor")


func test_arrow_bundles_fill_the_quiver_up_to_its_size() -> void:
	var world := _arena()
	world.arrows_left = world.quiver_size() - 1
	world.drop_loot(_generous(1), Vector2(world.player.x, world.player.y))
	var k := world.pickups[0]
	k.def = _pickups()[1]
	_run(world, 1.5)
	world.player.x = k.x
	world.player.y = k.y
	_run(world, 0.1)
	eq(world.arrows_left, world.quiver_size(), "topped up, not past the size")


func test_pickups_fade_after_their_lifetime() -> void:
	var world := _arena()
	world._tuning.pickup_lifetime = 2.0
	world.player.hp = 1
	world.drop_loot(_generous(1), Vector2(world.player.x + 100.0, world.player.y + 100.0))
	_run(world, 1.0)
	eq(world.pickups.size(), 1, "still there")
	_run(world, 1.2)
	eq(world.pickups.size(), 0, "faded")


func test_killed_enemies_drop_by_their_data() -> void:
	var world := _arena()
	world.player.hp = 1
	world.arrows_left = 0
	var e := Actors.Enemy.new(_generous(3), world.player.x + 60.0, world.player.y)
	world.enemies.append(e)
	e.hp = 0
	_run(world, DT)
	eq(world.pickups.size(), 3, "three rolls, all needed")
	var kept := _def("slime")
	kept.drop_chance = 0.0
	var none := Actors.Enemy.new(kept, world.player.x - 60.0, world.player.y)
	world.enemies.append(none)
	none.hp = 0
	_run(world, DT)
	eq(world.pickups.size(), 3, "no chance, no drop")


# ---------------------------------------------------------------- empty hands

func _fist_world() -> GameWorld:
	var world := _arena()
	world.weapon = WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "fists").duplicate_def()
	return world


func test_a_punch_does_a_fraction_of_a_hit() -> void:
	var world := _fist_world()
	var e := Actors.Enemy.new(_def("slime"), world.player.x + 12.0, world.player.y)
	e.stun = 10.0
	world.enemies.append(e)
	var hits := 0
	while e.hp == 3 and hits < 10:
		world.queue_attack()
		_run(world, 0.5)
		e.x = world.player.x + 12.0
		e.y = world.player.y
		hits += 1
	eq(hits, 3, "three punches (0.34 each) take off one hit point")
	eq(e.hp, 2, "only one")


func test_a_punch_cannot_charge() -> void:
	var world := _fist_world()
	world.press_attack()
	_run(world, 2.0)
	eq(world.charge_level(), 0, "holding does nothing more")
	check(not world.player.holding, "not charging")


func test_no_arrows_equipped_means_no_shot() -> void:
	var world := _arena()
	world.arrows_equipped = false
	world.press_attack()
	world.release_attack()
	eq(world.arrows.size(), 0, "nothing to shoot")
	eq(world.arrows_left, world.quiver_size(), "count untouched")


func test_no_shield_equipped_blocks_nothing() -> void:
	var world := _arena()
	world.weapon = WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "storm_sword").duplicate_def()
	check(world.has_shield(), "sword and shield")
	world.shield_equipped = false
	check(not world.has_shield(), "empty left hand")
