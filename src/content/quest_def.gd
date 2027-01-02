class_name QuestDef
extends RefCounted
## A quest as data (assets/content/quests/, explained in docs/quests.md): stages with goals, and talks
## as graphs. It holds no words, only their keys, and no behavior, only conditions and effects from two
## fixed lists. [Quest] plays it, [QuestCheck] walks through all of it.

const CONDITIONS: Array[String] = ["stage", "fact", "race", "wears", "has", "holds", "left", "knows"]
const EFFECTS: Array[String] = ["stage", "fact", "mark", "give", "heal", "xp", "start", "introduce"]
## What a goal looks like on the map: a cross at a place to go to, a green "!" where it can be turned
## in. Whoever has a quest to give is to get a yellow "?" (David, Dec 24), once there are more of them.
const MARKS: Array[String] = ["spot", "turn_in"]
const WORN: Array[String] = ["shield", "armor"]
const OWNED: Array[String] = ["shield", "bow", "magic"]


## A condition or an effect: what kind, and of what.
class Term:
	extends RefCounted
	var kind: String = ""
	var value: Variant = null
	## Conditions only: it must not hold.
	var negated: bool = false

	func id() -> String:
		return str(value)

	## Conditions can name several, any of which will do.
	func ids() -> Array[String]:
		var out: Array[String] = []
		out.assign(value if value is Array else [value])
		return out


## Where to go in a stage, until its conditions hold (none: until the stage is over).
class Goal:
	extends RefCounted
	var at: String = ""
	var until: Array[Term] = []
	## What to do, for the list of quests (word key).
	var text: String = ""
	var mark: String = "spot"


## Something that happens by itself as soon as its conditions hold, without a talk.
class Step:
	extends RefCounted
	var when: Array[Term] = []
	var effects: Array[Term] = []


class Stage:
	extends RefCounted
	## The first one not reached yet is the one to go for.
	var goals: Array[Goal] = []
	var once: Array[Step] = []
	## The quest is over, and how it ended (word key).
	var final: bool = false
	var text: String = ""


## Where a talk begins: at the first entry whose conditions hold.
class Entry:
	extends RefCounted
	var when: Array[Term] = []
	var goto: String = ""
	## Worth telling the player about ("!").
	var news: bool = false
	## A new quest to take on ("?").
	var offers: bool = false


class Line:
	extends RefCounted
	var key: String = ""
	## One line of the list, another one each time, instead of all of them.
	var next: bool = false
	## What the talk gives is shown with this line, not with the last one.
	var gives: bool = false


class Choice:
	extends RefCounted
	## Its id in the log; the words are "hero_" and this.
	var say: String = ""
	var when: Array[Term] = []
	var effects: Array[Term] = []
	var goto: String = ""


## What is said, and then either the hero's answers or the end of the talk with its effects.
class TalkNode:
	extends RefCounted
	var lines: Array[Line] = []
	var choices: Array[Choice] = []
	var effects: Array[Term] = []
	## What the hero is told they get for it in the end ("give" and "xp"). Only what whoever speaks hands over then (David, Jan 2).
	var reward: Array[Term] = []


class Talk:
	extends RefCounted
	var speaker: String = ""
	var entries: Array[Entry] = []
	var nodes: Dictionary[String, TalkNode] = {}


var id: String = ""
## Its name in the list of quests (word key).
var title: String = ""
## Who it is from, for that list (word key, "" = nobody in particular).
var from: String = ""
## The quest that has to be over before anybody speaks of this one ("" = none).
var after: String = ""
var start: String = ""
## It goes on right where it is taken on, so the map turns to it at once, whatever else is tracked.
var nearby: bool = false
## Lists of words that somebody calls out now and then, one line at a time, apart from the talks.
var calls: Array[String] = []
var places: Array[String] = []
var facts: Array[String] = []
var stages: Dictionary[String, Stage] = {}
var talks: Dictionary[String, Talk] = {}
var _wrong: Array[String] = []


## Null if anything in it is invalid (see PixelAssets.last_error).
static func parse(json: String) -> QuestDef:
	return from_dict(PixelAssets.parse_json(json))


static func from_dict(d: Dictionary) -> QuestDef:
	var q := QuestDef.new()
	q._read(d)
	if q._wrong.is_empty():
		return q
	PixelAssets.last_error = "Quest '%s': %s" % [q.id, "; ".join(q._wrong)]
	return null


