extends TestCase
## Outdoor ground types (assets/content/terrain.json), the outdoor generator
## (src/game/terrain.gd) and travelling between the dungeon and the outdoors.

const SIZE := 96


func _def() -> TerrainDef:
	return TerrainDef.parse(asset("content/terrain.json"))


func _map(seed_value: int) -> DungeonMap:
	return Terrain.generate(_def(), SIZE, SIZE, seed_value)


## Cells reachable on foot (4-way through non-solid cells) from the map's start.
func _reached(m: DungeonMap) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(m.width * m.height)
	var queue: Array[int] = [m.start_y * m.width + m.start_x]
	seen[queue[0]] = 1
	while not queue.is_empty():
		var c: int = queue.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var x := c % m.width + d.x
			var y := c / m.width + d.y
			if not m.is_solid(x, y) and seen[y * m.width + x] == 0:
				seen[y * m.width + x] = 1
				queue.append(y * m.width + x)
	return seen


func _count(m: DungeonMap, id: String) -> int:
	var n := 0
	for i: int in m.width * m.height:
		if m.grounds[m.ground[i]].id == id:
			n += 1
	return n


func test_terrain_data_parses_with_every_role() -> void:
	var def := _def()
	check(def != null, "terrain.json parses: " + PixelAssets.last_error)
	if def == null:
		return
	for r: String in TerrainDef.ROLES:
		check(def.roles.has(r), "role %s" % r)
	for id: String in ["grass", "short_grass", "tall_grass", "dirt", "sand", "pebbles", "shallow_water", "deep_water"]:
		check(def.ground_index(id) >= 0, "ground %s" % id)
	var tall := def.grounds[def.ground_index("tall_grass")]
	check(tall.walkable and tall.hides > 0.0 and tall.speed < 1.0, "tall grass hides you and slows you")
	var deep := def.grounds[def.ground_index("deep_water")]
	check(not deep.walkable and not deep.blocks_shots, "deep water: can't walk in, shots fly over")
	var shallow := def.grounds[def.ground_index("shallow_water")]
	check(shallow.walkable and shallow.wade and shallow.hides > 0.0, "shallow water: wade in it")


func test_bad_ground_data_is_rejected() -> void:
	check(GroundDef.parse_all([{"id": "mud", "sprites": []}]).is_empty(), "a ground needs a sprite")
	check(GroundDef.parse_all([{"id": "mud", "sprites": ["x.json"], "hides": 2.0}]).is_empty(), "hides is a share")
	check(GroundDef.parse_all([{"id": "mud", "sprites": ["x.json"], "overhang": -1}]).is_empty(), "overhang is pixels")
	var grounds := _def().grounds
	var by_id: Dictionary = {}
	for g: GroundDef in grounds:
		by_id[g.id] = g
	check((by_id["grass"] as GroundDef).overhang > 0, "grass overhangs its edges")
	check((by_id["dirt"] as GroundDef).overhang == 0, "dirt just ends")


func test_same_seed_same_outdoors() -> void:
	var a := _map(11)
	var b := _map(11)
	check(a.ground == b.ground and a.tiers == b.tiers, "deterministic")
	check(a.ground != _map(12).ground, "another seed, another map")


func test_outdoors_has_every_kind_of_ground() -> void:
	var m := _map(42)
	for id: String in ["grass", "short_grass", "tall_grass", "mud", "sand", "shallow_water", "deep_water", "cliff_face", "cliff_top", "cave_door"]:
		check(_count(m, id) > 0, "has %s" % id)
	check(_count(m, "ramp_ns") + _count(m, "ramp_ew") > 0, "has stairs")
	check(m.outdoor, "outdoor")


func test_walkable_matches_ground_and_border_is_rock() -> void:
	var m := _map(5)
	for i: int in m.width * m.height:
		var x := i % m.width
		var y := i / m.width
		check(m.is_solid(x, y) == not m.ground_at(x, y).walkable, "solid follows ground at %d,%d" % [x, y])
	for i: int in SIZE:
		check(m.is_solid(i, 0) and m.is_solid(i, SIZE - 1) and m.is_solid(0, i) and m.is_solid(SIZE - 1, i), "border %d" % i)


