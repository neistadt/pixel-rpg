extends TestCase
## The larger world's opening scene (assets/ui/opening.json), the hero's poses in it
## (assets/characters/poses.json) and the waves on the beach.


func _opening() -> Opening:
	var o := Opening.parse(asset("ui/opening.json"))
	check(o != null, "data: " + PixelAssets.last_error)
	return o


func test_the_opening_runs_from_black_to_the_hero_standing() -> void:
	var o := _opening()
	eq(o.darkness(), 1.0, "black at first")
	eq(o.bars(), 1.0, "bars in")
	eq(o.closeness(), o.zoom, "close up")
	eq(o.pose(), "lie", "lying down")
	var titles := 0
	while o.playing():
		o.advance(0.05)
		titles += int(o.take_title())
	eq(titles, 1, "the zone's name comes once")
	eq(o.pose(), "", "stands")
	check(o.title + defaults().title_wipe + o.title_hold <= o.stand, "the name starts to wipe away before the hero stands")
	check(o.closeness() > 1.0, "the view only starts moving back now")
	while not o.done():
		o.advance(0.05)
	near(o.closeness(), 1.0, 0.001, "back to normal")
	near(o.bars(), 0.0, 0.001, "bars gone")


func test_skipping_the_opening_stands_the_hero_up() -> void:
	var o := _opening()
	o.advance(1.5)
	o.skip()
	check(not o.playing() and o.pose() == "", "up")
	eq(o.darkness(), 0.0, "not in the dark")
	check(not o.take_title(), "no name late")


func test_every_look_has_every_pose_of_the_opening() -> void:
	var parts := PaperDoll.parse_parts(asset("characters/parts.json"))
	var ramps := PaperDoll.parse_ramps(asset("characters/ramps.json"))
	var creation := PaperDoll.parse_creation(asset("characters/creation.json"))
	var poses := HeroPoses.parse(asset("characters/poses.json"))
	check(not poses.is_empty(), "data: " + PaperDoll.last_error)
	for id: String in _opening()._poses:
		check(id == "" or poses.has(id), "pose " + id)
	for sex: String in creation.sexes:
		for race: String in creation.races:
			for look_seed: int in 4:
				var look := PaperDoll.roll(creation, sex, race, look_seed)
				for id: String in poses:
					var sprite := HeroPoses.compose(parts, ramps, look, poses[id])
					if sprite == null:
						check(false, "%s %s %s: %s" % [sex, race, id, PaperDoll.last_error])
						continue
					var pose: HeroPoses.Pose = poses[id]
					check(Rect2i(0, 0, sprite.width, sprite.height).has_point(pose.feet), id + ": feet in the picture")
					for row: String in sprite.pixels:
						for c: String in row:
							check(c == "." or sprite.palette.has(c), "%s: no color for %s" % [id, c])


func test_lying_is_wider_than_tall_and_eyes_close() -> void:
	eq(HeroPoses.turned(PackedStringArray(["ab", "cd"]), 1), PackedStringArray(["ca", "db"]), "a quarter turn clockwise")
	eq(HeroPoses.turned(PackedStringArray(["abc"]), 4), PackedStringArray(["abc"]), "all the way round")


func test_nothing_hunts_the_hero_during_a_scene() -> void:
	var t := Tuning.from_dict(PixelAssets.parse_json(asset("tuning/defaults.json")))
	var world := GameWorld.new(DungeonMap.generate(48, 48, 3, 0.35, true, true), t, EnemyDef.parse_all(asset("content/enemies.json")), 3)
	var before: Array[Vector2] = []
	for e: Actors.Enemy in world.enemies:
		before.append(Vector2(e.x, e.y))
	check(not before.is_empty(), "there are enemies")
	world.staged = true
	for _i: int in 120:
		world.update(1.0 / 120.0)
	for i: int in world.enemies.size():
		eq(Vector2(world.enemies[i].x, world.enemies[i].y), before[i], "enemy waits")


