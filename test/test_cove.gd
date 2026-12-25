extends TestCase
## The shut-in beach a new world starts on, and the start with nothing in hand.

const FOLDER := "user://test_worlds/cove"

var _world: WorldDef = null
var _terrain: TerrainDef = null
var _scenery: SceneryDef = null


func _store(seed_value: int, folder: String = "", race: String = "human", tiles: int = 2048) -> LandStore:
	_world = WorldDef.parse(asset("content/world.json"))
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	_scenery = SceneryDef.parse(asset("content/scenery.json"))
	check(_scenery != null and _scenery.cove != null, "data: " + PixelAssets.last_error)
	# Smaller than a real world: that makes no difference around the start.
	var o := WorldPlanner.Options.from_tuning(defaults())
	o.world_tiles = tiles
	var plan := LandStore.plan_for(folder, _world, o, seed_value, race)
	var store := LandStore.new(plan, _world, _terrain, folder)
	store.scenery = _scenery
	return store


func _gear() -> Equipment:
	return Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))


## A new game with nothing in hand, on the beach of [param store].
func _game(store: LandStore, gear: Equipment = null, tile: Vector2i = Vector2i.MAX) -> GameWorld:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	defs.append_array(EnemyDef.parse_all(asset("content/animals.json")))
	var t := defaults()
	t.animal_count = 0
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, defs, 1)
	w.pickup_defs = PickupDef.parse_all(asset("content/pickups.json"))
	if gear == null:
		gear = _gear()
		gear.apply_dict(Equipment.NOTHING)
	gear.give_to(w)
	var stream := LandStream.new(store)
	stream.in_step = true
	stream.home = store.plan.tile_of(store.plan.start)
	w.enter_land(stream, 1, stream.home if tile == Vector2i.MAX else tile)
	while stream.loading:
		w.update(0.0)
	return w


func _guard(w: GameWorld, id: String) -> Actors.Enemy:
	for e: Actors.Enemy in w.enemies:
		if e.def.id == id:
			return e
	return null


func _stand(w: GameWorld, at: Vector2) -> void:
	w.player.x = at.x
	w.player.y = at.y


## Cells that can be walked or swum to from [param from], all water counted as open.
func _reached(map: DungeonMap, from: Vector2i) -> Dictionary:
	var seen: Dictionary = {from: true}
	var queue: Array[Vector2i] = [from]
	var k := 0
	while k < queue.size():
		var at := queue[k]
		k += 1
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var c := at + d
			if not seen.has(c) and (not map.is_solid(c.x, c.y) or map.is_swim(c.x, c.y)) and map.ground_at(c.x, c.y) != null:
				seen[c] = true
				queue.append(c)
	return seen


## Rock wherever the sea is too strong to swim or wade against.
func _wall_off_the_current(map: DungeonMap, cove: Cove) -> void:
	for y: int in cove.size.y:
		for x: int in cove.size.x:
			var tile := cove.corner + Vector2i(x, y)
			if cove.current((Vector2(tile) + Vector2(0.5, 0.5)) * 16.0).length() > 0.7:
				var i := (tile.y - map.origin.y) * map.width + tile.x - map.origin.x
				map._solid[i] = 1
				map.ground[i] = map.terrain.ground_index("crag")


