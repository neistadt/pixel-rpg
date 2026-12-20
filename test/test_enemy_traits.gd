extends TestCase
## Enemy traits that mix on any enemy: armored front, leap, explode on death; and the TUNE
## enemy spawner.

const DT := 1.0 / 60.0


func _defs() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/enemies.json"))


func _def(id: String) -> EnemyDef:
	for d: EnemyDef in _defs():
		if d.id == id:
			return d
	check(false, "no %s def" % id)
	return null


## An open 24x24 room, the player at (190, 190) facing right, no enemies unless added.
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
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, _defs(), 1)
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


func _add(world: GameWorld, id: String, dx: float, dy: float) -> Actors.Enemy:
	var e := Actors.Enemy.new(_def(id), world.player.x + dx, world.player.y + dy)
	world.enemies.append(e)
	return e


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


func test_traits_parse_and_mix() -> void:
	check(_def("shield_grunt").armor != null, "grunt is armored")
	eq(_def("shield_grunt").behavior, EnemyDef.Behavior.CHASE, "grunt chases")
	check(_def("hopper").leap != null, "hopper leaps")
	check(_def("boomling").explode != null, "boomling explodes")
	var pop := _def("pop_hopper")
	check(pop.leap != null and pop.explode != null, "traits combine on one enemy")
	check(_def("slime").armor == null and _def("slime").leap == null and _def("slime").explode == null, "plain slime has none")


func test_armor_blocks_hits_from_the_front_only() -> void:
	var world := _arena()
	var front := _add(world, "shield_grunt", 14.0, 0.0)
	front.face = Vector2.LEFT
	front.stun = 1.0
	world.queue_attack()
	world.update(DT)
	eq(front.hp, front.def.hp, "front hit does no damage")
	check(front.guard_flash > 0.0, "armor sparks")
	check(front.vx > 0.0, "but it is shoved back")
	var world2 := _arena()
	var back := _add(world2, "shield_grunt", 14.0, 0.0)
	back.face = Vector2.RIGHT
	back.stun = 1.0
	world2.queue_attack()
	world2.update(DT)
	check(back.hp < back.def.hp, "a hit from behind lands")


func test_armor_turns_toward_the_player_over_time() -> void:
	var world := _arena()
	# Far enough that it is still walking over when the check comes.
	var e := _add(world, "shield_grunt", 120.0, 0.0)
	e.face = Vector2.RIGHT
	world.update(DT)
	check(e.face.angle_to(Vector2.LEFT) != 0.0 and absf(e.face.angle_to(Vector2.LEFT)) > 2.0, "can't spin around at once")
	_run(world, 1.0)
	check(absf(e.face.angle_to(Vector2(world.player.x - e.x, world.player.y - e.y))) > 1.0, "still turning after a second")
	_run(world, 2.5)
	check(absf(e.face.angle_to(Vector2(world.player.x - e.x, world.player.y - e.y))) < 0.2, "faces the player after a while")
	# The TUNE factor scales it.
	world.player.x = e.x - (world.player.x - e.x)
	var before := e.face
	world._tuning.armor_turn_factor = 0.5
	world.update(DT)
	near(absf(before.angle_to(e.face)), deg_to_rad(e.def.armor.turn_speed * 0.5) * DT, 0.001, "half speed")


func test_hopper_lands_on_the_player_past_the_shield() -> void:
	var world := _arena()
	var e := _add(world, "hopper", 50.0, 0.0)
	check(world.shield_blocks(Vector2.RIGHT), "shield faces the hopper")
	var hp := world.player.hp
	var saw_air := false
	for _i: int in 120:
		world.update(DT)
		saw_air = saw_air or e.airborne()
	check(saw_air, "it jumped")
	check(world.player.hp < hp, "landing hurts through the shield")


func test_moving_away_dodges_the_landing() -> void:
	var world := _arena()
	var e := _add(world, "hopper", 50.0, 0.0)
	var hp := world.player.hp
	while not e.airborne():
		world.update(DT)
	world.player.x -= 40.0
	_run(world, 0.8)
	eq(world.player.hp, hp, "the jump lands where the player was")


