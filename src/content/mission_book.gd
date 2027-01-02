class_name MissionBook
extends RefCounted
## Everything that can be said in the first mission, as data (assets/content/first_mission.json,
## which explains itself). [method roll] picks the story of one game out of it.

## Goes up when lines change so much that games already going should get the new ones too.
const LINES := 11
## Lists of lines everybody shares, and those every temper has of its own.
const SHARED: Array[String] = ["sources", "seen", "losses", "trails", "ruins", "lore", "promises", "marks", "shields", "jumpy_pet", "teaches", "missed", "blocked", "leaves", "where",
	"reunions", "debts", "changes", "truths", "where_hunter", "afters", "glads", "farewells", "led", "own_shields", "put_on", "trusts", "met"]
## What the neighbor's child says.
const CHILD: Array[String] = ["hello", "plea", "tells", "follow", "hails", "asks", "careful", "calls", "waits", "fetches", "arrives", "barks", "hopes", "plays", "together"]
## What the hunter on the way to the ruins says: one line for the whole game, or another one each time.
const HUNTER: Array[String] = ["hello", "arm", "pack", "own", "bow", "ready", "down", "heard", "way"]
const HUNTER_OFTEN: Array[String] = ["later", "again", "swap", "bag", "aim", "arrows", "after", "barks"]
const HERO_TO_HUNTER: Array[String] = ["shoot", "shoot_own", "not_yet"]
## What they say to a hero without a bow in town, where they walk up to them ([TownCaller]).
const HUNTER_IN_TOWN: Array[String] = ["town", "town_bow", "town_later"]
## What the carter with the frozen cart on the road to town says ([CartStop]), and the answers.
const CARTER: Array[String] = ["hello", "cart", "wand", "own", "give", "ready", "thawed", "wait", "town", "town_give", "town_later"]
const CARTER_OFTEN: Array[String] = ["later", "again", "bag", "swap", "cast", "chips", "after", "barks", "seeks"]
const HERO_TO_CARTER: Array[String] = ["take", "melt", "melt_own"]
## What the hero thinks before the ice on the den, another one each time.
const ICE: Array[String] = ["met", "chips", "bag", "swap", "cast"]
## What the list of quests says.
const LOG: Array[String] = ["title", "goal_hunter", "goal_find", "goal_home", "goal_tell", "outcome"]
const OWN: Array[String] = ["hello", "fine", "broken", "loss_lead", "thanks", "praise", "again", "no", "bye", "barks"]
const HERO: Array[String] = ["storm", "all_right", "what_happened", "offer", "ruins", "not_now", "more", "where", "practice", "bye", "truth"]
const HERO_TO_CHILD: Array[String] = ["lead", "tell"]
## Answers of whoever has a shield already.
const HERO_WITH_SHIELD: Array[String] = ["train", "no_training"]
## How they introduce themselves.
const HERO_NAMED: Array[String] = ["name"]

var _data: Dictionary = {}
## How it goes on, and who answers what.
var quest: QuestDef = null
## What the neighbor sends the hero on to afterwards.
var trip: QuestBook = null
## What the carter asks of them once the cart is free.
var errand: QuestBook = null


## The first mission: its words and its [QuestDef]. Null if anything is wrong with them.
static func read() -> MissionBook:
	var book := parse(PixelAssets.read_text("res://assets/content/first_mission.json"))
	if book != null:
		book.quest = QuestDef.parse(PixelAssets.read_text("res://assets/content/quests/first_mission.json"))
		book.errand = QuestBook.read("carters_ox")
		book.trip = QuestBook.read("first_town")
	return book if book != null and book.quest != null and book.trip != null and book.errand != null else null


## Null if anything is missing (see PixelAssets.last_error).
static func parse(json: String) -> MissionBook:
	var d: Dictionary = PixelAssets.parse_json(json)
	var missing: Array[String] = []
	for key: String in SHARED:
		if _lines(d, key).is_empty():
			missing.append(key)
	for key: String in HERO + HERO_TO_CHILD + HERO_WITH_SHIELD + HERO_NAMED + HERO_TO_HUNTER + HERO_TO_CARTER:
		if _lines(d.get("hero", {}) as Dictionary, key).is_empty():
			missing.append("hero." + key)
	for key: String in CHILD:
		if _lines(d.get("child", {}) as Dictionary, key).is_empty():
			missing.append("child." + key)
	for key: String in HUNTER + HUNTER_OFTEN + HUNTER_IN_TOWN + ["seeks"]:
		if _lines(d.get("hunter", {}) as Dictionary, key).is_empty():
			missing.append("hunter." + key)
	for key: String in CARTER + CARTER_OFTEN:
		if _lines(d.get("carter", {}) as Dictionary, key).is_empty():
			missing.append("carter." + key)
	for key: String in ICE:
		if _lines(d.get("ice", {}) as Dictionary, key).is_empty():
			missing.append("ice." + key)
	for temper: Dictionary in d.get("tempers", []):
		for key: String in OWN:
			if _lines(temper, key).is_empty():
				missing.append("%s.%s" % [temper.get("id", "?"), key])
	for belief: Dictionary in d.get("beliefs", []):
		if _lines(belief, "say").is_empty() or _lines(belief, "more").is_empty():
			missing.append("belief " + str(belief.get("id", "?")))
	for key: String in ["tempers", "beliefs", "pets", "names", "child_names", "signs", "toss", "places"]:
		if not d.has(key):
			missing.append(key)
	for key: String in LOG:
		if not (d.get("log", {}) as Dictionary).has(key):
			missing.append("log." + key)
	if not missing.is_empty():
		PixelAssets.last_error = "First mission without " + ", ".join(missing)
		return null
	var book := MissionBook.new()
	book._data = d
	return book


