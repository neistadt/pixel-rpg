extends TestCase
## Animals: who runs, who warns, who attacks and how, and where they live.

const DT := 1.0 / 60.0
const SIDE := 60
const T := 16.0
const Mood := Actors.Enemy.Mood

var _terrain: TerrainDef = null


func _defs() -> Array[EnemyDef]:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	defs.append_array(EnemyDef.parse_all(asset("content/animals.json")))
	return defs


func _animals() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/animals.json"))


## Open grass, the hero in the middle facing right. [param fill] changes cells before it starts:
## func(ground index by id: Callable, map: DungeonMap).
func _meadow(fill: Callable = Callable()) -> GameWorld:
	if _terrain == null:
		_terrain = TerrainDef.parse(asset("content/terrain.json"))
	var t := defaults()
	t.enemy_count = 0
	var solid := PackedByteArray()
	solid.resize(SIDE * SIDE)
	for i: int in SIDE * SIDE:
		var x := i % SIDE
		var y := i / SIDE
		solid[i] = int(x == 0 or y == 0 or x == SIDE - 1 or y == SIDE - 1)
	var map := DungeonMap.new(SIDE, SIDE, solid, SIDE / 2, SIDE / 2)
	map.outdoor = true
	map.terrain = _terrain
	map.grounds = _terrain.grounds
	map.ground.resize(SIDE * SIDE)
	map.ground.fill(_terrain.ground_index("grass"))
	map.tiers.resize(SIDE * SIDE)
	map.tiers.fill(1)
	if fill.is_valid():
		fill.call(map)
	var w := GameWorld.new(map, t, _defs(), 3)
	# So that what hits the hero is felt.
	w.shield_equipped = false
	return w


func _lay(map: DungeonMap, area: Rect2i, id: String) -> void:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			map.ground[y * SIDE + x] = _terrain.ground_index(id)
			map._solid[y * SIDE + x] = int(not _terrain.grounds[_terrain.ground_index(id)].walkable)


func _add(w: GameWorld, id: String, dx: float, dy: float = 0.0) -> Actors.Enemy:
	var e := Actors.Enemy.new(w.def_by_id(id), w.player.x + dx, w.player.y + dy)
	w.enemies.append(e)
	return e


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


## Runs until [param done] says so; false if it never does within [param seconds].
func _until(w: GameWorld, seconds: float, done: Callable) -> bool:
	for _i: int in roundi(seconds / DT):
		w.update(DT)
		if done.call():
			return true
	return false


func _away(w: GameWorld, e: Actors.Enemy) -> float:
	return Vector2(e.x - w.player.x, e.y - w.player.y).length()


func test_animals_parse_and_have_pictures_and_sounds() -> void:
	var defs := _animals()
	check(defs.size() >= 19, "all animals parse: " + PixelAssets.last_error)
	var sfx := PixelAssets.parse_json(asset("audio/animals.json"))
	var all := _defs()
	for def: EnemyDef in defs:
		check(def.wild != null and def.weight == 0, "%s is wild and no random monster" % def.id)
		var text := asset(def.sprite_path)
		check(PixelAssets.parse_sprite(text) != null, "%s sprite: %s" % [def.id, PixelAssets.last_error])
		check(not PixelAssets.parse_frames(text).is_empty(), "%s frames: %s" % [def.id, PixelAssets.last_error])
		check(not def.wild.sounds.is_empty(), "%s is heard" % def.id)
		for moment: String in def.wild.sounds:
			check(sfx.has(def.wild.sounds[moment]), "%s sound %s exists" % [def.id, def.wild.sounds[moment]])
		var others: Array[String] = [def.wild.spills]
		if def.wild.lives != null:
			others.append(def.wild.lives.brings)
		for id: String in others:
			check(id == "" or all.any(func(o: EnemyDef) -> bool: return o.id == id), "%s knows %s" % [def.id, id])