func test_the_only_way_off_the_first_beach_is_past_the_stubborn_crab() -> void:
	for seed_value: int in [42, 5, 15]:
		var store := _store(seed_value)
		var name := "seed %d" % seed_value
		var cove := store.start_cove()
		check(cove != null, name + ": there is one")
		if cove == null:
			continue
		var map := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
		var hero := store.start_scene().hero - map.origin
		var out := cove.exit - map.origin
		var all := _reached(map, hero)
		check(all.has(out), name + ": you can get out")
		check(all.has(Vector2i((store.start_scene().loot_at).floor()) - map.origin), name + ": and to the sword")
		# With the gate shut, not even by swimming: nobody gets far against the current.
		var sea := 0
		for y: int in cove.size.y:
			for x: int in cove.size.x:
				var tile := cove.corner + Vector2i(x, y)
				if cove.at(tile) == Cove.SEA:
					sea += 1
					check(map.is_swim(tile.x - map.origin.x, tile.y - map.origin.y) or map.ground_at(tile.x - map.origin.x, tile.y - map.origin.y).wade, name + ": water")
				if cove.piece_at(cove.corner + Vector2i(x, y)) == "gate":
					var c := cove.corner + Vector2i(x, y) - map.origin
					map._solid[c.y * map.width + c.x] = 1
		_wall_off_the_current(map, cove)
		check(sea > 20, "%s: open sea (%d)" % [name, sea])
		var shut := _reached(map, hero)
		check(not shut.has(out), name + ": only through the gate")
		check(shut.size() > 250, name + ": there is a beach to walk on")
		for i: int in cove.foes.size():
			var at := Vector2i(cove.posts[i].floor())
			check(cove.is_inside(at), "%s: %s stands inside" % [name, cove.foes[i]])


func test_no_tree_hides_the_sword() -> void:
	for seed_value: int in [5, 628]:
		var store := _store(seed_value)
		var map := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
		var at := Vector2i(store.start_scene().loot_at.floor()) - map.origin
		for y: int in range(-2, 2):
			for x: int in range(-1, 2):
				eq(map.tree_at(at.x + x, at.y + y), 0, "seed %d" % seed_value)


func test_the_sword_lies_there_until_it_is_taken() -> void:
	var w := _game(_store(42))
	check(w.weapon.unarmed and not w.has_shield() and w.gear.ranged_weapon() == null, "nothing in hand")
	eq(w.pickups.size(), 1, "the sword")
	var sword := w.pickups[0]
	for _i: int in 120 * 20:
		w.update(1.0 / 120.0)
	eq(w.pickups.size(), 1, "it doesn't fade")
	_stand(w, Vector2(sword.x, sword.y))
	w.update(1.0 / 120.0)
	eq(w.pickups.size(), 0, "taken")
	eq(w.weapon.id, "short_sword", "in hand")
	check(w.gear_changed, "the view is told")
	w.ashore.settle(w)
	eq(w.pickups.size(), 0, "there is only one")
	check(w.gear.wear(w, "short_sword", false) and w.weapon.unarmed, "put away")
	w.ashore.settle(w)
	eq(w.pickups.size(), 0, "no second one for who has it in the bag")
	var armed := _game(_store(42), _gear())
	eq(armed.pickups.size(), 0, "none for who has a weapon already")


func test_the_valley_is_open_country_around_the_crabs() -> void:
	for seed_value: int in [42, 5, 39, 81]:
		var store := _store(seed_value)
		var name := "seed %d" % seed_value
		var cove := store.start_cove()
		var map := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
		var from := Vector2i.ZERO
		var tiles := 0
		_wall_off_the_current(map, cove)
		var middle := Vector2.ZERO
		for i: int in cove.foes.size():
			if cove.foes[i] == "stubborn_crab":
				from = Vector2i(cove.posts[i].floor()) - map.origin
			elif cove.foes[i] == "beach_crab":
				middle += cove.posts[i] / cove.foes.count("beach_crab")
		for y: int in cove.size.y:
			for x: int in cove.size.x:
				var tile := cove.corner + Vector2i(x, y)
				var piece := cove.piece_at(tile)
				tiles += int(cove.is_inside(tile) and not ["beach", "gate", "mud", "deep_mud", "bank", "exit"].has(piece))
				# Nobody has to go near the crabs, or swim.
				if Vector2(tile).distance_to(middle) < 8.0 or piece == "pond" or piece == "beach":
					var c := tile - map.origin
					map._solid[c.y * map.width + c.x] = 1
		check(tiles > 400, "%s: wide (%d tiles)" % [name, tiles])
		var all := _reached(map, from)
		check(all.has(cove.exit - map.origin), name + ": a way around the crabs")
		# But the mud is in the way of everybody.
		for y: int in cove.size.y:
			for x: int in cove.size.x:
				if cove.piece_at(cove.corner + Vector2i(x, y)) == "deep_mud":
					var c := cove.corner + Vector2i(x, y) - map.origin
					map._solid[c.y * map.width + c.x] = 1
		check(not _reached(map, from).has(cove.exit - map.origin), name + ": and none around the mud")


