extends TestCase
## Trees and forests in the larger world: where they grow, that they never close off a way, and
## what they do to whoever walks or shoots there.

const S := LandChunk.SIZE
const T := GridPhysics.TILE

var _world: WorldDef = null
var _terrain: TerrainDef = null


func _store(seed_value: int) -> LandStore:
	_world = WorldDef.parse(asset("content/world.json"))
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	check(_world != null and _terrain != null, "data: " + PixelAssets.last_error)
	var o := WorldPlanner.Options.new()
	o.world_tiles = 768
	o.zone_tiles = 200
	return LandStore.new(WorldPlanner.plan(_world, o, seed_value), _world, _terrain)


func _forest(plan: WorldPlan) -> WorldPlan.Zone:
	for z: WorldPlan.Zone in plan.zones:
		if _world.lands[z.land].id == "forest":
			return z
	return null


## Open grass with one tree in the middle.
func _meadow(kind: String) -> DungeonMap:
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	var none := PackedByteArray()
	none.resize(21 * 21)
	var m := DungeonMap.new(21, 21, none.duplicate(), 10, 10)
	m.outdoor = true
	m.terrain = _terrain
	m.grounds = _terrain.grounds
	m.ground = none.duplicate()
	m.tiers = none.duplicate()
	var trees := none.duplicate()
	trees[10 * 21 + 10] = 1 + _terrain.tree_index(kind)
	Woods.lay(m, trees, [])
	return m


func test_data_names_things_that_exist() -> void:
	_store(1)
	for l: WorldDef.Land in _world.lands:
		if l.trees == null:
			continue
		for id: String in l.trees.ids:
			check(_terrain.tree_index(id) >= 0, "%s grows '%s'" % [l.id, id])
		for id: String in l.trees.grounds:
			check(_terrain.ground_index(id) >= 0, "%s: trees on '%s'" % [l.id, id])
	for t: TreeDef in _terrain.trees:
		for path: String in t.sprites:
			var sprite := PixelAssets.parse_sprite(asset(path))
			check(sprite != null and sprite.width <= TreeLook.REACH.x * T * 2 and sprite.height <= (TreeLook.REACH.y - 1) * T, path)
	for g: GroundDef in _terrain.grounds:
		check(g.on_map < WorldAtlas.WOODS, "the map has a number left for %s, and one for woods" % g.id)


func test_worlds_have_forests() -> void:
	for s: int in 3:
		var def := WorldDef.parse(asset("content/world.json"))
		var plan := WorldPlanner.plan(def, WorldPlanner.Options.new(), s)
		var forests := 0
		var land := def.lands[def.land_index("forest")]
		var nearest := WorldPlan.NO_ZONE
		for z: int in plan.zones.size():
			var it := plan.zones[z]
			forests += int(def.lands[it.land] == land)
			if z != plan.start_zone() and (def.lands[it.land] == land or land.from.has(def.lands[it.land].id)) and (nearest < 0 or it.distance < plan.zones[nearest].distance):
				nearest = z
		check(forests >= 1, "seed %d has a forest" % s)
		check(def.lands[plan.zones[plan.start_zone()].land] != land, "seed %d doesn't start in it" % s)
		eq(def.lands[plan.zones[nearest].land].id, "forest", "seed %d: one as near as can be" % s)
		var none := WorldPlanner.Options.new()
		none.forests = 0.0
		var bare := WorldPlanner.plan(def, none, s)
		check(bare.zones.all(func(z: WorldPlan.Zone) -> bool: return def.lands[z.land] != land), "seed %d: none if there are to be none" % s)
		check(bare.kind == plan.kind and bare.zone == plan.zone, "seed %d: the rest of the land stays the same" % s)


