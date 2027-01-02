class_name Scrolls
extends RefCounted
## The scrolls that teach spells (David, Jan 2): found in the world, kept until the hero meets what the spell asks for (a
## level, skills: [member SpellDef.level], [member SpellDef.skills]), and used up by learning it. It costs no points.
## Part of [Magic].

## Something a scroll asks for, and whether the hero has it.
class Need:
	extends RefCounted
	var text: String
	var met: bool

	func _init(what: String, has: bool) -> void:
		text = what
		met = has


## Scrolls of spells so many levels above the hero's can be found already.
const AHEAD := 5

## Ids of the spells whose scrolls wait to be learned, and of those learned.
var found: Array[String] = []
var learned: Array[String] = []


func has(id: String) -> bool:
	return found.has(id) or learned.has(id)


## The hero comes upon the scroll of spell [param id]. False if they have it, or there is none.
func find(w: GameWorld, id: String) -> bool:
	var d := w.magic.find(id)
	if d == null or not d.from_scroll or has(id):
		return false
	found.append(id)
	w.note("scroll", "found " + id, w.leveling.level)
	w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, "NEW SCROLL: UNDER SPELLS", Actors.Gain.Kind.ARROWS))
	w.save_wanted = true
	return true


func needs(w: GameWorld, d: SpellDef) -> Array[Need]:
	var out: Array[Need] = [Need.new("Level %d" % d.level, w.leveling.level >= d.level)]
	for id: String in d.skills:
		var skill := w.skills.book.find(id) if w.skills.book != null else null
		out.append(Need.new(skill.display_name if skill != null else id, w.skills.knows(id)))
	return out


func can_learn(w: GameWorld, id: String) -> bool:
	return found.has(id) and needs(w, w.magic.find(id)).all(func(n: Need) -> bool: return n.met)


## How many could be learned now.
func ready(w: GameWorld) -> int:
	return found.filter(func(id: String) -> bool: return can_learn(w, id)).size()


func learn(w: GameWorld, id: String) -> bool:
	if not can_learn(w, id):
		return false
	found.erase(id)
	learned.append(id)
	w.note("scroll", "learned " + id, w.leveling.level)
	w.magic.take_up(id)
	w.save_wanted = true
	return true


## What a beaten enemy leaves: always one from a boss, seldom (TUNE) from the others, "" = none. Only for heroes with a
## staff or wand, and none they have or that lies about.
func dropped_by(w: GameWorld, def: EnemyDef) -> String:
	if w.gear == null or not w.gear.has_magic() or def.drop_only != "" or def.drop_rolls <= 0:
		return ""
	var new: Array[String] = []
	for d: SpellDef in w.magic.book:
		if d.from_scroll and not has(d.id) and d.level <= w.leveling.level + AHEAD and not w.pickups.any(func(k: Actors.Pickup) -> bool: return k.def.scroll == d.id):
			new.append(d.id)
	if new.is_empty() or (not def.boss and w.rng().randf() >= w.tuning().scroll_drops):
		return ""
	return new[w.rng().randi_range(0, new.size() - 1)]


func to_dict() -> Dictionary:
	return {"found": found.duplicate(), "learned": learned.duplicate()}


## Without those there are no more.
func apply_dict(d: Dictionary, magic: Magic) -> void:
	found.clear()
	learned.clear()
	for id: String in d.get("learned", []):
		if magic.find(id) != null and not has(id):
			learned.append(id)
	for id: String in d.get("found", []):
		if magic.find(id) != null and not has(id):
			found.append(id)
