extends TestCase
## Forts: laid out from a seed so that everything can be walked to, their storeys, their place in
## the land, and how they are stored.

static var _stores: Dictionary = {}
static var _def: FortDef = null


func _fort_def() -> FortDef:
	if _def == null:
		_def = FortDef.parse(asset("content/fort.json"))
	return _def


func _new_store(plan: WorldPlan, folder: String = "") -> LandStore:
	var store := LandStore.new(plan, WorldDef.parse(asset("content/world.json")), TerrainDef.parse(asset("content/terrain.json")), folder)
	store.add_dungeons(DungeonDef.with_fort(DungeonDef.parse_all(asset("content/dungeons.json")), _fort_def()))
	return store


func _store(seed_value: int) -> LandStore:
	if not _stores.has(seed_value):
		var o := WorldPlanner.Options.new()
		o.world_tiles = 1024
		o.density = {"dungeon": 0.0, "mountain_dungeon": 0.0, "fort": 1.0}
		_stores[seed_value] = _new_store(WorldPlanner.plan(WorldDef.parse(asset("content/world.json")), o, seed_value))
	return _stores[seed_value]


func _fort(store: LandStore) -> FortSite:
	for f: WorldPlan.Placed in store.plan.features:
		if f.feature == "fort":
			var site := store.dungeon_in(f.cell) as FortSite
			if site != null:
				return site
	return null


func _game(store: LandStore, site: FortSite, enemies: bool = false) -> GameWorld:
	var t := defaults()
	if not enemies:
		t.enemy_count = 0
	var g := GameWorld.new(DungeonMap.generate(48, 48, 5), t, EnemyDef.parse_all(asset("content/enemies.json")), 5)
	var stream := LandStream.new(store)
	stream.in_step = true
	g.enter_land(stream, 5, site.front())
	g.update(0.01)
	return g


## Puts the hero on a cell of the fort.
func _put(g: GameWorld, site: FortSite, cell: Vector2) -> void:
	var at := (cell + Vector2(site.corner - g.map.origin)) * GridPhysics.TILE
	g.player.x = at.x
	g.player.y = at.y


## Walks the hero to a cell of the fort in small steps, straight on.
func _walk(g: GameWorld, site: FortSite, cell: Vector2) -> void:
	for _k: int in 400:
		var to := (cell + Vector2(site.corner - g.map.origin)) * GridPhysics.TILE
		if Vector2(g.player.x, g.player.y).distance_to(to) < 3.0:
			return
		g.has_move_target = true
		g.move_target = to
		g.update(1.0 / 60.0)


func _middle(r: Rect2i) -> Vector2:
	return Vector2(r.position) + Vector2(r.size) / 2.0


func test_every_fort_can_be_walked_everywhere() -> void:
	var sizes: Dictionary = {}
	var heights: Dictionary = {}
	for s: int in 12:
		var p := FortPlan.make(_fort_def(), s)
		check(p != null, "seed %d: a fort" % s)
		if p == null:
			continue
		sizes[p.size] = true
		var seen := p.reached()
		for level: int in p.levels():
			for c: Vector2i in p.walkable(level):
				if not seen.has(Vector3i(c.x, c.y, level)):
					check(false, "seed %d: %s on storey %d can't be reached" % [s, c, level])
					break
		# One way in: nothing else on the outer edge is open.
		for c: Vector2i in p.walkable(0):
			if c.x == 0 or c.y == 0 or c.x == p.size.x - 1 or c.y == p.size.y - 1:
				check(c.y == 0 and absi(c.x - p.gate) <= 2, "seed %d: only the gate leads out" % s)
		for corner: Vector2i in [Vector2i(1, 3), Vector2i(p.size.x - 2, 3), Vector2i(1, p.size.y - 4), Vector2i(p.size.x - 2, p.size.y - 4)]:
			var n := 0
			while p.at(corner, n) == FortPlan.ROOM or p.at(corner, n) == FortPlan.WALL:
				n += 1
			check(n >= 2, "seed %d: a tower at each corner" % s)
			heights[n] = true
	check(sizes.size() > 6, "different sizes")
	check(heights.size() > 2, "towers of different heights")


