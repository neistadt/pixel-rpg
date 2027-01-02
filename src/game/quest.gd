class_name Quest
extends RefCounted
## One quest of a game: how far it is, and the talk going on in it, played by its [QuestDef]. It knows
## nothing about who stands where; whoever does ([Mission]) opens the talks, tells it what happened
## and does what it asks for in [member to_start]. Saved with the game.


## What is being said, page by page, and what the hero can answer after the last one.
class Talk:
	extends RefCounted
	## Whose words ([member QuestDef.Talk.speaker]).
	var who: String = "person"
	## Who that is, if it isn't somebody of this quest.
	var title: String = ""
	## Where in the [QuestDef] it is.
	var id: String = ""
	var node: String = ""
	var pages: Array[String] = []
	var page: int = 0
	## Answers: their ids ([member QuestDef.Choice.say]) and their words.
	var ids: Array[String] = []
	var answers: Array[String] = []
	## What the hero gets, or ([member is_promise]) will get in the end: ids of items, or XP and how much ("xp 40"). Shown with one page.
	var gifts: Array[String] = []
	var gifts_page: int = 0
	var is_promise: bool = false

	func is_last() -> bool:
		return page >= pages.size() - 1

	func text() -> String:
		return pages[page] if page < pages.size() else ""


## A place of the quest: where it is (tile of the world) and what it is called on the map.
class Site:
	extends RefCounted
	var tile: Vector2i = Vector2i.ZERO
	var name: String = ""

	func _init(where: Vector2i, what: String) -> void:
		tile = where
		name = what


## Whoever speaks in it, as one household: what one of them is told, all know ([Acquaintances]; "" = the quest's id).
var circle: String = ""
var def: QuestDef = null:
	set(value):
		def = value
		_begin()
## What is said in this game: key -> a line, or a list of them.
var words: Dictionary = {}
var stage: String = ""
var facts: Array[String] = []
## Places marked on the hero's map.
var marked: Array[String] = []
## How many lines of a list were told already.
var told: Dictionary[String, int] = {}
var talk: Talk = null
## What its steps are called in the log.
var logs_as: String = "mission"
## func(fact: String) -> bool: did this happen? For what somebody else keeps track of.
var happened: Callable = Callable()
## func(w: GameWorld, id: String) -> Site: where that place is; null = not in this land.
var find: Callable = Callable()
## Something in code that an effect wants to begin ("" = nothing). When it is over, the talk of
## the same name is opened.
var to_start: String = ""


func reset() -> void:
	words = {}
	stage = ""
	facts.clear()
	marked.clear()
	told.clear()
	talk = null
	to_start = ""
	_begin()


func _begin() -> void:
	if stage == "" and def != null:
		stage = def.start


func is_over() -> bool:
	return def != null and def.stages.has(stage) and def.stages[stage].final


## The hero took it on: it is in the list of quests, from the first stage with something to do.
func is_known() -> bool:
	return def != null and def.stages.has(stage) and words.has(def.title) and (is_over() or not goals().is_empty())


func goals() -> Array[QuestDef.Goal]:
	return def.stages[stage].goals


func title() -> String:
	return line(def.title)


## Who it is from ("" = games from before that was known).
func from() -> String:
	return line(def.from)


## How it ended.
func outcome() -> String:
	return line(def.stages[stage].text)


func line(key: String) -> String:
	return str(words.get(key, ""))


func place(w: GameWorld, id: String) -> Site:
	return find.call(w, id) if find.is_valid() else null


func has_fact(id: String) -> bool:
	return facts.has(id) or (happened.is_valid() and bool(happened.call(id)))


func learn(w: GameWorld, id: String) -> void:
	if not has_fact(id):
		facts.append(id)
		w.note(logs_as, id.replace("_", " "))


func mark(w: GameWorld, place: String) -> void:
	if not marked.has(place):
		marked.append(place)
		w.note(logs_as, "marked " + place)


## What to do now, or null.
func aim(w: GameWorld) -> QuestDef.Goal:
	if def == null or not def.stages.has(stage):
		return null
	for g: QuestDef.Goal in goals():
		if g.until.is_empty() or not holds(w, g.until):
			return g
	return null


## The marked place to go to now ("" = none).
func goal(w: GameWorld) -> String:
	var g := aim(w)
	return g.at if g != null and marked.has(g.at) else ""


## Do all of these hold?
func holds(w: GameWorld, conditions: Array[QuestDef.Term]) -> bool:
	return conditions.all(func(t: QuestDef.Term) -> bool:
		return t.ids().any(func(id: String) -> bool: return _is_so(w, t.kind, id)) != t.negated)


