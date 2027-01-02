class_name ItemStories
extends RefCounted
## What can be told about items besides their numbers (David, Jan 2), put together from written pieces
## (assets/content/item_stories.json, which explains them).

const PATH := "res://assets/content/item_stories.json"
## One piece of each, in this order.
const PIECES: Array[String] = ["make", "past", "odd"]

## Item id -> {piece: its lines}.
var items: Dictionary = {}


static func read() -> ItemStories:
	return parse(PixelAssets.read_text(PATH))


## Null if an entry is invalid (see PixelAssets.last_error).
static func parse(json: String) -> ItemStories:
	var out := ItemStories.new()
	out.items = PixelAssets.parse_json(json).get("items", {})
	for id: String in out.items:
		for piece: String in PIECES:
			if ((out.items[id] as Dictionary).get(piece, []) as Array).is_empty():
				PixelAssets.last_error = "Item story '%s' has no '%s'" % [id, piece]
				return null
	return out if not out.items.is_empty() else null


## The story of [param id] in the game with that seed, always the same one; "" if nothing is known about it.
func of(id: String, seed_value: int) -> String:
	if not items.has(id):
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s %d" % [id, seed_value])
	var out := PackedStringArray()
	for piece: String in PIECES:
		var lines: Array = items[id][piece]
		out.append(str(lines[rng.randi_range(0, lines.size() - 1)]))
	return " ".join(out)
