extends TestCase
## Stamina: shield blocks, charging and dashes spend it, plain swings don't; running dry makes the
## hero tired (slow, shield lowered, no charging, no dashing) with a longer pause before it refills.

const DT := 1.0 / 60.0


func _tuning() -> Tuning:
	var t := defaults()
	t.stamina_enabled = true
	t.stamina_block_cost = 20.0
	t.stamina_charge_drain = 25.0
	t.stamina_dash_cost = 25.0
	t.stamina_tired_no_dash = true
	t.stamina_regen_rate = 40.0
	t.stamina_regen_delay = 0.8
	t.stamina_tired_delay = 2.0
	t.stamina_tired_speed = 0.5
	t.stamina_tired_until = 1.0
	t.stamina_release_when_empty = true
	return t


## An open room with the hero in the middle facing right, no enemies.
func _arena(t: Tuning) -> GameWorld:
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	t.enemy_count = 0
	t.auto_aim = false
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), t, no_defs, 1)
	var sword := WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "storm_sword").duplicate_def()
	sword.charge_time = 0.4
	world.weapon = sword
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


## A ball flying at the hero from the right, where the shield faces.
func _shoot_at(world: GameWorld) -> void:
	var p := world.player
	var ball := Actors.Shot.new(p.x + 30.0, p.y, Vector2.LEFT, 120.0, 60.0)
	ball.damage = 1
	ball.size = 3.0
	world.shots.append(ball)


# ---------------------------------------------------------------- the meter itself

func test_spending_pauses_then_refills() -> void:
	var t := _tuning()
	var s := Stamina.new()
	check(not s.spend(30.0, t), "not dry yet")
	near(s.value, 70.0, 0.001, "spent")
	s.update(0.5, t)
	near(s.value, 70.0, 0.001, "still pausing")
	s.update(0.4, t)
	s.update(0.25, t)
	near(s.value, 80.0, 0.001, "refills at the regen rate after the pause")


func test_running_dry_makes_tired_until_full() -> void:
	var t := _tuning()
	var s := Stamina.new()
	check(s.spend(150.0, t), "ran dry")
	check(s.tired, "tired")
	near(s.pause, 2.0, 0.001, "longer pause when tired")
	s.update(1.9, t)
	near(s.value, 0.0, 0.001, "nothing during the tired pause")
	s.update(0.2, t)
	var recovered := false
	for _i: int in 200:
		if s.update(DT, t):
			recovered = true
			break
		check(s.tired or s.value >= 99.9, "tired until full")
	check(recovered and not s.tired, "got their breath back")
	near(s.value, 100.0, 1.0, "full again")


func test_tired_until_share_of_the_bar() -> void:
	var t := _tuning()
	t.stamina_tired_until = 0.5
	var s := Stamina.new()
	s.spend(100.0, t)
	s.update(2.1, t)
	for _i: int in 200:
		if s.update(DT, t):
			break
	check(not s.tired, "recovered")
	near(s.value, 50.0, 1.0, "at half the bar")


func test_turned_off_never_spends() -> void:
	var t := _tuning()
	t.stamina_enabled = false
	var s := Stamina.new()
	check(not s.spend(500.0, t), "never dry")
	near(s.value, 100.0, 0.001, "untouched")


# ---------------------------------------------------------------- in the world

func test_shield_block_costs_stamina() -> void:
	var world := _arena(_tuning())
	_shoot_at(world)
	_run(world, 0.4)
	eq(world.player.hp, Actors.Player.MAX_HP, "blocked")
	near(world.stamina.value, 80.0, 0.001, "one block's cost")


func test_plain_swing_is_free() -> void:
	var world := _arena(_tuning())
	world.press_attack()
	world.release_attack()
	_run(world, 0.1)
	eq(world.slashes.size(), 1, "swung")
	near(world.stamina.value, 100.0, 0.001, "no cost")