func test_four_legged_animals_move_one_leg_at_a_time() -> void:
	for id: String in ["deer", "buck", "mountain_goat", "badger", "wild_horse", "wild_boar", "wolf", "bear", "mountain_lion"]:
		var frames := PixelAssets.parse_frames(asset("sprites/animals/%s.json" % id))
		eq((frames["walk"] as Array).size(), 8, "%s walk" % id)
		eq((frames["run"] as Array).size(), 8, "%s run" % id)
	# A stride goes through all the pictures in order, and starts over.
	var counts := {"walk": 8, "run": 8}
	var e := Actors.Enemy.new(EnemyDef.parse_all(asset("content/animals.json")).filter(func(d: EnemyDef) -> bool: return d.id == "deer")[0], 0.0, 0.0)
	e.vx = 140.0
	var seen: Array[String] = []
	for k: int in 9:
		e.stride = AnimalLook.RUN * (k + 0.5) / 8.0
		seen.append(AnimalLook.frame(e, 0.0, counts))
	eq(seen[0], "run:0", "from the first")
	eq(seen[7], "run:7", "to the last")
	eq(seen[8], "run:0", "and again")
	e.vx = 20.0
	check(AnimalLook.frame(e, 0.0, counts).begins_with("walk"), "slowly it walks")


## Animals in the easy zones of a real land, the other monsters in the hard ones.
func test_zones_hold_who_lives_there() -> void:
	var world := WorldDef.parse(asset("content/world.json"))
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	var o := WorldPlanner.Options.new()
	o.world_tiles = 768
	o.zone_tiles = 160
	var plan := WorldPlanner.plan(world, o, 42)
	var easy := 0
	var hard := 0
	var kinds: Dictionary = {}
	for zone: WorldPlan.Zone in plan.zones:
		if easy >= 3 and hard >= 1 or zone.difficulty > 4 and hard >= 1 or zone.difficulty <= 4 and easy >= 3:
			continue
		var store := LandStore.new(plan, world, terrain, "user://test_worlds/wild")
		var stream := LandStream.new(store)
		stream.in_step = true
		var w := GameWorld.new(DungeonMap.generate(32, 32, 1), defaults(), _defs(), 5)
		w.enter_land(stream, 1, plan.tile_of(zone.center))
		w.update(0.01)
		w._fill(DungeonMap.ZONE_OUTDOORS, 60)
		for e: Actors.Enemy in w.enemies:
			var cell := Vector2i(floori(e.x / T), floori(e.y / T)) + w.map.origin
			var at := plan.zone_at(cell / plan.cell_tiles)
			if at == WorldPlan.NO_ZONE or e.pack != e.uid and e.def.wild != null:
				continue
			var level := plan.zones[at].difficulty
			if e.def.id == "hawk":
				check(w.enemies.filter(func(o: Actors.Enemy) -> bool: return o.def == e.def).size() <= e.def.wild.lives.most, "only a few hawks")
			if level > Habitat.hardest(w):
				check(e.def.wild == null, "no %s in a zone of difficulty %d" % [e.def.id, level])
				hard += 1
			else:
				check(e.def.wild != null, "no %s in a zone of difficulty %d" % [e.def.id, level])
				if e.def.wild != null and e.def.wild.lives != null:
					check(level >= e.def.wild.lives.difficulty.x and level <= e.def.wild.lives.difficulty.y, "%s at difficulty %d" % [e.def.id, level])
				kinds[e.def.id] = true
				easy += 1
	check(easy > 0 and hard > 0, "both kinds of zones seen: %d, %d" % [easy, hard])
	check(kinds.size() >= 5, "a mix of animals: %s" % [kinds.keys()])


func test_shy_animals_run_and_hurt_nobody() -> void:
	for id: String in ["rabbit", "field_mouse", "deer"]:
		var w := _meadow()
		var e := _add(w, id, 30.0)
		_run(w, 1.5)
		check(_away(w, e) > 90.0, "%s ran (%.0f px)" % [id, _away(w, e)])
		eq(w.player.hp, Actors.Player.MAX_HP, "%s is harmless" % id)
	var w2 := _meadow()
	_add(w2, "deer", 6.0)
	_run(w2, 0.3)
	eq(w2.player.hp, Actors.Player.MAX_HP, "bumping into a deer doesn't hurt")


