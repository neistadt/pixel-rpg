class_name TipDef
extends RefCounted
## A tip of the tutorial, defined as data (assets/content/tips.json, which explains every entry).

## What can bring one up (see [Tips]).
const WHENS: Array[String] = ["left_sword", "fists_blocked", "foe_near", "crowd", "in_mud", "muddy", "has_shield", "two_weapons", "bow_in_hand", "magic_in_hand", ASKED]
const ACTS: Array[String] = ["press", "release", "swipe", "walk", "stop", "throw", "swap", "double_tap", "flick", "cast"]
## What the steering thumb does; the rest is the other one's.
const STEERING: Array[String] = ["walk", "stop", "double_tap"]
## Never comes up by itself, only from a play button.
const ASKED := "asked"


## Something the thumb does in the scene.
class Act:
	extends RefCounted
	var at: float = 0.0
	var what: String = ""
	var way: Vector2 = Vector2.ZERO
	## Waits until the charge is so far.
	var level: int = 0
	## What is flicked to.
	var spell: String = ""
	## The word beside the thumb from now on (null: stays).
	var say: Variant = null


## Someone or something in the scene, in tiles.
class Thing:
	extends RefCounted
	var id: String = ""
	var at: Vector2 = Vector2.ZERO


## The little scene.
class Scene:
	extends RefCounted
	var bare: bool = false
	## They carry two weapons, the first in hand: their own, if they have two.
	var pair: bool = false
	## A bow in hand.
	var bow: bool = false
	## A staff or wand, their own if they have one; or always a staff, which has room for all the spells.
	var magic: bool = false
	var staff: bool = false
	## The skills they have here, and the spells in the slots.
	var learned: Array[String] = []
	var spells: Array[String] = ["fire_bolt"]
	var hero: Vector2 = Vector2.ZERO
	var foes: Array[Thing] = []
	var loot: Thing = null
	## Deep mud from this column up to that one ((0, 0): none), and the hero comes covered in it.
	var mud: Vector2 = Vector2.ZERO
	var muddy: bool = false
	## The hero has a shield, if they don't have one already.
	var shield: bool = false
	## Shows the stamina bar.
	var stamina: bool = false
	var length: float = 0.0
	var acts: Array[Act] = []

	func does(what: String) -> bool:
		return acts.any(func(a: Act) -> bool: return a.what == what)


## All of them, in order, and the seconds of peace between two.
class Book:
	extends RefCounted
	var gap: float = 0.0
	var tips: Array[TipDef] = []

	## The one that shows the skill or stat [param what], or null.
	func showing(what: String) -> TipDef:
		for t: TipDef in tips:
			if t.of == what:
				return t
		return null

	func by_id(id: String) -> TipDef:
		for t: TipDef in tips:
			if t.id == id:
				return t
		return null


var id: String = ""
var title: String = ""
var text: String = ""
## The skill or stat whose play button shows it ("" = none).
var of: String = ""
var when: String = ""
var distance: float = 0.0
var foes: int = 1
var after: Array[String] = []
var done_by: Array[String] = []
var scene: Scene = null


## Null if any entry is invalid (see PixelAssets.last_error).
static func parse(json: String) -> Book:
	var d: Dictionary = PixelAssets.parse_json(json)
	var book := Book.new()
	book.gap = float(d.get("gap", 0.0))
	var entries: Array = d.get("tips", [])
	for item: Dictionary in entries:
		var t := TipDef.new()
		t.id = str(item.get("id", ""))
		t.title = str(item.get("title", ""))
		t.text = str(item.get("text", ""))
		t.of = str(item.get("of", ""))
		var by: Dictionary = item.get("when", {})
		t.when = str(by.get("what", ""))
		t.distance = float(by.get("distance", 0.0))
		t.foes = int(by.get("foes", 1))
		t.after.assign(item.get("after", []))
		t.done_by.assign(item.get("doneBy", []))
		t.scene = _scene(item.get("scene", {}))
		if t.id == "" or t.title == "" or t.text == "" or not WHENS.has(t.when) or (t.distance <= 0.0 and not t.when.contains("mud") and t.when != ASKED) or t.scene == null or t.after.any(func(a: String) -> bool: return book.by_id(a) == null):
			PixelAssets.last_error = "Tip '%s' is invalid" % t.id
			return null
		book.tips.append(t)
	if book.tips.is_empty():
		PixelAssets.last_error = "No tips"
		return null
	return book


static func _scene(d: Dictionary) -> Scene:
	var s := Scene.new()
	s.bare = str(d.get("gear", "")) == "fists"
	s.pair = str(d.get("gear", "")) == "pair"
	s.bow = str(d.get("gear", "")) == "bow"
	s.staff = str(d.get("gear", "")) == "staff"
	s.magic = s.staff or str(d.get("gear", "")) == "magic"
	s.learned.assign(d.get("learned", []))
	if d.has("spells"):
		s.spells.assign(d["spells"])
	s.hero = _point(d.get("hero", []))
	s.mud = _point(d.get("mud", []))
	s.muddy = bool(d.get("muddy", false))
	s.shield = bool(d.get("shield", false))
	s.stamina = bool(d.get("stamina", false))
	s.length = float(d.get("length", 0.0))
	for f: Dictionary in d.get("foes", []):
		s.foes.append(_thing(f))
	if d.has("loot"):
		s.loot = _thing(d["loot"])
	var last := 0.0
	for a: Dictionary in d.get("do", []):
		var act := Act.new()
		act.at = float(a.get("at", 0.0))
		act.what = str(a.get("act", ""))
		act.way = _point(a.get("way", []))
		act.level = int(a.get("level", 0))
		act.spell = str(a.get("spell", ""))
		act.say = a.get("say", null)
		if not ACTS.has(act.what) or act.at < last or act.at >= s.length:
			return null
		last = act.at
		s.acts.append(act)
	return s if s.hero != Vector2.ZERO and not s.acts.is_empty() else null


static func _thing(d: Dictionary) -> Thing:
	var t := Thing.new()
	t.id = str(d.get("id", ""))
	t.at = _point(d.get("at", []))
	return t


static func _point(list: Array) -> Vector2:
	return Vector2(float(list[0]), float(list[1])) if list.size() == 2 else Vector2.ZERO
