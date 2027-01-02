extends TestCase
## Bridges are walked onto at their ends only; from up there one can hop off their sides, and swim under them (David, Jan 2).

const DT := 1.0 / 60.0
const T := 16.0
const N := 24
## The bridge: columns 9 to 11, its ends at rows 6 and 15, over the river in rows 8 to 13 (the outer ones shallow).
const WEST := 9
const EAST := 11

var _def: WorldDef = WorldDef.parse(asset("content/world.json"))
var _terrain: TerrainDef = TerrainDef.parse(asset("content/terrain.json"))


## [param fallen]: its middle (rows 10 and 11) has fallen in, over a ford.
func _river(at: Vector2, fallen: bool = false) -> GameWorld:
	var solid := PackedByteArray()
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	var decks := PackedByteArray()
	for y: int in N:
		for x: int in N:
			var wet := y >= 8 and y <= 13
			var id := "grass"
			var deck := 0
			if x == 0 or y == 0 or x == N - 1 or y == N - 1:
				id = "cliff_top"
			elif wet:
				id = "shallow_water" if y == 8 or y == 13 else "deep_water"
			if x >= WEST and x <= EAST and y >= 6 and y <= 15:
				deck = DungeonMap.DECK_NS
				if fallen and (y == 10 or y == 11):
					id = "shallow_water"
					deck |= DungeonMap.DECK_GAP
				else:
					id = "bridge_ns"
					deck |= DungeonMap.DECK_WET if wet else 0
			var i := _terrain.ground_index(id)
			ground.append(i)
			solid.append(0 if _terrain.grounds[i].walkable else 1)
			tiers.append(1)
			decks.append(deck)
	var map := DungeonMap.new(N, N, solid, 6, 10)
	map.outdoor = true
	map.grounds = _terrain.grounds
	map.ground = ground
	map.tiers = tiers
	map.terrain = _terrain
	map.decks = decks
	var t := defaults()
	t.enemy_count = 0
	t.swimming = true
	t.ledge_hop = true
	var no_defs: Array[EnemyDef] = []
	var w := GameWorld.new(map, t, no_defs, 1)
	w.player.x = (at.x + 0.5) * T
	w.player.y = (at.y + 0.5) * T
	return w


