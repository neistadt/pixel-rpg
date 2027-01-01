class_name GearLesson
extends RefCounted
## The tutorial's lesson about the inventory (David, Dec 24): opening it, choosing armor, reading what it does, comparing
## and equipping it, on the real screens. Its steps are data (assets/content/gear_lesson.json, which explains them).

const PATH := "res://assets/content/gear_lesson.json"


class Step:
	extends RefCounted
	var id: String = ""
	## What it points at.
	var at: String = ""
	var say: String = ""
	## Goes on by a tap on that, not by NEXT.
	var tap: bool = false


## The item it is about.
var item: String = ""
var steps: Array[Step] = []
var _now: int = 0


## [param bare]: nothing is worn where the item goes. [param armor]: it is armor.
## [param two]: it is a weapon and the hero carries two already. Null if the data is invalid.
static func parse(json: String, item_id: String, item_name: String, bare: bool, armor: bool, two: bool = false) -> GearLesson:
	var out := GearLesson.new()
	out.item = item_id
	for entry: Dictionary in PixelAssets.parse_json(json).get("steps", []):
		var only := str(entry.get("only", ""))
		if only != "" and not only in ["bare" if bare else "worn", "armor" if armor else "other", "two" if two else ""]:
			continue
		var s := Step.new()
		s.id = str(entry.get("id", ""))
		s.at = str(entry.get("at", ""))
		s.say = str(entry.get("say", "")).format({"item": item_name.to_lower()})
		s.tap = bool(entry.get("tap", false))
		if s.id == "" or s.at == "" or s.say == "":
			PixelAssets.last_error = "Lesson step '%s' is invalid" % s.id
			return null
		out.steps.append(s)
	return out if not out.steps.is_empty() else null


## Null once it is over.
func step() -> Step:
	return steps[_now] if _now < steps.size() else null


func is_last() -> bool:
	return _now == steps.size() - 1


func go_on() -> void:
	_now += 1