static func _lines(d: Dictionary, key: String) -> Array:
	var list: Variant = d.get(key, [])
	return list if list is Array else []


## The story of one game, ready to be said: key -> a line, or a list of them. The same
## [param seed_value] always gives the same one. [param race]: the hero's and the neighbor's;
## [param kind]: what they live in ([member Homestead.kind]).
func roll(race: String, kind: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var temper: Dictionary = _pick(rng, _data["tempers"])
	var belief: Dictionary = _pick(rng, _for(race, _data["beliefs"]))
	var pet: Dictionary = _pick(rng, _for(race, _data["pets"]))
	# The pet.
	var male := rng.randf() < 0.5
	var sex := "male" if rng.randf() < 0.5 else "female"
	var names: Dictionary = _data["names"]
	var ruin := str(_pick(rng, _data["ruins"]))
	var says := {
		"npc": str(_pick(rng, (names.get(race, names["human"]) as Dictionary)[sex])), "place": str((_data["places"] as Dictionary).get(kind, kind)),
		"pet": str(pet["id"]), "name": str(_pick(rng, pet["names"])), "ruins": ruin,
		"he": "he" if male else "she", "him": "him" if male else "her", "his": "his" if male else "her", "himself": "himself" if male else "herself",
		"He": "He" if male else "She", "His": "His" if male else "Her",
		"toss": str(_pick(rng, (_data["toss"] as Dictionary)[kind])),
	}
	# Their child, picked apart from the rest, so that games from before it keep their people.
	var young := RandomNumberGenerator.new()
	young.seed = hash([seed_value, "child"])
	var girl := young.randf() < 0.5
	says["child"] = str(_pick(young, ((_data["child_names"] as Dictionary)[race if names.has(race) else "human"] as Dictionary)["female" if girl else "male"]))
	says["kid"] = "daughter" if girl else "son"
	says["parent"] = "mother" if sex == "female" else "father"
	says["Parent"] = "Mother" if sex == "female" else "Father"
	# So is the hunter; nobody around here has the neighbor's name.
	var far := RandomNumberGenerator.new()
	far.seed = hash([seed_value, "hunter"])
	var hunter_sex := "male" if far.randf() < 0.5 else "female"
	var others: Array = ((names.get(race, names["human"]) as Dictionary)[hunter_sex] as Array).filter(func(n: String) -> bool: return n != says["npc"])
	says["hunter"] = str(_pick(far, others))
	var tell := func(from: Variant) -> String: return _said(str(from), says)
	var some := func(from: Dictionary, key: String) -> String: return _said(str(_pick(rng, from[key])), says)
	var hero: Dictionary = _data["hero"]
	var story := {"lines": LINES, "race": race, "sex": sex, "look": rng.randi_range(1, 1 << 30),
		"npc": says["npc"], "place": says["place"], "pet": says["pet"], "name": says["name"], "ruins": ruin, "temper": temper["id"], "belief": belief["id"]}
	for key: String in ["hello", "fine", "thanks", "praise", "no", "bye"]:
		story[key] = some.call(temper, key)
	var sign_lines: Dictionary = {"signs": (_data["signs"] as Dictionary)[kind]}
	story["sign"] = some.call(sign_lines, "signs")
	# A second line was picked here once; what comes after it stays the same.
	rng.randi()
	story["storm"] = [some.call(belief, "say"), some.call(temper, "broken")]
	if not bool(belief.get("bare", false)):
		(story["storm"] as Array).push_front(some.call(_data, "sources"))
	story["loss"] = [some.call(temper, "loss_lead"), some.call(_data, "losses"), some.call(_data, "trails")]
	story["lore"] = some.call(_data, "lore")
	story["shield"] = some.call(_data, "shields")
	story["mark"] = some.call(_data, "marks")
	story["promise"] = some.call(_data, "promises")
	story["jumpy"] = some.call(_data, "jumpy_pet")
	story["teach"] = some.call(_data, "teaches")
	story["leaves"] = some.call(_data, "leaves")
	story["where"] = some.call(_data, "where")
	# Told one after the other, the next time they are asked.
	var seen := _shuffled(rng, _data["seen"])
	var more := _shuffled(rng, belief["more"])
	story["more"] = [more[0], seen[0], more[1] if more.size() > 1 else seen[1], seen[2]].map(tell)
	for key: String in ["again", "barks"]:
		story[key] = _shuffled(rng, temper[key]).map(tell)
	for key: String in ["missed", "blocked"]:
		story[key] = _shuffled(rng, _data[key]).map(tell)
	for key: String in HERO:
		story["hero_" + key] = some.call(hero, key)
	# The rest came later: picked last, so that games from before keep their story.
	# Two lines about the chest were picked here (until Jan 2, 2027): so that the same game still gets the same people.
	rng.randi_range(0, 4)
	rng.randi_range(0, 4)
	story["reunion"] = [some.call(_data, "reunions"), some.call(_data, "debts")]
	story["truth"] = more.slice(0, 2).map(tell) + [some.call(_data, "changes"), some.call(_data, "truths")]
	story["after"] = _shuffled(rng, _data["afters"]).map(tell)
	story["glad"] = _shuffled(rng, _data["glads"]).map(tell)
	story["child"] = says["child"]
	story["child_sex"] = "female" if girl else "male"
	story["child_look"] = young.randi_range(1, 1 << 30)
	story["led"] = _said(str(_pick(young, _data["led"])), says)
	var small: Dictionary = _data["child"]
	for key: String in CHILD:
		story["child_" + key] = _said(str(_pick(young, small[key])), says) if key in ["hello", "plea", "tells", "follow", "arrives"] else _shuffled(young, small[key]).map(tell)
	for key: String in HERO_TO_CHILD:
		story["hero_" + key] = _said(str(_pick(young, hero[key])), says)
	story["farewell"] = _shuffled(rng, _data["farewells"]).map(tell)
	story["own_shield"] = some.call(_data, "own_shields")
	story["put_on"] = _shuffled(rng, _data["put_on"]).map(tell)
	story["trusts"] = some.call(_data, "trusts")
	for key: String in HERO_WITH_SHIELD:
		story["hero_" + key] = some.call(hero, key)
	for key: String in ["found", "found_both", "rest"]:
		story[key] = _shuffled(rng, _data[key]).map(tell)
	story["met"] = some.call(_data, "met")
	for key: String in HERO_NAMED:
		story["hero_" + key] = some.call(hero, key)
	story["hunter"] = says["hunter"]
	story["hunter_sex"] = hunter_sex
	story["hunter_look"] = far.randi_range(1, 1 << 30)
	story["where_hunter"] = _said(str(_pick(far, _data["where_hunter"])), says)
	var of_hunter: Dictionary = _data["hunter"]
	for key: String in HUNTER:
		story["hunter_" + key] = _said(str(_pick(far, of_hunter[key])), says)
	for key: String in HUNTER_OFTEN:
		story["hunter_" + key] = _shuffled(far, of_hunter[key]).map(tell)
	for key: String in HERO_TO_HUNTER:
		story["hero_" + key] = _said(str(_pick(far, hero[key])), says)
	# As above, the line about the wand.
	far.randi_range(0, 3)
	for key: String in ICE:
		story["ice_" + key] = _shuffled(far, _data["ice"][key]).map(tell)
	# And those who wait on the road to town.
	for key: String in HUNTER_IN_TOWN:
		story["hunter_" + key] = _said(str(_pick(far, of_hunter[key])), says)
	story["hunter_seeks"] = _shuffled(far, of_hunter["seeks"])
	var carter_sex := "male" if far.randf() < 0.5 else "female"
	var still_free: Array = ((names.get(race, names["human"]) as Dictionary)[carter_sex] as Array).filter(func(n: String) -> bool: return n != says["npc"] and n != says["hunter"])
	says["carter"] = str(_pick(far, still_free))
	story["carter"] = says["carter"]
	story["carter_sex"] = carter_sex
	story["carter_look"] = far.randi_range(1, 1 << 30)
	var of_carter: Dictionary = _data["carter"]
	for key: String in CARTER:
		story["carter_" + key] = _said(str(_pick(far, of_carter[key])), says)
	for key: String in CARTER_OFTEN:
		story["carter_" + key] = _shuffled(far, of_carter[key]).map(tell)
	for key: String in HERO_TO_CARTER:
		story["hero_" + key] = _said(str(_pick(far, hero[key])), says)
	for key: String in LOG:
		story[key] = _said(str(_data["log"][key]), says)
	return story


## What kind of animal the pet [param id] is: its sprite, palette and sounds.
func pet(id: String) -> Dictionary:
	for p: Dictionary in _data["pets"]:
		if p["id"] == id:
			return p
	return {}


static func _said(line: String, says: Dictionary) -> String:
	for key: String in says:
		line = line.replace("{%s}" % key, str(says[key]))
	# Some names bring their own article to the start of a sentence.
	for start: String in ["the "]:
		if line.begins_with(start):
			line = line[0].to_upper() + line.substr(1)
		for end: String in [". ", "! ", "? "]:
			line = line.replace(end + start, end + "The ")
	return line


static func _for(race: String, list: Array) -> Array:
	return list.filter(func(d: Dictionary) -> bool: return not d.has("races") or (d["races"] as Array).has(race))


static func _pick(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi_range(0, list.size() - 1)]


static func _shuffled(rng: RandomNumberGenerator, list: Array) -> Array:
	var out := list.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: Variant = out[i]
		out[i] = out[j]
		out[j] = kept
	return out
