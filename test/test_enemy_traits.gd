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
