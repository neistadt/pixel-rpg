extends TestCase
## Dungeons under a mountain of their own: caves on several sides, a ground floor joining
## them, enemies in it, and how they are stored and mapped.

static var _stores: Dictionary = {}


func _store(seed_value: int) -> LandStore:
	if not _stores.has(seed_value):
		var world := WorldDef.parse(asset("content/world.json"))
		var o := WorldPlanner.Options.new()
		o.world_tiles = 1024
		o.density = {"dungeon": 0.0, "mountain_dungeon": 1.0}
		var store := LandStore.new(WorldPlanner.plan(world, o, seed_value), world, TerrainDef.parse(asset("content/terrain.json")))
		store.add_dungeons(DungeonDef.parse_all(asset("content/dungeons.json")))
		_stores[seed_value] = store
	return _stores[seed_value]


func _all(store: LandStore) -> Array[MountainSite]:
	var out: Array[MountainSite] = []
	for f: WorldPlan.Placed in store.plan.features:
		if f.feature == "mountain_dungeon":
			out.append(store.dungeon_in(f.cell) as MountainSite)
	return out


func _window(store: LandStore, site: DungeonSite) -> DungeonMap:
	return LandWindow.build(store, LandStream.corner_for(site.front()))


func _game(store: LandStore, site: DungeonSite) -> GameWorld:
	var g := GameWorld.new(DungeonMap.generate(48, 48, 5), defaults(), EnemyDef.parse_all(asset("content/enemies.json")), 5)
	var stream := LandStream.new(store)
	stream.in_step = true
	g.enter_land(stream, 5, site.front())
	g.update(0.01)
	return g


func _put(g: GameWorld, tile: Vector2i) -> void:
	g.player.x = (tile.x - g.map.origin.x + 0.5) * GridPhysics.TILE
	g.player.y = (tile.y - g.map.origin.y + 0.5) * GridPhysics.TILE


func test_all_caves_lead_to_the_stairs() -> void:
	var found := 0
	for s: int in [1, 3]:
		var store := _store(s)
		var bare := LandStore.new(store.plan, WorldDef.parse(asset("content/world.json")), store.terrain)
		for site: MountainSite in _all(store):
			check(site != null, "seed %d: no place for a mountain" % s)
			if site == null:
				continue
			found += 1
			check(site.mouths().size() >= 2, "seed %d: several caves" % s)
			var map := _window(store, site)
			var w := map.width
			var from := site.front() - map.origin
			var reached := Terrain._reach(map._solid, w, map.height, from)
			var opening := site.stairs().moved(-map.origin).opening(false)[0]
			check(reached[opening.y * w + opening.x] == 1, "seed %d: the stairs can be walked to" % s)
			for mouth: DungeonSite.Mouth in site.mouths():
				var front := site.front_of(mouth) - map.origin
				eq(reached[front.y * w + front.x], 1, "seed %d: in front of a cave" % s)
			for c: Vector2i in site.open_cells():
				var at := site.corner + c - map.origin
				if reached[at.y * w + at.x] == 0:
					check(false, "seed %d: a part of the ground floor is closed off" % s)
					break
			# The mountain closes nothing off outside, and is only open at its caves.
			var before := Terrain._reach(LandWindow.build(bare, LandStream.corner_for(site.front()))._solid, w, map.height, from)
			var lost := 0
			for i: int in before.size():
				lost += 1 if before[i] == 1 and reached[i] == 0 and map._solid[i] == 0 else 0
			eq(lost, 0, "seed %d: ground cut off" % s)
			# Without its doors nobody gets in.
			var shut := map._solid.duplicate()
			for mouth: DungeonSite.Mouth in site.mouths():
				for c: Vector2i in mouth.cells(0):
					var at := site.corner + c - map.origin
					shut[at.y * w + at.x] = 1
			eq(Terrain._reach(shut, w, map.height, from)[opening.y * w + opening.x], 0, "seed %d: another way in" % s)
	check(found >= 3, "enough mountains to tell (%d)" % found)


