class_name QuestBook
extends RefCounted
## A quest and everything that can be said in it, as data: assets/content/quests/<id>.json ([QuestDef]) and
## assets/content/quest_words/<id>.json. [method roll] picks the words of one game.

var quest: QuestDef = null
## Word key -> the lines there are.
var _lines: Dictionary = {}


## Null if anything is wrong or a line is missing (see PixelAssets.last_error).
static func read(id: String) -> QuestBook:
	var def := QuestDef.parse(PixelAssets.read_text("res://assets/content/quests/%s.json" % id))
	if def == null:
		return null
	return from(def, PixelAssets.parse_json(PixelAssets.read_text("res://assets/content/quest_words/%s.json" % id)))


static func from(def: QuestDef, words: Dictionary) -> QuestBook:
	var b := QuestBook.new()
	b.quest = def
	b._lines = words.get("lines", {})
	for key: String in def.words():
		if not b._lines.has(key) or (b._lines[key] as Array).is_empty():
			PixelAssets.last_error = "Quest '%s' without words for '%s'" % [def.id, key]
			return null
	return b


## The words of one game: key -> a line, or all of them in some order for those told one by one.
## [param names] stands for what is in braces. The same [param seed_value] always gives the same.
func roll(names: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var listed := quest.told_one_by_one()
	var out: Dictionary = {}
	for key: String in quest.words():
		var lines: Array = (_lines[key] as Array).map(func(l: Variant) -> String: return str(l).format(names))
		if not listed.has(key):
			out[key] = lines[rng.randi_range(0, lines.size() - 1)]
			continue
		var mixed: Array[String] = []
		for l: String in lines:
			mixed.insert(rng.randi_range(0, mixed.size()), l)
		out[key] = mixed
	return out