func test_jumpers_in_the_air_can_only_be_hit_when_tuned() -> void:
	for midair: bool in [false, true]:
		var t := defaults()
		t.hit_jumpers_midair = midair
		var world := _arena(t)
		var e := _add(world, "hopper", 14.0, 0.0)
		e.leap_state = Actors.Enemy.LeapState.AIR
		e.leap_from = Vector2(e.x, e.y)
		e.leap_to = Vector2(e.x, e.y)
		world.queue_attack()
		world.update(DT)
		eq(e.hp < e.def.hp, midair, "hit mid-air (tuned %s)" % midair)


func test_exploder_bursts_after_its_fuse_and_hurts_nearby() -> void:
	var world := _arena()
	var bomb := _add(world, "boomling", 14.0, 0.0)
	bomb.stun = 1.0
	var far := _add(world, "slime", -90.0, 0.0)
	far.stun = 5.0
	var neighbor := _add(world, "boomling", 30.0, 10.0)
	neighbor.stun = 5.0
	world.queue_attack()
	world.update(DT)
	world.update(DT)
	check(bomb.fusing() and world.enemies.has(bomb), "dead but fusing")
	# Hold the player in place, facing it with the shield, which doesn't stop blasts by default.
	bomb.vx = 0.0
	bomb.vy = 0.0
	bomb.x = world.player.x + 14.0
	var hp := world.player.hp
	world.player.invulnerable = 0.0
	_run(world, bomb.def.explode.fuse + 0.1)
	check(not world.enemies.has(bomb), "gone after bursting")
	check(world.player.hp < hp, "the blast hurts the player through the shield")
	check(neighbor.hp <= 0, "sets off another exploder")
	_run(world, 0.2)
	check(neighbor.fusing(), "whose fuse is now lit")
	eq(far.hp, far.def.hp, "out of reach is untouched")


func test_shield_can_be_tuned_to_stop_blasts() -> void:
	var t := defaults()
	t.shield_blocks_explosions = true
	var world := _arena(t)
	var bomb := _add(world, "boomling", 14.0, 0.0)
	bomb.hp = 0
	world.update(DT)
	bomb.vx = 0.0
	bomb.vy = 0.0
	var hp := world.player.hp
	_run(world, bomb.def.explode.fuse + 0.1)
	eq(world.player.hp, hp, "blocked by the shield")


func test_dying_exploder_never_hurts_by_touch() -> void:
	var world := _arena()
	var bomb := _add(world, "boomling", 8.0, 0.0)
	bomb.hp = 0
	world.player.aim = Vector2.LEFT
	world.update(DT)
	bomb.vx = -200.0
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "a fusing body sliding into you doesn't hurt")


func test_spawner_limits_random_spawns_and_drops_enemies_in_front() -> void:
	var t := defaults()
	t.spawn_only = "hopper"
	var world := _arena(t)
	for _i: int in 6:
		check(world.spawn_near_player(world.def_by_id(world._pick_def().id)) != null, "room to spawn")
	for e: Actors.Enemy in world.enemies:
		eq(e.def.id, "hopper", "only the picked type")
		check(Vector2(e.x - world.player.x, e.y - world.player.y).length() < 90.0, "near the hero")
	world.clear_enemies()
	eq(world.enemies.size(), 0, "cleared")


## A pip stuck on the hero, as if it had flown in.
func _clinger(world: GameWorld, hp: int, angle: float) -> Actors.Enemy:
	var e := _add(world, "pip", 0.0, 0.0)
	e.hp = hp
	e.cling_state = Actors.Enemy.ClingState.ATTACHED
	e.cling_angle = angle
	e.grip = Clingers.full_grip(world, e)
	return e


func test_pip_shoots_at_the_player_and_clings_without_hurting() -> void:
	var world := _arena()
	world.player.aim = Vector2.LEFT
	var e := _add(world, "pip", 50.0, 0.0)
	var hp := world.player.hp
	var saw_aim := false
	for _i: int in 90:
		world.update(DT)
		saw_aim = saw_aim or e.cling_state == Actors.Enemy.ClingState.AIM
	check(saw_aim, "tenses first")
	check(e.attached(), "stuck on")
	eq(world.player.hp, hp, "clinging doesn't hurt")
	check(Clingers.slow_factor(world) < 1.0, "slows the hero")
	world.player.x += 30.0
	world.update(DT)
	check(absf(e.x - world.player.x) < 10.0, "rides along")


