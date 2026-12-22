extends TestCase
## Dungeons with several floors: how they are built, walking the stairs, and what each floor
## holds.

const SEEDS: Array[int] = [1, 2, 3, 7, 11, 42]


func test_every_floor_is_reachable_and_the_boss_is_at_the_bottom() -> void:
	for seed_value: int in SEEDS:
		for floors: int in [2, 4]:
			var map := _dungeon(seed_value, floors)
			eq(map.floors.size(), floors, "floors")
			var reached := _reach(map)
			for i: int in map.floor_cells():
				if not reached.has(i):
					check(false, "seed %d: cell %d,%d unreachable" % [seed_value, i % map.width, i / map.width])
					break
			eq(map.depth_at(map.boss_room.position.y), floors - 1, "boss on the deepest floor")
			eq(map.depth_at(map.exit_cells[0] / map.width), 0, "way out on the ground floor")
			var down: Dictionary = {}
			for s: Stairwell in map.stairs:
				down[s.depth] = int(down.get(s.depth, 0)) + 1
			for k: int in floors - 1:
				check(int(down.get(k, 0)) >= 1 and int(down[k]) <= 3, "1 to 3 stairs down from floor %d" % k)


func test_same_seed_same_floors_and_one_floor_is_the_old_dungeon() -> void:
	eq(_dungeon(5, 3)._solid, _dungeon(5, 3)._solid, "same seed")
	eq(_dungeon(5, 1)._solid, DungeonMap.generate(96, 96, 5, 0.35, true, true)._solid, "one floor")


func test_harder_dungeons_go_deeper() -> void:
	var def := _def()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var last := 0
	for difficulty: int in range(1, def.difficulties.size() + 1):
		var r := def.difficulties[difficulty - 1]
		check(r.x >= last, "never shallower than the easier one")
		last = r.x
		for _i: int in 20:
			var n := def.floors_for(difficulty, rng)
			check(n >= r.x and n <= r.y, "within its range")
	eq(def.floors_for(1, rng), 1, "the easiest is one floor")


func test_both_ends_of_a_stairwell_look_the_same_and_hide_from_the_middle() -> void:
	var map := _dungeon(7, 3)
	for s: Stairwell in map.stairs:
		for y: int in range(1, Stairwell.SIZE.y - 1):
			for x: int in Stairwell.SIZE.x:
				eq(map.is_solid(s.upper.x + x, s.upper.y + y), map.is_solid(s.lower.x + x, s.lower.y + y), "same cell on both floors")
		for on_lower: bool in [false, true]:
			var middle := s.rect(on_lower).position + Stairwell.SIZE / 2
			for dx: int in [-1, 0]:
				for y: int in [Stairwell.LANDING_ROW, Stairwell.LANDING_ROW + 1]:
					var sight := Sight.new()
					sight.look(map, Vector2i(middle.x + dx, s.rect(on_lower).position.y + y), 14)
					for cell: Vector2i in s.opening(on_lower):
						check(not sight.sees(cell.x, cell.y), "the way out is around the corner")


func test_walking_the_stairs_changes_floors_without_a_jump() -> void:
	var world := _world(7, 3)
	var s := world.map.stairs[0]
	_put(world, s.outside(false))
	world.update(1.0 / 120.0)
	world.cues.clear()
	eq(world.hero_depth(), 0, "starts upstairs")
	var slime := world.def_by_id("slime")
	var follower := Actors.Enemy.new(slime, 0, 0)
	world.enemies.append(follower)
	var stops := _path(s)
	for k: int in stops.size() - 1:
		for step: int in 40:
			var before := Vector2(world.player.x, world.player.y) - world.camera
			var cell := stops[k].lerp(stops[k + 1], (step + 1) / 40.0)
			var base := Vector2(s.rect(world.hero_depth() == 1).position)
			_place(world, (base + cell) * GridPhysics.TILE)
			follower.x = world.player.x
			follower.y = world.player.y
			var moved := (Vector2(world.player.x, world.player.y) - world.camera) - before
			Stairwell.update(world)
			var after := (Vector2(world.player.x, world.player.y) - world.camera) - before
			near((after - moved).length(), 0.0, 0.01, "the camera comes along")
			eq(Vector2(follower.x, follower.y), Vector2(world.player.x, world.player.y), "an enemy at your heels follows")
			check(not world.map.is_solid(floori(world.player.x / 16.0), floori(world.player.y / 16.0)), "always on open ground")
	eq(world.hero_depth(), 1, "one floor down")
	world.update(1.0 / 120.0)
	eq(world.cues, ["area:dungeon/1"] as Array[String], "announces B1")
	world.update_sight()
	check(world.chart.entered.has(DungeonMap.ZONE_DUNGEON + 1), "B1 is on the map")
	# Dying on B1 puts you back at these stairs.
	eq(world.respawn.entrance(world.map, 1), s.outside(true), "came in here")


