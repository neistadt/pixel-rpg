extends TestCase
## Bows and arrows (draw, loose, power shots, element bursts, pierce, lock-on) and the
## two-handed weapons that leave no hand for the shield.

const DT := 1.0 / 60.0


func _weapon(weapon_id: String) -> WeaponDef:
	return WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), weapon_id).duplicate_def()


func _arrows(arrow_id: String) -> ArrowDef:
	for a: ArrowDef in ArrowDef.parse_all(asset("content/arrows.json")):
		if a.id == arrow_id:
			return a.duplicate_def()
	check(false, "no arrows " + arrow_id)
	return ArrowDef.basic()


## An open 24x24 room, the player at (190, 190) facing right with a bow, no enemies.
func _arena(auto_aim: bool = false) -> GameWorld:
	var tuning := defaults()
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	tuning.enemy_count = 0
	tuning.auto_aim = auto_aim
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, no_defs, 1)
	world.weapon = _weapon("bow")
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


## A brute (8 hp) held still, offset from the player.
func _brute(world: GameWorld, dx: float, dy: float = 0.0) -> Actors.Enemy:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == "brute":
			var e := Actors.Enemy.new(d, world.player.x + dx, world.player.y + dy)
			e.stun = 10.0
			world.enemies.append(e)
			return e
	check(false, "no brute def")
	return null


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


func _shoot(world: GameWorld, hold: float) -> void:
	world.press_attack()
	_run(world, hold)
	world.release_attack()


# ---------------------------------------------------------------- data

func test_arrow_data_parses() -> void:
	var arrows := ArrowDef.parse_all(asset("content/arrows.json"))
	eq(arrows.size(), 5, "kinds")
	eq(ArrowDef.parse_all('{"arrows": [{"id": "x", "pierce": -1}]}').size(), 0, "negative pierce rejected")
	eq(ArrowDef.parse_all('{"arrows": [{"id": "x", "element": "poison"}]}').size(), 0, "unknown element")


func test_bow_and_longsword_are_two_handed() -> void:
	var bow := _weapon("bow")
	check(bow.ranged and bow.two_handed, "bow")
	eq(bow.levels(), 2, "bow charges to 2")
	var longsword := _weapon("longsword")
	check(longsword.two_handed and not longsword.ranged, "longsword")
	check(longsword.reach > 1.0, "longsword reaches farther")
	check(not _weapon("storm_sword").two_handed, "swords are one-handed")


# ---------------------------------------------------------------- shooting

func test_a_tap_looses_an_arrow_on_release() -> void:
	var world := _arena()
	var brute := _brute(world, 80.0)
	world.press_attack()
	_run(world, 0.05)
	eq(world.arrows.size(), 0, "nothing while held")
	eq(world.slashes.size(), 0, "a bow doesn't swing")
	world.release_attack()
	eq(world.arrows.size(), 1, "loosed on release")
	_run(world, 0.6)
	eq(brute.hp, 7, "a plain shot does 1")
	eq(world.arrows.size(), 0, "it stopped in the brute")


func test_level_one_hits_harder_and_flies_faster() -> void:
	var world := _arena()
	_shoot(world, 0.05)
	var plain := world.arrows[0]
	var world2 := _arena()
	_shoot(world2, world2.weapon.charge_time + 0.05)
	var power := world2.arrows[0]
	eq(power.level, 1, "level 1")
	check(power.speed > plain.speed, "faster")
	check(power.knockback > plain.knockback, "more kick")
	eq(power.damage, plain.damage + 1, "harder")


func test_level_two_elemental_arrow_bursts_where_it_lands() -> void:
	var world := _arena()
	world.quiver = _arrows("fire_arrows")
	var brute := _brute(world, 80.0)
	var impact := brute.x - brute.radius
	_shoot(world, world.weapon.charge_time * 2.0 + 0.05)
	_run(world, 0.4)
	eq(world.waves.size(), 1, "a burst")
	eq(world.waves[0].element, "fire", "of the arrows' element")
	near(world.waves[0].max_radius, world.quiver.aoe_radius, 0.01, "the arrows' burst radius")
	check(absf(world.waves[0].x - impact) < 4.0, "at the impact site (%.1f)" % world.waves[0].x)


func test_level_two_plain_arrow_makes_no_burst() -> void:
	var world := _arena()
	_brute(world, 80.0)
	_shoot(world, world.weapon.charge_time * 2.0 + 0.05)
	eq(world.arrows[0].damage, 3, "hits harder still")
	_run(world, 0.4)
	eq(world.waves.size(), 0, "no element, no burst")


func test_level_one_elemental_arrow_does_not_burst() -> void:
	var world := _arena()
	world.quiver = _arrows("storm_arrows")
	_brute(world, 80.0)
	_shoot(world, world.weapon.charge_time + 0.05)
	_run(world, 0.4)
	eq(world.waves.size(), 0, "bursts need level 2")


