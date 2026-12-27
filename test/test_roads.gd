extends TestCase
## The roads between the towns, the bridges they cross rivers on and the signposts where they meet.

const S := LandChunk.SIZE

var _def: WorldDef = WorldDef.parse(asset("content/world.json"))
var _terrain: TerrainDef = TerrainDef.parse(asset("content/terrain.json"))
var _plans: Dictionary[int, WorldPlan] = {}


func _plan(seed_value: int) -> WorldPlan:
	if not _plans.has(seed_value):
		_plans[seed_value] = WorldPlanner.plan(_def, WorldPlanner.Options.from_tuning(defaults()), seed_value, "human")
	return _plans[seed_value]


## Every cell that can be reached along the roads from the first town.
func _reached(p: WorldPlan) -> Dictionary[int, bool]:
	var net := RoadNet.new(p, PlaceNames.new(_def, p))
	var from := p.index(p.first_town("human").cell)
	var seen: Dictionary[int, bool] = {from: true}
	var open := PackedInt32Array([from])
	while not open.is_empty():
		var i := open[-1]
		open.remove_at(open.size() - 1)
		for j: int in net.links[i]:
			if not seen.has(j):
				seen[j] = true
				open.append(j)
	return seen


func _check_joined(p: WorldPlan, what: String) -> void:
	var on := _reached(p)
	for f: WorldPlan.Placed in p.features:
		if f.site != Vector2i.ZERO:
			check(on.has(p.index(f.cell)), "%s: a way to %s" % [what, f.name])
			for road: PackedInt32Array in p.roads:
				check(not road.slice(1, -1).has(p.index(f.cell)), "%s: no road through the middle of %s" % [what, f.name])


func test_roads_join_all_towns_and_branch_off() -> void:
	for s: int in [1, 42]:
		var p := _plan(s)
		_check_joined(p, "seed %d" % s)
		check(RoadNet.new(p, PlaceNames.new(_def, p)).junctions().size() >= 2, "seed %d: roads meet" % s)


func test_a_peoples_own_roads_keep_out_of_other_lands() -> void:
	for s: int in [1, 42]:
		var p := _plan(s)
		for people: WorldDef.People in _def.peoples:
			var towns := p.features.filter(func(f: WorldPlan.Placed) -> bool: return f.people == people.id)
			var seen := _own_way(p, p.index((towns[0] as WorldPlan.Placed).cell), people.id)
			for f: WorldPlan.Placed in towns:
				check(seen.has(p.index(f.cell)), "seed %d: %s can be reached without leaving for another people's land" % [s, f.name])


## Every cell the roads lead to from [param from] without crossing land of anybody but [param id].
func _own_way(p: WorldPlan, from: int, id: String) -> Dictionary[int, bool]:
	var links := RoadNet.links_of(p.roads)
	var seen: Dictionary[int, bool] = {from: true}
	var open := PackedInt32Array([from])
	while not open.is_empty():
		var i := open[-1]
		open.remove_at(open.size() - 1)
		for j: int in links[i]:
			if not seen.has(j) and p.owner_at(j) in ["", id]:
				seen[j] = true
				open.append(j)
	return seen


func test_old_roads_lead_through_free_land() -> void:
	for s: int in [1, 42]:
		var p := _plan(s)
		var links := RoadNet.links_of(p.roads)
		var free := links.keys().filter(func(i: int) -> bool: return p.owner_at(i) == "").size()
		check(free > links.size() / 4, "seed %d: %d of %d cells" % [s, free, links.size()])
		for f: WorldPlan.Placed in p.features:
			if f.feature != "fort" or p.owner_at(p.index(f.cell)) != "":
				continue
			var near := links.keys().any(func(i: int) -> bool: return (p.cell_at(i) - f.cell).abs() <= Vector2i.ONE * RoadNet.BESIDE)
			check(near or not p.walkable_cells()[p.index(f.cell)], "seed %d: a road to the fort at %s" % [s, f.cell])
		for road: PackedInt32Array in p.roads:
			for k: int in range(1, road.size()):
				var step := (p.cell_at(road[k]) - p.cell_at(road[k - 1])).abs()
				var town := p.features.any(func(f: WorldPlan.Placed) -> bool: return f.site != Vector2i.ZERO and p.index(f.cell) in [road[k], road[k - 1]])
				check(step.x + step.y == 1 or town, "seed %d: each road goes on from cell to cell" % s)


func test_roads_are_best_near_the_capital_and_lapse_in_free_land() -> void:
	var p := _plan(1)
	var wear := RoadWear.new(p, _def.territories.wear)
	# Ground -> how often, near capitals, at the far ends of the lands, and in nobody's.
	var found: Array[Dictionary] = [{}, {}, {}]
	for road: PackedInt32Array in p.roads:
		for i: int in road:
			var tile := p.tile_of(p.cell_at(i))
			var far := wear.at(tile)
			eq(far == RoadWear.LAPSED, p.owner_at(i) == "", "only nobody's land has lapsed")
			var k := 2 if far == RoadWear.LAPSED else 0 if far < 0.2 else 1 if far > 0.92 else -1
			if k >= 0:
				var g := wear.ground_at(tile)
				found[k][g] = int(found[k].get(g, 0)) + 1
	eq(found[0].keys(), ["road_stone"], "paved by the capital")
	eq(found[1].keys(), ["road_rough"], "rocky at the far end")
	check(found[2].has("road_old") and not found[2].has("road_stone") and not found[2].has("road"), "forgotten in between: %s" % found[2])


