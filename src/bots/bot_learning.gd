class_name BotLearning
extends RefCounted
## What a bot has found out about the game so far. Like a person who gets no explanation, it starts a
## new game knowing how to move and tap ATK, and clumsily at that. It gets better with every fight,
## and finds the rest by accident or by trying things when in need; what it has found it then uses
## more and more. [member BotSkill.learns] says how fast.

const AUTO_AIM := "auto_aim"
const SHIELD := "shield"
const DASH := "dash"
const CHARGE := "charge"
const SWAP := "swap"
## Swiping off ATK to aim the bow.
const SWIPE := "swipe"
## In the order of the summary.
const FEATURES: Array[String] = [AUTO_AIM, SHIELD, DASH, CHARGE, SWAP, SWIPE]
## Only for who carries a bow.
const FOR_BOWS: Array[String] = [SWAP, SWIPE]
## For who watches.
const SAYS: Dictionary = {AUTO_AIM: "ATTACKS AIM THEMSELVES", SHIELD: "THE SHIELD BLOCKS", DASH: "DASHING", CHARGE: "CHARGING", SWAP: "SWAPPING WEAPONS", SWIPE: "AIMING THE BOW BY SWIPING"}
## So long (s).
const SAY_FOR := 5.0
## Chance that an average bot understands what it just saw happen, each time.
const NOTICED: Dictionary = {AUTO_AIM: 0.08, SHIELD: 0.15, DASH: 0.6, CHARGE: 0.5, SWAP: 1.0, SWIPE: 0.5}
## What a tip of the tutorial shows (tip id -> feature).
const TIPS: Dictionary = {"dash": DASH, "spin": CHARGE, "swap": SWAP}
## A feature it just found is used this much, and it takes about so many uses to get used to it.
const AT_FIRST := 0.35
const USES := 8.0


## How learning goes (assets/content/bots.json).
class Pace:
	extends RefCounted
	## Seconds of fighting until an average bot is two thirds of the way to its best.
	var grip: float = 150.0
	## Seconds of fighting an average bot has behind it in the middle of each level, from level 1.
	var fought: Array[float] = [0.0]
	## Feature -> seconds of fighting after which two thirds of the average bots have found it.
	var found: Dictionary = {}


var pace: Pace
## Seconds it has fought.
var fought: float = 0.0
## Feature -> when it was found (s of the world's time; -1 = before the run).
var found: Dictionary = {}
## The last one found, and when.
var newest: String = ""
var newest_at: float = -1.0
## Tips it tapped away (their ids).
var skipped: Array[String] = []
var _uses: Dictionary = {}
var _best: BotSkill
var _features: Array[String] = []


func _init(best: BotSkill, style: BotSkill.Style, how: Pace) -> void:
	_best = best
	pace = how
	for f: String in FEATURES:
		if style.bow or not FOR_BOWS.has(f):
			_features.append(f)


## It was given a bow: there is more to find out now.
func meet_bow() -> void:
	for f: String in FOR_BOWS:
		if not _features.has(f):
			_features.append(f)


## As if it had played up to the middle of [param level].
func start_at(level: int, rng: RandomNumberGenerator) -> void:
	fought = pace.fought[clampi(level - 1, 0, pace.fought.size() - 1)]
	for f: String in _features:
		var usual := float(pace.found.get(f, 0.0))
		# How long ago it found this one, if it did.
		var since := fought + log(maxf(rng.randf(), 0.0001)) * usual / maxf(_best.learns, 0.01)
		if since > 0.0:
			found[f] = -1.0
			_uses[f] = since / maxf(pace.grip, 1.0) * USES


func knows(feature: String) -> bool:
	return found.has(feature)


## 0 = doesn't know it, 1 = second nature.
func used_to(feature: String) -> float:
	if not found.has(feature):
		return 0.0
	return 1.0 - (1.0 - AT_FIRST) * exp(-float(_uses.get(feature, 0.0)) * _best.learns / USES)


## 0 = the first fight ever, 1 = as good as it gets.
func grip() -> float:
	return 1.0 - exp(-fought * _best.learns / pace.grip)


## Something happened that shows what [param feature] does. True if that made it understand.
func saw(feature: String, time: float, rng: RandomNumberGenerator) -> bool:
	if not _features.has(feature):
		return false
	if found.has(feature):
		_uses[feature] = float(_uses.get(feature, 0.0)) + 1.0
		return false
	if rng.randf() > float(NOTICED[feature]) * _best.learns:
		return false
	return told(feature, time)


## Somebody showed it [param feature]. True if that was news.
func told(feature: String, time: float) -> bool:
	if found.has(feature) or not _features.has(feature):
		return false
	found[feature] = time
	newest = feature
	newest_at = time
	return true


## The tip [param id] comes up. Does it tap that away without looking?
func skips(id: String, rng: RandomNumberGenerator) -> bool:
	if rng.randf() >= _best.skips_tips:
		return false
	skipped.append(id)
	return true


## How well it plays by now.
func skill() -> BotSkill:
	var green := 1.0 - grip()
	var s := BotSkill.new()
	s.id = _best.id
	s.display_name = _best.display_name
	s.learns = _best.learns
	s.patience = _best.patience
	s.lapse_time = _best.lapse_time
	s.lapses = _best.lapses * (1.0 + 0.5 * green)
	s.reaction = _best.reaction * (1.0 + 0.4 * green)
	s.think = _best.think * (1.0 + 0.4 * green)
	s.thumb_speed = _best.thumb_speed * (1.0 - 0.3 * green)
	s.aim_error = _best.aim_error * (1.0 + 1.5 * green)
	s.distance_error = _best.distance_error * (1.0 + 1.5 * green)
	s.tap = _best.tap * (1.0 + 0.25 * green)
	s.notices = _best.notices * (1.0 - 0.6 * green)
	s.knows = _best.knows * (1.0 - 0.7 * green)
	s.blocks = _best.blocks * used_to(SHIELD)
	s.dashes = _best.dashes * used_to(DASH)
	s.charges = _best.charges * used_to(CHARGE)
	return s


static func news(feature: String) -> String:
	return "   FOUND OUT: %s" % SAYS.get(feature, "")


## "shield@35s dash@122s", for the data; what it could have found but didn't as "-swap".
func found_text() -> String:
	var parts: Array[String] = []
	for f: String in _features:
		if not found.has(f):
			parts.append("-" + f)
		elif float(found[f]) < 0.0:
			parts.append(f)
		else:
			parts.append("%s@%ds" % [f, roundi(float(found[f]))])
	return " ".join(parts)