## The keys of all words it needs.
func words() -> Array[String]:
	var out: Dictionary[String, bool] = {title: true}
	if from != "":
		out[from] = true
	for s: Stage in stages.values():
		if s.final:
			out[s.text] = true
		for g: Goal in s.goals:
			out[g.text] = true
	for t: Talk in talks.values():
		for n: TalkNode in t.nodes.values():
			for l: Line in n.lines:
				out[l.key] = true
			for c: Choice in n.choices:
				out["hero_" + c.say] = true
	for key: String in calls:
		out[key] = true
	return out.keys()


## The keys of the lists that are told one line at a time.
func told_one_by_one() -> Array[String]:
	var out: Dictionary[String, bool] = {}
	for t: Talk in talks.values():
		for n: TalkNode in t.nodes.values():
			for l: Line in n.lines:
				if l.next:
					out[l.key] = true
	for key: String in calls:
		out[key] = true
	return out.keys()


func _read(d: Dictionary) -> void:
	id = str(d.get("id", ""))
	title = str(d.get("title", ""))
	from = str(d.get("from", ""))
	after = str(d.get("after", ""))
	start = str(d.get("start", ""))
	nearby = bool(d.get("nearby", false))
	calls.assign(d.get("calls", []))
	places.assign(d.get("places", []))
	facts.assign(d.get("facts", []))
	var all_stages: Dictionary = d.get("stages", {})
	# Their names first: conditions and effects refer to them.
	for key: String in all_stages:
		stages[key] = Stage.new()
	for key: String in all_stages:
		var from: Dictionary = all_stages[key]
		stages[key].final = bool(from.get("final", false))
		stages[key].text = str(from.get("text", ""))
		_need(stages[key].final == (stages[key].text != ""), "stage %s: a final stage, and only that, says how it ended" % key)
		for g: Dictionary in from.get("goals", []):
			var goal := Goal.new()
			goal.at = str(g.get("at", ""))
			goal.until = _conditions(g.get("until", []), "stage " + key)
			goal.text = str(g.get("text", ""))
			goal.mark = str(g.get("mark", "spot"))
			_need(goal.text != "", "stage %s: a goal without a text" % key)
			_need(MARKS.has(goal.mark), "stage %s: no mark '%s'" % [key, goal.mark])
			_need(places.has(goal.at), "stage %s: no place '%s'" % [key, goal.at])
			stages[key].goals.append(goal)
		for o: Dictionary in from.get("once", []):
			var step := Step.new()
			step.when = _conditions(o.get("when", []), "stage " + key)
			step.effects = _effects(o.get("do", []), "stage " + key)
			_need(not step.when.is_empty(), "stage %s: something happens at once" % key)
			_need(step.effects.any(func(e: Term) -> bool: return e.kind == "stage" and e.id() != key), "stage %s: what happens by itself has to lead to another stage" % key)
			_need(not step.effects.any(func(e: Term) -> bool: return e.kind == "start"), "stage %s: only a talk can start something" % key)
			stages[key].once.append(step)
	_need(id != "", "no id")
	_need(title != "", "no title")
	_need(stages.has(start), "no stage '%s' to start in" % start)
	_need(stages.values().any(func(s: Stage) -> bool: return s.final), "no final stage")
	var all_talks: Dictionary = d.get("talks", {})
	for key: String in all_talks:
		talks[key] = _talk(all_talks[key], key)
	for t: Talk in talks.values():
		for n: TalkNode in t.nodes.values():
			for e: Term in _effects_of(n):
				_need(e.kind != "start" or talks.has(e.id()), "nothing is said after '%s'" % e.id())


	_check_rewards()


## A promised reward has to be handed over where the quest ends.
func _check_rewards() -> void:
	var ends: Array[Array] = []
	for s: Stage in stages.values():
		for o: Step in s.once:
			ends.append(o.effects)
	for t: Talk in talks.values():
		for n: TalkNode in t.nodes.values():
			ends.append(n.effects)
			for c: Choice in n.choices:
				ends.append(c.effects)
	ends = ends.filter(func(all: Array) -> bool: return all.any(func(e: Term) -> bool: return e.kind == "stage" and stages.has(e.id()) and stages[e.id()].final))
	for key: String in talks:
		for n: TalkNode in talks[key].nodes.values():
			for r: Term in n.reward:
				_need(r.kind in ["give", "xp"], "%s: '%s' is no reward" % [key, r.kind])
				_need(ends.any(func(all: Array) -> bool: return all.any(func(e: Term) -> bool: return e.kind == r.kind and e.value == r.value)), "%s: promises %s %s, which nobody gives in the end" % [key, r.kind, r.value])


static func _effects_of(n: TalkNode) -> Array[Term]:
	var out: Array[Term] = n.effects.duplicate()
	for c: Choice in n.choices:
		out.append_array(c.effects)
	return out