## The heart of it: whatever could be walked to without the trees still can.
func test_trees_never_close_off_a_way() -> void:
	for s: int in [42, 7]:
		var store := _store(s)
		var zone := _forest(store.plan)
		check(zone != null, "seed %d has a forest" % s)
		var map := LandWindow.build(store, LandStream.corner_for(store.plan.tile_of(zone.center)))
		var w := map.width
		var bare := map._solid.duplicate()
		var count := 0
		for i: int in bare.size():
			if map.trees[i] == 0:
				continue
			count += 1
			bare[i] = 0
			for d: Vector2i in Woods.AROUND if not _terrain.trees[map.trees[i] - 1].across else []:
				check(map._solid[i + d.y * w + d.x] == 0, "seed %d: open all around a tree" % s)
		check(count > 800, "seed %d: a forest has trees (%d)" % [s, count])
		var tried := 0
		var from := PackedByteArray()
		from.resize(w * w)
		for i: int in w * w:
			if map._solid[i] == 1 or from[i] == 1:
				continue
			var at := Vector2i(i % w, i / w)
			var with_trees := Terrain._reach(map._solid, w, w, at)
			var without := Terrain._reach(bare, w, w, at)
			var lost := 0
			for k: int in w * w:
				if with_trees[k] == 1:
					from[k] = 1
				elif without[k] == 1 and map.trees[k] == 0:
					lost += 1
			eq(lost, 0, "seed %d: all of it can still be walked to" % s)
			tried += 1
			if tried > 5:
				break


func test_a_forest_is_much_denser_than_a_plain() -> void:
	var store := _store(42)
	var most: Dictionary = {}
	for z: WorldPlan.Zone in store.plan.zones:
		var c := store.chunk(LandChunk.of_tile(store.plan.tile_of(z.center)))
		var id := _world.lands[z.land].id
		most[id] = maxi(int(most.get(id, 0)), S * S - c.trees.count(0))
	for id: String in most:
		check(id == "forest" or int(most["forest"]) > int(most[id]) * 1.5, "%s: %s" % [id, most])


func test_the_same_trees_stand_there_through_any_window() -> void:
	var store := _store(42)
	var corner := LandStream.corner_for(store.plan.tile_of(_forest(store.plan).center))
	var a := LandWindow.build(store, corner)
	var b := LandWindow.build(LandStore.new(store.plan, _world, _terrain), corner + Vector2i(1, -1))
	var other := 0
	for y: int in range(1, a.height - S - 1):
		for x: int in range(S + 1, a.width - 1):
			other += int(a.trees[y * a.width + x] != b.trees[(y + S) * b.width + x - S])
	eq(other, 0, "tree for tree")


func test_trees_are_stored_with_the_land() -> void:
	var store := _store(42)
	var c := store.chunk(LandChunk.of_tile(store.plan.tile_of(_forest(store.plan).center)))
	var back := LandChunk.from_bytes(c.to_bytes(_terrain), _terrain)
	check(back.trees == c.trees and c.trees.count(0) < S * S, "as they were")
	# Kinds in another order, as after an update that adds some.
	var later := TerrainDef.parse(asset("content/terrain.json"))
	later.trees.reverse()
	var again := LandChunk.from_bytes(c.to_bytes(_terrain), later)
	for i: int in S * S:
		if c.trees[i] != 0:
			eq(later.trees[again.trees[i] - 1].id, _terrain.trees[c.trees[i] - 1].id, "the same kind")
			break
	# Land from before there were trees stays bare.
	var list: Array = bytes_to_var(c.to_bytes(_terrain))
	var raw := (list[3] as PackedByteArray).decompress(S * S * 7, FileAccess.COMPRESSION_ZSTD).slice(0, S * S * 6)
	var old := LandChunk.from_bytes(var_to_bytes([LandChunk.TREELESS, 2, list[2], raw.compress(FileAccess.COMPRESSION_ZSTD)]), _terrain)
	check(old != null and old.ground == c.ground and old.solid == c.solid, "old land can still be read")
	eq(old.trees.count(0), S * S, "without trees")


func test_nothing_grows_where_something_is_built() -> void:
	var map := _meadow("oak")
	eq(map.trees.count(0), 21 * 21 - 1, "one tree")
	var trees := map.trees.duplicate()
	var bare := _meadow("oak")
	bare._solid[10 * 21 + 10] = 0
	bare.trees.fill(0)
	Woods.lay(bare, trees, [Rect2i(8, 8, 3, 3)])
	eq(bare.trees.count(0), 21 * 21, "not on a clearing")
	bare._solid[9 * 21 + 9] = 1
	Woods.lay(bare, trees, [])
	eq(bare.trees.count(0), 21 * 21, "nor beside a wall")