func test_piercing_arrows_pass_through() -> void:
	var world := _arena()
	world.quiver = _arrows("piercing_arrows")
	var first := _brute(world, 50.0)
	var second := _brute(world, 90.0)
	_shoot(world, 0.05)
	_run(world, 0.8)
	eq(first.hp, 7, "first hit")
	eq(second.hp, 7, "and the one behind it")
	var world2 := _arena()
	var near_one := _brute(world2, 50.0)
	var far_one := _brute(world2, 90.0)
	_shoot(world2, 0.05)
	_run(world2, 0.8)
	eq(near_one.hp, 7, "plain arrow hits the first")
	eq(far_one.hp, 8, "and stops there")


func test_an_arrow_stops_at_a_wall_and_bursts_there() -> void:
	var world := _arena()
	world.quiver = _arrows("frost_arrows")
	world.player.aim = Vector2.LEFT
	_shoot(world, world.weapon.charge_time * 2.0 + 0.05)
	_run(world, 0.55)
	eq(world.arrows.size(), 0, "stopped")
	eq(world.waves.size(), 1, "burst at the wall")
	var wall_edge := float(GridPhysics.TILE)
	check(world.waves[0].x >= wall_edge and world.waves[0].x < wall_edge + 4.0, "against the wall (%.1f)" % world.waves[0].x)


func test_a_swipe_aims_the_shot() -> void:
	var world := _arena()
	world.press_attack()
	world.aim_shot(Vector2(0.0, 1.0))
	world.release_attack()
	near(world.arrows[0].dir.y, 1.0, 0.001, "flies where swiped")


# ---------------------------------------------------------------- auto-aim

func test_lock_on_only_inside_the_aim_cone() -> void:
	var world := _arena(true)
	var ahead := _brute(world, 70.0, 25.0)
	eq(world.shot_target(), ahead, "about 20 degrees off: locked")
	world.enemies.clear()
	_brute(world, 0.0, 60.0)
	eq(world.shot_target(), null, "90 degrees off: not locked")
	world.enemies.clear()
	_brute(world, world.weapon.shot_range + 20.0, 0.0)
	eq(world.shot_target(), null, "out of range")


func test_a_locked_shot_flies_at_the_target() -> void:
	var world := _arena(true)
	var target := _brute(world, 70.0, 25.0)
	_shoot(world, 0.05)
	_run(world, 0.6)
	eq(target.hp, 7, "hit off the steering line")


# ---------------------------------------------------------------- two hands

func test_two_handed_weapons_leave_no_shield() -> void:
	var world := _arena()
	check(not world.has_shield(), "bow")
	check(not world.shield_blocks(Vector2.RIGHT), "nothing blocks")
	world.weapon = _weapon("longsword")
	check(not world.shield_blocks(Vector2.RIGHT), "longsword")
	world.weapon = _weapon("storm_sword")
	check(world.shield_blocks(Vector2.RIGHT), "a one-handed sword keeps it")


func test_longsword_reaches_farther() -> void:
	var t := defaults()
	var dx := t.attack_range * 1.3
	var world := _arena()
	world.weapon = _weapon("storm_sword")
	var missed := _brute(world, 0.0)
	missed.x += dx + missed.radius
	_shoot(world, 0.0)
	_run(world, 0.3)
	eq(missed.hp, 8, "a sword falls short")
	var world2 := _arena()
	world2.weapon = _weapon("longsword")
	var hit := _brute(world2, 0.0)
	hit.x += dx + hit.radius
	_shoot(world2, 0.0)
	_run(world2, 0.3)
	check(hit.hp < 8, "the longsword reaches")


# ---------------------------------------------------------------- bleeding

func test_piercing_arrows_make_enemies_bleed() -> void:
	var world := _arena()
	world.quiver = _arrows("piercing_arrows")
	var t := world._tuning
	t.bleed_time = 3.0
	var near_one := _brute(world, 30.0)
	var far_one := _brute(world, 60.0)
	_shoot(world, 0.05)
	_run(world, 0.3)
	var after_hit := near_one.hp
	check(after_hit < 8, "hit")
	check(near_one.bleed > 0.0 and far_one.bleed > 0.0, "both pierced enemies bleed")
	_run(world, 3.0)
	eq(near_one.hp, after_hit - 3 * GameWorld.BLEED_DAMAGE, "a tick each second for 3 s")
	eq(near_one.bleed, 0.0, "stopped bleeding")


func test_plain_arrows_do_not_bleed() -> void:
	var world := _arena()
	var brute := _brute(world, 30.0)
	_shoot(world, 0.05)
	_run(world, 0.3)
	check(brute.hp < 8, "hit")
	eq(brute.bleed, 0.0, "no bleeding")