func test_levels_only_meet_at_cliffs_or_stairs() -> void:
	for seed_value: int in [3, 42, 77]:
		var m := _map(seed_value)
		var bad := 0
		for y: int in range(1, SIZE - 1):
			for x: int in range(1, SIZE - 1):
				var i := y * SIZE + x
				if m.is_solid(x, y) or m.ground_at(x, y).id.begins_with("ramp"):
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					var j := (y + d.y) * SIZE + x + d.x
					if not m.is_solid(x + d.x, y + d.y) and not m.ground_at(x + d.x, y + d.y).id.begins_with("ramp") and m.tiers[i] != m.tiers[j]:
						bad += 1
		eq(bad, 0, "seed %d: open neighbors on different levels" % seed_value)


func test_spawn_cells_are_reachable_from_the_cave_door() -> void:
	for seed_value: int in [3, 42]:
		var m := _map(seed_value)
		var reached := _reached(m)
		check(m.floor_cells().size() > SIZE * SIZE / 3, "most land is reachable (%d)" % m.floor_cells().size())
		for i: int in m.floor_cells():
			if reached[i] == 0:
				failures.append("seed %d: spawn cell %d unreachable" % [seed_value, i])
				break
		for i: int in m.exit_cells:
			check(reached[i] == 1, "the cave door is reachable")
		var at := Vector2i(floori(m.arrival.x / GridPhysics.TILE), floori(m.arrival.y / GridPhysics.TILE))
		check(not m.is_solid(at.x, at.y) and not m.is_exit(at.x, at.y), "arrive on open ground past the door")


func test_no_ledge_hop_leads_into_a_pit_without_a_way_out() -> void:
	# On the joined world, with the game's own hop rule.
	for seed_value: int in [2, 3, 4, 7]:
		var dungeon := DungeonMap.generate(48, 48, seed_value, 0.35, true, true)
		var outdoors := Terrain.generate(_def(), 144, 144, seed_value)
		var l := Overworld.layout(Vector2i(48, 48), Vector2i(144, 144))
		var m := Overworld.merge(dungeon, outdoors, l)
		var world := GameWorld.new(m, defaults(), EnemyDef.parse_all(asset("content/enemies.json")), seed_value)
		var reached := _reached(m)
		var hops := 0
		var pits := 0
		for i: int in reached.size():
			if reached[i] == 0 or m.zone[i] != DungeonMap.ZONE_OUTDOORS:
				continue
			var at := Vector2(i % m.width + 0.5, i / m.width + 0.5) * GridPhysics.TILE
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var land := world.ledge_drop(at.x, at.y, d * 90.0)
				if land == Vector2.INF:
					continue
				hops += 1
				if reached[floori(land.y / GridPhysics.TILE) * m.width + floori(land.x / GridPhysics.TILE)] == 0:
					pits += 1
		check(hops > 100, "seed %d has ledges to hop down (%d)" % [seed_value, hops])
		eq(pits, 0, "seed %d: hops into a pit" % seed_value)


func test_slopes_and_shots() -> void:
	var m := _map(42)
	var steepest := 0.0
	for y: int in range(2, SIZE - 2):
		for x: int in range(2, SIZE - 2):
			steepest = maxf(steepest, m.slope_at(x, y).length())
	check(steepest > 0.05, "hills have slopes")
	eq(DungeonMap.generate(32, 32, 1).slope_at(10, 10), Vector2.ZERO, "the dungeon is flat")
	for i: int in m.width * m.height:
		var g := m.grounds[m.ground[i]]
		if g.id == "deep_water":
			check(not m.blocks_flight(i % SIZE, i / SIZE), "shots fly over deep water")
			break
	check(m.blocks_flight(0, 0), "rock stops shots")