func test_one_deer_sets_off_the_herd() -> void:
	var w := _meadow()
	var near_one := _add(w, "deer", 80.0)
	var far_one := _add(w, "deer", 150.0)
	w.update(DT)
	eq(near_one.mood, Mood.FLEE, "the near one runs")
	eq(far_one.mood, Mood.FLEE, "so does the one that couldn't see the hero")


func test_rabbit_hides_in_tall_grass() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(36, 26, 4, 8), "tall_grass"))
	var e := _add(w, "rabbit", 30.0)
	check(_until(w, 4.0, func() -> bool: return e.mood == Mood.HIDDEN), "it hides")
	eq(w._nearest_enemy(400.0), null, "auto-aim doesn't give it away")
	w.player.x = e.x - 12.0
	w.player.y = e.y
	w.update(DT)
	eq(e.mood, Mood.FLEE, "stepping on it flushes it out")


func test_frog_dives_into_the_water() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(35, 20, 6, 20), "shallow_water"))
	var e := _add(w, "frog", 30.0)
	check(_until(w, 4.0, func() -> bool: return not w.enemies.has(e)), "it is gone")
	check(w.deaths.is_empty(), "but not dead")


func test_grouse_flies_off() -> void:
	var w := _meadow()
	var e := _add(w, "grouse", 20.0)
	check(_until(w, 1.0, func() -> bool: return e.aloft()), "it takes off")
	check(_until(w, 4.0, func() -> bool: return not w.enemies.has(e)), "and is gone")


func test_cornered_crab_pinches() -> void:
	var w := _meadow()
	var e := _add(w, "shore_crab", 12.0)
	e.mood = Mood.FLEE
	check(_until(w, 1.5, func() -> bool: return w.player.hp < Actors.Player.MAX_HP), "it pinches")


func test_buck_warns_first() -> void:
	var w := _meadow()
	var e := _add(w, "buck", 55.0)
	w.update(DT)
	eq(e.mood, Mood.WARN, "lowers its antlers")
	_run(w, 0.8)
	eq(w.player.hp, Actors.Player.MAX_HP, "nothing happens yet")
	w.player.x -= 70.0
	w.update(DT)
	eq(e.mood, Mood.CALM, "backing off settles it")
	w.player.x += 100.0
	check(_until(w, 5.0, func() -> bool: return w.player.hp < Actors.Player.MAX_HP), "coming close doesn't")


func test_warns_from_afar_and_attacks_only_up_close() -> void:
	for id: String in ["wild_boar", "buck", "mountain_goat", "badger", "goose"]:
		var w := _meadow()
		var d := w.def_by_id(id).wild
		var e := _add(w, id, (d.sees + d.attacks) / 2.0)
		_run(w, 6.0)
		eq(e.mood, Mood.WARN, "%s only warns, however long" % id)
		eq(Wildlife.mark(w, e), Wildlife.Mark.WARNING, "%s: yellow" % id)
		w.player.x = e.x - d.attacks + 4.0
		_run(w, 0.3)
		eq(Wildlife.mark(w, e), Wildlife.Mark.DANGER, "%s: red up close" % id)
		eq(e.state, Actors.Enemy.State.IDLE, "%s: with a moment to get away" % id)
		w.player.x = e.x - d.attacks * 1.3
		_run(w, 3.0)
		eq(Wildlife.mark(w, e), Wildlife.Mark.WARNING, "%s: yellow again after backing away" % id)
		eq(w.player.hp, Actors.Player.MAX_HP, "%s hurt nobody" % id)
		w.player.x = e.x - d.attacks + 4.0
		check(_until(w, 5.0, func() -> bool: return w.player.hp < Actors.Player.MAX_HP), "%s attacks who stays" % id)


func test_backing_away_stops_a_charge_about_to_start() -> void:
	var w := _meadow()
	var e := _add(w, "wild_boar", 40.0)
	check(_until(w, 3.0, func() -> bool: return e.state == Actors.Enemy.State.WINDUP), "gets ready")
	eq(Wildlife.mark(w, e), Wildlife.Mark.DANGER, "red")
	w.player.x -= 30.0
	_run(w, 2.0)
	eq(e.mood, Mood.WARN, "and thinks better of it")
	eq(w.player.hp, Actors.Player.MAX_HP, "no charge")


