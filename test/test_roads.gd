extends TestCase
## The roads between the towns, the bridges they cross rivers on and the signposts where they meet.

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
		for b: LandMaker.Bridge in store.bridges().slice(0, 7):
			var map := LandWindow.build(store, LandStream.corner_for(b.deck.get_center()))
			var deck := Rect2i(b.deck.position - map.origin, b.deck.size)
			var along := Vector2i.RIGHT if b.ew else Vector2i.DOWN
			var over := Vector2i.DOWN if b.ew else Vector2i.RIGHT
			var long := deck.size.x if b.ew else deck.size.y
			var planks := 0
			for k: int in range(-2, long + 2):
				var c := deck.position + along * k + over
				var g := map.ground_at(c.x, c.y)
				check(not map.is_solid(c.x, c.y), "seed %d: %s is open at %d of %d (%s)" % [s, b.deck, k, long, g.id])
				check(not g.wade and not g.swim, "seed %d: %s is dry at %d of %d" % [s, b.deck, k, long])
				planks += int(g.id.begins_with("bridge"))
			check(planks >= long - 2, "planks all the way: %d of %d" % [planks, long])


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
