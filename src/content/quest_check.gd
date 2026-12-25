class_name QuestCheck
extends RefCounted
## Walks through a [QuestDef] in every way it can go: every answer, with everything that can happen
## happening early, late or in between. Finds quests that can get stuck, and parts nobody ever
## sees. For tests, and for quests that are generated.

## Where a walk can be: the stage, the facts so far, what was started, and the talk and node ("" = none).
class Spot:
	extends RefCounted
	var stage: String = ""
	var facts: Array[String] = []
	var started: Array[String] = []
	var talk: String = ""
	var node: String = ""

	func key() -> String:
		facts.sort()
		started.sort()
		return "%s|%s|%s|%s|%s" % [stage, ",".join(facts), ",".join(started), talk, node]

	func copy() -> Spot:
		var s := Spot.new()
		s.stage = stage
		s.facts = facts.duplicate()
		s.started = started.duplicate()
		s.talk = talk
		s.node = node
		return s


var _def: QuestDef
var _race: String = ""
## Whether conditions about the hero's things and lines left to tell hold: tried both ways.
var _others: bool = false
## Facts that a condition asks for; the rest make no difference.
var _asked: Array[String] = []


## What is wrong with [param def]; empty if every way through it leads to an end.
static func problems(def: QuestDef) -> Array[String]:
	var out: Array[String] = []
	var check := QuestCheck.new()
	check._def = def
	var races: Array[String] = ["any other"]
	for t: QuestDef.Term in check._conditions():
		for id: String in t.ids():
			if t.kind == "race" and not races.has(id):
				races.append(id)
			elif t.kind == "fact" and not check._asked.has(id):
				check._asked.append(id)
	var seen: Dictionary[String, bool] = {}
	for race: String in races:
		for others: bool in [false, true]:
			check._race = race
			check._others = others
			var stuck := check._walk(seen)
			if stuck != "" and not out.has(stuck):
				out.append(stuck)
	for id: String in def.stages:
		if not seen.has("stage " + id):
			out.append("never gets to stage " + id)
	for id: String in def.talks:
		for node: String in def.talks[id].nodes:
			if not seen.has("%s.%s" % [id, node]):
				out.append("nobody ever hears %s.%s" % [id, node])
	return out


func _conditions() -> Array[QuestDef.Term]:
	var out: Array[QuestDef.Term] = []
	for s: QuestDef.Stage in _def.stages.values():
		for g: QuestDef.Goal in s.goals:
			out.append_array(g.until)
		for o: QuestDef.Step in s.once:
			out.append_array(o.when)
	for t: QuestDef.Talk in _def.talks.values():
		for e: QuestDef.Entry in t.entries:
			out.append_array(e.when)
		for n: QuestDef.TalkNode in t.nodes.values():
			for c: QuestDef.Choice in n.choices:
				out.append_array(c.when)
	return out


## Goes everywhere, then back from the ends. Returns somewhere it can't get to an end from, or "".
func _walk(seen: Dictionary[String, bool]) -> String:
	var first := Spot.new()
	first.stage = _def.start
	var spots: Dictionary[String, Spot] = {first.key(): first}
	var before: Dictionary[String, Array] = {first.key(): []}
	var queue: Array[String] = [first.key()]
	var ends: Array[String] = []
	while not queue.is_empty():
		var key: String = queue.pop_back()
		var spot := spots[key]
		seen["stage " + spot.stage] = true
		if spot.talk != "":
			seen["%s.%s" % [spot.talk, spot.node]] = true
		if _def.stages[spot.stage].final:
			ends.append(key)
		for to: Spot in _onward(spot):
			var to_key := to.key()
			if not spots.has(to_key):
				spots[to_key] = to
				before[to_key] = []
				queue.append(to_key)
			before[to_key].append(key)
	var fine: Dictionary[String, bool] = {}
	while not ends.is_empty():
		var key: String = ends.pop_back()
		if not fine.has(key):
			fine[key] = true
			ends.append_array(before.get(key, []))
	for key: String in spots:
		if not fine.has(key):
			var s := spots[key]
			return "stuck in stage %s%s%s" % [s.stage, " with " + ", ".join(s.facts) if not s.facts.is_empty() else "", " at %s.%s" % [s.talk, s.node] if s.talk != "" else ""]
	return ""


func _onward(from: Spot) -> Array[Spot]:
	var out: Array[Spot] = []
	if from.talk != "":
		var node := _def.talks[from.talk].nodes[from.node]
		if node.choices.is_empty():
			var to := from.copy()
			to.talk = ""
			to.node = ""
			_run(to, node.effects)
			out.append(to)
		for c: QuestDef.Choice in node.choices:
			if _holds(from, c.when):
				var to := from.copy()
				to.node = c.goto
				_run(to, c.effects)
				out.append(to)
		return out
	for o: QuestDef.Step in _def.stages[from.stage].once:
		if _holds(from, o.when):
			var to := from.copy()
			_run(to, o.effects)
			return [to]
	for fact: String in _asked:
		if not from.facts.has(fact) and not _is_told(fact):
			var to := from.copy()
			to.facts.append(fact)
			out.append(to)
	for id: String in _def.talks:
		if _is_started(id) and not from.started.has(id):
			continue
		for e: QuestDef.Entry in _def.talks[id].entries:
			if _holds(from, e.when):
				var to := from.copy()
				to.talk = id
				to.node = e.goto
				out.append(to)
				break
	return out


func _effects() -> Array[QuestDef.Term]:
	var out: Array[QuestDef.Term] = []
	for t: QuestDef.Talk in _def.talks.values():
		for n: QuestDef.TalkNode in t.nodes.values():
			out.append_array(QuestDef._effects_of(n))
	for s: QuestDef.Stage in _def.stages.values():
		for o: QuestDef.Step in s.once:
			out.append_array(o.effects)
	return out


## A fact that comes from what is said, so it doesn't happen by itself.
func _is_told(fact: String) -> bool:
	return _effects().any(func(e: QuestDef.Term) -> bool: return e.kind == "fact" and e.id() == fact)


## A talk that only comes after something an effect starts.
func _is_started(id: String) -> bool:
	return _effects().any(func(e: QuestDef.Term) -> bool: return e.kind == "start" and e.id() == id)


func _run(spot: Spot, effects: Array[QuestDef.Term]) -> void:
	for e: QuestDef.Term in effects:
		if e.kind == "stage":
			spot.stage = e.id()
		elif e.kind == "fact" and _asked.has(e.id()) and not spot.facts.has(e.id()):
			spot.facts.append(e.id())
		elif e.kind == "start" and not spot.started.has(e.id()):
			spot.started.append(e.id())


func _holds(spot: Spot, conditions: Array[QuestDef.Term]) -> bool:
	return conditions.all(func(t: QuestDef.Term) -> bool:
		return t.ids().any(func(id: String) -> bool: return _is_so(spot, t.kind, id)) != t.negated)


func _is_so(spot: Spot, kind: String, id: String) -> bool:
	match kind:
		"stage":
			return spot.stage == id
		"fact":
			return spot.facts.has(id)
		"race":
			return _race == id
	return _others