func test_the_sea_carries_swimmers_back_until_they_have_been_through_the_mud() -> void:
	var store := _store(42)
	var w := _game(store)
	var cove := w.map.cove
	# Where the current starts, as far out as there is.
	var at := Vector2.ZERO
	var away := Vector2.ZERO
	for i: int in cove.cells.size():
		var tile := cove.corner + Vector2i(i % cove.size.x, i / cove.size.x)
		var by := cove.current((Vector2(tile) + Vector2(0.5, 0.5)) * 16.0)
		if by.length() > 0.25 and by.length() < 0.35 and w.map.is_swim(tile.x - w.map.origin.x, tile.y - w.map.origin.y) and cove.at(tile - Vector2i(by.normalized().round()) * 4) == Cove.SEA:
			at = (Vector2(tile - w.map.origin) + Vector2(0.5, 0.5)) * 16.0
			away = -by.normalized()
			break
	check(at != Vector2.ZERO, "there is open sea")
	for gone: bool in [false, true]:
		_stand(w, at)
		w.swim.active = true
		w.swim.entry = at
		if gone:
			w.mud.crossed = true
		w.has_move_target = true
		var farthest := 0.0
		# In the world, since the window may move along.
		var began := at + Vector2(w.map.origin) * 16.0
		for i: int in 120 * 3:
			w.stamina.value = 100.0
			w.move_target = Vector2(w.player.x, w.player.y) + away * 200.0
			if i % 60 == 0:
				w.dash(away, false)
			w.update(1.0 / 120.0)
			farthest = maxf(farthest, (Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * 16.0 - began).dot(away))
		if gone:
			check(farthest > 64.0, "then the sea is open (%.0f)" % farthest)
		else:
			# Three tiles out it is stronger than anybody (Cove.CURRENT).
			check(farthest < 48.0, "no farther (%.0f)" % farthest)
	w.enter_land(w.land, 1, w.land.home)
	check(not w.mud.crossed, "a new game starts with the current again")


func test_rocks_show_where_the_cliffs_end_in_the_sea() -> void:
	for seed_value: int in [4, 42]:
		var store := _store(seed_value)
		var cove := store.start_cove()
		var map := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
		var shallow := 0
		for i: int in cove.cells.size():
			var c := cove.corner + Vector2i(i % cove.size.x, i / cove.size.x) - map.origin
			var g := map.ground_at(c.x, c.y)
			shallow += int(cove.cells[i] == Cove.SEA and g != null and g.wade)
		var boulders := 0
		var rocks := 0
		for p: Scenery.Prop in map.props:
			if not p.def.id.begins_with("reef"):
				continue
			var tile := Vector2i((p.at + (Vector2.ZERO if not p.def.blocks.is_empty() else Vector2(0.5, 0.5))).floor())
			eq(cove.at(tile), Cove.SEA, "only where the current is")
			rocks += 1
			if not p.def.blocks.is_empty():
				boulders += 1
				var c := tile - map.origin
				check(map.is_solid(c.x, c.y) and map.ground_at(c.x, c.y).wade, "boulders stand in the shallows and block them")
		check(shallow > 10 and rocks > shallow * 0.45 and boulders > 2, "seed %d: %d rocks, %d boulders on %d shallow tiles" % [seed_value, rocks, boulders, shallow])
		var again := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
		eq(again.props.size(), map.props.size(), "always the same")


