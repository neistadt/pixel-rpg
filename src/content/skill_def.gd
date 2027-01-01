class_name SkillDef
extends RefCounted
## A skill or a passive of a skill tree (assets/content/skills.json, see [Skills]).


## One tree: what it is called and what is in it.
class SkillTree:
	extends RefCounted
	var id: String = ""
	var display_name: String = ""
	var icon_path: String = ""
	## What everybody can do from the start: shown with the others, nothing to learn.
	var basics: Array[SkillDef] = []
	var skills: Array[SkillDef] = []
	var passives: Array[SkillDef] = []

	func all() -> Array[SkillDef]:
		return skills + passives


class Book:
	extends RefCounted
	var trees: Array[SkillTree] = []
	## For tier 1, 2, 3...: points in the tree that open it, and what a skill of it costs.
	var opens: Array[int] = []
	var costs: Array[int] = []

	func find(skill_id: String) -> SkillDef:
		for t: SkillTree in trees:
			for d: SkillDef in t.all():
				if d.id == skill_id:
					return d
		return null

	## One of what everybody can do from the start, or null.
	func basic(basic_id: String) -> SkillDef:
		for t: SkillTree in trees:
			for d: SkillDef in t.basics:
				if d.id == basic_id:
					return d
		return null

	func tree(tree_id: String) -> SkillTree:
		for t: SkillTree in trees:
			if t.id == tree_id:
				return t
		return null

	## All of them in a fixed order, for [HeroControls].
	func ids() -> Array[String]:
		var out: Array[String] = []
		for t: SkillTree in trees:
			for d: SkillDef in t.all():
				out.append(d.id)
		return out


var id: String = ""
var display_name: String = ""
var does: String = ""
## The gesture for it.
var how: String = ""
var tree: String = ""
## 1 to 5; 0 = a passive.
var tier: int = 0
## 0 = left (or up, held sideways), 1 = right.
var side: int = 0
## The skill to learn first ("" = none).
var needs: String = ""
## The spell it puts on the wheel ("" = it isn't one).
var spell: String = ""
## Shown, but not in the game yet.
var later: bool = false
var icon_path: String = ""
## A passive's: what each upgrade makes it, and how that reads ({n} is the number).
var steps: Array[float] = []
var shows: String = "{n}"


func is_passive() -> bool:
	return tier == 0


## How often it can be learned.
func most() -> int:
	return maxi(1, steps.size())


## What a passive's upgrade number [param rank] makes it, as the screen shows it.
func text(rank: int) -> String:
	return shows.replace("{n}", str(roundi(steps[rank - 1]))) if rank >= 1 and rank <= steps.size() else ""


## Null if [param text_of] is invalid (see [member PixelAssets.last_error]).
static func parse(text_of: String) -> Book:
	var d: Dictionary = PixelAssets.parse_json(text_of)
	var book := Book.new()
	for item: Dictionary in d.get("tiers", []):
		book.opens.append(int(item.get("opens", 0)))
		book.costs.append(int(item.get("cost", 0)))
	for entry: Dictionary in d.get("trees", []):
		var t := SkillTree.new()
		t.id = str(entry.get("id", ""))
		t.display_name = str(entry.get("name", t.id))
		t.icon_path = str(entry.get("icon", ""))
		for item: Dictionary in entry.get("basics", []):
			t.basics.append(_read(item, t.id))
		for item: Dictionary in entry.get("skills", []):
			t.skills.append(_read(item, t.id))
		for item: Dictionary in entry.get("passives", []):
			t.passives.append(_read(item, t.id))
		book.trees.append(t)
	var seen: Dictionary = {}
	for t: SkillTree in book.trees:
		for s: SkillDef in t.basics + t.all():
			var passive := t.passives.has(s)
			var bad := s.id == "" or seen.has(s.id) or s.icon_path == ""
			bad = bad or t.basics.has(s) and (s.does == "" or s.how == "") or (passive and (s.steps.is_empty() or s.tier != 0)) or (t.skills.has(s) and (s.tier < 1 or s.tier > book.costs.size() or s.side not in [0, 1]))
			# The line between the two runs along their side.
			var first := book.find(s.needs) if s.needs != "" else null
			bad = bad or (s.needs != "" and (first == null or first.tree != t.id or first.side != s.side or first.tier >= s.tier))
			if bad:
				PixelAssets.last_error = "Skill '%s' is invalid" % s.id
				return null
			seen[s.id] = true
	if book.trees.is_empty() or book.costs.is_empty() or book.costs.min() < 1:
		PixelAssets.last_error = "No skill trees"
		return null
	return book


static func _read(item: Dictionary, tree_id: String) -> SkillDef:
	var s := SkillDef.new()
	s.id = str(item.get("id", ""))
	s.display_name = str(item.get("name", s.id))
	s.does = str(item.get("does", ""))
	s.how = str(item.get("how", ""))
	s.tree = tree_id
	s.tier = int(item.get("tier", 0))
	s.side = int(item.get("side", 0))
	s.needs = str(item.get("needs", ""))
	s.spell = str(item.get("spell", ""))
	s.later = bool(item.get("later", false))
	s.icon_path = str(item.get("icon", ""))
	s.shows = str(item.get("shows", "{n}"))
	for step: Variant in item.get("steps", []):
		s.steps.append(float(step))
	return s
