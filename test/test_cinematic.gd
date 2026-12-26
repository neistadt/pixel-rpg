extends TestCase
## Big moments: the rules cue them (entering an area, meeting a boss) and the view stages
## them with letterbox bars and large text (assets/ui/moments.json).


func test_a_new_world_announces_the_dungeon() -> void:
	var world := GameWorld.new(DungeonMap.generate(48, 48, 3, 0.35, true, true), _quiet(), _defs(), 3)
	eq(world.cues, ["area:dungeon"] as Array[String], "start")


func test_boss_is_introduced_once_on_entering_its_room() -> void:
	var t := _quiet()
	var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), t, _defs(), 7)
	world.cues.clear()
	world.update(1.0 / 120.0)
	check(world.cues.is_empty(), "nothing before the room")
	var room := world.map.boss_room
	world.player.x = (room.position.x + room.size.x / 2.0) * GridPhysics.TILE
	world.player.y = (room.position.y + room.size.y / 2.0) * GridPhysics.TILE
	world.update(1.0 / 120.0)
	eq(world.cues, ["boss:" + world.boss_def().id] as Array[String], "introduced")
	world.cues.clear()
	for _i: int in 10:
		world.update(1.0 / 120.0)
	check(not world.cues.has("boss:" + world.boss_def().id), "only once")


func test_top_charged_attack_and_boss_death_zoom_in() -> void:
	var t := _quiet()
	var world := GameWorld.new(DungeonMap.generate(96, 96, 7, 0.35, true), t, _defs(), 7)
	world.cues.clear()
	world.weapon = WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "storm_sword")
	world.press_attack()
	for _i: int in 600:
		world.update(1.0 / 120.0)
	world.release_attack()
	check(world.cues.has("zoom:0.35"), "a top-level charged move zooms in")
	world.cues.clear()
	for e: Actors.Enemy in world.enemies:
		if e.def.boss:
			e.hp = 0
	world.update(1.0 / 120.0)
	check(world.cues.has("zoom:%.2f" % t.slow_motion_time), "a boss death zooms in for the slow motion")


func test_moment_fades_in_holds_and_ends() -> void:
	var c := _cinematic()
	check(c.start("boss:stone_boss", "Stone Golem"), "known cue")
	eq(c.text, "Stone Golem", "boss name filled in")
	check(c.letterbox, "boss gets the letterbox")
	near(c.amount(), 0.0, 0.001, "starts hidden")
	near(c.bar_fill(), 0.0, 0.001, "boss bar starts empty")
	c.advance(Cinematic.FADE_IN)
	near(c.amount(), 1.0, 0.001, "fully in")
	c.advance(Cinematic.BAR_FILL_TIME)
	near(c.bar_fill(), 1.0, 0.001, "boss bar filled up")
	near(c.bar_move(), 0.0, 0.001, "still under the title")
	c.advance(c.hold - Cinematic.BAR_FILL_TIME + Cinematic.FADE_OUT * 0.5)
	check(c.bar_move() > 0.2 and c.bar_move() < 0.8, "on its way to the HUD")
	c.advance(Cinematic.FADE_OUT * 0.5 + 0.01)
	check(not c.showing(), "gone")
	c.free()


func test_areas_get_text_without_bars_and_unknown_cues_are_ignored() -> void:
	var c := _cinematic()
	check(c.start("area:outdoors"), "outdoors")
	eq(c.text, "The Outdoors", "area name")
	check(not c.letterbox, "no bars for areas")
	check(not c.start("nonsense"), "unknown ignored")
	c.free()


func test_all_zone_titles_are_the_same_size() -> void:
	var c := _cinematic()
	c.screen = Vector2(1080, 2400)
	c.unit = 6
	c.zone_names = ["Fen", "Sandwash Coast", "Meadowstride Plains"]
	var sizes: Array[float] = []
	for name: String in c.zone_names:
		check(c.start("zone:" + name, name), "has a title")
		sizes.append(c.title_scale())
	check(sizes[0] == sizes[1] and sizes[1] == sizes[2], "sizes %s" % [sizes])
	c.free()


func _cinematic() -> Cinematic:
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	return Cinematic.new(asset("ui/moments.json"), font, Color.BLACK)


func _quiet() -> Tuning:
	var t := defaults()
	t.enemy_count = 0
	return t


func _defs() -> Array[EnemyDef]:
	return EnemyDef.parse_all(asset("content/enemies.json"))


func test_a_moment_can_be_cut_short() -> void:
	var c := _cinematic()
	c.start("area:dungeon")
	c.advance(0.5)
	check(c.showing(), "the dungeon's title is up")
	c.stop()
	check(not c.showing() and c.amount() == 0.0, "gone at once")
	c.free()


func test_area_names_wipe_slowly_and_boss_names_as_before() -> void:
	var c := _cinematic()
	c.place_wipe = 1.4
	c.start("zone:Fen", "Fen")
	c.advance(0.7)
	near(c.amount(), 0.5, 0.001, "half in after half its time")
	near(c.duration(), 2.8 + c.hold, 0.001, "in, held and away")
	c.start("boss:stone_boss", "Stone Golem")
	near(c.duration(), Cinematic.FADE_IN + c.hold + Cinematic.FADE_OUT, 0.001, "boss")
	c.free()


func test_a_place_with_a_name_shows_it_on_every_floor() -> void:
	var c := _cinematic()
	c.start("area:dungeon", "Mossroot Crypt")
	eq([c.text, c.subtitle], ["Mossroot Crypt", "Ground floor"], "the ground floor")
	c.start("area:dungeon/2", "Mossroot Crypt")
	eq([c.text, c.subtitle], ["Mossroot Crypt", "B2"], "further down")
	c.start("area:fort", "")
	eq(c.text, "The Fort", "one without a name")
	c.free()
