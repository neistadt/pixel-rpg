extends TestCase
## The rough plan of a whole world: land, zones, difficulty, features and names.

const SEEDS: Array[int] = [1, 7, 42, 1234]

static var _made: Dictionary = {}


func _def() -> WorldDef:
	var def := WorldDef.parse(asset("content/world.json"))
	check(def != null, "world.json: " + PixelAssets.last_error)
	return def


func _plan(seed_value: int) -> WorldPlan:
	if not _made.has(seed_value):
		_made[seed_value] = WorldPlanner.plan(_def(), WorldPlanner.Options.from_tuning(defaults()), seed_value)
	return _made[seed_value]


func test_same_seed_same_world() -> void:
	var a := _plan(42)
	var b := WorldPlanner.plan(_def(), WorldPlanner.Options.from_tuning(defaults()), 42)
	eq(b.zone, a.zone, "zones")
	eq(b.flow, a.flow, "rivers")
	eq(b.start, a.start, "start")
	eq(b.zones[3].name, a.zones[3].name, "names")
	check(_plan(7).zone != a.zone, "another seed gives another world")


func test_every_river_reaches_the_ocean() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var rivers := 0
		for i: int in p.kind.size():
			if not p.has_river(i):
				continue
			rivers += 1
			var at := i
			var steps := 0
			while p.kind[at] != WorldPlan.OCEAN and p.down[at] >= 0 and steps < p.kind.size():
				if p.flow[p.down[at]] <= p.flow[at]:
					check(false, "seed %d: rivers only grow" % s)
				at = p.down[at]
				steps += 1
			eq(p.kind[at], WorldPlan.OCEAN, "seed %d: river ends at" % s)
		check(rivers > 20, "seed %d has rivers (%d cells)" % [s, rivers])


func test_streams_join_into_smooth_rivers() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var straight := 0
		var longest := 0
		for i: int in p.kind.size():
			if not p.has_river(i):
				continue
			var curves := p.river_curves(i)
			var to := p.down[i]
			var out := (p.river_point[i] + p.river_point[to]) / 2.0
			check(curves.size() >= 3 and curves.size() % 3 == 0, "a course in curves")
			if p.has_river(to):
				check(curves[2].is_equal_approx(out) and p.river_curves(to).has(out), "seed %d: the river breaks off at %s" % [s, p.cell_at(i)])
			# How far it runs in one direction.
			var way := p.cell_at(to) - p.cell_at(i)
			var at := to
			straight = 1
			while p.has_river(at) and p.cell_at(p.down[at]) - p.cell_at(at) == way:
				straight += 1
				at = p.down[at]
			longest = maxi(longest, straight)
		check(longest < 14, "seed %d: a river runs %d cells dead straight" % [s, longest])


func test_no_zone_is_mostly_water() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var wet := PackedInt32Array()
		wet.resize(p.zones.size())
		for i: int in p.kind.size():
			if p.kind[i] == WorldPlan.LAKE:
				wet[p.zone[i]] += 1
		for z: int in p.zones.size():
			check(wet[z] < p.zones[z].cells * 0.6, "seed %d: %s is %d of %d water" % [s, p.zones[z].name, wet[z], p.zones[z].cells])


func test_edges_are_ocean_or_rock() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var oceans := 0
		for k: int in p.size:
			for c: Vector2i in [Vector2i(k, 0), Vector2i(k, p.size - 1), Vector2i(0, k), Vector2i(p.size - 1, k)]:
				check(p.kind[p.index(c)] <= WorldPlan.RIM, "seed %d: nobody walks off the world at %s" % [s, c])
		for c: Vector2i in [Vector2i(p.size / 2, 0), Vector2i(p.size / 2, p.size - 1), Vector2i(0, p.size / 2), Vector2i(p.size - 1, p.size / 2)]:
			oceans += 1 if p.kind[p.index(c)] == WorldPlan.OCEAN else 0
		check(oceans == 1 or oceans == 2, "seed %d: one or two ocean edges, got %d" % [s, oceans])