func test_bridges_go_from_stone_to_wood_to_ruins() -> void:
	var p := _plan(1)
	var wear := RoadWear.new(p, _def.territories.wear)
	var capital: WorldPlan.Placed = p.features.filter(func(f: WorldPlan.Placed) -> bool: return f.feature == "capital")[0]
	var seen: Dictionary[int, int] = {}
	for i: int in p.zone.size():
		var b := LandMaker.Bridge.new()
		b.ew = i % 2 == 0
		b.deck = Rect2i(p.tile_of(p.cell_at(i)), Vector2i(12, 3) if b.ew else Vector2i(3, 12))
		if i == p.index(capital.cell):
			check(wear.is_stone(b) and wear.state_of(b) == RoadWear.WHOLE, "stone and whole by the capital")
		if i % 5 != 0 or p.zone[i] < 0:
			continue
		var state := wear.state_of(b)
		var free := p.owner_at(p.index(Vector2i(b.deck.get_center()) / p.cell_tiles)) == ""
		if free:
			seen[state] = int(seen.get(state, 0)) + 1
		check(state != RoadWear.WHOLE if free else state < RoadWear.BROKEN, "only bridges in free land have fallen in, and all there are in a bad way")
		if state == RoadWear.BATTERED:
			for k: int in 12:
				var g := wear.bridge_at(b, b.deck.position + (Vector2i(k, 1) if b.ew else Vector2i(1, k)))
				check(g != "" and not g.ends_with("_broken"), "one gets over a battered one: %s" % g)
	var down := float(seen[RoadWear.BROKEN] + seen[RoadWear.RUINED]) / (seen[RoadWear.BATTERED] + seen[RoadWear.BROKEN] + seen[RoadWear.RUINED])
	near(down, _def.territories.wear["broken"], 0.05, "as many have fallen in as wanted")


func test_a_world_from_before_gets_them_too() -> void:
	var p := WorldPlan.from_bytes(_plan(42).to_bytes(_def), _def)
	p.begin("human")
	var first := p.roads.slice(0, 3)
	p.roads.assign(first)
	LandStore.new(p, _def, _terrain)
	eq(p.roads.slice(0, 3), first, "what was there stays")
	_check_joined(p, "from before")
	var many := p.roads.size()
	LandStore.new(p, _def, _terrain)
	eq(p.roads.size(), many, "only once")


func test_bridges_lead_from_bank_to_bank() -> void:
	for s: int in [1, 42]:
		var store := LandStore.new(_plan(s), _def, _terrain)
		check(store.bridges().size() >= 5, "seed %d: there are some" % s)
		for b: LandMaker.Bridge in _some_of(store):
			var map := LandWindow.build(store, LandStream.corner_for(b.deck.get_center()))
			var deck := Rect2i(b.deck.position - map.origin, b.deck.size)
			var along := Vector2i.RIGHT if b.ew else Vector2i.DOWN
			var over := Vector2i.DOWN if b.ew else Vector2i.RIGHT
			var long := deck.size.x if b.ew else deck.size.y
			var planks := 0
			var down := store.road_wear().state_of(b) >= RoadWear.BROKEN
			for k: int in range(-2, long + 2):
				var c := deck.position + along * k + over
				var g := map.ground_at(c.x, c.y)
				check(not map.is_solid(c.x, c.y), "seed %d: %s is open at %d of %d (%s)" % [s, b.deck, k, long, g.id])
				# Where one has fallen in there is a ford.
				check(down or not g.wade and not g.swim, "seed %d: %s is dry at %d of %d" % [s, b.deck, k, long])
				planks += int(g.id.begins_with("bridge"))
			check(down or planks >= long - 2, "planks all the way: %d of %d" % [planks, long])


func test_bridges_have_ramps_and_no_waves_over_them() -> void:
	var store := LandStore.new(_plan(42), _def, _terrain)
	var baker := GroundBaker.new(_terrain)
	for b: LandMaker.Bridge in store.bridges().slice(0, 3):
		var map := LandWindow.build(store, LandStream.corner_for(b.deck.get_center()))
		var whole := Rect2i(b.whole().position - map.origin, b.whole().size)
		eq(b.whole().get_area(), b.deck.get_area() + LandMaker.RAMP * 2 * _def.territories.road, "longer at both ends")
		var middle := whole.get_center()
		check(GroundBaker._is_bridge(map, middle.x, middle.y), "planks in the middle")
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0)] if b.ew else [Vector2i(0, 1), Vector2i(0, -1)]:
			eq(GroundBaker._to_ramp_end(map, middle.x, middle.y, d), LandMaker.RAMP, "high in the middle")
			var c := middle
			while GroundBaker._is_bridge(map, c.x + d.x, c.y + d.y):
				c += d
			if not map.ground_at(c.x + d.x, c.y + d.y).wade:
				eq(GroundBaker._to_ramp_end(map, c.x, c.y, d), 0, "down at its end")
		var img := baker.bake_region(map, Rect2i(middle, Vector2i.ONE), true)
		check(img.get_pixel(8, 8).a < 0.98, "marked to stay dry")
		check(ShoreWaves.distance(map, middle.x, middle.y) == INF, "out of the waves' reach")