func test_one_that_was_hit_fights_on_for_a_while() -> void:
	var w := _meadow()
	var e := _add(w, "wild_boar", 75.0)
	w._hit(e, Vector2.RIGHT, 1, 1.0)
	check(_until(w, 3.0, func() -> bool: return e.state == Actors.Enemy.State.DASH), "charges from farther away")
	e.provoked = 0.0
	w.player.x = e.x - 100.0
	check(_until(w, 3.0, func() -> bool: return e.mood == Mood.WARN), "then can be calmed")


func test_without_the_ranges_a_boar_charges_on_sight() -> void:
	var w := _meadow()
	w.tuning().animals_warn = false
	var e := _add(w, "wild_boar", 75.0)
	check(_until(w, 2.0, func() -> bool: return e.state == Actors.Enemy.State.DASH), "as before")


func test_hitting_a_calm_animal_makes_it_fight() -> void:
	var w := _meadow()
	var e := _add(w, "badger", 20.0)
	w._hit(e, Vector2.RIGHT, 1, 1.0)
	eq(e.mood, Mood.ANGRY, "no warning any more")
	w.player.x -= 200.0
	_run(w, 0.5)
	eq(e.mood, Mood.ANGRY, "and it keeps coming")


func test_goose_stays_on_its_patch() -> void:
	var w := _meadow()
	var e := _add(w, "goose", 50.0)
	Wildlife.anger(w, e)
	e.provoked = 5.0
	w.player.x -= 90.0
	_run(w, 0.2)
	eq(e.mood, Mood.CALM, "it lets the hero go")


func test_goat_butts_the_hero_off_a_ledge() -> void:
	var w := _meadow(func(m: DungeonMap) -> void:
		_lay(m, Rect2i(28, 1, 1, SIDE - 2), "cliff_top")
		for y: int in SIDE:
			for x: int in 28:
				m.tiers[y * SIDE + x] = 0)
	w.player.x = 29.6 * T
	var e := _add(w, "mountain_goat", 40.0)
	Wildlife.anger(w, e)
	check(_until(w, 4.0, func() -> bool: return w.ledge_hop >= 0.0), "over the edge")
	_run(w, 1.0)
	check(w.player.x < 28.0 * T, "and down")


func test_horse_kicks_only_from_behind() -> void:
	var w := _meadow()
	var front := _add(w, "wild_horse", 26.0)
	front.facing_left = true
	_run(w, 0.2)
	eq(front.state, Actors.Enemy.State.IDLE, "from the front it lets the hero be")
	w = _meadow()
	var back := _add(w, "wild_horse", 26.0)
	back.facing_left = false
	w.update(DT)
	eq(back.state, Actors.Enemy.State.WINDUP, "from behind it kicks")
	_run(w, 0.6)
	check(w.player.hp < Actors.Player.MAX_HP, "and that hurts")


func test_bees_come_out_of_a_hit_nest_and_hate_water() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(5, 5, 6, 6), "shallow_water"))
	var nest := _add(w, "bee_nest", 24.0)
	_run(w, 1.0)
	eq(w.enemies.size(), 1, "calm until hit")
	w._hit(nest, Vector2.RIGHT, 1, 1.0)
	w._hit(nest, Vector2.RIGHT, 1, 1.0)
	w.update(DT)
	eq(w.enemies.size(), 1 + nest.def.wild.spill_count, "one swarm, however often it is hit")
	check(_until(w, 4.0, func() -> bool: return w.player.hp < Actors.Player.MAX_HP), "they sting")
	_run(w, 0.3)
	check(w.enemies.size() < 1 + nest.def.wild.spill_count, "and die of it")
	w.player.x = 8.0 * T
	w.player.y = 8.0 * T
	for e: Actors.Enemy in w.enemies:
		if e.def.id == "bee":
			e.x = w.player.x + 60.0
			e.y = w.player.y
	var hp := w.player.hp
	_run(w, 3.0)
	eq(w.player.hp, hp, "no stings in the water")
	eq(w.enemies.filter(func(e: Actors.Enemy) -> bool: return e.def.id == "bee").size(), 0, "they give up")