func test_uphill_is_slower_than_downhill() -> void:
	var up := Terrain.slope_speed(Vector2.RIGHT, Vector2(0.3, 0.0), 1.0)
	var down := Terrain.slope_speed(Vector2.LEFT, Vector2(0.3, 0.0), 1.0)
	check(up < 1.0 and down > 1.0, "up %f, down %f" % [up, down])
	eq(Terrain.slope_speed(Vector2.ZERO, Vector2(0.3, 0.0), 1.0), 1.0, "standing still")
	eq(Terrain.slope_speed(Vector2.RIGHT, Vector2(0.3, 0.0), 0.0), 1.0, "turned off")


func test_dungeon_way_out_is_reachable() -> void:
	var m := DungeonMap.generate(SIZE, SIZE, 9, 0.35, true, true)
	var reached := _reached(m)
	eq(m.exit_cells.size(), 2, "a two-wide door")
	for i: int in m.exit_cells:
		check(reached[i] == 1, "way out reachable from the start")
	var at := Vector2i(floori(m.arrival.x / GridPhysics.TILE), floori(m.arrival.y / GridPhysics.TILE))
	check(not m.is_solid(at.x, at.y) and not m.is_exit(at.x, at.y), "arrive in the corridor")


func _world(t: Tuning = null) -> GameWorld:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	if t == null:
		t = defaults()
	var world := GameWorld.new(DungeonMap.generate(SIZE, SIZE, 9, 0.35, true, true), t, defs, 9)
	var def := _def()
	world.outdoor_maker = func(seed_value: int, w: int, h: int) -> DungeonMap: return Terrain.generate(def, w, h, seed_value)
	return world


func test_walking_through_the_door_goes_outdoors_and_back() -> void:
	var world := _world()
	var first_enemy := world.enemies[0]
	var corpse_count := world.corpses.size()
	# Step down into the door: the outdoors joins the dungeon in one map.
	world.go_to_exit()
	world.has_move_target = true
	world.move_target = Vector2(world.player.x, world.player.y - 200.0)
	for _i: int in 120:
		world.update(1.0 / 60.0)
		if world.joined():
			break
	check(world.joined(), "the outdoors joined in")
	check(world.hero_zone() == DungeonMap.ZONE_OUTDOORS, "walked outdoors")
	check(world.player.y < world.map.arrival.y + 1.0, "came out just past the cave door")
	check(world.enemies.has(first_enemy), "the dungeon's enemies are still there")
	eq(world.map.zone_at(floori(first_enemy.x / GridPhysics.TILE), floori(first_enemy.y / GridPhysics.TILE)), DungeonMap.ZONE_DUNGEON, "still inside")
	check(world.map.zone_floor(DungeonMap.ZONE_OUTDOORS).size() > 0, "outdoor floor")
	var outside := 0
	for e: Actors.Enemy in world.enemies:
		if world.map.zone_at(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE)) == DungeonMap.ZONE_OUTDOORS:
			outside += 1
	check(outside > 0, "the outdoors has its own enemies")
	eq(world.corpses.size(), corpse_count, "nothing reset")
	var map := world.map
	world.has_move_target = false
	world.travel()
	check(world.map == map, "same map inside")
	eq(world.hero_zone(), DungeonMap.ZONE_DUNGEON, "back inside")


func test_the_way_out_walks_straight_into_the_outdoors() -> void:
	var world := _world()
	world.travel()
	world.clear_enemies()
	var m := world.map
	# From the dungeon's start to the outdoors' arrival on foot, through the cave mouth.
	var start := Vector2i(m.start_x, m.start_y)
	var goal := Vector2i(floori(m.arrival.x / GridPhysics.TILE), floori(m.arrival.y / GridPhysics.TILE))
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty() and not seen.has(goal):
		var c: Vector2i = queue.pop_front()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not seen.has(n) and not m.is_solid(n.x, n.y):
				seen[n] = true
				queue.append(n)
	check(seen.has(goal), "walkable from the dungeon to the outdoors")
	eq(m.zone_at(start.x, start.y), DungeonMap.ZONE_DUNGEON, "start inside")
	eq(m.zone_at(goal.x, goal.y), DungeonMap.ZONE_OUTDOORS, "arrival outside")