func test_a_beach_cut_off_from_the_gap_is_joined_again() -> void:
	_forget()
	var cove := _store(42, FOLDER).start_cove()
	# As David found it: rocks across the end of the strip before the gap.
	var gap := Vector2i.ZERO
	var d := Vector2i.ZERO
	for i: int in cove.cells.size():
		var tile := cove.corner + Vector2i(i % cove.size.x, i / cove.size.x)
		for to: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if cove.piece_at(tile) == "gate" and cove.piece_at(tile + to) == "beach":
				gap = tile
				d = to
	var cut := cove.size.x * cove.size.y
	for far: int in [3, 4]:
		for off: int in range(-60, 61):
			var c := gap + d * far + Vector2i(d.y, d.x) * off - cove.corner
			if Rect2i(Vector2i.ZERO, cove.size).has_point(c) and cove.at(c + cove.corner) == Cove.BEACH:
				cove.cells[c.y * cove.size.x + c.x] = Cove.ROCK
				cut -= 1
	check(cut < cove.size.x * cove.size.y, "cut off")
	var file := FileAccess.open(FOLDER.path_join("human_" + LandStore.COVE_FILE), FileAccess.WRITE)
	file.store_buffer(cove.to_bytes())
	file.close()
	var store := _store(42, FOLDER)
	var map := LandWindow.build(store, LandStream.corner_for(store.start_scene().hero))
	check(_reached(map, store.start_scene().hero - map.origin).has(store.start_cove().exit - map.origin), "you can get out again")
	_forget()


func test_the_mud_has_no_straight_edges() -> void:
	for seed_value: int in [42, 81]:
		var cove := _store(seed_value).start_cove()
		# How far along the way the deep mud begins and ends, from side to side.
		var way := cove.inland
		var near: Dictionary[int, int] = {}
		var far: Dictionary[int, int] = {}
		for y: int in cove.size.y:
			for x: int in cove.size.x:
				if cove.piece_at(cove.corner + Vector2i(x, y)) == "deep_mud":
					var u := x * way.x + y * way.y
					var v := x * way.y + y * way.x
					near[v] = mini(int(near.get(v, 1000)), u)
					far[v] = maxi(int(far.get(v, -1000)), u)
		var begins: Dictionary[int, bool] = {}
		var ends: Dictionary[int, bool] = {}
		for v: int in near:
			begins[near[v]] = true
			ends[far[v]] = true
		check(begins.size() >= 3 and ends.size() >= 3, "seed %d: it winds (%d, %d)" % [seed_value, begins.size(), ends.size()])


func test_a_cove_from_before_the_valley_still_loads() -> void:
	var cove := _store(42).start_cove()
	var stored: Array = bytes_to_var(cove.to_bytes())
	stored.resize(11)
	var old := Cove.from_bytes(var_to_bytes(stored))
	check(old != null and old.cells == cove.cells and old.grown.size() == old.pieces.size(), "with as many trees everywhere")


## The way inland at the stubborn crab.
func _way(w: GameWorld) -> Vector2:
	var cove := w.map.cove
	var best := Vector2.ZERO
	var crab := Vector2i(cove.posts[0].floor())
	for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if cove.piece_at(crab + d) == "gate" and cove.piece_at(crab + d * 5) == "valley":
			best = Vector2(d)
	return best