func test_boar_charges_straight_and_can_be_dodged() -> void:
	var w := _meadow()
	var e := _add(w, "wild_boar", 46.0)
	check(_until(w, 2.0, func() -> bool: return e.state == Actors.Enemy.State.DASH), "it charges")
	w.player.y += 40.0
	_run(w, 0.8)
	eq(w.player.hp, Actors.Player.MAX_HP, "a sidestep is enough")


func test_wolves_attack_in_turn_and_the_last_one_runs() -> void:
	var w := _meadow()
	var pack: Array[Actors.Enemy] = []
	for k: int in 3:
		var e := _add(w, "wolf_pack", 60.0, -30.0 + 30.0 * k)
		e.pack = 900
		e.pack_size = 3
		pack.append(e)
	var most := 0
	for _i: int in 480:
		w.update(DT)
		w.player.hp = Actors.Player.MAX_HP
		var busy := 0
		for e: Actors.Enemy in pack:
			busy += int(e.state == Actors.Enemy.State.WINDUP or e.state == Actors.Enemy.State.DASH)
		most = maxi(most, busy)
	eq(most, 1, "one at a time")
	pack[0].hp = 0
	pack[1].hp = 0
	_run(w, 0.2)
	check(_until(w, 3.0, func() -> bool: return pack[2].mood == Mood.FLEE), "the last one runs")
	var lone := _meadow()
	var one := _add(lone, "wolf", 60.0)
	_run(lone, 2.0)
	eq(one.mood, Mood.ANGRY, "a wolf that came alone doesn't")


func test_snake_rattles_before_it_strikes() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(29, 26, 8, 8), "tall_grass"))
	var e := _add(w, "snake", 60.0)
	_run(w, 2.0)
	eq(e.mood, Mood.HIDDEN, "lies in the grass")
	w.player.x = e.x - 28.0
	w.player.y = e.y
	w.update(DT)
	eq(e.mood, Mood.WARN, "rattles")
	check(_until(w, 3.0, func() -> bool: return w.player.hp < Actors.Player.MAX_HP), "then strikes")


func test_bear_swipes_hard_and_isnt_stopped_by_hits() -> void:
	var w := _meadow()
	var e := _add(w, "bear", 28.0)
	Wildlife.anger(w, e)
	check(_until(w, 2.0, func() -> bool: return e.state == Actors.Enemy.State.WINDUP), "rears up")
	w._hit(e, Vector2.RIGHT, 1, 1.0)
	eq(e.state, Actors.Enemy.State.WINDUP, "a hit doesn't stop it")
	check(_until(w, 2.0, func() -> bool: return w.player.hp <= Actors.Player.MAX_HP - 2), "two hit points")


func test_lion_pounces_down_a_ledge() -> void:
	var w := _meadow(func(m: DungeonMap) -> void:
		_lay(m, Rect2i(33, 1, 1, SIDE - 2), "cliff_top")
		for y: int in SIDE:
			for x: int in range(33, SIDE):
				m.tiers[y * SIDE + x] = 2)
	var e := _add(w, "mountain_lion", 78.0)
	check(_until(w, 3.0, func() -> bool: return e.airborne() and e.leap_clears), "it jumps")
	_run(w, 0.8)
	check(e.x < 33.0 * T, "and lands below")
	eq(Wildlife.pounce_landing(w, e, Vector2(36.0 * T, e.y)), Vector2.INF, "never up a cliff")


func test_hawk_is_only_in_reach_when_it_dives() -> void:
	var w := _meadow()
	var e := _add(w, "hawk", 40.0)
	w._hit(e, Vector2.RIGHT, 1, 1.0)
	eq(e.hp, e.def.hp, "too high")
	check(_until(w, 8.0, func() -> bool: return e.state == Actors.Enemy.State.REST and not e.aloft()), "comes down")
	w._hit(e, Vector2.RIGHT, 1, 1.0)
	eq(e.hp, e.def.hp - 1, "now it can be hit")


func test_auto_aim_prefers_the_one_that_attacks() -> void:
	var w := _meadow()
	var deer := _add(w, "deer", 14.0)
	var boar := _add(w, "wild_boar", -24.0)
	boar.mood = Mood.ANGRY
	eq(w._nearest_enemy(100.0), boar, "the boar, though the deer is nearer")
	boar.hp = 0
	w.enemies.erase(boar)
	eq(w._nearest_enemy(100.0), deer, "nobody else: the deer")


