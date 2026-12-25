extends TestCase
## Whose land is whose in a larger world: territories, starts, towns and roads.

const SEEDS: Array[int] = [1, 42, 911]

static var _plans: Dictionary[int, WorldPlan] = {}
static var _def: WorldDef = null


func _plan(seed_value: int) -> WorldPlan:
	if _def == null:
		_def = WorldDef.parse(asset("content/world.json"))
	if not _plans.has(seed_value):
		_plans[seed_value] = WorldPlanner.plan(_def, WorldPlanner.Options.from_tuning(defaults()), seed_value)
	return _plans[seed_value]


func _zones(p: WorldPlan, id: String) -> Array[int]:
	var out: Array[int] = []
	for z: int in p.zones.size():
		if p.zones[z].people == id:
			out.append(z)
	return out


func test_every_race_is_a_people() -> void:
	_plan(1)
	var races: Dictionary = (PixelAssets.parse_json(asset("characters/creation.json")) as Dictionary)["races"]
	eq(_def.peoples.map(func(p: WorldDef.People) -> String: return p.id), races.keys(), "as in character creation")
	near(_def.territories.share, WorldPlanner.TERRITORIES, 0.0001, "the same share in the data and the code")
	near(defaults().territory_share, WorldPlanner.TERRITORIES, 0.0001, "and in TUNE")


func test_each_has_one_stretch_of_land_and_much_is_free() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		var free := _zones(p, "").size()
		check(free >= p.zones.size() * 0.4, "seed %d: %d of %d zones are nobody's" % [s, free, p.zones.size()])
		for who: WorldDef.People in _def.peoples:
			var mine := _zones(p, who.id)
			check(mine.size() >= roundi(p.zones.size() * 0.15), "seed %d: %s own %d zones" % [s, who.name, mine.size()])
			var reached: Dictionary[int, bool] = {mine[0]: true}
			var grew := true
			while grew:
				grew = false
				for i: int in p.zone.size():
					for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
						var a := p.zone[i]
						var b := p.zone_at(p.cell_at(i) + d)
						if a >= 0 and b >= 0 and p.zones[a].people == who.id and p.zones[b].people == who.id and reached.has(a) != reached.has(b):
							reached[a] = true
							reached[b] = true
							grew = true
			eq(reached.size(), mine.size(), "seed %d: the land of the %s is in one piece" % [s, who.name])
			for z: int in mine:
				check(Array(who.names.first).any(func(word: String) -> bool: return p.zones[z].name.begins_with(word)), "%s sounds like the %s" % [p.zones[z].name, who.name])


func test_land_is_kept_for_the_first_beach_of_everybody() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		for who: WorldDef.People in _def.peoples:
			p.begin(who.id)
			var kept := p.place_of(LandStore.FIRST_BEACH, who.id)
			check(kept != null, "seed %d: %s have a place" % [s, who.name])
			if kept == null:
				continue
			check(kept.room.grow(1).has_point(p.tile_of(p.start)), "seed %d: it begins where they start" % s)
			for f: WorldPlan.Placed in p.features:
				var site := p.site_of(f) if f.site != Vector2i.ZERO else Rect2i(p.tile_of(f.cell), Vector2i.ONE)
				check(not site.intersects(kept.room), "seed %d: %s keeps off" % [s, f.name])
			# Dry land all the way in, but for the shore.
			for y: int in range(kept.room.position.y, kept.room.end.y, p.cell_tiles):
				for x: int in range(kept.room.position.x, kept.room.end.x, p.cell_tiles):
					var off := Vector2i(x, y) - p.tile_of(p.start)
					var kind := p.kind[p.index(Vector2i(x, y) / p.cell_tiles)]
					if off.x * kept.inland.x + off.y * kept.inland.y >= p.cell_tiles:
						check(kind == WorldPlan.LOW or kind == WorldPlan.HILL, "seed %d: open land at %d %d" % [s, x, y])
	var again := WorldPlan.from_bytes(_plan(1).to_bytes(_def), _def)
	eq(again.reserved.map(_what), _plan(1).reserved.map(_what), "stored and read")


func _what(r: WorldPlan.Reserved) -> Array:
	return [r.place, r.people, r.room, r.inland, r.shore]