func test_caves_are_cut_into_level_rock() -> void:
	var store := _store(1)
	for site: MountainSite in _all(store):
		for mouth: DungeonSite.Mouth in site.mouths():
			for c: Vector2i in mouth.cells(0):
				check(site.covers(c) and not site.covers(c - mouth.into), "a cave is at the mountain's edge")
				eq(site._ledge(c), 0, "in its lowest face")
			var map := _window(store, site)
			for deep: int in [-1, -2, -3]:
				for c: Vector2i in mouth.cells(deep):
					var at := site.corner + c - map.origin
					eq(map.tiers[at.y * map.width + at.x], site.level, "and level with the land")


func test_stored_and_read_again() -> void:
	var site := _all(_store(1))[0]
	var again := DungeonSite.from_bytes(site.to_bytes(site.map.seen)) as MountainSite
	check(again != null, "it is a mountain again")
	if again == null:
		return
	eq(again.open_cells(), site.open_cells(), "the same floor")
	eq(again._rise, site._rise, "the same rock")
	eq(again.corner, site.corner, "in the same place")
	eq(again.stairs().upper, site.stairs().upper, "the same stairs")
	eq(again.mouths().size(), site.mouths().size(), "the same caves")
	for i: int in site.mouths().size():
		eq([again.mouths()[i].door, again.mouths()[i].into], [site.mouths()[i].door, site.mouths()[i].into], "cave %d" % i)


func test_enemies_live_on_its_ground_floor() -> void:
	var store := _store(1)
	var site := _all(store)[0]
	var g := _game(store, site)
	var inside := 0
	var settled := 0
	for e: Actors.Enemy in g.enemies:
		var tile := Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE)) + g.map.origin
		if site.is_inside(tile):
			inside += 1
			# The others of a pack aren't counted.
			settled += 0 if e.lives_in.is_empty() else 1
	check(inside > 0, "enemies inside")
	eq(g._count_enemies().get(DungeonMap.ZONE_DUNGEON, 0), settled, "all in the mountain")
	check(g.enemies.size() > inside, "and outside")


func test_each_cave_is_mapped_when_seen() -> void:
	var store := _store(1)
	var site := _all(store)[0]
	var g := _game(store, site)
	var atlas := g.land.atlas
	var count := 0
	for mouth: DungeonSite.Mouth in site.mouths():
		_put(g, site.front_of(mouth))
		g.update_sight()
		g.update(0.01)
		count += 1
		check((atlas.entrances.get(site.cell, []) as Array).has(site.front_of(mouth)), "cave %d is on the map" % count)
	eq((atlas.entrances[site.cell] as Array).size(), site.mouths().size(), "each once")
	var kept := WorldAtlas.new(store.plan)
	kept.restore(WorldAtlas.pack(atlas.snapshot()))
	eq(kept.entrances, atlas.entrances, "and stored")
	# Worlds from before there were several know one tile per dungeon.
	var old := atlas.snapshot()
	for i: int in old.size():
		if old[i] is Dictionary and (old[i] as Dictionary).has(site.cell) and (old[i] as Dictionary)[site.cell] is Array:
			old[i] = {site.cell: site.front()}
	kept = WorldAtlas.new(store.plan)
	kept.restore(WorldAtlas.pack(old))
	eq(kept.entrances, {site.cell: [site.front()]}, "an older map is understood")


func test_inside_is_a_dungeon() -> void:
	var store := _store(1)
	var site := _all(store)[0]
	var g := _game(store, site)
	check(g.dungeon_here() == null, "outside")
	_put(g, site.corner + site.mouths()[0].cells(4)[0])
	g.update_sight()
	check(g.dungeon_here() == site, "inside")
	var tile := site.corner + site.mouths()[0].cells(4)[0]
	check(g.map.zone_at(tile.x - g.map.origin.x, tile.y - g.map.origin.y) == DungeonMap.ZONE_DUNGEON, "in the dark")