func test_nothing_stays_stuck_or_breaks_in_a_crowd() -> void:
	var w := _meadow(func(m: DungeonMap) -> void:
		_lay(m, Rect2i(20, 20, 6, 6), "tall_grass")
		_lay(m, Rect2i(36, 34, 8, 8), "shallow_water")
		_lay(m, Rect2i(38, 36, 4, 4), "deep_water")
		_lay(m, Rect2i(16, 36, 8, 1), "cliff_face"))
	var k := 0
	for def: EnemyDef in _animals():
		k += 1
		var e := _add(w, def.id, cos(k) * 130.0, sin(k) * 130.0)
		if GridPhysics.overlaps(w.map, e.x, e.y, e.radius, e.radius):
			w.enemies.erase(e)
	for i: int in 1200:
		w.player.hp = Actors.Player.MAX_HP
		w.move_target = Vector2(w.player.x, w.player.y) + Vector2.from_angle(i * 0.01) * 60.0
		w.has_move_target = true
		if i % 25 == 0:
			w.queue_attack()
		w.update(DT)
		for e: Actors.Enemy in w.enemies:
			if is_nan(e.x) or (e.def.wild.flies <= 0.0 and not e.airborne() and GridPhysics.overlaps(w.map, e.x, e.y, e.radius, e.radius)):
				check(false, "%s ended up in a wall" % e.tag())
				return


func test_animals_only_live_where_they_like_it() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(36, 34, 8, 8), "shallow_water"))
	var frog := w.def_by_id("frog").wild.lives
	check(Habitat.lives_here(frog, w.map, Vector2i(35, 36), "plains", 1), "a frog by the water")
	check(not Habitat.lives_here(frog, w.map, Vector2i(10, 10), "plains", 1), "not out on the grass")
	check(not Habitat.lives_here(frog, w.map, Vector2i(35, 36), "mountains", 1), "not in the mountains")
	var bear := w.def_by_id("bear").wild.lives
	check(not Habitat.lives_here(bear, w.map, Vector2i(10, 10), "plains", 1), "no bears near the start")
	check(Habitat.lives_here(bear, w.map, Vector2i(10, 10), "plains", 4), "but farther out")
	eq(Habitat.hardest(w), 4, "harder zones keep the monsters")


func test_a_ring_in_the_sand_waits_for_the_hero_to_walk_in() -> void:
	var w := _meadow(func(m: DungeonMap) -> void: _lay(m, Rect2i(8, 8, 44, 44), "sand"))
	var first := _add(w, "beach_crab", 150.0, 0.0)
	Habitat.settle(w, first)
	var ring := w.enemies.duplicate()
	check(ring.size() >= 4, "a pack (%d)" % ring.size())
	_run(w, 1.0)
	check(ring.all(func(e: Actors.Enemy) -> bool: return Wildlife.is_hidden(e)), "all in the sand")
	w.player.x = first.home.x
	w.player.y = first.home.y
	_run(w, 2.0)
	check(ring.all(func(e: Actors.Enemy) -> bool: return e.mood == Actors.Enemy.Mood.ANGRY), "all out")


## Every kind of land in the easy zones has somebody living in it, passive ones first.
func test_every_easy_zone_has_animals() -> void:
	var world := WorldDef.parse(asset("content/world.json"))
	for land: WorldDef.Land in world.lands:
		for difficulty: int in range(2, 5):
			var n := 0
			for def: EnemyDef in _animals():
				var l := def.wild.lives
				n += int(l != null and (l.lands.is_empty() or l.lands.has(land.id)) and difficulty >= l.difficulty.x and difficulty <= l.difficulty.y)
			check(n >= 2, "%s, difficulty %d: %d kinds" % [land.id, difficulty, n])