func _steer(w: GameWorld, dir: Vector2, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.has_move_target = dir != Vector2.ZERO
		w.move_target = Vector2(w.player.x, w.player.y) + dir * 200.0
		w.update(DT)


func _cell(w: GameWorld) -> Vector2i:
	return Vector2i(floori(w.player.x / T), floori(w.player.y / T))


func test_one_walks_over_it_from_end_to_end() -> void:
	var w := _river(Vector2(10, 3))
	_steer(w, Vector2.DOWN, 3.5)
	check(_cell(w).y > 15 and _cell(w).x == 10, "across: %s" % _cell(w))
	check(not w.swim.active, "dry")


func test_nobody_gets_onto_it_from_the_side() -> void:
	for row: int in [6, 7, 14, 15]:
		var w := _river(Vector2(6, row))
		_steer(w, Vector2.RIGHT, 1.5)
		eq(_cell(w), Vector2i(WEST - 1, row), "the side stops them")
	var map := _river(Vector2(6, 7)).map
	var r := GridPhysics.move(map, 7.5 * T, 7.5 * T, 5.0, 5.0, 60.0, 0.0)
	check(r.hit_x and r.x < WEST * T, "animals and monsters as well")


func test_one_hops_off_its_side_onto_land() -> void:
	var w := _river(Vector2(EAST, 7))
	_steer(w, Vector2.RIGHT, 1.0)
	check(_cell(w).x > EAST, "off it: %s" % _cell(w))
	_steer(w, Vector2.LEFT, 1.5)
	eq(_cell(w).x, EAST + 1, "and not back up")


func test_one_hops_off_its_side_into_the_water_and_swims_back_under_it() -> void:
	var w := _river(Vector2(EAST, 10))
	_steer(w, Vector2.RIGHT, 0.9)
	check(w.swim.active and _cell(w).x > EAST, "in the water: %s" % _cell(w))
	var under := false
	for _i: int in 30:
		_steer(w, Vector2.LEFT, 0.1)
		if w.is_under_bridge():
			under = true
			check(w.swim.active, "never up on it")
			check(not w._hurt_player(1), "nothing reaches them from up there")
	check(under, "it went over their head")
	check(w.swim.active and _cell(w).x < WEST, "out on the other side: %s" % _cell(w))


func test_one_ducks_under_it_from_where_one_can_stand() -> void:
	var w := _river(Vector2(EAST + 1, 8))
	_steer(w, Vector2.LEFT, 3.0)
	check(_cell(w).x < WEST, "through: %s" % _cell(w))
	eq(_cell(w).y, 8, "straight on")
	check(not w.swim.active, "on their feet again")


func test_where_it_has_fallen_in_one_gets_over_through_the_ford() -> void:
	var w := _river(Vector2(10, 3), true)
	_steer(w, Vector2.DOWN, 5.0)
	check(_cell(w).y > 15, "down into the ford and up the other end: %s" % _cell(w))
	check(not w.map.has_rail(Vector2i(8, 10), Vector2i(9, 10)), "the ford has no sides")


func test_nobody_stands_astride_its_side() -> void:
	var w := _river(Vector2(10, 10))
	check(GridPhysics.overlaps(w.map, WEST * T, 10.5 * T, 5.0, 5.0), "neither walking")
	check(not GridPhysics.overlaps(w.map, WEST * T, 10.5 * T, 5.0, 5.0, true, true), "but swimming one can be half under it")


func test_who_follows_the_hero_goes_under_it_from_the_water_only() -> void:
	var map := _river(Vector2(10, 3)).map
	check(Rescue.is_in_river(map, Vector2i(8, 10)), "from beside it")
	check(not Rescue.is_in_river(map, Vector2i(10, 5)), "not from its end")
	check(not Rescue.is_in_river(_river(Vector2(10, 3), true).map, Vector2i(10, 10)), "nor from the ford where it has fallen in")


func test_a_saved_game_knows_who_was_under_a_bridge() -> void:
	var g := SavedGame.new()
	g.swims_under = true
	check(SavedGame.from_bytes(g.to_bytes()).swims_under, "kept")


## Cells joined by walking, wading and swimming (also under bridges, if there are [param rails]).
func _joined(map: DungeonMap, from: Vector2i, room: Rect2i, rails: bool) -> Dictionary[Vector2i, bool]:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var open: Array[Vector2i] = [from]
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for d: Vector2i in Terrain.N4:
			var to := c + d
			if seen.has(to) or not room.has_point(to) or (map.is_solid(to.x, to.y) and not map.is_swim(to.x, to.y)):
				continue
			if rails and map.has_rail(c, to):
				# Under it and out on the other side.
				while map.is_under_deck(to.x, to.y):
					to += d
				var out := map.ground_at(to.x, to.y)
				if to == c + d or map.is_deck(to.x, to.y) or out == null or seen.has(to) or not room.has_point(to) or not (out.wade or out.swim) or not map.ground_at(c.x, c.y).wade and not map.is_swim(c.x, c.y):
					continue
			seen[to] = true
			open.append(to)
	return seen


func test_no_bridge_shuts_anybody_in() -> void:
	for s: int in [1, 42]:
		var plan := WorldPlanner.plan(_def, WorldPlanner.Options.from_tuning(defaults()), s, "human")
		var store := LandStore.new(plan, _def, _terrain)
		for b: LandMaker.Bridge in store.bridges().slice(0, 12):
			var map := LandWindow.build(store, LandStream.corner_for(b.deck.get_center()))
			var whole := Rect2i(b.whole().position - map.origin, b.whole().size)
			var way := Vector2i(1, 0) if b.ew else Vector2i(0, 1)
			var end := whole.position + (Vector2i(0, 1) if b.ew else Vector2i(1, 0)) - way
			var room := Rect2i(0, 0, map.width, map.height).grow(-1)
			var before := _joined(map, end, room, false)
			var now := _joined(map, end, room, true)
			var lost := 0
			for c: Vector2i in before:
				lost += int(not now.has(c))
			check(before.size() > 200, "seed %d: %s starts on open land" % [s, b.deck])
			eq(lost, 0, "seed %d: places cut off by the bridge at %s" % [s, b.deck])