func test_everybody_starts_on_the_coast_of_their_own_land() -> void:
	for s: int in SEEDS:
		var p := _plan(s)
		for who: WorldDef.People in _def.peoples:
			p.begin(who.id)
			eq(p.people, who.id, "begun")
			var home := p.zones[p.start_zone()]
			eq([home.people, home.difficulty], [who.id, 1], "seed %d: an easy start at home" % s)
			check(WorldPlanner.SIDES.any(func(d: Vector2i) -> bool: return p.kind[p.index(p.start + d)] == WorldPlan.OCEAN), "seed %d: by the ocean" % s)
			for z: int in _zones(p, who.id):
				check(not p.zones[z].pocket, "no dangerous pockets at home")
	_plan(1).begin("human")
	var again := WorldPlan.from_bytes(_plan(1).to_bytes(_def), _def)
	again.begin("orc")
	_plan(1).begin("orc")
	eq([again.start, again.zones[5].difficulty, again.zones[5].people, again.roads], [_plan(1).start, _plan(1).zones[5].difficulty, _plan(1).zones[5].people, _plan(1).roads], "stored and read")
	eq([again.first_town("orc").name, again.site_of(again.first_town("orc"))], [_plan(1).first_town("orc").name, _plan(1).site_of(_plan(1).first_town("orc"))], "towns too")


func test_towns_and_capitals() -> void:
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	for s: int in SEEDS:
		var p := _plan(s)
		var names: Dictionary[String, bool] = {}
		for who: WorldDef.People in _def.peoples:
			p.begin(who.id)
			var capital: WorldPlan.Placed = null
			var towns := 0
			for f: WorldPlan.Placed in p.features:
				if f.people != who.id:
					continue
				towns += 1 if f.feature == "town" else 0
				capital = f if f.feature == "capital" else capital
				check(not names.has(f.name), "%s is there twice" % f.name)
				names[f.name] = true
				for ch: String in f.name.to_upper():
					check(font.glyphs.has(ch), "no letter '%s'" % ch)
				eq([p.zones[f.zone].people, p.zone_at(f.cell)], [who.id, f.zone], "in their own land")
				var site := p.site_of(f)
				eq(site.size, _def.territories.site, "room")
				for y: int in range(site.position.y, site.end.y, p.cell_tiles):
					for x: int in range(site.position.x, site.end.x, p.cell_tiles):
						var i := p.index(Vector2i(x, y) / p.cell_tiles)
						check(p.is_dry(i) and not p.has_river(i) and p.kind[i] != WorldPlan.MOUNTAIN, "seed %d: %s lies dry" % [s, f.name])
				for other: WorldPlan.Placed in p.features:
					var off := (other.cell - f.cell).abs()
					check(other == f or maxi(off.x, off.y) >= 8, "seed %d: %s too close to a %s" % [s, f.name, other.feature])
			check(towns >= 4 and towns <= 5 and capital != null, "seed %d: %d towns of the %s" % [s, towns, who.name])
			var first := p.first_town(who.id)
			var far := Vector2(first.cell - p.start).length() * p.cell_tiles
			check(first.zone != p.start_zone() and far > 300.0 and far < 1200.0, "seed %d: the first town is %.0f tiles away" % [s, far])
			check(p.zones[capital.zone].distance > p.zones[first.zone].distance, "seed %d: the capital is farther" % s)