func test_a_fort_is_the_same_every_time_and_when_stored() -> void:
	var p := FortPlan.make(_fort_def(), 7)
	var again := FortPlan.make(_fort_def(), 7)
	eq(var_to_bytes(p.to_dict()), var_to_bytes(again.to_dict()), "the same seed gives the same fort")
	var back := FortPlan.from_dict(bytes_to_var(var_to_bytes(p.to_dict())), _fort_def())
	eq(var_to_bytes(back.to_dict()), var_to_bytes(p.to_dict()), "and so does storing it")


func test_rooms_have_what_they_are_for() -> void:
	var p := FortPlan.make(_fort_def(), 3)
	var ids: Dictionary = {}
	for t: FortPlan.Thing in p.things:
		ids[t.piece.id] = true
	for id: String in ["cook_fire", "fireplace", "well", "catapult"]:
		check(ids.has(id), "there is a %s" % id)
	check(not p.windows.is_empty() and not p.torches.is_empty(), "windows and torches")


func test_it_stands_in_the_land() -> void:
	var store := _store(1)
	var site := _fort(store)
	check(site != null, "a place for a fort")
	if site == null:
		return
	var map := LandWindow.build(store, LandStream.corner_for(site.front()))
	var from := site.front() - map.origin
	var reached := Terrain._reach(map._solid, map.width, map.height, from)
	var opening := site.stairs().moved(-map.origin).opening(false)[0]
	eq(reached[opening.y * map.width + opening.x], 1, "the way down can be walked to")
	eq((map.storeys[site.cell] as Array).size(), site.plan.levels() - 1, "every storey is ready")
	var bytes := site.to_bytes(site.map.seen)
	var back := DungeonSite.from_bytes(bytes, _fort_def()) as FortSite
	check(back != null, "it can be read back")
	if back != null:
		eq(back.plan.cells, site.plan.cells, "as it was")
		eq(back.corner, site.corner, "where it was")


func test_climbing_a_tower_and_back() -> void:
	var store := _store(1)
	var site := _fort(store)
	var g := _game(store, site)
	for f: FortFlight in site.plan.flights:
		if f.level != 0:
			continue
		_put(g, site, _middle(f.foot()))
		_walk(g, site, _middle(f.top()))
		eq(g.map.storey, 1, "up on the next storey")
		eq(g.map.fort, site, "of the fort")
		_walk(g, site, _middle(f.foot()))
		eq(g.map.storey, 0, "and down again")
	# Over the side of the stairs there is no way.
	var f: FortFlight = site.plan.flights[0]
	var side := Vector2(FortFlight.TOWARD[f.way].y, FortFlight.TOWARD[f.way].x).abs()
	for way: float in [-1.0, 1.0]:
		var beside := _middle(f.rect) + side * 1.5 * way
		if site.plan.walkable(0).has(Vector2i(beside.floor())):
			_put(g, site, beside)
			_walk(g, site, _middle(f.rect))
			eq(g.map.storey, 0, "not over its side")


func test_going_on_up_in_a_tower() -> void:
	var store := _store(1)
	var site := _fort(store)
	var g := _game(store, site)
	for f: FortFlight in site.plan.flights:
		if f.level == 0:
			_put(g, site, _middle(f.foot()))
			_walk(g, site, _middle(f.top()))
			break
	var game := SavedGame.from_bytes(SavedGame.of(g).to_bytes())
	eq(game.storey, 1, "saved upstairs")
	var other := _game(store, site)
	var stream := other.land
	other.resume(stream, game)
	other.update(0.01)
	eq(other.map.storey, 1, "and back there")
	near(other.player.x + other.map.origin.x * GridPhysics.TILE, g.player.x + g.map.origin.x * GridPhysics.TILE, 0.5, "on the same spot")


func test_enemies_live_in_it() -> void:
	var store := _store(1)
	var site := _fort(store)
	var g := _game(store, site, true)
	var inside := 0
	for e: Actors.Enemy in g.enemies:
		if site.is_inside(Vector2i((Vector2(e.x, e.y) / GridPhysics.TILE).floor()) + g.map.origin):
			inside += 1
	check(inside > 0, "on the ground floor")
	for f: FortFlight in site.plan.flights:
		if f.level == 0:
			g.climb(site, f, 1)
			break
	check(not g.enemies.is_empty(), "and upstairs")
	for e: Actors.Enemy in g.enemies:
		check(site.plan.at(Vector2i(site.cell_of(g.map, Vector2(e.x, e.y)).floor()), 1) != FortPlan.VOID, "on its floors")