func test_clinger_slow_is_capped() -> void:
	var world := _arena()
	for i: int in 12:
		_clinger(world, 1, i * 0.5)
	near(Clingers.slow_factor(world), 1.0 - world._tuning.cling_max_slow, 0.001, "capped")


func test_swing_points_wear_grip_weakest_first() -> void:
	var world := _arena()
	var strong := _clinger(world, 3, 0.0)
	var weak := _clinger(world, 1, 2.0)
	var mid := _clinger(world, 2, 4.0)
	world._strike(Vector2.RIGHT, 120.0, 22.0, 2, 1.0)
	check(weak.hopping() and mid.hopping(), "the two weakest lose their grip and jump off")
	eq(weak.hp, 1, "knocked off, not hurt")
	eq(mid.hp, 2, "knocked off, not hurt")
	check(strong.attached(), "no third point")
	eq(Clingers.count(world), 1, "chipped off one at a time")


func test_grip_soaks_damage_before_hp() -> void:
	var t := defaults()
	t.cling_grip_bonus = 2
	var world := _arena(t)
	var e := _clinger(world, 5, 0.0)
	eq(e.grip, 3, "pip grip 1 plus the TUNE bonus")
	world._strike(Vector2.RIGHT, 120.0, 22.0, 2, 1.0)
	eq(e.grip, 1, "a 2-point swing takes 2 grip")
	eq(e.hp, 5, "no damage yet")
	check(e.attached(), "still stuck")
	world._strike(Vector2.RIGHT, 120.0, 22.0, 2, 1.0)
	eq(e.grip, 0, "grip gone")
	eq(e.hp, 4, "the leftover point hurts")
	check(e.hopping(), "and it jumps off")
	_run(world, 0.5)
	check(not e.hopping() and not e.attached(), "landed")
	Clingers.attach(world, e)
	eq(e.grip, 3, "a new stick refills the grip")
	eq(e.hp, 4, "but the damage stays")


func test_knocked_off_clingers_jump_and_die_on_landing() -> void:
	var world := _arena()
	var e := _clinger(world, 1, 0.0)
	world._strike(Vector2.RIGHT, 120.0, 22.0, 2, 1.0)
	eq(e.hp, 0, "a 2-point hit knocks a pip off and kills it")
	world.update(DT)
	check(world.enemies.has(e), "it doesn't vanish on the hero")
	check(e.hopping(), "it jumps off first")
	check(e.hop_height > 0.0, "up in the air")
	eq(world.deaths.size(), 0, "not dead yet")
	_run(world, 0.5)
	check(not world.enemies.has(e), "gone after landing")
	eq(world.deaths.size(), 1, "with a death effect")
	check(Vector2(world.deaths[0].x - world.player.x, world.deaths[0].y - world.player.y).length() > 10.0, "off the hero")


func test_clinger_killed_while_stuck_still_jumps_off() -> void:
	var world := _arena()
	var e := _clinger(world, 1, 0.0)
	e.hp = 0
	world.update(DT)
	check(e.hopping(), "jumps off even when burning or bleeding kills it")


func test_every_enemy_gets_a_death_effect() -> void:
	var world := _arena()
	var e := _add(world, "slime", 40.0, 0.0)
	e.hp = 0
	world.update(DT)
	eq(world.enemies.size(), 0, "removed")
	eq(world.deaths.size(), 1, "but leaves a death effect")
	_run(world, 1.0)
	eq(world.deaths.size(), 0, "which fades")


