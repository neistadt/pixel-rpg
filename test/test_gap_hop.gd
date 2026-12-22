extends TestCase
## Hopping over gaps one tile wide: deep water and clefts between ledges.

const DT := 1.0 / 60.0
const T := 16.0
const N := 12


## Grass on level 1 with a gap of [param ids] (one ground per column from column 5) on level
## [param gap_tier], and [param far_tier] behind it.
func _world(ids: Array[String], gap_tier: int, far_tier: int = 1) -> GameWorld:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var solid := PackedByteArray()
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	for y: int in N:
		for x: int in N:
			var id := "grass"
			var tier := 1 if x < 5 else far_tier
			if x == 0 or y == 0 or x == N - 1 or y == N - 1:
				id = "cliff_top"
			elif x >= 5 and x < 5 + ids.size():
				id = ids[x - 5]
				tier = gap_tier
			var i := def.ground_index(id)
			ground.append(i)
			solid.append(0 if def.grounds[i].walkable else 1)
			tiers.append(tier)
	var map := DungeonMap.new(N, N, solid, 3, 6)
	map.outdoor = true
	map.grounds = def.grounds
	map.ground = ground
	map.tiers = tiers
	map.terrain = def
	var t := defaults()
	t.enemy_count = 0
	t.gap_hop = true
	var no_defs: Array[EnemyDef] = []
	return GameWorld.new(map, t, no_defs, 1)


## Walks [param dir] for a while; true if the hero was ever in the water.
func _walk(world: GameWorld, dir: Vector2, seconds: float = 1.5) -> bool:
	var swam := false
	for _i: int in roundi(seconds / DT):
		world.has_move_target = true
		world.move_target = Vector2(world.player.x, world.player.y) + dir * 200.0
		world.update(DT)
		swam = swam or world.swim.active
	return swam


func test_hops_over_one_tile_of_deep_water_and_back() -> void:
	var world := _world(["deep_water"], 1)
	check(not _walk(world, Vector2.RIGHT), "never in the water")
	check(world.player.x > 6.0 * T, "on the far side (x %f)" % world.player.x)
	check(not _walk(world, Vector2.LEFT), "nor on the way back")
	check(world.player.x < 5.0 * T, "back again (x %f)" % world.player.x)


func test_out_of_breath_still_hops_over_water() -> void:
	var world := _world(["deep_water"], 1)
	world.stamina.value = 0.0
	world.stamina.tired = true
	check(not _walk(world, Vector2.RIGHT, 1.8), "never in the water")
	check(world.player.x > 6.0 * T, "across (x %f)" % world.player.x)


func test_hops_over_a_cleft_between_ledges() -> void:
	var world := _world(["cliff_top"], 0)
	_walk(world, Vector2.RIGHT)
	check(world.player.x > 6.0 * T, "across (x %f)" % world.player.x)


func test_wider_water_is_still_for_swimming() -> void:
	var world := _world(["deep_water", "deep_water"], 1)
	check(_walk(world, Vector2.RIGHT, 1.0), "jumped in")


func test_no_hop_over_walls_or_up_or_when_off() -> void:
	var right := Vector2(90, 0)
	var at := Vector2(4.5, 6.5) * T
	eq(_world(["cliff_top"], 1).gap_landing(at.x, at.y, right), Vector2.INF, "rock as high as the hero is a wall")
	eq(_world(["cliff_top"], 0, 2).gap_landing(at.x, at.y, right), Vector2.INF, "not up")
	eq(_world(["cliff_top", "cliff_top"], 0).gap_landing(at.x, at.y, right), Vector2.INF, "too wide")
	var world := _world(["deep_water"], 1)
	check(world.gap_landing(at.x, at.y, right) != Vector2.INF, "one tile of water is hopped")
	world.tuning().gap_hop = false
	eq(world.gap_landing(at.x, at.y, right), Vector2.INF, "toggle off")
	check(_walk(world, Vector2.RIGHT), "and the hero swims instead")