func test_walking_into_a_tree_goes_around_it() -> void:
	var map := _meadow("oak")
	var middle := Vector2(10.5, 10.5) * T
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		for radius: float in [5.0, 11.0]:
			var at := middle - way * 40.0
			var nearest := INF
			for _i: int in 120:
				var r := GridPhysics.move(map, at.x, at.y, radius, radius, way.x, way.y, false, true)
				at = Vector2(r.x, r.y)
				nearest = minf(nearest, maxf(absf(at.x - middle.x), absf(at.y - middle.y)))
				check(not map.is_solid(floori(at.x / T), floori(at.y / T)), "never onto its tile")
			check((at - middle).dot(way) > 30.0, "%s, %d wide: past it (%s)" % [way, radius * 2, at - middle])
			check(nearest >= radius + DungeonMap.TRUNK - 0.01, "not through it: %f" % nearest)
	var hit := GridPhysics.move(map, middle.x - 12.0, middle.y, 5.0, 5.0, 20.0, 0.0)
	check(hit.hit_x and hit.x < middle.x, "whoever charges runs into it")


func test_trunks_stop_shots_and_bushes_dont() -> void:
	var middle := Vector2(10.5, 10.5) * T
	check(_meadow("oak").tree_stops(middle.x, middle.y), "a trunk")
	check(not _meadow("oak").tree_stops(middle.x + 7.0, middle.y), "past it")
	check(not _meadow("bush").tree_stops(middle.x, middle.y), "over a bush")
	check(not _meadow("oak").blocks_flight(10, 10), "trees don't block the view")


func test_the_log_tells_when_the_hero_is_among_trees() -> void:
	var store := _store(42)
	var stream := LandStream.new(store)
	stream.in_step = true
	stream.home = store.plan.tile_of(store.plan.start)
	var t := defaults()
	t.enemy_count = 0
	t.animals = false
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, [], 1)
	w.enter_land(stream, 42, store.plan.tile_of(_forest(store.plan).center))
	w.play_log.on = true
	w.update(0.01)
	# From tile to tile through the forest.
	for i: int in range(0, w.map.width * w.map.height, 97):
		if w.map._solid[i] == 0:
			w.player.x = (i % w.map.width + 0.5) * T
			w.player.y = (i / w.map.width + 0.5) * T
			w.woods.update(w)
	var kinds: Dictionary = {}
	for r: PlayLog.Row in w.play_log.rows:
		if r.kind == "woods":
			kinds[r.what] = true
	check(kinds.has("in") and kinds.has("out"), "in and out: %s" % kinds)


# ------------------------------------------------------------------ broken branches

## A hero with [param weapon] one tile to the left of branches in the middle of a meadow.
func _at_branches(weapon: String) -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(_meadow("branches"), t, [], 1)
	w.enemies.clear()
	w.play_log.on = true
	for d: WeaponDef in WeaponDef.parse_all(asset("content/weapons.json")):
		if d.id == weapon:
			w.weapon = d
	eq(w.weapon.id, weapon, "holding it")
	w.player.x = 9.4 * T
	w.player.y = 10.5 * T
	w.player.aim = Vector2.RIGHT
	return w


func test_branches_fill_their_tile_and_stop_shots() -> void:
	var map := _meadow("branches")
	var middle := Vector2(10.5, 10.5) * T
	for off: float in [-7.0, 0.0, 7.0]:
		var r := GridPhysics.move(map, middle.x - 30.0, middle.y + off, 5.0, 5.0, 60.0, 0.0, false, true)
		check(r.hit_x and r.x < middle.x - 12.0, "nobody slips past at %f" % off)
	check(map.tree_stops(middle.x + 7.0, middle.y), "an arrow stops anywhere on the tile")


func test_only_a_blade_clears_branches() -> void:
	for weapon: String in ["short_sword", "longsword", "storm_sword"]:
		var w := _at_branches(weapon)
		w._attack()
		check(w.map.branches_at(10, 10), "%s: one blow isn't enough" % weapon)
		w._attack()
		check(not w.map.branches_at(10, 10) and not w.map.is_solid(10, 10), "%s: the second clears them" % weapon)
	var fists := _at_branches("fists")
	var bow := _at_branches("bow")
	for _i: int in 12:
		fists._attack()
		bow.arrows_left = 5
		bow._attack()
		for _k: int in 30:
			bow._update_arrows(1.0 / 60.0)
	check(fists.map.branches_at(10, 10), "no punch does it")
	check(bow.map.branches_at(10, 10), "no arrow does it")
	check(bow.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "branches" and r.what == "arrow"), "they were hit, though")
	bow.waves.append(Actors.Wave.new(bow.player.x, bow.player.y, 64.0, 5, 1.0, "fire"))
	for _k: int in 60:
		bow._update_waves(1.0 / 60.0)
	check(bow.map.branches_at(10, 10), "nor an arrow's burst")