func test_a_road_on_level_land_leads_to_the_first_town() -> void:
	var p := _plan(42)
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	var rules := RunRules.new()
	for who: String in ["human", "elf"]:
		p.begin(who)
		var store := LandStore.new(p, _def, terrain)
		store.scenery = rules.scenery
		store.homes = rules.homes
		store.home_kind = "farm"
		var town := p.first_town(who)
		var site := p.site_of(town)
		var tier := -1
		for y: int in range(site.position.y - LandMaker.SITE_BARE, site.end.y + LandMaker.SITE_BARE):
			for x: int in range(site.position.x - LandMaker.SITE_BARE, site.end.x + LandMaker.SITE_BARE):
				var c := store.chunk(LandChunk.of_tile(Vector2i(x, y)))
				var i := posmod(y, LandChunk.SIZE) * LandChunk.SIZE + posmod(x, LandChunk.SIZE)
				tier = c.tiers[i] if tier < 0 else tier
				if c.tiers[i] != tier or c.solid[i] == 1 or c.trees[i] != 0 or c.rise[i] != 0 or terrain.grounds[c.ground[i]].mire or terrain.grounds[c.ground[i]].slide > 0.0:
					check(false, "the site of %s isn't level, bare and dry at %s" % [town.name, Vector2i(x, y)])
					return
		var road := p.road_to(town)
		eq(road[0], p.index(p.start), "from the beach")
		check(_walks_along(store, road, store.start_home()), "a way on foot to %s" % town.name)
		# Where it meets the town: the middle of a side.
		var from := p.cell_at(road[-2]) - town.cell
		var gate := site.get_center() + Vector2i(from.sign()) * (site.size / 2 + Vector2i.ONE * 2)
		var at := store.chunk(LandChunk.of_tile(gate))
		eq(terrain.grounds[at.ground[posmod(gate.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(gate.x, LandChunk.SIZE)]].id, _def.borders.trail, "the road is there")


func test_roads_join_all_towns() -> void:
	for s: int in [1, 42]:
		var p := _plan(s)
		var joined: Dictionary[int, int] = {}
		var towns: Array[int] = []
		for f: WorldPlan.Placed in p.features:
			if f.site != Vector2i.ZERO:
				towns.append(p.index(f.cell))
				joined[p.index(f.cell)] = p.index(f.cell)
		check(towns.size() > 3, "there are some")
		for road: PackedInt32Array in p.roads:
			for k: int in range(1, road.size() - 1):
				check(not towns.has(road[k]), "seed %d: through no town" % s)
			if joined.has(road[0]):
				var was := joined[road[-1]]
				for t: int in towns:
					if joined[t] == was:
						joined[t] = joined[road[0]]
		for t: int in towns:
			eq(joined[t], joined[towns[0]], "seed %d: a way from every town to every other" % s)


func test_the_road_shows_in_play_and_on_the_map() -> void:
	var p := _plan(42)
	p.begin("human")
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	var store := LandStore.new(p, _def, terrain)
	var road := p.road_to(p.first_town("human"))
	var tile := p.tile_of(p.cell_at(road[road.size() / 2]))
	var map := LandWindow.build(store, LandStream.corner_for(tile))
	var paved := terrain.ground_index("road")
	check(map.ground.count(paved) > 100, "a long stretch of it: %d" % map.ground.count(paved))
	var lines := store.road_lines()
	var on := 0
	var all := 0
	for k: int in range(0, lines.size(), 2):
		var c := Vector2i(((lines[k] + lines[k + 1]) / 2.0).floor()) - map.origin
		if Rect2i(0, 0, map.width, map.height).has_point(c):
			var g := map.ground_at(c.x, c.y)
			all += 1
			on += int(g.id == "road" or not LandMaker.can_pave(g) or map.is_solid(c.x, c.y))
	check(all > 5, "on the map too")
	store.scenery = RunRules.new().scenery
	var signs := store.road_signs_in(Rect2i(Vector2i.ZERO, Vector2i.ONE * p.size * p.cell_tiles))
	var town := p.first_town("human")
	check(signs.size() > p.roads.size(), "signposts along the roads")
	check(signs.any(func(s: TownSite.Sign) -> bool: return s.title.begins_with(town.name + ": ")), "to the first town too")
	map = LandWindow.build(store, LandStream.corner_for(signs[0].at))
	var post := signs[0].at - map.origin
	check(map.road_signs.any(func(s: TownSite.Sign) -> bool: return s.at == signs[0].at) and map.is_solid(post.x, post.y), "it stands there")
	check(map.ground_at(post.x, post.y).id != "road", "beside the road, not on it")
	eq(on, all, "just where it is")


func test_nobody_owns_land_when_turned_off() -> void:
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = 2048
	var key := o.key()
	o.territories = 0.0
	check(o.key() != key, "another world")
	var p := WorldPlanner.plan(_def, o, 42, "elf")
	eq(_zones(p, "").size(), p.zones.size(), "all free")
	check(p.first_town("elf") == null and p.roads.is_empty(), "no towns")
	eq(p.zones[p.start_zone()].difficulty, 1, "but a start")


## Can one walk from the first beach to the end of [param road] without swimming, and never far from the road?
func _walks_along(store: LandStore, road: PackedInt32Array, home: Homestead) -> bool:
	const OFF := 14
	var plan := store.plan
	var near: Dictionary[Vector2i, bool] = {}
	for k: int in road.size() - 1:
		var from := plan.tile_of(plan.cell_at(road[k]))
		var to := plan.tile_of(plan.cell_at(road[k + 1]))
		var area := Rect2i(from.min(to), (to - from).abs() + Vector2i.ONE).grow(OFF)
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				near[Vector2i(x, y)] = true
	for tile: Vector2i in home.road + home.branch:
		for y: int in range(-OFF, OFF + 1):
			for x: int in range(-OFF, OFF + 1):
				near[tile + Vector2i(x, y)] = true
	var goal := plan.tile_of(plan.cell_at(road[-1]))
	var todo := home.road.duplicate()
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if c == goal:
			return true
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := c + d
			if not near.has(next):
				continue
			near.erase(next)
			var chunk := store.chunk(LandChunk.of_tile(next))
			var i := posmod(next.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(next.x, LandChunk.SIZE)
			var ground := store.terrain.grounds[chunk.ground[i]]
			if chunk.solid[i] == 0 and not ground.swim and not ground.mire:
				todo.append(next)
	return false