func test_walking_back_up_returns_to_the_ground_floor() -> void:
	var world := _world(11, 2)
	var s := world.map.stairs[0]
	var middle := (Vector2(s.lower) + Vector2(Stairwell.SIZE) / 2.0) * GridPhysics.TILE
	var up := Vector2.RIGHT if s.flip else Vector2.LEFT
	_put(world, middle)
	Stairwell.update(world)
	eq(world.hero_depth(), 1, "standing on the line changes nothing")
	_put(world, middle + up * 6.0)
	Stairwell.update(world)
	eq(world.hero_depth(), 0, "up")
	_put(world, Vector2(world.player.x, world.player.y) - up * 6.0)
	Stairwell.update(world)
	eq(world.hero_depth(), 0, "back on the line: still up")


func test_floors_hold_their_own_enemies_and_get_harder() -> void:
	var t := defaults()
	t.swarm_chance_factor = 0.0
	var world := GameWorld.new(_dungeon(3, 4), t, _defs(), 3)
	var count: Dictionary = {}
	for e: Actors.Enemy in world.enemies:
		var z := world.map.zone_at(floori(e.x / 16.0), floori(e.y / 16.0))
		count[z] = int(count.get(z, 0)) + 1
	for z: int in world.map.zones():
		check(absi(int(count.get(z, 0)) - world.enemy_quota(z)) <= 1, "zone %d has its enemies" % z)
	check(world.enemy_quota(DungeonMap.ZONE_DUNGEON + 3) > world.enemy_quota(DungeonMap.ZONE_DUNGEON + 1), "more farther down")
	var hp: Array[float] = [0.0, 0.0]
	for k: int in 2:
		for _i: int in 2000:
			hp[k] += world._pick_def(k * 1.05).hp / 2000.0
	check(hp[1] > hp[0] + 0.5, "tougher ones farther down (%f, %f)" % [hp[0], hp[1]])
	for e: Actors.Enemy in world.enemies:
		if world.map.depth_at(floori(e.y / 16.0)) != 0:
			check(not world.awake(e), "other floors wait")


func test_dying_below_returns_to_the_stairs_or_the_start() -> void:
	for stay: bool in [true, false]:
		var world := _world(7, 3)
		world.tuning().respawn_on_floor = stay
		var s := world.map.stairs[world.map.stairs.size() - 1]
		_put(world, s.outside(true))
		world.respawn.arrived(s.depth + 1, s.outside(true))
		world.respawn.revive(world)
		eq(world.hero_depth(), s.depth + 1 if stay else 0, "respawn")
		check(not GridPhysics.overlaps(world.map, world.player.x, world.player.y, world.player.radius, world.player.radius), "on open floor")


func test_the_whole_world_keeps_the_floors() -> void:
	var world := _world(7, 3)
	var def := TerrainDef.parse(asset("content/terrain.json"))
	world.outdoor_maker = func(s: int, w: int, h: int) -> DungeonMap: return Terrain.generate(def, w, h, s)
	var s := world.map.stairs[0]
	_put(world, s.outside(true))
	var before := Vector2(world.player.x, world.player.y)
	world.travel()
	eq(world.hero_zone(), DungeonMap.ZONE_OUTDOORS, "out the door from any floor")
	var map := world.map
	eq(map.zones(), [0, 1, 2, 3] as Array[int], "outdoors and three floors")
	var at := before + Vector2(world.dungeon_at) * GridPhysics.TILE
	eq(map.zone_at(floori(at.x / 16.0), floori(at.y / 16.0)), DungeonMap.ZONE_DUNGEON + 1, "B1 moved along")
	eq(map.stairs[0].outside(true), at, "and its stairs")
	eq(Overworld.surface(map).height, map.ground_rows(), "no floors under the sky")
	for z: int in [1, 2, 3]:
		check(map.zone_borders().has(z), "every floor has an outline")
	for i: int in map.width * map.height:
		if map.zone[i] == DungeonMap.ZONE_OUTDOORS and i / map.width >= map.ground_rows():
			check(false, "no outdoors down there")
			break
	# Each floor is mapped right under the ground floor.
	for f: DungeonMap.Floor in map.floors:
		check(map.floors[0].rect.encloses(Rect2i(f.rect.position + map.plan_shift(f.depth), f.rect.size)), "floor %d under the ground floor" % f.depth)