func test_its_pictures_show_who_is_behind_a_wall() -> void:
	var painter := FortPainter.new(_fort_def())
	var p := FortPlan.make(_fort_def(), 3)
	var out := painter.outside(p)
	# The front wall by the gate, and the yard's first row right behind the front building.
	var column := p.gate - 4
	var tile := Vector2i(column, out.ground / FortPainter.T - 1)
	eq(out.hidden_by(tile), 0, "the front wall")
	eq(out.hidden_by(Vector2i(column, out.ground / FortPainter.T + 1)), 1000, "nothing in front of it")
	check(out.image.get_pixel(column * 16 + 8, out.ground - 8).a == 1.0, "it is solid")
	var inside := painter.storey(p, 0)
	eq(inside.hidden_by(tile), 1000, "cut open, nothing is hidden")
	check(inside.image.get_pixel(p.gate * 16 + 8, inside.ground - 72).a == 1.0, "the passage has a floor")


func test_walls_in_front_of_the_hero_open_up() -> void:
	var store := _store(3)
	var site := _fort(store)
	var g := _game(store, site)
	var look := FortLook.new(_fort_def())
	var x := site.plan.gate + 1
	var yard: int = range(1, site.plan.size.y).filter(func(y: int) -> bool: return site.plan.at(Vector2i(x, y), 0) == FortPlan.OPEN)[0]
	var see := func(cell: Vector2i, left: float) -> Vector2:
		var at := Vector2(cell + site.corner - g.map.origin) * GridPhysics.TILE
		var body := Rect2(at.x + 2.0, -at.y - 18.0, 12.0, 18.0)
		for _i: int in 60:
			look.see_through(g.map, body, cell.y + site.corner.y - g.map.origin.y, 1.0 / 60.0, 7.0, left)
		return body.get_center()
	var middle: Vector2 = see.call(Vector2i(x, yard), 0.2)
	near(look.open, 1.0, 0.001, "behind the front building")
	near(look._wall_at(middle), 0.2, 0.001, "little of it stays")
	check(look.shows(middle + Vector2(60.0, 0.0)) and not look.shows(middle + Vector2(120.0, 0.0)), "around the hero, not everywhere")
	var p := look._picture(site, FortLook.OUTSIDE)
	var hero := Vector2i(x, p.ground / FortPainter.T - 1 - yard)
	check(look._gives_way(site, g.map, p, hero) > 0, "the roof in front of the hero")
	check(look._gives_way(site, g.map, p, Vector2i(x, p.ground / FortPainter.T - 1)) == 0, "not the wall by the gate")
	see.call(Vector2i(x, -3), 0.2)
	eq(look.open, 0.0, "nothing in front: closed again")
	look.close()


func test_the_top_of_a_battlement_hides_what_is_behind_it() -> void:
	var store := _store(3)
	var site := _fort(store)
	var g := _game(store, site)
	var look := FortLook.new(_fort_def())
	var p := look._picture(site, FortLook.OUTSIDE)
	var found := 0
	for i: int in p.peaks.size():
		var tile := Vector2i(i % p.across, i / p.across)
		var behind := FortLook._behind(g.map, p, tile)
		# Free ground that only the upper part of a battlement reaches into.
		if p.peaks[i] == 0 or p.cover[i] != 0 or site.plan.at(behind, 0) != FortPlan.OPEN:
			continue
		found += 1
		check(p.peak_height(tile) in [FortPainter.MERLON - 16, FortPainter.CRENEL - 16], "as high as it is painted")
		var at := Vector2(behind + site.corner - g.map.origin) * GridPhysics.TILE
		var row := behind.y + site.corner.y - g.map.origin.y
		check(look.hides(g.map, Rect2(at.x + 2.0, -at.y - 4.0, 12.0, 4.0), row), "whoever stands there is behind it")
		check(not look.hides(g.map, Rect2(at.x + 2.0, -at.y - 16.0, 12.0, 2.0), row), "but not above it")
		look._row = behind.y + site.corner.y
		eq(look._gives_way(site, g.map, p, tile), p.peak_height(tile), "and it opens up with the rest")
	check(found > 0, "the yard has such places")
	look.close()