func test_placeholder_matches_the_joined_world() -> void:
	var def := _def()
	var d := DungeonMap.generate(SIZE, SIZE, 5, 0.35, true, true)
	var l := Overworld.layout(Vector2i(SIZE, SIZE), Vector2i(160, 128))
	var early := Overworld.placeholder(d, l)
	var full := Overworld.merge(d, Terrain.generate(def, 160, 128, 6), l)
	eq(Vector2i(early.width, early.height), Vector2i(full.width, full.height), "same size")
	eq(Vector2i(early.start_x, early.start_y), Vector2i(full.start_x, full.start_y), "same start")
	eq(early.boss_room, full.boss_room, "same boss room")
	for i: int in early.floor_cells():
		if full.is_solid(i % full.width, i / full.width) or full.zone[i] != DungeonMap.ZONE_DUNGEON:
			failures.append("dungeon floor %d differs" % i)
			return
	eq(full.zone_floor(DungeonMap.ZONE_DUNGEON).size(), early.floor_cells().size() + 2, "same dungeon floor, plus the way out through its bottom wall")


func test_the_mountain_covers_the_dungeon_from_outside() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	# A roofed dungeon wall: casts no shadow seen from outside, blocks from inside.
	var wall := -1
	for i: int in m.width * m.height:
		if m.roof[i] == 1 and m._solid[i] == 1 and m.touches_floor(i % m.width, i / m.width):
			wall = i
			break
	check(wall >= 0, "found a dungeon wall")
	world.update_sight()
	eq(world.hero_zone(), DungeonMap.ZONE_OUTDOORS, "outside")
	check(not world.sight.blocks_at(wall % m.width, wall / m.width), "no shadow from outside")
	world.travel()
	world.update_sight()
	check(world.sight.blocks_at(wall % m.width, wall / m.width), "a wall from inside")
	var mouth := 0
	for i: int in m.width * m.height:
		if m.zone[i] == DungeonMap.ZONE_DUNGEON and m.roof[i] == 0:
			mouth += 1
	check(mouth > 0 and mouth <= 2 * (Overworld.MOUTH + 1), "only the cave mouth shows (%d cells)" % mouth)


func test_dungeon_walls_hide_from_the_outdoors() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	var wall := Vector2i(m.start_x, m.start_y)
	while not m.is_solid(wall.x, wall.y):
		wall.x += 1
	check(Sight.blocks(m, wall.x, wall.y, 0, 3), "a dungeon wall blocks sight")


func test_the_dungeon_keeps_its_bottom_wall() -> void:
	var world := _world()
	world.travel()
	world.travel()
	var m := world.map
	var at := world.dungeon_at
	world.update_sight()
	eq(world.hero_zone(), DungeonMap.ZONE_DUNGEON, "inside")
	var open := 0
	for x: int in range(at.x, at.x + world.dungeon.width):
		eq(m.zone_at(x, at.y), DungeonMap.ZONE_DUNGEON, "bottom row is dungeon")
		if not m.is_solid(x, at.y):
			open += 1
		elif m.touches_floor(x, at.y) and not world.sight.blocks_at(x, at.y):
			failures.append("bottom wall at %d lets sight through" % x)
			return
	eq(open, 2, "only the way out crosses it")


