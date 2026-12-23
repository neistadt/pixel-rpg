extends TestCase
## Big maps are baked and drawn a chunk at a time: chunks stitched together must look
## exactly like baking the whole map at once.


func test_chunks_match_the_whole_map_bake() -> void:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var map := Terrain.generate(def, 40, 40, 5)
	var baker := GroundBaker.new(def)
	for style: int in [GroundBaker.CliffStyle.CONNECTED, GroundBaker.CliffStyle.SEAMLESS_ROCK]:
		var whole := baker.bake(map, true, style, true, true, true, true)
		var t := GroundBaker.T
		for cy: int in range(0, 40, 16):
			for cx: int in range(0, 40, 16):
				var region := Rect2i(cx, cy, mini(16, 40 - cx), mini(16, 40 - cy))
				var part := baker.bake_region(map, region, true, style, true, true, true, true)
				var expect := whole.get_region(Rect2i(cx * t, (40 - region.end.y) * t, region.size.x * t, region.size.y * t))
				check(part.get_size() == expect.get_size(), "chunk %d,%d size" % [cx, cy])
				check(part.get_data() == expect.get_data(), "chunk %d,%d (style %d) matches the whole bake" % [cx, cy, style])


func test_chunk_keys_cover_the_view() -> void:
	var keys := GroundChunks.needed(Rect2i(30, 5, 10, 40), 32, Vector2i(192, 192), 0)
	check(keys.has(Vector2i(0, 0)) and keys.has(Vector2i(1, 0)) and keys.has(Vector2i(1, 1)), "chunks under the view")
	eq(keys.size(), 4, "2 x 2 chunks")
	var more := GroundChunks.needed(Rect2i(30, 5, 10, 40), 32, Vector2i(192, 192), 1)
	check(more.has(Vector2i(2, 2)) and not more.has(Vector2i(-1, 0)), "one ring more, clipped to the map")


func _look() -> Array:
	return [true, GroundBaker.CliffStyle.CONNECTED, true, true, true, true, true]


func test_chunks_near_the_view_are_baked_and_far_ones_dropped() -> void:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var map := Terrain.generate(def, 160, 160, 3)
	var chunks := GroundChunks.new(def)
	check(chunks.update(map, "a", _look(), Rect2i(0, 0, 20, 20)), "first update bakes")
	check(chunks.textures.has(Vector2i(0, 0)), "the chunk under the view is ready at once")
	for _i: int in 200:
		chunks.update(map, "a", _look(), Rect2i(0, 0, 20, 20))
		if chunks.textures.has(Vector2i(1, 1)):
			break
		OS.delay_msec(10)
	check(chunks.textures.has(Vector2i(1, 1)), "the ring around it is baked in the background")
	chunks.update(map, "a", _look(), Rect2i(138, 138, 20, 20))
	check(not chunks.textures.has(Vector2i(0, 0)), "far chunks are dropped")
	chunks.update(map, "b", _look(), Rect2i(138, 138, 20, 20))
	eq(chunks.textures.size(), 1, "new look: starts over with just the view")
	chunks.finish()


func test_prefetched_chunks_are_ready_when_you_arrive() -> void:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var here := Terrain.generate(def, 64, 64, 4)
	var there := Terrain.generate(def, 64, 64, 5)
	var chunks := GroundChunks.new(def)
	chunks.update(here, "a", _look(), Rect2i(0, 0, 10, 10))
	var ahead: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 0)]
	chunks.prefetch(there, "a", _look(), ahead)
	for _i: int in 400:
		chunks.pump()
		OS.delay_msec(10)
	chunks.finish()
	chunks.pump()
	chunks.update(there, "a", _look(), Rect2i(40, 40, 10, 10))
	check(chunks.textures.has(Vector2i(1, 0)), "baked ahead, kept on arrival")
	chunks.finish()


func test_background_maker_hands_over_the_same_map() -> void:
	var def := TerrainDef.parse(asset("content/terrain.json"))
	var maker := BackgroundMaker.new(func(s: int, w: int, h: int) -> DungeonMap: return Terrain.generate(def, w, h, s))
	maker.start(9, 48, 48)
	var bg := maker.take(9, 48, 48)
	var now := Terrain.generate(def, 48, 48, 9)
	check(bg != null, "built")
	eq(bg.ground, now.ground, "same ground as building it right away")
	eq(bg.tiers, now.tiers, "same levels")
	var other := maker.take(10, 48, 48)
	eq(other.ground, Terrain.generate(def, 48, 48, 10).ground, "not started: built on the spot")
