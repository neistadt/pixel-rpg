extends TestCase
## The keyring (Keyring) and its keys (keys.json).


func test_the_words_of_every_key() -> void:
	var defs := KeyDef.parse_all(asset("content/keys.json"))
	check(defs.any(func(k: KeyDef) -> bool: return k.id == Rescue.KEY), "the key to the den")
	for k: KeyDef in defs:
		check(FileAccess.file_exists("res://assets/" + k.icon_path), "a picture")
		for text: String in [k.from, k.opens]:
			check(not text.format({"ruins": "the Broken Hall"}).contains("{"), text)
	eq(KeyDef.parse_all('{"keys": [{"id": "a", "name": "A key", "icon": "x"}]}').size(), 0, "from nowhere")


func test_keys_are_found_once_used_and_saved() -> void:
	var solid := PackedByteArray()
	solid.resize(400)
	var no_defs: Array[EnemyDef] = []
	var w := GameWorld.new(DungeonMap.new(20, 20, solid, 10, 10), defaults(), no_defs, 1)
	w.play_log.on = true
	var ring := w.keyring
	ring.find(w, "den_key", {"ruins": "Mossgate"})
	ring.find(w, "den_key", {"ruins": "Mossgate"})
	eq([ring.keys.size(), w.gains.size()], [1, 1], "once")
	ring.use(w, "den_key")
	ring.use(w, "den_key")
	eq(w.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what), ["key found den_key", "key used den_key"], "noted")
	var again := Keyring.new()
	again.apply_data(bytes_to_var(var_to_bytes(ring.to_data())))
	check(again.has("den_key") and again.keys[0].used and again.keys[0].words["ruins"] == "Mossgate", "saved")
	again.make_up("den_key", {}, false)
	eq(again.keys.size(), 1, "nothing to make up for")
	again = Keyring.new()
	again.make_up("den_key", {"ruins": "Mossgate"}, true)
	check(again.keys[0].used, "a game from before the keyring")
