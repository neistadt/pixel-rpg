class_name BotSkill
extends RefCounted
## How well a bot plays (assets/content/bots.json): how fast it reacts, how precisely its thumbs
## move, and how often it does the right thing. None of it is better than a person could be.

var id: String = ""
var display_name: String = ""
## Seconds until it acts on what it sees, and between two decisions.
var reaction: float = 0.3
var think: float = 0.15
## How fast the steering thumb moves (of its full reach per second), and how far off it aims (degrees).
var thumb_speed: float = 8.0
var aim_error: float = 12.0
## How far off (px) it judges distances.
var distance_error: float = 5.0
## Seconds between two taps on the attack button.
var tap: float = 0.45
## Chance to answer an enemy's tell at all, and to do it with the shield when that works.
var notices: float = 0.6
var blocks: float = 0.5
## Chance to dash (instead of walking) out of the way, and to charge up when there is time.
var dashes: float = 0.3
var charges: float = 0.3
## Chance to know an enemy's trick (walk around armor).
var knows: float = 0.7
## Moments of not paying attention: how many a minute, and how long (s).
var lapses: float = 2.0
var lapse_time: float = 0.6
## Losses to the same thing before it does something else first (see [BotPlan]).
var patience: int = 3
## Seconds it strolls around at something it hasn't seen before (0 = always rushes on).
var curious: float = 6.0
## Ground ids that are something to see, the same for all.
var sights: PackedStringArray = []
## Chance to tap a tip of the tutorial away without looking at it.
var skips_tips: float = 0.0
## How fast it learns: 1 = like most people, 2 = twice as fast (see [BotLearning]).
var learns: float = 1.0


## How a bot is armed: which weapon sets it uses, and where its points go, in turns.
class Style:
	extends RefCounted
	var id: String = ""
	var display_name: String = ""
	var melee: bool = true
	var bow: bool = false
	var points: Array[String] = []
	## What it learns from the skill trees, in this order (a passive once for each upgrade).
	var learns: Array[String] = []
	## Says "not now" to the first mission and walks down the road to the first big town.
	var passes: bool = false


## Everything in the file.
class Book:
	extends RefCounted
	var skills: Array[BotSkill] = []
	var styles: Array[Style] = []
	var pace := BotLearning.Pace.new()
	## What a bot sees of the world around the hero (tiles from the middle), like a phone's screen.
	var view: Vector2 = Vector2(14.0, 6.5)

	func skill(skill_id: String) -> BotSkill:
		for s: BotSkill in skills:
			if s.id == skill_id:
				return s
		return null

	func style(style_id: String) -> Style:
		for s: Style in styles:
			if s.id == style_id:
				return s
		return null


## Null if [param text] is invalid (see [member PixelAssets.last_error]).
static func parse(text: String) -> Book:
	var d: Dictionary = PixelAssets.parse_json(text)
	var book := Book.new()
	var view: Array = d.get("viewTiles", [14.0, 6.5])
	book.view = Vector2(float(view[0]), float(view[1]))
	var learning: Dictionary = d.get("learning", {})
	book.pace.grip = maxf(1.0, float(learning.get("grip", book.pace.grip)))
	book.pace.found = learning.get("found", {})
	if learning.has("fought"):
		book.pace.fought.assign(learning["fought"])
	if book.pace.fought.is_empty() or not BotLearning.FEATURES.all(func(f: String) -> bool: return book.pace.found.has(f)):
		PixelAssets.last_error = "Bots: 'learning' needs 'fought' and all of %s in 'found'" % str(BotLearning.FEATURES)
		return null
	for item: Dictionary in d.get("skills", []):
		var s := BotSkill.new()
		for p: Dictionary in s.get_property_list():
			var key := str(p["name"]).to_camel_case()
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and item.has(key):
				s.set(str(p["name"]), float(item[key]) if int(p["type"]) == TYPE_FLOAT else item[key])
		s.display_name = str(item.get("name", s.id))
		s.sights = PackedStringArray(d.get("sights", []))
		book.skills.append(s)
	for item: Dictionary in d.get("styles", []):
		var s := Style.new()
		s.id = str(item.get("id", ""))
		s.display_name = str(item.get("name", s.id))
		s.melee = bool(item.get("melee", true))
		s.bow = bool(item.get("bow", false))
		s.passes = bool(item.get("passes", false))
		for stat: String in item.get("points", []):
			if not HeroStats.IDS.has(stat):
				PixelAssets.last_error = "Bot style '%s' puts points into unknown '%s'" % [s.id, stat]
				return null
			s.points.append(stat)
		s.learns.assign(item.get("learns", []))
		if s.id == "" or not (s.melee or s.bow):
			PixelAssets.last_error = "Bot style '%s' is invalid" % s.id
			return null
		book.styles.append(s)
	if book.skills.is_empty() or book.styles.is_empty() or book.skills.any(func(s: BotSkill) -> bool: return s.id == ""):
		PixelAssets.last_error = "No bots"
		return null
	return book