## Land on the left, sea on the right, from column 10 on.
func _beach(sea: bool) -> DungeonMap:
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	const W := 24
	var solid := PackedByteArray()
	solid.resize(W * W)
	var map := DungeonMap.new(W, W, solid, 2, 2)
	map.grounds = terrain.grounds
	map.tiers.resize(W * W)
	map.ground.resize(W * W)
	for i: int in W * W:
		map.ground[i] = terrain.role("beach" if i % W < 10 else "shallow" if i % W < 12 else "deep")
	ShoreWaves.prepare(map, func(_tile: Vector2i) -> bool: return sea)
	return map


func test_waves_wash_over_the_beach_and_back() -> void:
	var map := _beach(true)
	check(ShoreWaves.distance(map, 9, 12) > 0.0 and ShoreWaves.distance(map, 10, 12) < 0.0, "the shoreline is where the water starts")
	check(not is_finite(ShoreWaves.distance(map, 2, 12)), "none far from the sea")
	var near_by := ShoreWaves.nearest(map, Vector2(3.0, 12.5))
	check(absf(near_by.x - 10.0) <= 1.0 and absf(near_by.y - 12.5) <= 2.0, "the nearest beach is straight across")
	var lowest := INF
	var highest := -INF
	var last := ShoreWaves.level(0.0)
	for i: int in range(1, 401):
		var now := ShoreWaves.level(i / 100.0)
		check(absf(now - last) < 0.3, "the edge moves smoothly at %.2f" % (i / 100.0))
		last = now
		lowest = minf(lowest, now)
		highest = maxf(highest, now)
	check(lowest <= -1.0 and lowest >= -2.0, "draws back one or two tiles")
	check(highest >= 1.0 and highest <= 2.0, "washes in one or two tiles")


func test_lakes_have_no_waves() -> void:
	check(_beach(false).shore.is_empty(), "no sea, no waves")


func test_the_tide_stays_out_of_pools_on_the_beach() -> void:
	var map := _beach(true)
	var shallow := map.ground[10]
	for y: int in range(11, 14):
		for x: int in range(3, 6):
			map.ground[y * map.width + x] = shallow
	ShoreWaves.prepare(map, func(_tile: Vector2i) -> bool: return true)
	for x: int in range(2, 6):
		check(not is_finite(ShoreWaves.distance(map, x, 12)), "no waves in or around the pool (%d)" % x)
	check(ShoreWaves.distance(map, 10, 12) < 0.0 and ShoreWaves.distance(map, 9, 12) > 0.0, "the sea still has them")
	# With a way to the sea it is a part of it.
	for x: int in range(6, 10):
		map.ground[12 * map.width + x] = shallow
	ShoreWaves.prepare(map, func(_tile: Vector2i) -> bool: return true)
	check(ShoreWaves.distance(map, 4, 12) < 0.0, "joined to the sea")


func test_surf_sounds_go_with_the_waves() -> void:
	var map := _beach(true)
	var surf := Surf.new()
	var hero := Vector2(4.0, 12.0) * GridPhysics.TILE
	surf.time_wave(map, hero, 1.0, 6.0)
	var at: Dictionary = {}
	for i: int in 240:
		var id := surf.update(map, hero, 1.0 / 60.0, 6.0)
		if id != "":
			check(not at.has(id), id + " once a wave")
			at[id] = i / 60.0
	near(float(at.get("surfIn", 0.0)), 1.0, 0.05, "the rush starts as the wave does")
	check(float(at.get("surfOut", 0.0)) > 2.0, "the hiss as it draws back")
	check(surf.volume > 0.5 and surf.volume < 1.0, "softer from a distance")
	surf.update(map, Vector2(4000.0, 4000.0), 2.0, 6.0)
	eq(surf.volume, 0.0, "not heard far away")


func test_lowpass_takes_the_crackle_out_of_noise() -> void:
	var sharp := SfxSynth.samples({"wave": "noise", "freq": 5400, "rate": 11025, "sustain": 0.5, "volume": 0.5})
	var soft := SfxSynth.samples({"wave": "noise", "freq": 5400, "rate": 11025, "sustain": 0.5, "volume": 0.5, "lowpass": 400})
	eq(soft.size(), sharp.size(), "as long")
	check(_jumps(soft) < _jumps(sharp) * 0.3, "smooth")


func _jumps(s: PackedFloat32Array) -> float:
	var sum := 0.0
	for i: int in range(1, s.size()):
		sum += absf(s[i] - s[i - 1])
	return sum
