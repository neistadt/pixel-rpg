class_name GearLesson
extends RefCounted
## The tutorial's lesson about the inventory (David, Dec 24): opening it, choosing armor, reading what it does, comparing
## and equipping it, on the real screens. Its steps are data (assets/content/gear_lesson.json, which explains them).
## The ones about the skill trees and the first chest work the same way ([method about_skills], [method about_chest]).

const PATH := "res://assets/content/gear_lesson.json"
const SKILLS_PATH := "res://assets/content/skill_lesson.json"
const CHEST_PATH := "res://assets/content/chest_lesson.json"


class Step:
	extends RefCounted
	var id: String = ""
	## What it points at.
	var at: String = ""
	var say: String = ""
	## Goes on by a tap on that, not by NEXT.
	var tap: bool = false


## Which lesson it is ([constant Tips.GEAR], [constant Tips.SKILL] or [constant Tips.CHEST]).
var about: String = Tips.GEAR
## The item it is about.
var item: String = ""
var steps: Array[Step] = []
var _now: int = 0


## [param bare]: nothing is worn where the item goes. [param armor]: it is armor.
## [param two]: it is a weapon and the hero carries two already. Null if the data is invalid.
static func parse(json: String, item_id: String, item_name: String, bare: bool, armor: bool, two: bool = false) -> GearLesson:
	var out := _read(json, {"item": item_name.to_lower()}, ["bare" if bare else "worn", "armor" if armor else "other", "two" if two else ""])
	if out != null:
		out.item = item_id
	return out


## The one about the skill trees. [param missing]: a weapon the hero has never used, "" = they have used all kinds.
static func about_skills(json: String, missing: String) -> GearLesson:
	var out := _read(json, {"missing": missing}, ["late" if missing != "" else ""])
	if out != null:
		out.about = Tips.SKILL
	return out


## The one in the first chest. [param first]: the name of the first thing in it. [param more]: there are others.
static func about_chest(json: String, first: String, more: bool) -> GearLesson:
	var out := _read(json, {"item": first.to_lower()}, ["more" if more else ""])
	if out != null:
		out.about = Tips.CHEST
	return out


static func _read(json: String, words: Dictionary, holds: Array[String]) -> GearLesson:
	var out := GearLesson.new()
	for entry: Dictionary in PixelAssets.parse_json(json).get("steps", []):
		var only := str(entry.get("only", ""))
		if only != "" and not holds.has(only):
			continue
		var s := Step.new()
		s.id = str(entry.get("id", ""))
		s.at = str(entry.get("at", ""))
		s.say = str(entry.get("say", "")).format(words)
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
