extends TestCase
## The boss room (an arena behind one door) and the Stone Slime boss's traits: a cracking
## shell, a fist on stone arms, shooting and bursting into minions.

const DT := 1.0 / 60.0


func _defs() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/enemies.json"))


func _boss_def() -> EnemyDef:
	for d: EnemyDef in _defs():
		if d.boss:
			return d
	check(false, "no boss def")
	return null


## An open room with the player at (190, 190) facing right.
func _arena(t: Tuning = null) -> GameWorld:
	var tuning := t if t != null else defaults()
	var w := 30
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	tuning.enemy_count = 0
	tuning.auto_aim = false
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, _defs(), 1)
	world.player.x = 240.0
	world.player.y = 240.0
	world.player.aim = Vector2.RIGHT
	return world


func _boss(world: GameWorld, dx: float, dy: float) -> Actors.Enemy:
	var e := Actors.Enemy.new(_boss_def(), world.player.x + dx, world.player.y + dy)
	world.enemies.append(e)
	return e


func _run(world: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.update(DT)


## Every floor cell reachable from the start.
func _reachable(map: DungeonMap) -> Dictionary:
	var seen: Dictionary = {}
	var todo: Array[Vector2i] = [Vector2i(map.start_x, map.start_y)]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if seen.has(c) or map.is_solid(c.x, c.y):
			continue
		seen[c] = true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			todo.append(c + d)
	return seen


func test_boss_room_is_an_arena_behind_one_door() -> void:
	for seed_value: int in [1, 2, 3]:
		var map := DungeonMap.generate(96, 96, seed_value, 0.35, true)
		check(map.has_boss_room(), "has a boss room")
		var room := map.boss_room
		check(room.size.x >= 16 and room.size.y >= 12, "room to fight")
		eq(map.door_cells.size(), 2, "a two-wide door")
		var reach := _reachable(map)
		check(reach.has(room.get_center()), "reachable from the start (seed %d)" % seed_value)
		# The only gaps in the arena's walls are the door.
		var openings := 0
		for tx: int in range(room.position.x - 1, room.end.x + 1):
			for ty: int in [room.position.y - 1, room.end.y]:
				if not map.is_solid(tx, ty):
					openings += 1
		for ty: int in range(room.position.y, room.end.y):
			for tx: int in [room.position.x - 1, room.end.x]:
				if not map.is_solid(tx, ty):
					openings += 1
		eq(openings, 2, "walled except the door (seed %d)" % seed_value)
		map.door_locked = true
		check(not _reachable(map).has(room.get_center()), "a locked door shuts it")


func test_boss_waits_in_its_room_and_never_spawns_at_random() -> void:
	var t := defaults()
	t.enemy_count = 30
	var world := GameWorld.new(DungeonMap.generate(96, 96, 5, 0.35, true), t, _defs(), 5)
	var bosses := 0
	for e: Actors.Enemy in world.enemies:
		var tx := floori(e.x / GridPhysics.TILE)
		var ty := floori(e.y / GridPhysics.TILE)
		if e.def.boss:
			bosses += 1
			check(world.map.in_boss_room(tx, ty), "boss in its room")
		else:
			check(not world.map.in_boss_room(tx, ty), "others stay out of it")
	eq(bosses, 1, "one boss")


func test_door_locks_once_inside_and_opens_when_the_boss_falls() -> void:
	var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), defaults(), _defs(), 7)
	world.go_to_boss_door()
	world.update(DT)
	check(not world.map.door_locked, "open while outside")
	var room := world.map.boss_room
	world.player.x = (room.position.x + 3) * GridPhysics.TILE
	world.player.y = (room.position.y + 3) * GridPhysics.TILE
	world.update(DT)
	check(world.map.door_locked, "locks behind you")
	for e: Actors.Enemy in world.enemies:
		if e.def.boss:
			e.hp = 0
	_run(world, 0.5)
	check(world.map.door_locked, "stays shut while the boss dies")
	# Slow motion stretches the death by up to its own (real-time) length.
	_run(world, world._tuning.boss_death_time + world._tuning.slow_motion_time)
	check(not world.map.door_locked, "opens once the boss is gone")


func test_door_opens_when_you_respawn_after_dying_inside() -> void:
	var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), defaults(), _defs(), 7)
	var room := world.map.boss_room
	world.player.x = (room.position.x + 3) * GridPhysics.TILE
	world.player.y = (room.position.y + 3) * GridPhysics.TILE
	world.update(DT)
	check(world.map.door_locked, "locked while you fight")
	world.player.invulnerable = 0.0
	world.player.dash_timer = 0.0
	check(world._hurt_player(Actors.Player.MAX_HP), "the hit kills you")
	world.update(DT)
	check(not world.map.door_locked, "opens once you respawn outside")
	check(world.boss_alive(), "the boss is still there")


