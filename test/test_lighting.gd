extends TestCase
## Wall torch placement and flicker (src/game/torches.gd), and the lighting tuning defaults.


## A room of floor inside a one-tile wall ring, w x h tiles.
func _room(w: int, h: int) -> DungeonMap:
	var solid := PackedByteArray()
	solid.resize(w * h)
	for ty: int in h:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == h - 1 else 0
	return DungeonMap.new(w, h, solid, w / 2, h / 2)


func test_torches_hang_on_wall_faces_above_floor() -> void:
	var map := _room(20, 10)
	var torches := Torches.place(map, 4)
	check(not torches.is_empty(), "a room gets torches")
	for t: Vector2i in torches:
		check(map.is_solid(t.x, t.y), "torch %s is on a wall" % t)
		check(not map.is_solid(t.x, t.y - 1), "torch %s has floor below it" % t)
		eq(t.y, 9, "torches hang on the top wall of the room")


func test_torches_keep_their_spacing() -> void:
	var map := DungeonMap.generate(64, 64, 1234, 0.35, true)
	var spacing := 6
	var torches := Torches.place(map, spacing)
	check(torches.size() > 3, "a dungeon gets several torches")
	for i: int in torches.size():
		for j: int in range(i + 1, torches.size()):
			var a := torches[i]
			var b := torches[j]
			check(absi(a.x - b.x) >= spacing or absi(a.y - b.y) >= spacing, "torches %s and %s too close" % [a, b])


func test_wider_spacing_means_fewer_torches() -> void:
	var map := DungeonMap.generate(64, 64, 99, 0.35, true)
	check(Torches.place(map, 10).size() < Torches.place(map, 4).size(), "spacing thins torches out")


func test_placement_is_stable_for_a_map() -> void:
	var map := DungeonMap.generate(48, 48, 7, 0.35, false)
	eq(Torches.place(map, 5), Torches.place(map, 5), "same map, same torches")


func test_flicker_stays_in_range_and_moves() -> void:
	var lo := 1.0
	var hi := 0.0
	for i: int in 600:
		var f := Torches.flicker(i / 60.0, 1.3)
		lo = minf(lo, f)
		hi = maxf(hi, f)
	check(lo >= 0.75 and hi <= 1.0, "flicker within 0.75..1 (got %f..%f)" % [lo, hi])
	check(hi - lo > 0.1, "flicker visibly changes")
	check(Torches.phase_of(Vector2i(3, 4)) != Torches.phase_of(Vector2i(4, 3)), "torches flicker out of step")


func test_lighting_defaults() -> void:
	var t := defaults()
	check(t.lighting, "lighting on by default")
	check(t.wall_torches and t.element_lights and t.drop_shadows, "starter effects on")
	check(not t.hero_light, "the hero gives off no light")
	check(t.darkness > 0.0 and t.darkness < 1.0, "darkness is partial")
