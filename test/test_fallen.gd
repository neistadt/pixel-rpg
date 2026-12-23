extends TestCase
## Killed monsters stay dead until the hero has left the region around them (see [Fallen]).

const FOLDER := "user://test_worlds/fallen"

var _plan: WorldPlan = null


func _store() -> LandStore:
	var world := WorldDef.parse(asset("content/world.json"))
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	if _plan == null:
		var o := WorldPlanner.Options.new()
		o.world_tiles = 1024
		o.zone_tiles = 160
		_plan = WorldPlanner.plan(world, o, 42)
	var store := LandStore.new(_plan, world, terrain, "")
	store.add_dungeons([DungeonDef.parse_all(asset("content/dungeons.json"))[0]])
	return store


## Monsters only: animals choose their spots, so how many there are depends on the land.
func _world(stay: bool = true) -> GameWorld:
	var t := defaults()
	t.animals = false
	t.stay_dead = stay
	# Whoever bursts does so after a fuse, which waits while the hero is far away.
	var defs := EnemyDef.parse_all(asset("content/enemies.json")).filter(func(d: EnemyDef) -> bool: return d.explode == null)
	var list: Array[EnemyDef] = []
	list.assign(defs)
	return GameWorld.new(DungeonMap.generate(48, 48, 5), t, list, 5)


func _stream() -> LandStream:
	var stream := LandStream.new(_store())
	stream.in_step = true
	stream.home = stream.store.plan.tile_of(stream.store.plan.start)
	return stream


func _game(tile: Vector2i, stay: bool = true) -> GameWorld:
	var g := _world(stay)
	g.enter_land(_stream(), 5, tile)
	g.update(0.01)
	return g


func _site(g: GameWorld) -> DungeonSite:
	for f: WorldPlan.Placed in _plan.features:
		if f.feature == "dungeon":
			var site := g.land.store.dungeon_in(f.cell)
			if site != null:
				return site
	return null


## Kills everybody who lives here. Returns how many.
func _kill_all(g: GameWorld) -> int:
	var before := g.fallen.spots.size()
	for e: Actors.Enemy in g.enemies:
		e.stun = 1.0
		e.hp = 0
	_run(g, 0.5)
	return g.fallen.spots.size() - before


func _run(g: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds * 30.0):
		g.player.hp = g.player.max_hp
		g.player.invulnerable = 1.0
		g.update(1.0 / 30.0)


func _living(g: GameWorld) -> int:
	var n := 0
	for e: Actors.Enemy in g.enemies:
		n += int(not e.lives_in.is_empty())
	return n


func test_the_dead_stay_dead_in_the_old_dungeon_or_come_back_with_the_toggle_off() -> void:
	for stay: bool in [true, false]:
		var g := _world(stay)
		var many := g.enemies.size()
		check(many >= 16, "enemies to begin with: %d" % many)
		_kill_all(g)
		_run(g, 10.0)
		if stay:
			eq(_living(g), 0, "nobody came back")
		else:
			check(_living(g) >= 14, "endless: %d" % _living(g))


func test_land_fills_up_again_only_once_left_far_behind() -> void:
	var g := _game(Vector2i(500, 500))
	# The land in play reaches 100 tiles beside the hero, and all of it is cleared here.
	g.tuning().stay_dead_tiles = 300
	var origin := g.map.origin
	var many := _living(g)
	check(many > 10, "monsters around: %d" % many)
	eq(_kill_all(g), many, "each leaves a place")
	_run(g, 10.0)
	eq(_living(g), 0, "all stay dead")
	# Farther than the land in play reaches, but not out of the region.
	g.land.go_to(Vector2i(500, 500) + Vector2i(170, 0))
	g.update(0.01)
	check(_living(g) > 0, "others live there")
	g.land.go_to(Vector2i(500, 500))
	g.update(0.01)
	eq(g.map.origin, origin, "back at the same land")
	eq(_living(g), 0, "still dead")
	g.play_log.on = true
	g.land.go_to(Vector2i(500, 500) + Vector2i(420, 0))
	g.update(0.01)
	var let_go := 0.0
	for r: PlayLog.Row in g.play_log.rows:
		let_go += r.amount if r.kind == "left behind" else 0.0
	eq(int(let_go), many, "noted")
	g.land.go_to(Vector2i(500, 500))
	g.update(0.01)
	check(_living(g) >= many - 2, "all new: %d" % _living(g))