func test_the_stubborn_crab_stays_until_a_sword_hits_it() -> void:
	var w := _game(_store(42))
	var crab := _guard(w, "stubborn_crab")
	check(crab != null, "it is there")
	if crab == null:
		return
	var at := Vector2(crab.x, crab.y)
	var way := _way(w)
	check(way != Vector2.ZERO, "in the gap")
	# A little off the middle: then it has to find its way along the gap.
	at += way.orthogonal() * 2.0
	_stand(w, at - way * 16.0)
	for i: int in 120 * 6:
		if i % 60 == 0:
			w.queue_attack()
		w.update(1.0 / 120.0)
		_stand(w, at - way * 16.0)
	eq(crab.hp, 3, "punches bounce off")
	near(Vector2(crab.x, crab.y).distance_to(at), 2.0, 0.01, "it doesn't move")
	eq(w.player.hp, w.player.max_hp, "it doesn't hurt anybody")
	w.gear.take("short_sword")
	w.gear.give_to(w)
	w.queue_attack()
	for _i: int in 120 * 2:
		w.update(1.0 / 120.0)
	check(_guard(w, "stubborn_crab") == null, "a sword gets it out")
	check(Vector2(crab.x, crab.y).distance_to(at) > 60.0, "and it makes off")
	w.ashore.settle(w)
	check(_guard(w, "stubborn_crab") == null, "for good")


func test_crabs_come_out_of_the_sand_all_around() -> void:
	var w := _game(_store(42), _gear())
	var crabs: Array[Actors.Enemy] = []
	var middle := Vector2.ZERO
	for e: Actors.Enemy in w.enemies:
		if e.def.id == "beach_crab":
			crabs.append(e)
			middle += Vector2(e.x, e.y)
	eq(crabs.size(), 6, "a bunch")
	middle /= crabs.size()
	for _i: int in 120:
		w.update(1.0 / 120.0)
	check(crabs.all(func(e: Actors.Enemy) -> bool: return Wildlife.is_hidden(e)), "nobody to be seen from afar")
	_stand(w, middle)
	w.camera = middle
	for _i: int in 120 * 2:
		w.update(1.0 / 120.0)
	check(crabs.all(func(e: Actors.Enemy) -> bool: return not Wildlife.is_hidden(e)), "all out")
	check(crabs.all(func(e: Actors.Enemy) -> bool: return Vector2(e.x - w.player.x, e.y - w.player.y).length() > 40.0), "but not here yet")
	eq(w.player.hp, w.player.max_hp, "time to look around")
	for _i: int in 120 * 2:
		w.update(1.0 / 120.0)
	var sides: Dictionary = {}
	for e: Actors.Enemy in crabs:
		var off := Vector2(e.x - w.player.x, e.y - w.player.y)
		if off.length() < 60.0:
			sides[Vector2i(off.sign())] = true
	check(sides.size() >= 3, "closing in from all sides (%d)" % sides.size())


func test_no_monsters_on_the_beach() -> void:
	for seed_value: int in [42, 5]:
		var w := _game(_store(seed_value))
		var cove := w.map.cove
		for i: int in cove.foes.size():
			check(cove.piece_at(Vector2i(cove.posts[i].floor())) != "beach", "%d: %s is not on it" % [seed_value, cove.foes[i]])
		w.tuning().animal_count = 70
		w.tuning().enemy_count = 20
		for _i: int in 120 * 8:
			w.update(1.0 / 120.0)
		for e: Actors.Enemy in w.enemies:
			var tile := Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE)) + w.map.origin
			check(cove.piece_at(tile) != "beach", "%d: %s came onto it" % [seed_value, e.def.id])


func test_trees_grow_in_the_valley_and_leave_the_way_and_the_crabs_alone() -> void:
	var store := _store(42)
	store.cove_kind = "meadow,wooded"
	var w := _game(store)
	var cove := w.map.cove
	var grown: Dictionary[String, int] = {}
	for y: int in w.map.height:
		for x: int in w.map.width:
			if w.map.tree_at(x, y) > 0:
				var piece := cove.piece_at(Vector2i(x, y) + w.map.origin)
				grown[piece] = int(grown.get(piece, 0)) + 1
	check(int(grown.get("valley", 0)) > 5, "the valley has trees")
	check(int(grown.get("thicket", 0)) > 10, "and thick woods")
	for piece: String in ["gate", "hollow", "pond", "mud", "deep_mud", "exit"]:
		eq(int(grown.get(piece, 0)), 0, "none in the way: %s" % piece)
	for e: Actors.Enemy in w.enemies:
		check(w.map.tree_at(floori(e.x / 16.0), floori(e.y / 16.0)) == 0, "nobody stands in a tree")