func test_a_road_goes_around_one_in_its_way() -> void:
	var store := LandStore.new(_plan(42), _def, _terrain)
	var road := store.roads()[0]
	var tile := Vector2i(road[road.size() / 2])
	for by_road: bool in [true, false]:
		var s := WaypointSites.Site.new()
		s.id = "zone:0"
		s.tile = tile if by_road else tile + Vector2i(12, 0)
		while not by_road and store.has_road_by(s.tile, 8.0):
			s.tile.x += 4
		var map := LandWindow.build(store, LandStream.corner_for(s.tile))
		# Bare level land all around, so that only the ring counts.
		map._solid.fill(0)
		map.ground.fill(map.terrain.ground_index("dirt"))
		var growing := PackedByteArray()
		growing.resize(map.ground.size())
		growing.fill(1)
		WaypointSites.stamp(s, map, growing, store)
		for way: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4), Vector2i(3, 3), Vector2i(-3, -3)]:
			var at := s.tile + way
			var c := at - map.origin
			var expected := store.road_wear().ground_at(at) if by_road else "dirt"
			eq(map.ground_at(c.x, c.y).id, expected if expected != "" else "dirt", "beside it at %s" % way)
			eq(int(growing[c.y * map.width + c.x]), 0 if by_road and expected != "" else 1, "trees at %s" % way)


func test_a_cart_can_go_along_a_road() -> void:
	var store := LandStore.new(_plan(42), _def, _terrain)
	var road := store.roads()[1]
	var last := Vector2i(-1, 0)
	var ups := 0
	var gone := 0.0
	for k: int in range(1, road.size()):
		var steps := maxi(1, ceili(road[k - 1].distance_to(road[k])))
		gone += road[k - 1].distance_to(road[k])
		for q: int in steps:
			var tile := Vector2i(road[k - 1].lerp(road[k], float(q) / steps).floor())
			var c := store.chunk(LandChunk.of_tile(tile))
			var i := posmod(tile.y, S) * S + posmod(tile.x, S)
			var g := _terrain.grounds[c.ground[i]]
			check(c.solid[i] == 0 and not g.id.begins_with("ramp"), "no rock and no stairs at %s: %s" % [tile, g.id])
			if g.wade:
				continue
			check(last.x < 0 or absi(last.x - c.tiers[i]) <= 1, "one level at a time at %s" % tile)
			ups += int(last.x >= 0 and last.x != c.tiers[i])
			last.x = c.tiers[i]
	check(gone > 300.0 and ups <= gone / 150.0, "seldom up or down: %d times in %d tiles" % [ups, gone])


## A few bridges, and the first ones that have fallen in.
func _some_of(store: LandStore) -> Array[LandMaker.Bridge]:
	var fallen := store.bridges().filter(func(b: LandMaker.Bridge) -> bool: return store.road_wear().state_of(b) >= RoadWear.BROKEN)
	return store.bridges().slice(0, 5) + fallen.slice(0, 3)


func test_a_signpost_where_roads_meet() -> void:
	var p := _plan(42)
	var store := LandStore.new(p, _def, _terrain)
	store.scenery = RunRules.new().scenery
	var net := RoadNet.new(p, store.names)
	var names := net.places.values()
	var posts := store.road_signs()
	var all := net.junctions().size()
	var stand := 0
	for k: int in all:
		var planned := posts.all[k]
		var lines := planned.title.split("\n")
		check(lines.size() >= 3, "a line for every way: %s" % planned.title)
		for line: String in lines:
			check(names.has(line.get_slice(": ", 0)) and line.get_slice_count(": ") == 2, "it names a place: %s" % line)
		var signs := posts.within(store, Rect2i(planned.spots[0] - Vector2i.ONE * 20, Vector2i.ONE * 40))
		stand += int(signs.any(func(t: TownSite.Sign) -> bool: return t.title == planned.title))
	check(stand >= all - 1, "they found room: %d of %d" % [stand, all])


func test_the_nearest_place_along_the_road() -> void:
	var p := _plan(42)
	var net := RoadNet.new(p, PlaceNames.new(_def, p))
	var town := p.first_town("human")
	var road := p.road_to(town)
	eq(net.ahead(road[-3], road[-2]), town.name, "the town right ahead")
	eq(net.ahead(road[2], road[1]), "The shore", "and the shore behind")