func test_zones_cover_the_land_in_one_piece_each() -> void:
	var o := WorldPlanner.Options.from_tuning(defaults())
	for s: int in SEEDS:
		var p := _plan(s)
		var typical := pow(float(o.zone_tiles) / p.cell_tiles, 2.0)
		var seen := PackedByteArray()
		seen.resize(p.zone.size())
		var pieces := 0
		for i: int in p.zone.size():
			if (p.zone[i] >= 0) != (p.kind[i] >= WorldPlan.LAKE):
				check(false, "seed %d: land has a zone, the rest none (cell %d)" % [s, i])
			if p.zone[i] < 0 or seen[i] == 1:
				continue
			pieces += 1
			var open: Array[int] = [i]
			seen[i] = 1
			while not open.is_empty():
				var c := p.cell_at(open.pop_back())
				for d: Vector2i in WorldPlanner.SIDES:
					if p.zone_at(c + d) == p.zone[i] and seen[p.index(c + d)] == 0:
						seen[p.index(c + d)] = 1
						open.append(p.index(c + d))
		eq(pieces, p.zones.size(), "seed %d: pieces" % s)
		check(p.zones.size() >= 50 and p.zones.size() <= 100, "seed %d: %d zones" % [s, p.zones.size()])
		for z: WorldPlan.Zone in p.zones:
			check(z.cells >= floori(typical * o.smallest), "seed %d: %s is too small (%d)" % [s, z.name, z.cells])
			check(z.cells <= ceili(typical * (o.largest + o.smallest)), "seed %d: %s is too big (%d)" % [s, z.name, z.cells])
			eq(p.zones[p.zone_at(z.center)], z, "a zone's center is in it")


func test_borders_follow_the_land() -> void:
	# Along a border the land changes (river, shore, mountain foot) far more often than elsewhere.
	var border := Vector2.ZERO
	var inside := Vector2.ZERO
	for s: int in SEEDS:
		var p := _plan(s)
		for i: int in p.zone.size():
			var c := p.cell_at(i)
			if p.zone[i] < 0 or c.x + 1 >= p.size or p.zone[i + 1] < 0:
				continue
			var changes := p.kind[i] != p.kind[i + 1] or p.has_river(i) != p.has_river(i + 1)
			var count := Vector2(1.0 if changes else 0.0, 1.0)
			if p.zone[i] != p.zone[i + 1]:
				border += count
			else:
				inside += count
	check(border.x / border.y > 2.0 * inside.x / inside.y, "borders %.2f vs inside %.2f" % [border.x / border.y, inside.x / inside.y])


func test_start_is_an_easy_beach() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var by_ocean := false
		for d: Vector2i in WorldPlanner.SIDES:
			by_ocean = by_ocean or p.kind[p.index(p.start + d)] == WorldPlan.OCEAN
		check(by_ocean, "seed %d starts by the ocean" % s)
		eq(p.zones[p.start_zone()].difficulty, 1, "seed %d: start difficulty" % s)


func test_difficulty_rises_with_distance_but_for_pockets() -> void:
	for s: int in SEEDS:
		var home := _plan(s).zones[_plan(s).start_zone()]
		for a: WorldPlan.Zone in _plan(s).zones:
			for b: WorldPlan.Zone in _plan(s).zones:
				# The one you start in is easy wherever its middle is.
				if a != home and b != home and not a.pocket and not b.pocket and a.distance < b.distance:
					check(a.difficulty <= b.difficulty, "seed %d: %s is nearer but harder than %s" % [s, a.name, b.name])
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.pockets = 1.0
	var pockets := 0
	for z: WorldPlan.Zone in WorldPlanner.plan(_def(), o, 7).zones:
		pockets += 1 if z.pocket else 0
	check(pockets > 0, "pockets appear when asked for")


func test_dungeons_match_their_density_with_one_near_the_start() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		eq(_count(p, "dungeon"), roundi(p.zones.size() * 0.5), "seed %d: dungeons" % s)
		var zones: Dictionary = {}
		for f: WorldPlan.Placed in p.features:
			eq(p.zone_at(f.cell), f.zone, "a feature is in its zone")
			check(p.kind[p.index(f.cell)] >= WorldPlan.MOUNTAIN and not p.has_river(p.index(f.cell)), "on dry land")
			zones[[f.feature, f.zone]] = true
		eq(zones.size(), p.features.size(), "one of a kind per zone")
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.density = {"dungeon": 0.0, "mountain_dungeon": 0.0, "fort": 0.0}
	var bare := WorldPlanner.plan(_def(), o, 42)
	eq(_count(bare, "dungeon"), 3, "one near each start is always there:")
	for from: WorldPlan.Origin in bare.origins.values():
		var nearest := INF
		for f: WorldPlan.Placed in bare.features:
			nearest = minf(nearest, Vector2(f.cell - from.start).length() if f.feature == "dungeon" else INF)
		check(nearest * bare.cell_tiles < 600.0, "near the start (%.0f cells)" % nearest)


func _count(p: WorldPlan, id: String) -> int:
	return p.features.filter(func(f: WorldPlan.Placed) -> bool: return f.feature == id).size()