func _is_so(w: GameWorld, kind: String, id: String) -> bool:
	match kind:
		"stage":
			return stage == id
		"fact":
			return has_fact(id)
		"race":
			return str(w.look.get("race", "human")) == id
		"wears":
			return w.gear != null and (w.gear.shield_equipped() if id == "shield" else w.gear.is_armored())
		"has":
			return w.gear != null and (w.gear.has_any("Shield") if id == "shield" else w.gear.has_magic() if id == "magic" else w.gear.owns_bow())
		"holds":
			return w.has_shield() if id == "shield" else w.weapon.magic if id == "magic" else w.weapon.ranged
		"left":
			return int(told.get(id, 0)) < _list(id).size()
		"knows":
			# Also when there is no name to tell.
			return not w.acquaintances.can_meet(w, _circle())
	return false


## What happens by itself, without a talk.
func update(w: GameWorld) -> void:
	if def == null or words.is_empty() or talk != null or not def.stages.has(stage):
		return
	for o: QuestDef.Step in def.stages[stage].once:
		if not holds(w, o.when):
			continue
		_run(w, o.effects)
		w.save_wanted = true
		for e: QuestDef.Term in o.effects:
			if e.kind == "xp" and w.tuning().xp_numbers:
				var gain := Actors.Gain.new(w.player.x, w.player.y + 26.0, "%s: +%d XP" % [title(), int(e.value)], Actors.Gain.Kind.XP)
				gain.lasts = 2.8
				w.gains.append(gain)
		return


# ------------------------------------------------------------------ words

func _circle() -> String:
	return circle if circle != "" else def.id


## [param l] as the people of this quest say it.
func _said(w: GameWorld, l: String) -> String:
	return Acquaintances.fill(l, w.acquaintances.name_for(w, _circle()))


func _list(key: String) -> Array[String]:
	var out: Array[String] = []
	var said: Variant = words.get(key, [])
	out.assign(said if said is Array else [said])
	return out


## The next line of a list, from the start again after the last one.
func next_line(w: GameWorld, key: String) -> String:
	var list := _list(key)
	var n := int(told.get(key, 0))
	told[key] = n + 1
	return _said(w, list[n % list.size()]) if not list.is_empty() else ""


# ------------------------------------------------------------------ talking

## Where the talk [param id] would begin now, or null.
func entry(w: GameWorld, id: String) -> QuestDef.Entry:
	if def == null or not def.talks.has(id):
		return null
	for e: QuestDef.Entry in def.talks[id].entries:
		if holds(w, e.when):
			return e
	return null


func open(w: GameWorld, id: String) -> void:
	var e := entry(w, id)
	if e != null:
		_say(w, id, e.goto)


## [param got]: what the hero was just given for their answer.
func _say(w: GameWorld, id: String, node_id: String, got: Array[String] = []) -> void:
	var node := def.talks[id].nodes[node_id]
	talk = Talk.new()
	talk.id = id
	talk.node = node_id
	talk.who = def.talks[id].speaker
	var gives_at := -1
	for l: QuestDef.Line in node.lines:
		if l.gives:
			gives_at = talk.pages.size()
		if l.next:
			talk.pages.append(next_line(w, l.key))
		else:
			for one: String in _list(l.key):
				talk.pages.append(_said(w, one))
	for c: QuestDef.Choice in node.choices:
		if holds(w, c.when) and not talk.ids.has(c.say):
			talk.ids.append(c.say)
			talk.answers.append(Acquaintances.fill(str(words.get("hero_" + c.say, c.say)), w.hero_name()))
	talk.gifts = got
	if got.is_empty():
		talk.gifts = _gifts(w, node.effects)
		talk.gifts_page = gives_at if gives_at >= 0 else talk.pages.size() - 1
	if talk.gifts.is_empty() and not node.reward.is_empty():
		talk.gifts = _gifts(w, node.reward)
		talk.gifts_page = talk.pages.size() - 1
		talk.is_promise = true
	w.sound("talk")


## The next page, or the end of the talk if there is nothing to answer.
func next(w: GameWorld) -> void:
	if talk == null:
		return
	if not talk.is_last():
		talk.page += 1
		w.sound("talk")
	elif talk.ids.is_empty() and talk.id == "":
		# Small talk ([Townsfolk]): nothing comes of it.
		talk = null
		w.sound("talkEnd")
	elif talk.ids.is_empty():
		var node := def.talks[talk.id].nodes[talk.node]
		talk = null
		w.sound("talkEnd")
		_run(w, node.effects)
		# There is something to lose now.
		w.save_wanted = true