func _talk(d: Dictionary, where: String) -> Talk:
	var t := Talk.new()
	t.speaker = str(d.get("speaker", ""))
	_need(t.speaker != "", where + ": no speaker")
	var nodes: Dictionary = d.get("nodes", {})
	for e: Dictionary in d.get("entries", []):
		var entry := Entry.new()
		entry.when = _conditions(e.get("when", []), where)
		entry.goto = str(e.get("goto", ""))
		entry.news = bool(e.get("news", false))
		entry.offers = bool(e.get("offers", false))
		_need(nodes.has(entry.goto), "%s: no node '%s'" % [where, entry.goto])
		t.entries.append(entry)
	_need(not t.entries.is_empty() and t.entries[-1].when.is_empty(), where + ": the last entry must always fit")
	for key: String in nodes:
		t.nodes[key] = _node(nodes, key, where + "." + key)
	return t


func _node(nodes: Dictionary, key: String, where: String) -> TalkNode:
	var d: Dictionary = nodes[key]
	var n := TalkNode.new()
	for l: Variant in d.get("lines", []):
		var line := Line.new()
		line.next = l is Dictionary and (l as Dictionary).has("next")
		line.gives = l is Dictionary and (l as Dictionary).has("gives")
		line.key = str((l as Dictionary).get("next", (l as Dictionary).get("gives", ""))) if l is Dictionary else str(l)
		_need(line.key != "", where + ": a line without a key")
		n.lines.append(line)
	_need(not n.lines.is_empty(), where + ": says nothing")
	var choices: Variant = d.get("choices", [])
	if choices is String:
		# The same answers as another node.
		choices = (nodes.get(choices, {}) as Dictionary).get("choices", [])
		_need(choices is Array and not (choices as Array).is_empty(), where + ": no answers there to share")
	for c: Dictionary in choices if choices is Array else []:
		var choice := Choice.new()
		choice.say = str(c.get("say", ""))
		choice.when = _conditions(c.get("when", []), where)
		choice.effects = _effects(c.get("do", []), where)
		choice.goto = str(c.get("goto", ""))
		_need(choice.say != "" and nodes.has(choice.goto), "%s: answer '%s' leads nowhere ('%s')" % [where, choice.say, choice.goto])
		_need(not n.choices.any(func(o: Choice) -> bool: return o.say == choice.say and o.when.is_empty()), "%s: answer '%s' twice" % [where, choice.say])
		n.choices.append(choice)
	n.effects = _effects(d.get("do", []), where)
	n.reward = _effects(d.get("reward", []), where)
	_need(n.choices.is_empty() or n.effects.is_empty(), where + ": effects belong to the answers, or to the end of a talk")
	_need(n.choices.is_empty() or n.choices.any(func(c: Choice) -> bool: return c.when.is_empty()), where + ": no answer that always fits")
	return n


func _conditions(list: Array, where: String) -> Array[Term]:
	var out: Array[Term] = []
	for item: Dictionary in list:
		var negated := item.has("not")
		var t := _term(item["not"] if negated else item, CONDITIONS, where)
		t.negated = negated
		for one: String in t.ids():
			match t.kind:
				"stage":
					_need(stages.has(one), "%s: no stage '%s'" % [where, one])
				"fact":
					_need(facts.has(one), "%s: no fact '%s'" % [where, one])
				"wears":
					_need(WORN.has(one), "%s: can't wear '%s'" % [where, one])
				"knows":
					_need(one == "name", "%s: can't know '%s'" % [where, one])
				"has", "holds":
					_need(OWNED.has(one), "%s: can't have '%s'" % [where, one])
		out.append(t)
	return out


func _effects(list: Array, where: String) -> Array[Term]:
	var out: Array[Term] = []
	for item: Dictionary in list:
		var t := _term(item, EFFECTS, where)
		match t.kind:
			"stage":
				_need(stages.has(t.id()), "%s: no stage '%s'" % [where, t.id()])
			"fact":
				_need(facts.has(t.id()), "%s: no fact '%s'" % [where, t.id()])
			"mark":
				_need(places.has(t.id()), "%s: no place '%s'" % [where, t.id()])
		out.append(t)
	return out


func _term(d: Dictionary, kinds: Array[String], where: String) -> Term:
	var t := Term.new()
	if d.size() == 1:
		t.kind = str(d.keys()[0])
		t.value = d.values()[0]
	_need(kinds.has(t.kind), "%s: %s isn't one of %s" % [where, JSON.stringify(d), ", ".join(kinds)])
	return t


func _need(ok: bool, wrong: String) -> void:
	if not ok:
		_wrong.append(wrong)