func test_dash_wears_grip_but_never_hurts_clingers() -> void:
	for loosens: bool in [true, false]:
		var t := defaults()
		t.dash_shakes_clingers = loosens
		t.cling_grip_bonus = 1
		var world := _arena(t)
		var a := _clinger(world, 1, 0.0)
		var b := _clinger(world, 1, 3.0)
		eq(world.player.dash_power, 1, "dash power starts at 1")
		world.dash(Vector2.UP, true)
		eq(Clingers.count(world), 2, "grip 2 holds through one dash (tuned %s)" % loosens)
		eq(a.grip, 1 if loosens else 2, "one grip torn off (tuned %s)" % loosens)
		world.player.dash_cooldown = 0.0
		world.dash(Vector2.UP, true)
		_run(world, 0.1)
		eq(Clingers.count(world), 0 if loosens else 2, "second dash (tuned %s)" % loosens)
		eq(a.hp + b.hp, 2, "the dash strike never damages them (tuned %s)" % loosens)


func test_charged_swings_hit_every_clinger_when_tuned() -> void:
	for every: bool in [true, false]:
		var t := defaults()
		t.charged_hits_clingers = every
		var world := _arena(t)
		for i: int in 3:
			_clinger(world, 1, i * 2.0)
		world.weapon = WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "short_sword")
		world._charged_attack(world.weapon.charged[0], false)
		_run(world, 0.6)
		eq(world.enemies.size(), 0 if every else 3, "charged level 1 (tuned %s)" % every)


func test_area_attacks_hit_every_clinger_when_tuned() -> void:
	for aoe: bool in [true, false]:
		var t := defaults()
		t.aoe_hits_clingers = aoe
		var world := _arena(t)
		for i: int in 4:
			_clinger(world, 1, i * 1.5)
		world.waves.append(Actors.Wave.new(world.player.x, world.player.y, 40.0, 2, 1.0))
		_run(world, 0.6)
		eq(Clingers.count(world), 0 if aoe else 4, "wave (tuned %s)" % aoe)
		if aoe:
			eq(world.enemies.size(), 0, "all four took the hit")


func test_swarm_types_spawn_in_clusters() -> void:
	var t := defaults()
	t.spawn_only = "pip"
	t.swarm_chance_factor = 10.0
	var world := _arena(t)
	t.enemy_count = 2
	world._spawn_enemy()
	var pip := _def("pip")
	check(world.enemies.size() >= pip.swarm.min_count, "a group, got %d" % world.enemies.size())
	var first := world.enemies[0]
	for e: Actors.Enemy in world.enemies:
		check(Vector2(e.x - first.x, e.y - first.y).length() <= 40.0, "clustered")
	var t2 := defaults()
	t2.spawn_only = "pip"
	t2.swarm_chance_factor = 0.0
	var world2 := _arena(t2)
	world2._spawn_enemy()
	eq(world2.enemies.size(), 1, "no swarm at chance 0")


func test_clingers_crawl_around_the_hero() -> void:
	var world := _arena()
	var e := _clinger(world, 1, 0.0)
	world.update(DT)
	var start := Vector2(e.x - world.player.x, e.y - world.player.y)
	_run(world, 1.0)
	var later := Vector2(e.x - world.player.x, e.y - world.player.y)
	check(start.distance_to(later) > 2.0, "it moves around")
	check(later.length() < 16.0, "but stays on the hero")
	# Crawling the ring takes it behind the hero (far side) and back in front.
	e.cling_angle = PI / 2.0
	check(e.behind_player(), "far side is behind")
	e.cling_angle = -PI / 2.0
	check(not e.behind_player(), "near side is in front")


func test_pip_sticks_when_you_walk_into_it() -> void:
	var world := _arena()
	var e := _add(world, "pip", 8.0, 0.0)
	e.cling_cooldown = 5.0
	world.update(DT)
	check(e.attached(), "sticks on touch, even before it launches")
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "no damage")


func test_grip_wear_is_logged_for_the_debug_overlay() -> void:
	var world := _arena()
	var e := _clinger(world, 1, 0.0)
	world._strike(Vector2.RIGHT, 120.0, 22.0, 2, 1.0)
	check(world.events.size() > 0, "logged")
	var last := world.events[world.events.size() - 1]
	check(last.contains(e.tag()) and last.contains("grip 1->0") and last.contains("hp 1->0"), last)
	_run(world, 0.5)
	check(world.events[world.events.size() - 1].contains("dies"), "death logged")
