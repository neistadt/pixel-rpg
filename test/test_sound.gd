extends TestCase
## Sound effects: made from numbers in assets/audio/sfx.json, asked for by the rules.


func test_every_sound_in_the_data_synthesizes() -> void:
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	check(defs.size() >= 10, "a set of sounds")
	for id: String in defs:
		var s := SfxSynth.samples(defs[id])
		check(s.size() > 0.02 * SfxSynth.MIX_RATE, "%s is long enough to hear" % id)
		var peak := 0.0
		for v: float in s:
			peak = maxf(peak, absf(v))
		check(peak > 0.05 and peak <= 1.0, "%s is audible and doesn't clip (%.2f)" % [id, peak])


func test_same_numbers_same_sound() -> void:
	var p := {"wave": "noise", "freq": 500, "sustain": 0.05}
	eq(SfxSynth.samples(p, 3), SfxSynth.samples(p, 3), "noise repeats with the seed")


func test_envelope_fades_out() -> void:
	var s := SfxSynth.samples({"wave": "square", "freq": 440, "sustain": 0.02, "decay": 0.05, "volume": 1.0})
	near(absf(s[s.size() - 1]), 0.0, 0.05, "ends silent")


func test_stream_is_16_bit_mono() -> void:
	var w := SfxSynth.stream({"freq": 440, "sustain": 0.1, "decay": 0.0})
	eq(w.format, AudioStreamWAV.FORMAT_16_BITS, "16-bit")
	eq(w.data.size(), roundi(0.1 * SfxSynth.MIX_RATE) * 2, "two bytes a sample")


func test_rules_ask_for_known_sounds() -> void:
	var defs: Dictionary = PixelAssets.parse_json(asset("audio/sfx.json"))
	var world := _arena()
	world.weapon = _sword()
	world.press_attack()
	world.release_attack()
	world.update(1.0 / 120.0)
	world.dash(Vector2.RIGHT, false)
	check(world.sounds.has("swing"), "a swing whooshes")
	check(world.sounds.has("dash"), "a dash whooshes")
	for id: String in world.sounds:
		check(defs.has(id), "%s is in sfx.json" % id)


func test_sound_queue_stays_small() -> void:
	var world := _arena()
	for i: int in 100:
		world.sound("hit")
	eq(world.sounds.size(), 32, "capped")


func _sword() -> WeaponDef:
	return WeaponDef.find(WeaponDef.parse_all(asset("content/weapons.json")), "storm_sword")


func _arena() -> GameWorld:
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for y: int in w:
		for x: int in w:
			solid[y * w + x] = 1 if x == 0 or y == 0 or x == w - 1 or y == w - 1 else 0
	var tuning := defaults()
	tuning.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, no_defs, 1)
	world.player.x = 190.0
	world.player.y = 190.0
	return world
