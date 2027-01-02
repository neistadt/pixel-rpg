class_name QuestLog
extends RefCounted
## All quests of a game, and the one the player tracks: the map shows where that one goes on (David,
## Dec 24). Whoever plays out a quest ([Mission]) adds it. Saved with the game.

var quests: Array[Quest] = []
## The id of the tracked quest ("" = none).
var tracked: String = ""
## Quests that came up before, so that one the player stopped tracking stays that way.
var _met: Array[String] = []


## What the map shows of the tracked quest.
class Mark:
	extends RefCounted
	## What to do there ([constant QuestDef.MARKS]).
	var kind: String = ""
	var place: Quest.Site = null


func _init(all: Array[Quest] = []) -> void:
	quests = all


## The quests themselves are reset by whoever plays them out.
func reset() -> void:
	tracked = ""
	_met.clear()


func by_id(id: String) -> Quest:
	for q: Quest in quests:
		if q.def != null and q.def.id == id:
			return q
	return null


## The quests the hero took on, those still going on first.
func known() -> Array[Quest]:
	var out := quests.filter(func(q: Quest) -> bool: return q.is_known() and not q.is_over())
	out.append_array(quests.filter(func(q: Quest) -> bool: return q.is_known() and q.is_over()))
	return out


## Tracks the quest [param id] from now on ("" = none).
func track(w: GameWorld, id: String) -> void:
	if id != tracked:
		tracked = id
		w.note("quest", "tracks " + (id if id != "" else "none"))
		w.save_wanted = true


## A new quest is tracked if no other is, or if it goes on right there ([member QuestDef.nearby]); when the tracked one is over, the next one is.
func update(w: GameWorld) -> void:
	for q: Quest in quests:
		q.update(w)
	var now := by_id(tracked)
	if tracked != "" and (now == null or not now.is_known() or now.is_over()):
		var open := known().filter(func(q: Quest) -> bool: return not q.is_over())
		track(w, (open[0] as Quest).def.id if not open.is_empty() else "")
	for q: Quest in quests:
		if q.is_known() and not _met.has(q.def.id):
			_met.append(q.def.id)
			if (tracked == "" or q.def.nearby) and not q.is_over():
				track(w, q.def.id)


## Where the tracked quest goes on, or null if there is none or the hero doesn't know where.
func mark(w: GameWorld) -> Mark:
	var q := by_id(tracked)
	var goal := q.aim(w) if q != null and q.is_known() else null
	var place := q.place(w, goal.at) if goal != null and q.marked.has(goal.at) else null
	if place == null:
		return null
	var m := Mark.new()
	m.kind = goal.mark
	m.place = place
	return m


func to_dict() -> Dictionary:
	return {"tracked": tracked, "met": _met.duplicate()}


func apply_dict(d: Dictionary) -> void:
	reset()
	tracked = str(d.get("tracked", ""))
	_met.assign(d.get("met", []))
