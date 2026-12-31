class_name TownTales
extends RefCounted
## Small bits of character for towns (David, Dec 24: "a wide variety of these little tiny bits of
## character"), as data: assets/content/town_tales.json, which explains itself. [method roll] settles
## what one town and its shops are called and what it is known for; [method lines] is what
## somebody there has to say.

const KEYS: Array[String] = ["words", "people", "towns", "shops", "known", "keepers", "lands", "folk", "guests", "families", "children", "introductions"]
## How deep words may be made of other words.
const DEEP := 6


## What one town has settled on.
class Story:
	extends RefCounted
	var people: String = ""
	var name: String = ""
	## What stands under its name, which entry of "known" that is, and whose trade it is.
	var known: String = ""
	var fact: int = 0
	var fact_id: String = ""
	var known_by: String = ""
	## Role -> what the shop is called.
	var shops: Dictionary[String, String] = {}
	## Role -> who runs it: [name, sex].
	var owners: Dictionary[String, Array] = {}
	## Everything above by the word that stands for it in a line, and what the fact made up.
	var words: Dictionary[String, String] = {}


var _data: Dictionary = {}


## Null if anything is missing (see PixelAssets.last_error).
static func parse(text: String) -> TownTales:
	var d: Dictionary = PixelAssets.parse_json(text)
	for key: String in KEYS:
		if not d.has(key):
			PixelAssets.last_error = "Town tales without " + key
			return null
	var t := TownTales.new()
	t._data = d
	return t


## The town of [param people] with shops of [param roles] (the inn among them) that [param seed_value]
## gives. [param known_name]: what it is called, if that is settled already.
func roll(people: String, roles: Array[String], seed_value: int, known_name: String = "") -> Story:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s := Story.new()
	s.people = people
	var from: Dictionary = (_data["towns"] as Dictionary)[people]
	var own: Dictionary = {}
	for key: String in from:
		if key != "names":
			own[key] = from[key]
	s.name = known_name if known_name != "" else _fill(_pick(rng, from["names"]), s.words, rng, own)
	s.words["town"] = s.name
	for role: String in roles:
		var owner := person(people, rng)
		# Nor do two keepers.
		for _try: int in 8:
			if not s.owners.values().any(func(o: Array) -> bool: return o[0] == owner[0]):
				break
			owner = person(people, rng)
		s.owners[role] = owner
		var ways: Dictionary = (_data["shops"] as Dictionary)[role]
		var patterns: Array = ways.get("any", []) + ways.get(people, []) as Array
		s.words["owner"] = str(s.owners[role][0])
		# No two shops of a town share a name.
		for _try: int in 8:
			s.shops[role] = _title(_fill(_pick(rng, patterns), s.words, rng))
			if s.shops.values().count(s.shops[role]) == 1:
				break
		s.words[role] = s.shops[role]
	s.words.erase("owner")
	var fits: Array[int] = []
	var facts: Array = _data["known"]
	for i: int in facts.size():
		var fact: Dictionary = facts[i]
		if (roles.has(str(fact["by"])) or str(fact["by"]) == "folk") and (not fact.has("races") or (fact["races"] as Array).has(people)):
			fits.append(i)
	s.fact = fits[rng.randi_range(0, fits.size() - 1)]
	var chosen: Dictionary = facts[s.fact]
	s.fact_id = str(chosen["id"])
	s.known_by = str(chosen["by"])
	var make: Dictionary = chosen.get("make", {})
	for word: String in make:
		s.words[word] = _fill(str(make[word]).split("|")[rng.randi_range(0, str(make[word]).split("|").size() - 1)], s.words, rng)
	s.known = _fill(_pick(rng, chosen["sign"]), s.words, rng)
	s.words["known"] = s.known
	return s


## Somebody of [param people]: [name, sex].
func person(people: String, rng: RandomNumberGenerator) -> Array:
	var sex := "male" if rng.randf() < 0.5 else "female"
	return [_pick(rng, ((_data["people"] as Dictionary)[people] as Dictionary)[sex]), sex]


## What somebody in the town of [param s] says, one thing after the other. [param who]: "keeper" (of
## [param role]), "folk", "guest", "family" or "child". What the town is known for comes up with whoever has
## to do with it, and with [param knows].
func lines(s: Story, who: String, role: String, called: String, seed_value: int, knows: bool) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var fact: Dictionary = (_data["known"] as Array)[s.fact]
	var out: Array[String] = []
	var own: Array = (_data["keepers"] as Dictionary)[role] if who == "keeper" else _data[{"folk": "folk", "guest": "guests", "family": "families", "child": "children"}[who]]
	var words := s.words.duplicate()
	words["self"] = called
	words["shop"] = str(s.shops.get(role, ""))
	for i: int in _shuffled(own.size(), rng):
		out.append(_fill(str(own[i]), words, rng))
	if who != "keeper":
		out = out.slice(0, 3)
	var about: Array = []
	if who == "keeper" and role == s.known_by:
		about = fact["keeper"]
	elif knows:
		about = fact["folk"]
	var at := 0
	for i: int in _shuffled(about.size(), rng):
		out.insert(mini(at, out.size()), _fill(str(about[i]), words, rng))
		at += 2
	return out


## What an innkeeper of [param people] tells a stranger about whose land is whose, page by page.
func lands(people: String) -> Array[String]:
	var out: Array[String] = []
	out.assign((_data["lands"] as Dictionary)[people])
	return out


## How the hero introduces themselves ("hero_name"), or doesn't ("hero_bye"), and what the shopkeeper [param called] so says
## to that ("met"): always the same with the same one.
func greeting(what: String, called: String) -> String:
	var lines: Array = (_data["introductions"] as Dictionary)[what]
	return str(lines[absi(hash([called, what])) % lines.size()]).replace("{self}", called)


## What [param food] is called in the town of [param s]: its own word if it is known for one.
func food_name(s: Story, food: FoodDef) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s.name, food.id])
	var word := s.words.get(food.word, "") as String
	return word if word != "" else _fill(food.name, {}, rng)


static func _shuffled(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var out: Array[int] = []
	for i: int in count:
		out.insert(rng.randi_range(0, i), i)
	return out


static func _pick(rng: RandomNumberGenerator, from: Array) -> String:
	return str(from[rng.randi_range(0, from.size() - 1)])


## Puts words in for all that is in braces: what is settled first, then lists of [param own], then those
## everybody shares. A list never gives the same word twice in a row.
func _fill(line: String, settled: Dictionary, rng: RandomNumberGenerator, own: Dictionary = {}) -> String:
	var used: Array[String] = []
	var at := 0
	for _k: int in DEEP * 4:
		var from := line.find("{", at)
		if from < 0:
			break
		var to := line.find("}", from)
		var key := line.substr(from + 1, to - from - 1)
		if key == "hero":
			# Only once somebody says it ([Acquaintances]).
			at = to + 1
			continue
		var word := ""
		if settled.has(key):
			word = str(settled[key])
		else:
			var list: Array = own.get(key, (_data["words"] as Dictionary).get(key, []))
			if list.is_empty():
				push_error("Town tales: nothing for {%s} in '%s'" % [key, line])
				word = "?"
			for _try: int in 6 if word == "" else 0:
				word = _pick(rng, list)
				if not used.has(word):
					break
			used.append(word)
		line = line.left(from) + word + line.substr(to + 1)
	return line


## Every word with a capital, as on a sign.
static func _title(line: String) -> String:
	var out: PackedStringArray = []
	for word: String in line.split(" "):
		out.append(word if word in ["and", "on", "the"] and not out.is_empty() else word.left(1).to_upper() + word.substr(1))
	return " ".join(out)