func test_nobody_squeezes_or_dashes_past_the_stubborn_crab() -> void:
	var w := _game(_store(42))
	var crab := _guard(w, "stubborn_crab")
	var way := _way(w)
	for off: float in [-3.0, 0.0, 3.0]:
		_stand(w, Vector2(crab.x, crab.y) - way * 20.0 + way.orthogonal() * off)
		w.has_move_target = true
		for i: int in 120 * 3:
			w.move_target = Vector2(w.player.x, w.player.y) + way * 60.0
			if i % 90 == 0:
				w.dash(way, false)
			w.update(1.0 / 120.0)
		var past := (Vector2(w.player.x, w.player.y) - Vector2(crab.x, crab.y)).dot(way)
		check(past < 0.0, "still before it, from %d px off (%.0f)" % [off, past])


func test_who_is_beaten_and_what_is_carried_is_saved() -> void:
	var store := _store(42)
	var w := _game(store)
	w.gear.take("short_sword")
	w.gear.give_to(w)
	_guard(w, "stubborn_crab").hp = 0
	w.update(1.0 / 120.0)
	var g := SavedGame.from_bytes(SavedGame.of(w).to_bytes())
	eq(str(g.gear["melee"]), "short_sword", "the gear")
	var gear := _gear()
	gear.apply_dict(g.gear)
	check(not gear.can_swap() and not gear.shield_equipped(), "and only that")
	var again := _game(store, gear)
	check(_guard(again, "stubborn_crab") != null, "a new game has it back")
	again.resume(again.land, g)
	while again.land.loading:
		again.update(0.0)
	check(_guard(again, "stubborn_crab") == null, "the saved one hasn't")
	check(_guard(again, "beach_crab") != null, "the others are still there")


func test_old_worlds_keep_their_open_beach_and_new_ones_their_cove() -> void:
	_forget()
	var store := _store(42, FOLDER)
	var cove := store.start_cove()
	check(cove != null and FileAccess.file_exists(FOLDER.path_join("human_" + LandStore.COVE_FILE)), "stored")
	var again := _store(42, FOLDER).start_cove()
	check(again != null and again.cells == cove.cells and again.corner == cove.corner, "read back the same")
	# As it was before there were any.
	DirAccess.remove_absolute(FOLDER.path_join("human_" + LandStore.COVE_FILE))
	eq(_store(42, FOLDER).start_cove(), null, "none in a world from before")
	# Another race starts on another beach of the same world, and has that one shut in too.
	var elf := _store(42, FOLDER, "elf")
	check(elf.plan.start != store.plan.start and elf.plan.zone == store.plan.zone, "the same world, another beach")
	check(elf.start_cove() != null and _store(42, FOLDER, "elf").start_cove() != null, "with a cove of its own")
	_forget()


func _forget() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))
		DirAccess.remove_absolute(FOLDER)


func test_past_the_tutorial_the_hero_is_out_with_the_sword() -> void:
	var store := _store(42)
	var gear := _gear()
	gear.apply_dict(Equipment.NOTHING)
	gear.take("short_sword")
	var w := _game(store, gear, store.start_cove().exit)
	var tile := Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin
	eq(tile, store.start_cove().exit, "at the way out")
	check(["", "exit"].has(w.map.cove.piece_at(tile)), "past the mud")
	eq(w.weapon.id, "short_sword", "in hand")
	eq(w.pickups.size(), 0, "none on the beach")