func test_mountain_dungeons_are_in_high_land_with_room_around() -> void:
	var def := _def()
	var kind := def.feature("mountain_dungeon")
	near(kind.per_zone, WorldPlanner.MOUNTAIN_DUNGEONS, 0.0001, "the same share in the data and the code")
	near(defaults().mountain_dungeon_density, WorldPlanner.MOUNTAIN_DUNGEONS, 0.0001, "and in TUNE")
	var all := 0
	for s: int in SEEDS:
		var p := _plan(s)
		all += _count(p, "mountain_dungeon")
		for f: WorldPlan.Placed in p.features:
			if f.feature != "mountain_dungeon":
				continue
			check(kind.lands.has(def.lands[p.zones[f.zone].land].id), "seed %d: in %s" % [s, def.lands[p.zones[f.zone].land].id])
			for other: WorldPlan.Placed in p.features:
				var off := (other.cell - f.cell).abs()
				check(other == f or maxi(off.x, off.y) >= kind.room, "seed %d: too close to a %s" % [s, other.feature])
	check(all >= SEEDS.size(), "there are some (%d)" % all)
	var o := WorldPlanner.Options.from_tuning(defaults())
	var key := o.key()
	var t := defaults()
	t.mountain_dungeon_density = 0.0
	o = WorldPlanner.Options.from_tuning(t)
	check(o.key() != key, "another world without them")
	eq(_count(WorldPlanner.plan(def, o, 42), "mountain_dungeon"), 0, "none when turned off")


func test_names_are_unique_and_fit_the_font() -> void:
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	for s: int in SEEDS:
		var names: Dictionary = {}
		for z: WorldPlan.Zone in _plan(s).zones:
			check(not names.has(z.name), "%s is there twice" % z.name)
			names[z.name] = true
			for ch: String in z.name.to_upper():
				check(font.glyphs.has(ch), "no letter '%s'" % ch)


func test_sizes_are_adjustable() -> void:
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = 1024
	o.zone_tiles = 200
	var p := WorldPlanner.plan(_def(), o, 5)
	eq(p.size, 1024 / p.cell_tiles, "cells across")
	check(p.zones.size() >= 12, "small zones, many of them (%d)" % p.zones.size())
	o.zone_tiles = 1200
	check(WorldPlanner.plan(_def(), o, 5).zones.size() <= 3, "big zones, few of them")


func test_mountains_are_entered_by_a_few_passes() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var closed := 0
		for i: int in p.kind.size():
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var to := p.cell_at(i) + d
				if to.x < p.size and to.y < p.size and p.side[i] != p.side[p.index(to)] and p.is_dry(i) and p.is_dry(p.index(to)):
					closed += 1
		check(p.passes.size() >= 2 and p.passes.size() * 5 < closed, "seed %d: %d passes in a border of %d cells" % [s, p.passes.size(), closed])
		for at: Vector2i in p.passes:
			check(p.side[at.x] != p.side[at.y] and p.is_dry(at.x) and p.is_dry(at.y), "seed %d: a pass joins dry land on two sides" % s)
			eq((p.cell_at(at.x) - p.cell_at(at.y)).length_squared(), 1, "side by side")
		var reached := p.walkable_cells()
		var lost := 0
		for i: int in p.kind.size():
			lost += 1 if p.is_dry(i) and reached[i] == 0 else 0
		eq(lost, 0, "seed %d: land nobody can walk to" % s)
	var o := WorldPlanner.Options.from_tuning(defaults())
	var key := o.key()
	o.pass_tiles = 0
	check(o.key() != key, "another world")
	var free := WorldPlanner.plan(_def(), o, 42)
	check(free.side.is_empty() and free.passes.is_empty(), "no closed borders")
	eq(free.features.size(), _plan(42).features.size(), "but the same world otherwise")
	eq(free.zones[2].name, _plan(42).zones[2].name, "names too")


func test_bad_data_is_refused() -> void:
	var d: Dictionary = PixelAssets.parse_json(asset("content/world.json"))
	d["required"] = [{"feature": "castle", "distance": [0.5, 1.0]}]
	check(WorldDef.parse(JSON.stringify(d)) == null, "a required feature must exist")
	d = PixelAssets.parse_json(asset("content/world.json"))
	d["startLand"] = "moon"
	check(WorldDef.parse(JSON.stringify(d)) == null, "the start land must exist")


func test_dungeons_and_forts_have_names_of_their_own() -> void:
	var plan := _plan(42)
	var names := PlaceNames.new(_def(), plan)
	var again := PlaceNames.new(_def(), plan)
	var used: Dictionary[String, bool] = {}
	var many := 0
	for f: WorldPlan.Placed in plan.features:
		var called := names.of(f.cell)
		check(called != "" and not called.contains("{"), "%s has a name: '%s'" % [f.feature, called])
		check(called.length() <= 24, "that fits on the screen: " + called)
		check(not used.has(called), "no two are called " + called)
		eq(again.of(f.cell), called, "always the same")
		if f.name != "":
			eq(called, f.name, "a town keeps its own")
		else:
			many += 1
		used[called] = true
	check(many > 5, "there are some: %d" % many)
