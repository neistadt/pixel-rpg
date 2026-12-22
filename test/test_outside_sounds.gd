extends TestCase
## What is heard outside: the hero's footsteps on each kind of ground, birds away from the
## surf, and enemies jumping and exploding.


func test_every_ground_you_stand_on_has_a_footstep() -> void:
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	for g: GroundDef in TerrainDef.parse(asset("content/terrain.json")).grounds:
		check(not g.walkable or defs.has(g.step), "%s: footstep '%s' is in sfx.json" % [g.id, g.step])
	check(defs.has(Footsteps.INSIDE), "stone floors too")


func test_footsteps_follow_the_ground() -> void:
	for id: String in ["grass", "tall_grass", "pebbles", "shallow_water"]:
		var world := _field(id)
		var heard := _walk(world, 2.0)
		# Two steps per walk cycle, half a second long.
		check(heard.size() >= 7 and heard.size() <= 9, "%s: a sound per step, got %d" % [id, heard.size()])
		var ground := world.map.ground_at(5, 5)
		for s: String in heard:
			eq(s, ground.step, id)


func test_no_footsteps_standing_dashing_swimming_or_inside() -> void:
	var world := _field("grass")
	world.player.moving = false
	check(_steps(world, 1.0).is_empty(), "standing still")
	world.player.moving = true
	world.player.dash_timer = 0.1
	check(_steps(world, 1.0).is_empty(), "dashing")
	world.player.dash_timer = 0.0
	world.swim.active = true
	check(_steps(world, 1.0).is_empty(), "swimming")
	world.swim.active = false
	world.map.ground = PackedByteArray()
	world.map.tiers = PackedByteArray()
	if world.hero_zone() != DungeonMap.ZONE_OUTDOORS:
		check(_steps(world, 1.0).is_empty(), "in a dungeon")
		check(_steps(world, 1.0, true).has(Footsteps.INSIDE), "unless asked for")


func test_landing_from_a_hop_is_heard() -> void:
	var world := _field("dirt")
	var steps := Footsteps.new()
	world.ledge_hop = 0.1
	eq(steps.update(world, false), "", "nothing in the air")
	world.ledge_hop = -1.0
	eq(steps.update(world, false), "stepDirt", "feet hit the ground")
	eq(steps.update(world, false), "", "once")


func test_birds_sing_now_and_then_but_not_by_the_surf() -> void:
	var data: Dictionary = PixelAssets.parse_json(asset("audio/birds.json"))
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	var birds := Birds.new(data, 5)
	var calls: Array[String] = _listen(birds, 120.0, true, 1.0)
	check(calls.size() > 25 and calls.size() < 120, "now and then: %d calls in two minutes" % calls.size())
	var kinds: Dictionary = {}
	for id: String in calls:
		check(defs.has(id), id + " is in sfx.json")
		kinds[id] = true
	check(kinds.size() >= 3, "different birds")
	check(birds.volume > 0.0 and birds.volume <= 1.0, "volume is a share")
	check(_listen(birds, 60.0, false, 1.0).is_empty(), "none in a dungeon")
	check(_listen(birds, 60.0, true, 0.0).is_empty(), "none by the surf")


func test_enemies_jumping_and_exploding_are_heard() -> void:
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	for def: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if def.boss or (def.leap == null and def.explode == null and def.cling == null):
			continue
		var world := _field("grass")
		world.player.invulnerable = 1000.0
		var e := Actors.Enemy.new(def, world.player.x + 30.0, world.player.y)
		world.enemies.append(e)
		var heard: Dictionary = {}
		for i: int in 720:
			if i == 480:
				e.hp = 0
			world.update(1.0 / 120.0)
			for id: String in world.sounds:
				check(defs.has(id), id + " is in sfx.json")
				heard[id] = true
			world.sounds.clear()
		if def.leap != null:
			check(heard.has("leap") and heard.has("land"), def.id + " jumps and lands")
		if def.cling != null:
			check(heard.has("hop"), def.id + " hops at the hero")
		if def.explode != null:
			check(heard.has("fuse") and heard.has("boom"), def.id + " fizzes and explodes")


func test_layers_add_up() -> void:
	var note := {"wave": "sine", "freq": 440, "attack": 0.01, "sustain": 0.05, "decay": 0.04, "volume": 0.4}
	var later := note.duplicate()
	later.merge({"at": 0.5, "times": 2, "every": 0.2, "fade": 0.5})
	var s := SfxSynth.samples({"layers": [note, later]})
	near(s.size() / float(SfxSynth.MIX_RATE), 0.8, 0.01, "as long as its last note")
	near(_peak(s, 0.0, 0.1), 0.4, 0.02, "the first note")
	eq(_peak(s, 0.15, 0.45), 0.0, "a pause")
	near(_peak(s, 0.7, 0.8), 0.2, 0.02, "the repeat is softer")


func _peak(s: PackedFloat32Array, from: float, to: float) -> float:
	var most := 0.0
	for i: int in range(int(from * SfxSynth.MIX_RATE), mini(s.size(), int(to * SfxSynth.MIX_RATE))):
		most = maxf(most, absf(s[i]))
	return most


func _listen(birds: Birds, seconds: float, outside: bool, share: float) -> Array[String]:
	var out: Array[String] = []
	for _i: int in int(seconds * 30.0):
		var id := birds.update(1.0 / 30.0, outside, share)
		if id != "":
			out.append(id)
	return out


## Steers the hero back and forth for [param seconds]; the footsteps heard.
func _walk(world: GameWorld, seconds: float) -> Array[String]:
	var steps := Footsteps.new()
	var out: Array[String] = []
	world.has_move_target = true
	for i: int in int(seconds * 60.0):
		world.move_target = Vector2(world.player.x, world.player.y) + Vector2(100.0 if i % 120 < 60 else -100.0, 0.0)
		world.update(1.0 / 60.0)
		var id := steps.update(world, false)
		if id != "":
			out.append(id)
	return out


## Footsteps as time passes with the world otherwise as it is.
func _steps(world: GameWorld, seconds: float, inside: bool = false) -> Array[String]:
	var steps := Footsteps.new()
	var out: Array[String] = []
	for _i: int in int(seconds * 60.0):
		world.time += 1.0 / 60.0
		var id := steps.update(world, inside)
		if id != "":
			out.append(id)
	return out


## Open outdoor land, all of one ground, without enemies.
func _field(ground: String) -> GameWorld:
	const W := 40
	var terrain := TerrainDef.parse(asset("content/terrain.json"))
	var solid := PackedByteArray()
	solid.resize(W * W)
	var map := DungeonMap.new(W, W, solid, W / 2, W / 2)
	map.grounds = terrain.grounds
	map.tiers.resize(W * W)
	map.ground.resize(W * W)
	for i: int in terrain.grounds.size():
		if terrain.grounds[i].id == ground:
			map.ground.fill(i)
	var t := Tuning.from_dict(PixelAssets.parse_json(asset("tuning/defaults.json")))
	t.enemy_count = 0
	var none: Array[EnemyDef] = []
	return GameWorld.new(map, t, none, 1)