func test_boss_starts_over_when_you_die() -> void:
	for heals: bool in [true, false]:
		var t := defaults()
		t.boss_heals = heals
		t.enemy_count = 0
		var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), t, _defs(), 7)
		var room := world.map.boss_room
		world.player.x = (room.position.x + 3) * GridPhysics.TILE
		world.player.y = (room.position.y + 3) * GridPhysics.TILE
		world.update(DT)
		var boss: Actors.Enemy = null
		for e: Actors.Enemy in world.enemies:
			if e.def.boss:
				boss = e
		eq(world.chart.bosses.size(), 1, "met")
		boss.shell_hp = 0
		boss.hp = 5
		boss.x += 20.0
		world._burst_minions(boss)
		check(world.minion_count(boss) > 0, "it has minions")
		var other := Actors.Enemy.new(world.def_by_id("slime"), world.player.x + 60.0, world.player.y)
		world.enemies.append(other)
		world.player.invulnerable = 0.0
		check(world._hurt_player(world.player.hp), "the hit kills you")
		world.update(DT)
		check(world.enemies.has(other), "other enemies stay")
		if not heals:
			check(world.enemies.has(boss) and boss.hp == 5 and world.minion_count(boss) > 0, "off: as you left it")
			continue
		eq(world.enemies.size(), 2, "one boss, no minions")
		for e: Actors.Enemy in world.enemies:
			if e.def.boss:
				eq(e.hp, boss.def.hp, "full health")
				eq(e.shell_hp, boss.def.shell.hp, "whole shell")
				near(Vector2(e.x, e.y).distance_to(boss.home), 0.0, 0.01, "back at its spot")
				check(e.guarding, "waits for you")
				world.player.x = (room.position.x + 3) * GridPhysics.TILE
				world.player.y = (room.position.y + 3) * GridPhysics.TILE
				world.update_sight()
				eq(world.chart.bosses.size(), 1, "still one boss on the map")
				eq(world.chart.bosses[0].uid, e.uid, "this one")


func test_boss_in_a_dungeon_you_left_starts_over_too() -> void:
	var world := _arena()
	var boss := _boss(world, 80.0, 0.0)
	boss.hp = 5
	var place := Place.of(world)
	world.enemies = []
	world._places[Vector2i(1, 1)] = place
	world._hurt_player(world.player.hp)
	world.update(DT)
	eq(place.enemies.size(), 1, "still one boss")
	eq(place.enemies[0].hp, boss.def.hp, "healed")


func test_shell_takes_the_damage_and_cracks_until_it_breaks() -> void:
	var world := _arena()
	var b := _boss(world, 30.0, 0.0)
	var shell := b.def.shell
	eq(shell.stage(b.shell_hp), 0, "intact")
	world._hit(b, Vector2.RIGHT, 1, 1.0)
	eq(b.hp, b.def.hp, "core untouched while shelled")
	eq(b.shell_hp, shell.hp - 1, "shell took it")
	var last := 0
	for _i: int in shell.hp - 2:
		world._hit(b, Vector2.RIGHT, 1, 1.0)
		check(shell.stage(b.shell_hp) >= last, "cracks only grow")
		last = shell.stage(b.shell_hp)
	eq(last, shell.sprites.size() - 1, "most cracked near the end")
	world._hit(b, Vector2.RIGHT, 1, 1.0)
	check(not b.shelled(), "broken off")
	check(not world.chunks.is_empty(), "chunks fly")
	world._hit(b, Vector2.RIGHT, 2, 1.0)
	eq(b.hp, b.def.hp - 2, "now the slime takes damage")


func test_shelled_boss_punches_and_the_shield_can_stop_it() -> void:
	for blocks: bool in [false, true]:
		var t := defaults()
		t.shield_blocks_fist = blocks
		var world := _arena(t)
		var b := _boss(world, 40.0, 0.0)
		var hp := world.player.hp
		var swung := false
		for _i: int in 90:
			world.update(DT)
			swung = swung or b.fist_state == Actors.Enemy.FistState.SWING
		check(swung, "it punched")
		check(world.shots.is_empty(), "no shooting in the shell")
		eq(world.player.hp < hp, not blocks, "hurt unless the shield blocks (tuned %s)" % blocks)


func test_bare_boss_shoots_slime_balls_the_shield_stops() -> void:
	var world := _arena()
	var b := _boss(world, 100.0, 0.0)
	b.shell_hp = 0
	b.burst_cooldown = 99.0
	_run(world, 0.2)
	check(not world.shots.is_empty(), "shoots once bare")
	var hp := world.player.hp
	_run(world, 1.0)
	eq(world.player.hp, hp, "the shield facing it stops the balls")
	world.player.aim = Vector2.LEFT
	_run(world, 1.5)
	check(world.player.hp < hp, "they hurt from behind the shield")