func test_nothing_is_in_the_way_while_the_hero_wakes_up() -> void:
	for seed_value: int in [1, 74]:
		var store := _store(seed_value)
		var scene := store.start_scene()
		var map := LandWindow.build(store, LandStream.corner_for(scene.hero))
		eq(scene.views.size(), 2, "sideways and upright")
		check(scene.views[0].size == Vector2(scene.views[1].size.y, scene.views[1].size.x), "turned")
		for v: Rect2 in scene.views:
			check(not v.has_point(scene.loot_at), "seed %d: the sword is out of sight" % seed_value)
			for y: int in range(floori(v.position.y) - 4, ceili(v.end.y)):
				for x: int in range(floori(v.position.x) - 2, ceili(v.end.x) + 2):
					eq(map.tree_at(x - map.origin.x, y - map.origin.y), 0, "seed %d: no tree or crown" % seed_value)
					if v.has_point(Vector2(x, y) + Vector2(0.5, 0.5)):
						check(store.start_cove().at(Vector2i(x, y)) != Cove.ROCK, "seed %d: no cliffs" % seed_value)
		check(scene.loot_at.distance_to(Vector2(scene.hero)) < 11.0, "seed %d: still near" % seed_value)
		var here := Vector2i(scene.loot_at.floor()) - map.origin
		check(_reached(map, scene.hero - map.origin).has(here), "seed %d: and can be walked to" % seed_value)


func test_a_narrow_land_gets_a_small_valley_rather_than_none() -> void:
	check(_store(57).start_cove() != null, "the way out is there")


func test_there_is_room_in_front_of_the_gap() -> void:
	# Water came right up to it on 15 and 76.
	for seed_value: int in [15, 76, 1]:
		var store := _store(seed_value)
		var cove := store.start_cove()
		check(cove.landing.size() >= 50, "seed %d: %d tiles of open beach" % [seed_value, cove.landing.size()])
		var map := LandWindow.build(store, LandStream.corner_for(cove.landing.keys()[0]))
		var bad := 0
		for tile: Vector2i in cove.landing:
			var c := tile - map.origin
			var g := map.ground_at(c.x, c.y)
			bad += int(cove.at(tile) != Cove.BEACH or map.is_solid(c.x, c.y) or g.wade or g.swim)
		check(bad == 0, "seed %d: dry and open" % seed_value)
		check(Cove.from_bytes(cove.to_bytes()).landing == cove.landing, "stored with it")


func test_the_way_out_leads_to_where_a_road_has_room() -> void:
	# From the mud on 38 and 105 one came out on a headland, with neither signpost nor road.
	var rules := RunRules.new()
	for seed_value: int in [38, 105, 27]:
		var store := _store(seed_value)
		store.homes = rules.homes
		var home := store.start_home()
		check(home != null and home.road.size() >= Homestead.SHORTEST, "seed %d: a road" % seed_value)
		check(home != null and home.road[0].distance_to(store.start_cove().exit) < 3.0, "seed %d: from the end of the mud" % seed_value)


## The world is planned around it (David, Dec 24).
func test_the_whole_first_beach_is_where_land_is_kept_for_it() -> void:
	# On 30 the hero wakes up on a spit, which the rocks cut in two.
	for at: Array in [[30, "human", 4096], [5, "orc", 2048], [22, "elf", 2048]]:
		var store := _store(at[0], "", at[1], at[2])
		var kept := store.plan.place_of(LandStore.FIRST_BEACH, at[1])
		var cove := store.start_cove()
		check(kept != null and cove != null, "%s: there is one" % str(at))
		if cove == null:
			continue
		eq(cove.inland, kept.inland, "%s: the way kept for it" % str(at))
		var way := 0
		for k: int in cove.cells:
			way += int(k >= Cove.WAY and k != Cove.SEA)
		check(way > 950, "%s: a valley of full size: %d" % [str(at), way])


