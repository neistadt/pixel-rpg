extends TestCase
## Swimming: hopping into deep water, stamina by the weight of the gear, climbing out, and
## going under (back where you went in, with the health you had then).

const DT := 1.0 / 60.0
const T := 16.0


func _tuning() -> Tuning:
	var t := defaults()
	t.swimming = true
	t.swim_drain = 10.0
	t.swim_drain_per_kg = 1.0
	t.stamina_enabled = true
	t.enemy_count = 0
	return t


## A 20x20 outdoor map, grass with a lake (columns 8-12), and a pond one level down behind a
## rock rim (column 2 rock, column 3 water) reached from column 1.
func _lake(t: Tuning) -> GameWorld:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var n := 20
	var solid := PackedByteArray()
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	for y: int in n:
		for x: int in n:
			var id := "grass"
			if x == 0 or y == 0 or x == n - 1 or y == n - 1 or x == 2 or x == 4:
				id = "cliff_top"
			elif x == 3 or (x >= 8 and x <= 12):
				id = "deep_water"
			var i := def.ground_index(id)
			ground.append(i)
			solid.append(0 if def.grounds[i].walkable else 1)
			tiers.append(1 if x < 3 else 0)
	var map := DungeonMap.new(n, n, solid, 6, 10)
	map.outdoor = true
	map.grounds = def.grounds
	map.ground = ground
	map.tiers = tiers
	map.terrain = def
	var no_defs: Array[EnemyDef] = []
	return GameWorld.new(map, t, no_defs, 1)


func _steer(world: GameWorld, dir: Vector2, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.has_move_target = dir != Vector2.ZERO
		world.move_target = Vector2(world.player.x, world.player.y) + dir * 200.0
		world.update(DT)


func _swim_out(world: GameWorld) -> void:
	_steer(world, Vector2.RIGHT, 1.3)


func test_pushing_against_deep_water_hops_in() -> void:
	var world := _lake(_tuning())
	var hopped := false
	for _i: int in 70:
		_steer(world, Vector2.RIGHT, DT)
		hopped = hopped or world.hop_height() > 0.0
	check(hopped, "hopped like down a ledge")
	check(world.swim.active, "swimming")
	check(world.player.x > 8.0 * T, "in the lake")
	check(world.sounds.has("splash"), "a splash")
	check(world.stamina.value < 100.0, "costs stamina")


func test_sounds_in_the_water() -> void:
	var world := _lake(_tuning())
	_swim_out(world)
	world.sounds.clear()
	_steer(world, Vector2.UP, 1.0)
	check(world.sounds.count("stroke") >= 1 and world.sounds.count("strokeOther") >= 1, "each hand's strokes")
	check(world.sounds.size() <= 4, "not a constant noise (%d in a second)" % world.sounds.size())
	_steer(world, Vector2.ZERO, 0.3)
	world.sounds.clear()
	_steer(world, Vector2.ZERO, 1.6)
	check(world.sounds.has("lap") and not world.sounds.has("stroke"), "treading water just laps")
	world.sounds.clear()
	world.stamina.value = 0.01
	_steer(world, Vector2.ZERO, 0.1)
	eq(world.sounds[0], "bubble", "going under is bubbles from the start")
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	for id: String in ["splash", "stroke", "strokeOther", "lap", "waterOut", "bubble", "bubbleBig"]:
		check(defs.has(id), "sound " + id)


func test_turned_off_or_tired_stays_ashore() -> void:
	var t := _tuning()
	t.swimming = false
	var world := _lake(t)
	_swim_out(world)
	check(not world.swim.active and world.player.x < 8.0 * T, "water is a wall with the toggle off")
	t.swimming = true
	world.stamina.spend(200.0, t)
	t.stamina_regen_rate = 0.0
	_swim_out(world)
	check(not world.swim.active, "too out of breath to go in")


func test_swims_across_and_climbs_out() -> void:
	var world := _lake(_tuning())
	_steer(world, Vector2.RIGHT, 3.5)
	check(not world.swim.active, "out of the water")
	check(world.player.x > 13.0 * T, "on the far shore (x %f)" % world.player.x)
	check(not GridPhysics.overlaps(world.map, world.player.x, world.player.y, 5.0, 5.0), "not stuck in the shore")
	world.stamina.value = 50.0
	_steer(world, Vector2.ZERO, 2.0)
	check(world.stamina.value > 50.0, "gets their breath back on land")


func test_heavier_gear_tires_faster() -> void:
	var left: Array[float] = []
	for kg: float in [0.0, 15.0]:
		var world := _lake(_tuning())
		world.gear_weight = kg
		_swim_out(world)
		var before := world.stamina.value
		_steer(world, Vector2.ZERO, 1.0)
		left.append(before - world.stamina.value)
	near(left[0], 10.0, 0.2, "no gear: the plain cost")
	near(left[1], 25.0, 0.2, "15 kg: 1 more per kg")


func test_arrows_and_both_sets_count_as_weight() -> void:
	var gear := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))
	near(gear.weight(), 10.0, 0.001, "sword 3, shield 5, bow 2")
	gear.swap_set()
	near(gear.weight(), 10.0, 0.001, "the weapon not in use is carried too")
	gear.cycle_shield(-1)
	near(gear.weight(), 5.0, 0.001, "without the shield")
	var world := _lake(_tuning())
	world.gear_weight = gear.weight()
	world.arrow_weight = gear.arrow_weight()
	world.arrows_left = 20
	near(world.carried_weight(), 7.0, 0.001, "20 arrows weigh 2 kg")
	world.arrows_left = 0
	near(world.carried_weight(), 5.0, 0.001, "shot arrows are gone")
	gear.cycle_place(1, 1)
	near(gear.arrow_weight(), 0.0, 0.001, "no bow, no quiver")