func test_bare_boss_shakes_then_bursts_into_minions() -> void:
	var world := _arena()
	var b := _boss(world, 120.0, 0.0)
	b.shell_hp = 0
	b.burst_cooldown = 0.1
	b.shot_cooldown = 99.0
	var before := world.enemies.size()
	_run(world, 0.3)
	check(b.shaking > 0.0, "shakes first")
	eq(world.enemies.size(), before, "nothing out yet")
	_run(world, b.def.burst.shake + 0.1)
	var out := world.enemies.size() - before
	check(out >= b.def.burst.min_count and out <= b.def.burst.max_count, "4 to 6 minions, got %d" % out)


func test_boss_waits_at_its_spot_until_you_enter_the_room() -> void:
	var t := defaults()
	t.enemy_count = 0
	t.boss_door_locks = false
	var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), t, _defs(), 7)
	var boss: Actors.Enemy = null
	for e: Actors.Enemy in world.enemies:
		if e.def.boss:
			boss = e
	var home := Vector2(boss.x, boss.y)
	world.go_to_boss_door()
	_run(world, 3.0)
	check(Vector2(boss.x, boss.y).distance_to(home) < 1.0, "doesn't come to the door")
	check(world.shots.is_empty(), "nor attack from afar")
	var room := world.map.boss_room
	world.player.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
	world.player.y = (room.position.y + 2) * GridPhysics.TILE
	_run(world, 1.5)
	check(Vector2(boss.x, boss.y).distance_to(home) > 4.0, "comes for you once you're in")
	world.go_to_boss_door()
	_run(world, 8.0)
	check(Vector2(boss.x, boss.y).distance_to(home) < 2.5, "goes back when you leave")


## The boss with [param count] of its minions around it, bare and about to die.
func _dying_boss_with_minions(world: GameWorld, count: int) -> Actors.Enemy:
	var b := _boss(world, 120.0, 0.0)
	b.shell_hp = 0
	for i: int in count:
		var m := Actors.Enemy.new(world.def_by_id("slime"), b.x - 40.0, b.y - 60.0 + 30.0 * i)
		m.summoner = b.uid
		world.enemies.append(m)
	b.hp = 0
	return b


func test_boss_keeps_at_most_its_cap_of_minions_alive() -> void:
	var t := defaults()
	t.boss_max_minions = 3
	var world := _arena(t)
	var b := _boss(world, 120.0, 0.0)
	b.shell_hp = 0
	b.shot_cooldown = 999.0
	var most := 0
	for _i: int in 4:
		b.burst_cooldown = 0.0
		_run(world, b.def.burst.shake + 0.2)
		most = maxi(most, world.minion_count(b))
	eq(most, 3, "bursts stop at the cap")
	# Room again once one dies.
	var minion: Actors.Enemy = null
	for e: Actors.Enemy in world.enemies:
		if e.summoner == b.uid:
			minion = e
	world.enemies.erase(minion)
	b.burst_cooldown = 0.0
	_run(world, b.def.burst.shake + 0.2)
	eq(world.minion_count(b), 3, "tops back up to the cap")


func test_boss_death_freezes_minions_then_they_collapse_and_a_corpse_stays() -> void:
	var world := _arena()
	var hp := world.player.hp
	var b := _dying_boss_with_minions(world, 3)
	world.update(DT)
	check(world.boss_fall != null, "the ceremony starts")
	check(not world.enemies.has(b), "the boss leaves the fight")
	for e: Actors.Enemy in world.enemies:
		check(e.held, "minions freeze")
	var spot := Vector2(world.enemies[0].x, world.enemies[0].y)
	_run(world, 1.0)
	eq(Vector2(world.enemies[0].x, world.enemies[0].y), spot, "frozen minions stay put")
	world.player.invulnerable = 0.0
	check(not world._hurt_player(1, "test"), "nothing hurts the hero meanwhile")
	eq(world.player.hp, hp, "hero unhurt")
	_run(world, world._tuning.boss_death_time)
	check(world.boss_fall == null, "the ceremony ends")
	eq(world.minion_count(b), 0, "every minion collapsed")
	eq(world.corpses.size(), 1, "the boss leaves a corpse")


func test_boss_death_pops_explosions_across_its_body() -> void:
	var world := _arena()
	var b := _dying_boss_with_minions(world, 0)
	var pops := 0
	for _i: int in roundi(world._tuning.boss_death_time * 0.6 / DT):
		world.update(DT)
		for bl: Actors.Blast in world.blasts:
			if bl.age == 0.0:
				pops += 1
				check(Vector2(bl.x - b.x, bl.y - b.y).length() <= b.radius * 1.3, "on the body")
	check(pops >= 6, "a ripple of explosions, got %d" % pops)


func test_without_the_ceremony_the_boss_shatters_and_minions_die() -> void:
	var t := defaults()
	t.boss_death_ceremony = false
	var world := _arena(t)
	_dying_boss_with_minions(world, 2)
	world.update(DT)
	check(world.boss_fall == null, "no ceremony: it shatters")
	eq(world.enemies.size(), 0, "its minions die with it")
	eq(world.corpses.size(), 0, "no corpse")