func test_animals_only_drop_hearts() -> void:
	var pickups := PickupDef.parse_all(asset("content/pickups.json"))
	var rng := RandomNumberGenerator.new()
	for _i: int in 200:
		for got: PickupDef in Loot.roll(_defs().filter(func(d: EnemyDef) -> bool: return d.id == "bear")[0], Loot.Need.new(1, 5, 0, 20), pickups, 1.0, 1.0, rng):
			eq(got.id, "heart", "drop")


func test_slow_animals_never_run() -> void:
	for id: String in ["giant_snail", "old_toad", "tortoise", "hedgehog"]:
		var w := _meadow()
		var e := _add(w, id, 24.0)
		e.hp = 50
		var from := Vector2(e.x, e.y)
		for _i: int in 5:
			w._hit(e, Vector2.ZERO, 1, 0.0)
			_run(w, 2.0)
			check(e.mood != Mood.FLEE and e.mood != Mood.ANGRY, "%s stays" % id)
		check(Vector2(e.x, e.y).distance_to(from) < 160.0, "%s is still about (%.0f px)" % [id, Vector2(e.x, e.y).distance_to(from)])
		eq(w.player.hp, Actors.Player.MAX_HP, "%s hurts nobody" % id)


func test_a_tortoise_is_safe_in_its_shell_until_it_looks_out() -> void:
	var w := _meadow()
	var e := _add(w, "tortoise", 60.0)
	w._hit(e, Vector2.RIGHT, 1, 0.0)
	eq(e.hp, 2, "the first blow hurts")
	_run(w, 0.5)
	w._hit(e, Vector2.RIGHT, 1, 0.0)
	w._punch_hit(e, Vector2.RIGHT, 0.0, "punch")
	eq(e.hp, 2, "not in there")
	check(_until(w, 3.0, func() -> bool: return Wildlife.is_peeking(e)), "it looks out")
	w._hit(e, Vector2.RIGHT, 1, 0.0)
	eq(e.hp, 1, "now it does")
	_run(w, e.def.wild.tucks + e.def.wild.peeks + 0.6)
	eq(e.mood, Mood.CALM, "and it goes on")


func test_a_hedgehog_rolls_up_and_stings_whoever_bumps_into_it() -> void:
	var w := _meadow()
	var e := _add(w, "hedgehog", 60.0)
	_run(w, 0.5)
	eq(e.mood, Mood.CALM, "from afar it doesn't mind")
	w.player.x = e.x - 26.0
	_run(w, 3.0)
	eq(e.mood, Mood.TUCKED, "rolled up as long as the hero is near")
	eq(w.player.hp, Actors.Player.MAX_HP, "and does nothing by itself")
	w._hit(e, Vector2.ZERO, 1, 0.0)
	eq(e.hp, 1, "a sword gets through")
	w.player.x = e.x - 8.0
	w.update(DT)
	check(w.player.hp < Actors.Player.MAX_HP, "bumping into it stings")


func test_a_toad_makes_one_hop_and_sits_again() -> void:
	var w := _meadow()
	var e := _add(w, "old_toad", 100.0)
	check(_until(w, 8.0, func() -> bool: return Vector2(e.vx, e.vy).length() > 3.0), "it hops")
	var from := Vector2(e.x, e.y)
	_run(w, 1.5)
	near(Vector2(e.x, e.y).distance_to(from), AnimalLook.HOP, 3.0, "one hop")
	check(e.grazing, "and sits")


func test_slow_animals_are_on_the_way_to_the_ruins() -> void:
	var home := Homestead.new()
	home.yard = Vector2i(0, 0)
	home.ruins = Vector2i(180, 0)
	var spots := home.along_the_way()
	check(spots.size() >= 4, "enough of them (%d)" % spots.size())
	for at: Vector2i in spots:
		check(not home.yard_area().grow(8).has_point(at) and not home.ruins_area().grow(8).has_point(at), "%s is on the way" % at)
	home.road = [Vector2i.ZERO]
	home.stops = [Vector2i(50, 9), Vector2i(90, 4)]
	eq(Homestead.from_bytes(home.to_bytes()).along_the_way(), home.stops, "kept with the world")
	for def: EnemyDef in _animals():
		if def.wild.placid:
			check(def.wild.lives.on_the_way and def.drop_chance >= 0.5, "%s: there, with a heart more often" % def.id)