func test_going_under_returns_to_the_shore_with_the_health_from_then() -> void:
	for hp_in_water: int in [1, 5]:
		var world := _lake(_tuning())
		world.player.hp = 3
		_steer(world, Vector2.RIGHT, 1.3)
		check(world.swim.active, "swimming")
		var entry := world.swim.entry
		check(entry.x < 8.0 * T, "remembers the shore")
		world.player.hp = hp_in_water
		world.stamina.value = 0.5
		_steer(world, Vector2.ZERO, 0.2)
		check(world.swim.drowning >= 0.0, "goes under")
		check(not world._hurt_player(1), "nothing hurts them meanwhile")
		_steer(world, Vector2.ZERO, 1.0)
		check(world.sounds.has("bubble") and world.sounds.has("bubbleBig"), "bubbles")
		_steer(world, Vector2.ZERO, 0.9)
		check(not world.swim.active, "no longer in the water")
		eq(world.player.hp, 3, "health from when they went in")
		near(Vector2(world.player.x, world.player.y).distance_to(entry), 0.0, 0.01, "where they went in")
		check(world.stamina.tired, "out of breath")


func test_no_fighting_in_the_water_and_dying_there_is_a_normal_death() -> void:
	var world := _lake(_tuning())
	_swim_out(world)
	check(world.swim.active, "swimming")
	world.press_attack()
	check(not world.player.holding, "no attack")
	check(not world.dash(Vector2.RIGHT, false), "no dash")
	check(not world.shield_blocks(world.player.aim), "no shield")
	world.player.hp = 1
	world.player.invulnerable = 0.0
	check(world._hurt_player(1), "can be killed")
	check(not world.swim.active, "respawned on land")
	eq(world.player.hp, Actors.Player.MAX_HP, "as after any death")


func test_down_a_small_cliff_into_water_and_back_up() -> void:
	var world := _lake(_tuning())
	world.player.x = 1.5 * T
	_steer(world, Vector2.RIGHT, 1.0)
	check(world.swim.active, "jumped off the rim into the pond")
	near(world.player.x, 3.5 * T, 4.0, "in the pond")
	_steer(world, Vector2.LEFT, 1.0)
	check(not world.swim.active and world.player.x < 2.0 * T, "climbed back up (x %f)" % world.player.x)


## David: never a place you can get into without a way out. Cells you can get to by walking,
## hopping down, swimming and climbing out all lead back to the start.
func test_water_never_traps_the_hero() -> void:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	for seed_value: int in [2, 3, 4, 7]:
		var m := Terrain.generate(def, 96, 96, seed_value)
		_check_no_traps(m, m.start_y * m.width + m.start_x, "seed %d" % seed_value)


func _check_no_traps(m: DungeonMap, start: int, label: String) -> void:
	var no_defs: Array[EnemyDef] = []
	var t := _tuning()
	var world := GameWorld.new(m, t, no_defs, 1)
	var back: Dictionary = {}
	var seen: Dictionary = {start: true}
	var queue: Array[int] = [start]
	var swims := 0
	while not queue.is_empty():
		var c: int = queue.pop_back()
		var x := c % m.width
		var y := c / m.width
		var at := (Vector2(x, y) + Vector2(0.5, 0.5)) * T
		var wet := m.is_swim(x, y)
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var nx := x + int(d.x)
			var ny := y + int(d.y)
			var to := -1
			if not m.is_solid(nx, ny) or (wet and m.is_swim(nx, ny)):
				to = ny * m.width + nx
			else:
				var land := Swimming.hop_spot(m, at, d * 90.0, 5.0, not wet)
				if land == Vector2.INF and not wet:
					land = world.ledge_drop(at.x, at.y, d * 90.0)
				if not wet:
					var over := world.gap_landing(at.x, at.y, d * 90.0)
					land = over if over != Vector2.INF else land
				if land != Vector2.INF:
					to = floori(land.y / T) * m.width + floori(land.x / T)
			if to < 0:
				continue
			if not back.has(to):
				back[to] = PackedInt32Array()
			var from: PackedInt32Array = back[to]
			from.append(c)
			back[to] = from
			if not seen.has(to):
				seen[to] = true
				queue.append(to)
				swims += 1 if m.is_swim(to % m.width, to / m.width) else 0
	var home: Dictionary = {start: true}
	queue = [start]
	while not queue.is_empty():
		var c: int = queue.pop_back()
		for from: int in back.get(c, PackedInt32Array()):
			if not home.has(from):
				home[from] = true
				queue.append(from)
	check(swims > 20, "%s has water to swim in (%d)" % [label, swims])
	eq(seen.size() - home.size(), 0, "%s: cells with no way back" % label)