func test_the_mountain_steps_up_over_the_dungeon() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	var l := world.world_layout()
	var face := m.terrain.role("face")
	eq(m.cover_ground.size(), m.width * m.height, "cover for every cell")
	var door_x := l.dungeon_at.x + world.dungeon.width / 2
	for x: int in m.width:
		if m.cover_ground[(l.door_row - 1) * m.width + x] != DungeonMap.NO_COVER:
			failures.append("the outdoors stays open at %d" % x)
			return
		var last := 0
		for y: int in range(l.door_row + 1, m.height):
			var t: int = m.cover_tiers[y * m.width + x]
			if m.cover_ground[y * m.width + x] == DungeonMap.NO_COVER or t < last:
				failures.append("mountain dips at %d,%d" % [x, y])
				return
			last = t
	for dx: int in [-1, 0]:
		for r: int in range(1, m.terrain.mountain_foot_rows + 1):
			eq(int(m.cover_ground[(l.door_row + r) * m.width + door_x + dx]), face, "rock face over the cave mouth")
	var top: int = m.cover_tiers[(m.height - 1) * m.width + door_x]
	check(top > m.cover_tiers[(l.door_row + 1) * m.width + door_x], "it rises")
	check(Overworld.surface(m).is_solid(door_x, l.door_row + 1), "the mountain covers the way in")


func test_no_ledge_hop_into_the_mountain() -> void:
	var world := _world()
	world.travel()
	world.clear_enemies()
	var m := world.map
	var l := world.world_layout()
	var x := l.dungeon_at.x + world.dungeon.width / 2 + 6
	var low: int = m.tiers[l.door_row * m.width + x - 6]
	# A raised platform against the mountain's foot, with dungeon floor just behind the rock.
	var plat := (l.door_row - 1) * m.width + x
	m.ground[plat] = m.terrain.role("land")
	m.tiers[plat] = low + 1
	m._solid[plat] = 0
	m.ground[l.door_row * m.width + x] = m.terrain.role("face")
	m._solid[l.door_row * m.width + x] = 1
	var inside := (l.door_row + 2) * m.width + x
	m._solid[inside] = 0
	m.ground[inside] = m.terrain.role("land")
	m.tiers[inside] = low
	eq(m.zone[inside], DungeonMap.ZONE_DUNGEON, "behind the rock is the dungeon")
	var at := Vector2((x + 0.5) * GridPhysics.TILE, (l.door_row - 0.5) * GridPhysics.TILE)
	eq(world.ledge_drop(at.x, at.y, Vector2(0, 90)), Vector2.INF, "no hopping through the mountain into the dungeon")


func test_no_outdoors_without_a_maker() -> void:
	var world := GameWorld.new(DungeonMap.generate(SIZE, SIZE, 9, 0.35, true, true), defaults(), [], 9)
	world.travel()
	check(not world.map.outdoor, "door does nothing")


func test_ground_slows_the_hero() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	var sand := Vector2.ZERO
	for i: int in m.floor_cells():
		if m.grounds[m.ground[i]].id == "sand":
			sand = Vector2((i % m.width + 0.5) * GridPhysics.TILE, (i / m.width + 0.5) * GridPhysics.TILE)
			break
	var t := defaults()
	t.slope_speed = 0.0
	var flat := GameWorld.new(m, t, [], 1)
	near(flat.ground_speed(sand.x, sand.y, Vector2.RIGHT), 0.85, 0.001, "sand speed from data")
	t.ground_speeds = false
	near(flat.ground_speed(sand.x, sand.y, Vector2.RIGHT), 1.0, 0.001, "toggle off")


func test_only_slippery_ground_slides_you_downhill() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	var sliding := 0
	for i: int in m.floor_cells():
		var at := Vector2((i % m.width + 0.5) * GridPhysics.TILE, (i / m.width + 0.5) * GridPhysics.TILE)
		var g := m.grounds[m.ground[i]]
		var drift := world.slope_drift(at.x, at.y)
		if g.slide <= 0.0:
			if drift != Vector2.ZERO:
				failures.append("%s slid the hero" % g.id)
				return
		elif drift.length() > 0.0:
			sliding += 1
	check(sliding > 0, "mud on a slope slides you")