func test_every_shape_of_the_way_out_can_be_walked() -> void:
	# A small valley could begin beside the gap, which then led onto bare rock.
	var store := _store(1)
	var scene := store.start_scene()
	var full := _scenery.cove
	var reach := ceili(maxf(full.beach.x, full.beach.y)) + full.way_length() + 8 + full.wall + Cove.AROUND
	var land := DungeonSite.Around.new(store, scene.center - Vector2i.ONE * reach, reach * 2 + 1)
	var no_sea := PackedByteArray()
	no_sea.resize(land.side * land.side)
	for part: float in Cove.PARTS:
		var def := full.smaller(part)
		for gate: int in [def.gate, -def.gate, def.gate - 4, 0]:
			for turn: int in [-8, 8, 0]:
				var o := Cove.Option.new()
				o.inland = Vector2i.UP
				o.shifts = [gate, gate + turn]
				var cove := Cove._lay(land, no_sea, def, o, reach, scene)
				var seen: Dictionary[Vector2i, bool] = {scene.center: true}
				var queue: Array[Vector2i] = [scene.center]
				var k := 0
				while k < queue.size():
					for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						var c := queue[k] + d
						if not seen.has(c) and (cove.is_inside(c) or c == cove.exit):
							seen[c] = true
							queue.append(c)
					k += 1
				check(seen.has(cove.exit), "%d%% of the valley, gap at %d, turning %d" % [roundi(part * 100.0), gate, turn])


## Variety in the starting area too (David, Dec 24).
func test_worlds_have_different_kinds_of_beach_and_valley() -> void:
	_store(42)
	var def := _scenery.cove
	var seen: Dictionary[String, bool] = {}
	for pick: int in 60:
		var kind := def.varied(pick).kind()
		eq(def.varied(pick).kind(), kind, "the same each time")
		for part: String in kind.split(","):
			seen[part] = true
	for k: String in _valleys(def) + _shores(def):
		check(seen.has(k), "there is one: " + k)
	eq(def.varied(3, "lake,rocky").kind(), "lake,rocky", "asked for")
	eq(def.varied(3).smaller(0.7).kind(), def.varied(3).kind(), "a smaller one is of the same kind")


func test_every_kind_of_beach_and_valley_can_be_walked() -> void:
	var valleys := _valleys(_store(42).scenery.cove)
	var shores := _shores(_scenery.cove)
	for n: int in valleys.size():
		var store := _store(42)
		store.cove_kind = valleys[n] + "," + shores[n % shores.size()]
		var cove := store.start_cove()
		eq(cove.kind, store.cove_kind, "its kind")
		var scene := store.start_scene()
		var map := LandWindow.build(store, LandStream.corner_for((scene.hero + cove.exit) / 2))
		var reached := _reached(map, scene.hero - map.origin)
		check(reached.has(cove.exit - map.origin), cove.kind + ": there is a way out")
		for i: int in cove.posts.size():
			check(reached.has(Vector2i(cove.posts[i].floor()) - map.origin), "%s: one can get to %s %d" % [cove.kind, cove.foes[i], i])
		for t: Vector2i in cove.strewn:
			check(cove.at(t) == Cove.BEACH and not cove.landing.has(t), cove.kind + ": on the beach, off the gap")
			check(not scene.views.any(func(v: Rect2) -> bool: return v.has_point(Vector2(t) + Vector2(0.5, 0.5))), cove.kind + ": not in view while the hero wakes up")
		var again := Cove.from_bytes(cove.to_bytes())
		eq([again.kind, again.strewn, again.lying], [cove.kind, cove.strewn, cove.lying], "stored and read")


func _valleys(def: CoveDef) -> Array[String]:
	var out: Array[String] = []
	for p: CoveDef.Piece in def.way:
		if p.open:
			out.append(p.look)
			for q: CoveDef.Piece in p.looks:
				out.append(q.look)
	return out


func _shores(def: CoveDef) -> Array[String]:
	var out: Array[String] = []
	for s: CoveDef.Shore in def.shores:
		out.append(s.id)
	return out