func test_the_edges_of_a_home_open_up_with_the_rest() -> void:
	var image := Image.create_empty(48, 32, false, Image.FORMAT_RGBA8)
	# Leaves that fill the middle tile, and reach 3 px into those beside it.
	image.fill_rect(Rect2i(13, 0, 22, 32), Color.GREEN)
	var painter := FortPainter.new(_fort_def())
	painter._images["res://assets/leaves"] = image
	var site := FortSite.new()
	site.plan = FortPlan.new()
	site.plan.size = Vector2i(3, 1)
	site.plan.face = "leaves"
	var cells := PackedByteArray()
	cells.resize(3)
	cells.fill(FortPlan.VOID)
	site.plan.cells = [cells]
	var p := painter.outside(site.plan)
	var look := FortLook.new(_fort_def())
	var open := PackedByteArray()
	open.resize(64)
	var map := DungeonMap.new(8, 8, open, 1, 1)
	look._row = 1
	for y: int in 2:
		check(p.hidden_by(Vector2i(1, y)) == 0, "the middle hides who is behind it")
		for x: int in [0, 2]:
			check(p.hidden_by(Vector2i(x, y)) == 1000, "its edges don't")
			eq(look._gives_way(site, map, p, Vector2i(x, y)), FortPainter.T, "but they open up too")
	look._row = 0
	eq(look._gives_way(site, map, p, Vector2i(0, 0)), 0, "only for who is behind it")
	look.close()


func test_walking_along_a_battlement_changes_nothing() -> void:
	var painter := FortPainter.new(_fort_def())
	eq((painter._tiles["merlon"] as Image).get_height(), FortPainter.MERLON, "a merlon's height")
	eq((painter._tiles["crenel"] as Image).get_height(), FortPainter.CRENEL, "a crenel's height")
	var p := FortPlan.make(_fort_def(), 3)
	var out := painter.outside(p)
	var whole := 0
	var hidden := 0
	for level: int in range(1, p.levels()):
		for y: int in p.size.y:
			for x: int in p.size.x:
				var c := Vector2i(x, y)
				if p.at(c, level) != FortPlan.PARAPET:
					continue
				var high := 0
				for part: Rect2i in FortLook.battlement(out, c, level):
					high += part.size.y
					check(out.hidden_by(part.position / 16) >= y, "%s on %d shows only what nothing nearer hides" % [c, level])
				if high == (FortPainter.MERLON if (x + y) % 2 == 0 else FortPainter.CRENEL):
					whole += 1
				elif high == 0:
					hidden += 1
	check(whole > 0, "most stand free")
	check(hidden > 0, "a tower hides some")


func test_pieces_have_sprites() -> void:
	for id: String in _fort_def().pieces:
		var piece: FortDef.Piece = _fort_def().pieces[id]
		check(PixelAssets.parse_sprite(asset(piece.sprite_path)) != null, id)


func test_down_to_the_basement_and_back() -> void:
	var store := _store(1)
	var site := _fort(store)
	var g := _game(store, site)
	var stairs := site.stairs()
	var steps := Stairwell.steps(site.flip)
	# From the top of the first flight on past the landing.
	for deep: int in [Stairwell.FLIGHT + 2, Stairwell.FLIGHT]:
		for c: Vector2i in steps:
			if int(steps[c]) != deep:
				continue
			var at := Vector2(stairs.upper + c - g.map.origin) if g.below == null else Vector2(site.map.stairs[0].lower + c)
			g.player.x = (at.x + 0.5) * GridPhysics.TILE
			g.player.y = (at.y + 0.5) * GridPhysics.TILE
			break
		g.update(0.01)
		eq(g.below, site if deep > Stairwell.FLIGHT else null, "in the basement" if deep > Stairwell.FLIGHT else "and up again")


func test_nobody_hops_over_its_walls() -> void:
	var store := _store(1)
	var site := _fort(store)
	var g := _game(store, site)
	for storey: int in [0, 1]:
		if storey == 1:
			for f: FortFlight in site.plan.flights:
				if f.level == 0:
					g.climb(site, f, 1)
					break
		for c: Vector2i in site.plan.walkable(storey):
			_put(g, site, Vector2(c) + Vector2(0.5, 0.5))
			for d: Vector2i in Terrain.N4:
				var wants := Vector2(d) * 100.0
				if g.gap_landing(g.player.x, g.player.y, wants) != Vector2.INF or g.ledge_drop(g.player.x, g.player.y, wants) != Vector2.INF:
					check(false, "a way over a wall from %s on storey %d" % [c, storey])
					return