## A cliff face with open ground one level up north of it and one level down south of it.
func _find_ledge(m: DungeonMap) -> Vector2i:
	for y: int in range(3, SIZE - 4):
		for x: int in range(3, SIZE - 3):
			var g := m.ground_at(x, y)
			if g.id != "cliff_face":
				continue
			var up := m.ground_at(x, y + 1)
			var down := m.ground_at(x, y - 1)
			if up.walkable and down.walkable and not up.id.begins_with("ramp") and not down.id.begins_with("ramp") and m.tiers[(y + 1) * SIZE + x] == m.tiers[(y - 1) * SIZE + x] + 1:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_hop_down_small_cliffs_but_never_up() -> void:
	var world := _world()
	world.travel()
	var m := world.map
	var ledge := _find_ledge(m)
	check(ledge.x >= 0, "map has a one-level cliff face")
	if ledge.x < 0:
		return
	var above := Vector2((ledge.x + 0.5) * GridPhysics.TILE, (ledge.y + 1.5) * GridPhysics.TILE)
	var below := Vector2((ledge.x + 0.5) * GridPhysics.TILE, (ledge.y - 0.5) * GridPhysics.TILE)
	check(world.ledge_drop(above.x, above.y, Vector2(0, -90)) != Vector2.INF, "can hop down from above")
	eq(world.ledge_drop(below.x, below.y, Vector2(0, 90)), Vector2.INF, "can't hop up from below")
	# Push against it from above until the hop lands below.
	world.clear_enemies()
	world.player.x = above.x
	world.player.y = above.y
	world.has_move_target = true
	world.move_target = Vector2(above.x, above.y - 200.0)
	var hopped := false
	for _i: int in 90:
		world.update(1.0 / 60.0)
		hopped = hopped or world.hop_height() > 0.0
	check(hopped, "the hero hopped")
	check(world.player.y < (ledge.y) * GridPhysics.TILE, "landed below the cliff (y %f)" % world.player.y)


func test_hills_rise_in_half_steps_with_banks_between() -> void:
	var m := _map(42)
	var raised := 0
	var banks := 0
	for ty: int in SIZE:
		for tx: int in SIZE:
			var i := ty * SIZE + tx
			raised += m.rise[i]
			banks += m.banks[i]
			if m.banks[i] == 1:
				check(m.bank_slope(tx, ty) != Vector2.ZERO, "a bank slopes")
				check(m.ground_at(tx, ty).walkable, "banks are walkable")
			else:
				check(m.bank_slope(tx, ty) == Vector2.ZERO, "flat off the banks")
			if m.rise[i] == 0:
				continue
			for d: Vector2i in Terrain.N8:
				var j := (ty + d.y) * SIZE + tx + d.x
				var g := m.ground_at(tx + d.x, ty + d.y)
				if m.tiers[j] == m.tiers[i] and m.rise[j] == 0 and g.walkable and not g.wade and g.layer >= 0 and m.banks[j] == 0:
					failures.append("raised land at %d,%d meets flat land without a bank" % [tx, ty])
					return
	check(raised > 0 and banks > 0, "some land is raised (%d) with banks (%d)" % [raised, banks])


func test_only_banks_slow_you_uphill_with_hill_pieces() -> void:
	var t := defaults()
	t.ground_speeds = false
	t.hill_pieces = true
	var world := _world(t)
	world.travel()
	var m := world.map
	var checked := false
	for i: int in m.floor_cells():
		var tx := i % m.width
		var ty := i / m.width
		var at := Vector2((tx + 0.5) * GridPhysics.TILE, (ty + 0.5) * GridPhysics.TILE)
		var up := m.bank_slope(tx, ty)
		if up == Vector2.ZERO:
			eq(world.ground_speed(at.x, at.y, Vector2.RIGHT), 1.0, "flat ground keeps its pace")
			continue
		check(world.ground_speed(at.x, at.y, up) < 1.0, "slower climbing a bank")
		check(world.ground_speed(at.x, at.y, -up) > 1.0, "faster going down it")
		checked = true
		break
	check(checked, "found a bank")