func test_a_dungeon_stays_cleared_until_the_hero_goes_far_away() -> void:
	var g := _game(_plan.tile_of(_plan.start) if _plan != null else Vector2i(300, 500))
	var site := _site(g)
	g.land.go_to(site.front())
	g.update(0.01)
	g._swap_place(site)
	g._settle_in(true)
	var many := _living(g)
	check(many > 10 and g.boss_alive(), "inhabited: %d" % many)
	var boss := g.boss_alive()
	for e: Actors.Enemy in g.enemies.duplicate():
		if e.def.boss:
			g.enemies.erase(e)
	check(boss, "the boss is no inhabitant")
	eq(_kill_all(g), many, "all killed, on every floor")
	_run(g, 5.0)
	eq(_living(g), 0, "nobody comes while the hero is in there")
	g._swap_place(null)
	g._settle_in(false)
	_run(g, 1.0)
	g._settle_in(g._swap_place(site))
	eq(_living(g), 0, "nor after a walk outside")
	# Far away and back.
	g.land.go_to(site.front() + Vector2i(250, 0) * (1 if site.front().x < 512 else -1))
	g.update(0.01)
	g.land.go_to(site.front())
	g.update(0.01)
	g._settle_in(g._swap_place(site))
	check(_living(g) >= many - 1, "inhabited again: %d of %d" % [_living(g), many])


func test_closing_the_game_brings_nobody_back() -> void:
	var g := _game(Vector2i(300, 500))
	var many := _kill_all(g)
	var saved := SavedGame.from_bytes(SavedGame.of(g).to_bytes())
	eq(saved.fallen.size(), many, "stored")
	var again := _world()
	again.resume(_stream(), saved)
	again.update(0.0001)
	_run(again, 5.0)
	eq(_living(again), 0, "still dead")


func test_a_newcomer_never_comes_in_view() -> void:
	var g := _game(Vector2i(300, 500))
	_run(g, 0.5)
	# Gone without being killed: the land may fill up again.
	g.enemies.clear()
	g.play_log.on = true
	_run(g, 12.0)
	var came := 0
	for r: PlayLog.Row in g.play_log.rows:
		if r.kind == "newcomer":
			came += 1
			check(r.amount * GridPhysics.TILE > Habitat.OUT_OF_VIEW - 1.0, "%s came %.0f tiles away" % [r.what, r.amount])
	check(came > 0, "newcomers")


func test_newcomers_keep_off_cleared_ground() -> void:
	var g := _game(Vector2i(300, 500))
	_run(g, 0.5)
	# One is killed beside the hero, the others are gone without that.
	var one := g.enemies[0]
	one.x = g.player.x + 100.0
	one.y = g.player.y
	one.hp = 0
	g.enemies = [one]
	_run(g, 0.2)
	eq(g.fallen.spots.size(), 1, "one place")
	var at := g.fallen.spots[0].at
	_run(g, 4.0)
	var came := 0
	for _i: int in 5:
		for e: Actors.Enemy in g.enemies:
			came += 1
			var d := (Fallen.tile_of(g, e.home.x, e.home.y) - at).abs()
			check(maxi(d.x, d.y) >= Fallen.CLEARED - 1, "%s settled %s tiles away" % [e.def.id, d])
		g.enemies.clear()
		_run(g, 3.2)
	check(came > 0, "newcomers elsewhere")


func test_who_followed_the_hero_upstairs_and_died_there_is_dead() -> void:
	var g := _game(_site(_game(Vector2i(300, 500))).front())
	var site := _site(g)
	g._settle_in(g._swap_place(site))
	var many := _living(g)
	var chaser: Actors.Enemy = null
	for e: Actors.Enemy in g.enemies:
		if not e.lives_in.is_empty():
			chaser = e
	g.enemies.erase(chaser)
	g._swap_place(null)
	chaser.x = g.player.x + 100.0
	chaser.y = g.player.y
	chaser.hp = 0
	g.enemies = [chaser]
	_run(g, 0.2)
	g._settle_in(g._swap_place(site))
	eq(_living(g), many - 1, "nobody took its place")