## The hero gives answer number [param index].
func choose(w: GameWorld, index: int) -> void:
	if talk == null or not talk.is_last() or index < 0 or index >= talk.ids.size():
		return
	for c: QuestDef.Choice in def.talks[talk.id].nodes[talk.node].choices:
		if c.say == talk.ids[index] and holds(w, c.when):
			w.note("talk", c.say)
			var got := _gifts(w, c.effects)
			_run(w, c.effects)
			_say(w, talk.id, c.goto, got)
			return


# ------------------------------------------------------------------ effects

func _run(w: GameWorld, effects: Array[QuestDef.Term]) -> void:
	for e: QuestDef.Term in effects:
		match e.kind:
			"stage":
				if stage != e.id():
					stage = e.id()
					w.note(logs_as, "stage " + stage)
			"fact":
				learn(w, e.id())
			"mark":
				mark(w, e.id())
			"give":
				_give(w, e.id())
			"heal":
				w.player.hp = w.player.max_hp
			"xp":
				w.leveling.add(w, int(e.value))
				w.note(logs_as, "xp", int(e.value))
			"start":
				to_start = e.id()
			"introduce":
				w.acquaintances.meet(w, _circle(), _circle())


## What the hero would get from [param effects], for [member Talk.gifts].
static func _gifts(w: GameWorld, effects: Array[QuestDef.Term]) -> Array[String]:
	var out: Array[String] = []
	for e: QuestDef.Term in effects:
		if e.kind == "xp":
			out.append("xp %d" % int(e.value))
		elif e.kind == "give" and w.gear != null and w.gear.kind_of(e.id()) != "" and not _has_own(w, e.id()):
			out.append(e.id())
	return out


## The hero has something of that kind already and keeps it: one of each way to fight is enough.
static func _has_own(w: GameWorld, id: String) -> bool:
	var kind := w.gear.kind_of(id)
	if kind != Equipment.WEAPON:
		return w.gear.has_any(kind)
	return w.gear.has_magic() if (w.gear.item(id) as WeaponDef).magic else w.gear.owns_bow()


## A shield, armor, a weapon or arrows. Whoever found something on the way keeps that.
func _give(w: GameWorld, id: String) -> void:
	if w.gear == null:
		return
	var is_shield := w.gear.shields.any(func(s: ShieldDef) -> bool: return s.id == id)
	var kind := w.gear.kind_of(id)
	if kind == Equipment.WEAPON or kind == "Quiver":
		if _has_own(w, id):
			w.note("gift", "kept own instead of " + id)
			return
		if not w.gear.find(w, id):
			push_error("Quest gives '%s', which isn't there" % id)
			return
		w.sound("pickup")
		w.note("gift", id)
		return
	# Worn or in the bag.
	if _has_own(w, id):
		var has := w.gear.items().filter(func(i: String) -> bool: return w.gear.kind_of(i) == kind)
		w.note("mission", "kept " + (w.gear.worn(w.gear.place_of(id)) if w.gear.worn(w.gear.place_of(id)) != "" else str(has[0])))
		return
	if not w.gear.find(w, id):
		push_error("Quest gives '%s', which isn't there" % id)
		return
	w.sound("pickup")
	w.note("mission", "shield " + (w.shield.id if w.shield_equipped else "none") if is_shield else "armor " + id)


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"story": words, "stage": stage, "facts": facts, "marked": marked, "told": told}


func apply_dict(d: Dictionary) -> void:
	reset()
	words = (d.get("story", {}) as Dictionary).duplicate(true)
	stage = str(d.get("stage", ""))
	facts.assign(d.get("facts", []))
	marked.assign(d.get("marked", []))
	told.assign(d.get("told", {}))
	_begin()


## The talk going on right now (recorded runs).
func talk_to_data() -> Array:
	return [talk.id, talk.node, talk.who, talk.pages, talk.page, talk.ids, talk.answers, talk.gifts, talk.gifts_page, talk.is_promise] if talk != null else []


func talk_from_data(data: Array) -> void:
	talk = null
	# Runs from before quests were data had six entries; the next snapshot after that talk is fine again. Until Jan 2, 2027 there were seven.
	if data.size() not in [7, 10]:
		return
	talk = Talk.new()
	talk.id = str(data[0])
	talk.node = str(data[1])
	talk.who = str(data[2])
	talk.pages.assign(data[3])
	talk.page = int(data[4])
	talk.ids.assign(data[5])
	talk.answers.assign(data[6])
	if data.size() == 10:
		talk.gifts.assign(data[7])
		talk.gifts_page = int(data[8])
		talk.is_promise = bool(data[9])