func test_no_torch_near_the_stairs_but_the_pair_over_the_landing() -> void:
	var map := _dungeon(7, 3)
	var torches := Torches.place(map, 7)
	for s: Stairwell in map.stairs:
		for on_lower: bool in [false, true]:
			var near_by := torches.filter(func(t: Vector2i) -> bool: return s.rect(on_lower).has_point(t))
			eq(near_by, [s.torch(on_lower)], "one torch")
			check(Torches.is_wall_face(map, s.torch(on_lower).x, s.torch(on_lower).y), "on a wall over the landing")


func test_moments_name_the_floors() -> void:
	var c := Cinematic.new(asset("ui/moments.json"), PixelAssets.parse_font(asset("ui/font5x7.json")), Color.BLACK)
	c.start("area:dungeon")
	eq([c.text, c.subtitle], ["The Dungeon", "Ground floor"], "ground floor")
	c.start("area:dungeon/2")
	eq([c.text, c.subtitle], ["The Dungeon", "B2"], "second floor down")
	c.start("area:outdoors")
	eq(c.subtitle, "", "no floors outdoors")
	c.free()


## Through the stairwell from the upper opening to the lower one, in cells from its corner.
func _path(s: Stairwell) -> Array[Vector2]:
	var a := 8.0 if s.flip else 2.0
	var b := 2.0 if s.flip else 8.0
	return [Vector2(a, 11.5), Vector2(a, 6.0), Vector2(b, 6.0), Vector2(b, 0.5)]


## Moves the hero without moving the camera.
func _place(world: GameWorld, at: Vector2) -> void:
	world.player.x = at.x
	world.player.y = at.y


func _put(world: GameWorld, at: Vector2) -> void:
	_place(world, at)
	world.camera = at


## Every cell the hero can walk to from the start, stairs included.
func _reach(map: DungeonMap) -> Dictionary:
	var links: Dictionary = {}
	for s: Stairwell in map.stairs:
		for at: Vector2i in Stairwell.steps(s.flip):
			var up := s.upper + at
			var down := s.lower + at
			links[up.y * map.width + up.x] = down.y * map.width + down.x
			links[down.y * map.width + down.x] = up.y * map.width + up.x
	var start := map.start_y * map.width + map.start_x
	var reached: Dictionary = {start: true}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var i: int = queue.pop_back()
		for n: int in [i + 1, i - 1, i + map.width, i - map.width, int(links.get(i, i))]:
			if n >= 0 and n < map._solid.size() and map._solid[n] == 0 and not reached.has(n):
				reached[n] = true
				queue.append(n)
	return reached


func _dungeon(seed_value: int, floors: int) -> DungeonMap:
	return DungeonBuilder.build(_def(), 96, floors, 3, seed_value)


func _def() -> DungeonDef:
	return DungeonDef.parse_all(asset("content/dungeons.json"))[0]


func _world(seed_value: int, floors: int) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	return GameWorld.new(_dungeon(seed_value, floors), t, _defs(), seed_value)


func _defs() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/enemies.json"))


func test_every_stairs_look_has_a_picture_of_both_flights() -> void:
	for style: String in [_def().stairs_look, "carpet"]:
		var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/stairs/%s.json" % style))
		check(sprite != null, "%s: %s" % [style, PixelAssets.last_error])
		if sprite != null:
			check(sprite.width == 4 * GridPhysics.TILE and sprite.height == Stairwell.FLIGHT * GridPhysics.TILE, "%s covers both flights" % style)
