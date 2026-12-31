class_name Acquaintances
extends RefCounted
## Who knows the hero's name (David, Dec 27: people call you "stranger" until you introduce yourself). The name itself
## is part of [member GameWorld.look], so saved games, recordings and reports have it; a hero without one (bots, runs from
## before there were names) never gets to introduce themselves. Saved with the game: in another world nobody
## knows them.
##
## Lines have a version for those who know it and one for those who don't: "[Go well, {hero}|Go well]. Come back."

const MOST_LETTERS := 12
const MARK := "{hero}"
## Letters the pixel font doesn't have.
const PLAIN: Dictionary[String, String] = {"ÀÁÂÃÄÅ": "A", "ÈÉÊË": "E", "ÌÍÎÏ": "I", "ÒÓÔÕÖØ": "O", "ÙÚÛÜ": "U", "Ç": "C", "Ñ": "N", "ÝŸ": "Y"}

## Household or person -> true.
var _knows: Dictionary[String, bool] = {}


func reset() -> void:
	_knows.clear()


## The hero's name as [param who] knows it ("" = they don't).
func name_for(w: GameWorld, who: String) -> String:
	return w.hero_name() if _knows.has(who) else ""


## Is there somebody to introduce, and does [param who] not know them yet?
func can_meet(w: GameWorld, who: String) -> bool:
	return w.hero_name() != "" and not _knows.has(who)


## The hero tells [param who] their name. [param what]: who that is, for the log, which never has the name itself.
func meet(w: GameWorld, who: String, what: String) -> void:
	if not can_meet(w, who):
		return
	_knows[who] = true
	w.note("introduced", what, _knows.size())
	w.save_wanted = true


func to_data() -> Array:
	return _knows.keys()


func apply_data(data: Array) -> void:
	reset()
	for who: String in data:
		_knows[who] = true


## [param line] as somebody says it who knows the hero as [param called] ("" = doesn't know them).
static func fill(line: String, called: String) -> String:
	var out := line
	var from := out.find("[")
	while from >= 0:
		var to := out.find("]", from)
		var ways := out.substr(from + 1, to - from - 1).split("|")
		if to < 0 or ways.size() != 2:
			push_error("Not two versions: " + line)
			break
		out = out.left(from) + (ways[0] if called != "" else ways[1]) + out.substr(to + 1)
		from = out.find("[")
	return out.replace(MARK, called)


## [param typed] as a name: only letters the font has, "" if nothing is left.
static func clean(typed: String) -> String:
	var out := ""
	for ch: String in typed.strip_edges().to_upper():
		for from: String in PLAIN:
			if from.contains(ch):
				ch = PLAIN[from]
		var is_letter := ch >= "A" and ch <= "Z"
		if is_letter or (out != "" and ch in [" ", "-", "'"] and not out.right(1) in [" ", "-", "'"]):
			out += ch
	out = out.left(MOST_LETTERS)
	while out != "" and out.right(1) in [" ", "-", "'"]:
		out = out.left(-1)
	# "ANNA-LENA" -> "Anna-Lena".
	var name := ""
	for i: int in out.length():
		name += out[i] if i == 0 or out[i - 1] in [" ", "-"] else out[i].to_lower()
	return name