## Each lot across a way really shuts it, and there is always another way around.
func test_branches_across_a_way_leave_another_one() -> void:
	var store := _store(42)
	var across := 1 + _terrain.tree_index("branch_pile")
	var lots := 0
	var loose := 0
	var chunks := 0
	store.branch_amount = 3.0
	for cy: int in range(4, 20):
		for cx: int in range(4, 20):
			var c := store.chunk(Vector2i(cx, cy))
			chunks += 1
			loose += c.trees.count(1 + _terrain.tree_index("branches"))
			if c.trees.count(across) == 0:
				continue
			lots += 1
			var shut := c.solid.duplicate()
			for i: int in S * S:
				if c.trees[i] == across:
					shut[i] = 1
					check(i % S > 0 and i % S < S - 1 and i / S > 0 and i / S < S - 1, "not on the border")
					check(c.solid[i] == 0, "on open ground")
			var from := shut.find(0)
			var before := Terrain._reach(c.solid, S, S, Vector2i(from % S, from / S))
			var after := Terrain._reach(shut, S, S, Vector2i(from % S, from / S))
			var lost := 0
			for i: int in S * S:
				lost += int(before[i] == 1 and after[i] == 0 and shut[i] == 0)
			eq(lost, 0, "chunk %d,%d: still everywhere to get to" % [cx, cy])
	check(lots > 2 and lots < chunks / 2, "%d of %d chunks" % [lots, chunks])
	check(loose > 10, "%d lie about" % loose)


func test_cleared_branches_stay_gone() -> void:
	var store := _store(42)
	var stream := LandStream.new(store)
	stream.in_step = true
	var t := defaults()
	t.enemy_count = 0
	t.animals = false
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, [], 1)
	w.enter_land(stream, 42, store.plan.tile_of(_forest(store.plan).center))
	w.update(0.01)
	var tile := Vector2i.MAX
	for i: int in w.map.trees.size():
		if w.map.branches_at(i % w.map.width, i / w.map.width):
			tile = Vector2i(i % w.map.width, i / w.map.width) + w.map.origin
			break
	check(tile != Vector2i.MAX, "there are some")
	# The next window may be made already when they go.
	var corner := w.map.origin / S
	stream._start(corner + Vector2i.RIGHT, w.map.origin, w.chart.state)
	w.map.uproot(tile)
	stream.uproot(tile)
	stream.save(w.map, w.chart.state)
	var ready := stream._made
	check(not ready.branches_at(tile.x - ready.origin.x, tile.y - ready.origin.y), "not in a window made before")
	var again := LandWindow.build(store, corner)
	var at := tile - again.origin
	check(not again.is_solid(at.x, at.y) and again.tree_at(at.x, at.y) == 0, "not in one made later")
	var c := store.chunk(LandChunk.of_tile(tile))
	var back := LandChunk.from_bytes(c.to_bytes(_terrain), _terrain)
	check(back.trees == c.trees and back.trees != LandMaker.new(store.plan, _world, _terrain).make(LandChunk.of_tile(tile)).trees, "stored as cleared")


## A bot whose way leads through branches gets its sword out and chops them.
func test_bots_chop_their_way_through() -> void:
	var rules := RunRules.new()
	for style: String in ["sword", "bow"]:
		var w := _at_branches("bow" if style == "bow" else "short_sword")
		var bot := Bot.new(rules.bots.skill("average"), rules.bots.style("mix" if style == "bow" else style), rules.bots.view, 120, 1, rules.bots.pace)
		bot._guide._nudge = Vector2.RIGHT
		bot._guide._nudge_until = INF
		var sword := _at_branches("short_sword").weapon
		for _i: int in 600:
			bot.decide(w).apply(w, func() -> void: w.weapon = sword)
			w.update(1.0 / 120.0)
		check(not w.map.branches_at(10, 10), "%s: through" % style)