func test_longer_charge_costs_more() -> void:
	var world := _arena(_tuning())
	world.press_attack()
	_run(world, 0.5)
	var short := 100.0 - world.stamina.value
	_run(world, 0.5)
	var long := 100.0 - world.stamina.value
	check(short > 5.0, "a charge costs stamina (%f)" % short)
	check(long > short * 1.8, "twice as long costs about twice as much (%f vs %f)" % [long, short])
	world.release_attack()


func test_quick_tap_does_not_drain() -> void:
	var world := _arena(_tuning())
	world.press_attack()
	_run(world, 0.1)
	world.release_attack()
	near(world.stamina.value, 100.0, 0.001, "tap grace")


func test_dashes_cost_stamina_until_the_hero_is_tired() -> void:
	var world := _arena(_tuning())
	check(world.dash(Vector2.RIGHT, false), "dashes")
	near(world.stamina.value, 75.0, 0.001, "one dash's cost")
	check(not world.dash(Vector2.RIGHT, false), "on cooldown")
	near(world.stamina.value, 75.0, 0.001, "a refused dash is free")
	world.player.dash_cooldown = 0.0
	check(world.dash(Vector2.LEFT, true), "a dash attack")
	near(world.stamina.value, 50.0, 0.001, "costs the same")
	world.stamina.value = 10.0
	world.player.dash_cooldown = 0.0
	check(world.dash(Vector2.RIGHT, false), "the last bit of breath is enough for one more")
	check(world.stamina.tired, "and then they are tired")
	world.player.dash_cooldown = 0.0
	check(not world.dash(Vector2.RIGHT, false), "too tired to dash")
	world.stamina.refill()
	check(world.dash(Vector2.RIGHT, false), "dashes again with their breath back")


func test_tired_hero_can_dash_if_allowed() -> void:
	var t := _tuning()
	t.stamina_tired_no_dash = false
	var world := _arena(t)
	world.spend_stamina(100.0, "test")
	check(world.dash(Vector2.RIGHT, false), "dashes anyway")


func test_tired_hero_is_slow_has_no_shield_and_cannot_charge() -> void:
	var world := _arena(_tuning())
	world.spend_stamina(100.0, "test")
	check(world.stamina.tired, "tired")
	check(world.shield_lowered(), "shield at the side")
	check(not world.shield_blocks(Vector2.RIGHT), "blocks nothing")
	_shoot_at(world)
	_run(world, 0.4)
	eq(world.player.hp, Actors.Player.MAX_HP - 1, "the ball gets through")
	world.player.cooldown = 0.0
	world.press_attack()
	check(not world.player.holding, "no charging")
	_run(world, 0.05)
	eq(world.slashes.size(), 1, "the plain swing still comes out")
	world.release_attack()
	# Steer right and compare top speed with a fresh hero.
	var fresh := _arena(_tuning())
	for w: GameWorld in [world, fresh]:
		w.move_target = Vector2(w.player.x + 200.0, w.player.y)
		w.has_move_target = true
	_run(world, 0.5)
	_run(fresh, 0.5)
	near(world.player.vx, fresh.player.vx * 0.5, 2.0, "half speed while tired")


## Charges until stamina runs out (or 2 s pass).
func _charge_until_dry(world: GameWorld) -> void:
	world.press_attack()
	for _i: int in 120:
		world.update(DT)
		if world.stamina.tired:
			return


func test_running_dry_mid_charge_releases_the_move() -> void:
	var t := _tuning()
	t.stamina_charge_drain = 200.0
	var world := _arena(t)
	_charge_until_dry(world)
	check(world.stamina.tired, "ran dry charging")
	check(not world.player.holding, "charge ended")
	check(world.player.charge_time == 0.0, "charge reset")
	# The opening swing is long gone (0.15 s); this is the level 1 wide swing.
	eq(world.slashes.size(), 1, "the move reached came out")


func test_running_dry_mid_charge_can_fizzle() -> void:
	var t := _tuning()
	t.stamina_charge_drain = 200.0
	t.stamina_release_when_empty = false
	var world := _arena(t)
	_charge_until_dry(world)
	world.release_attack()
	check(world.stamina.tired, "ran dry")
	check(not world.player.holding, "charge ended")
	eq(world.slashes.size(), 0, "no charged move")
