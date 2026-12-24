class_name Keyring
extends RefCounted
## The keys the hero has found (David, Dec 24), oldest first. They stay on the ring once they have opened what they
## are for. What a key is called and opens is data ([KeyDef]).


class Held:
	extends RefCounted
	## [member KeyDef.id].
	var id: String = ""
	## Words of the story it belongs to, for its texts ({"ruins": "the Broken Hall"}).
	var words: Dictionary = {}
	## It has opened what it is for.
	var used: bool = false


var keys: Array[Held] = []


func has(id: String) -> bool:
	return keys.any(func(k: Held) -> bool: return k.id == id)


## The hero of [param w] finds a key.
func find(w: GameWorld, id: String, words: Dictionary) -> void:
	if has(id):
		return
	_add(id, words, false)
	w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, "NEW KEY: ON YOUR KEYRING", Actors.Gain.Kind.ARROWS))
	w.note("key", "found " + id)
	w.save_wanted = true


func use(w: GameWorld, id: String) -> void:
	for k: Held in keys:
		if k.id == id and not k.used:
			k.used = true
			w.note("key", "used " + id)


## Games from before there was a keyring: hangs a key on it that was found already.
func make_up(id: String, words: Dictionary, used: bool) -> void:
	if not has(id):
		_add(id, words, used)


func _add(id: String, words: Dictionary, used: bool) -> void:
	var k := Held.new()
	k.id = id
	k.words = words
	k.used = used
	keys.append(k)


func to_data() -> Array:
	return keys.map(func(k: Held) -> Dictionary: return {"id": k.id, "words": k.words, "used": k.used})


func apply_data(data: Array) -> void:
	keys.clear()
	for d: Dictionary in data:
		_add(str(d["id"]), d["words"], bool(d["used"]))
