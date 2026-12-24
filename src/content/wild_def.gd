class_name WildDef
extends RefCounted
## What makes an enemy an animal (the "wild" part of an entry in assets/content/animals.json):
## what it does when the hero comes near or hurts it, how it attacks, how it runs away, where it
## lives and what it sounds like. The rules are in [Wildlife], where it turns up in [Habitat].

## SHY runs when the hero comes near. STEADY lets them, and only minds being hurt. WARY warns
## them off first and attacks if they stay. FIERCE attacks on sight.
enum Temper { SHY, STEADY, WARY, FIERCE }
## CHARGE runs at the hero in a straight line (a short one is a bite). SWIPE and KICK hit all in
## an arc, in front and behind. POUNCE is the enemy's leap trait. DIVE comes down from the air.
enum Attack { CHARGE, SWIPE, KICK, POUNCE, DIVE }


class Strike:
	extends RefCounted
	var kind: Attack = Attack.CHARGE
	## Starts when the hero is this close (px between the bodies), after [member windup] s (the tell).
	var strike_range: float = 30.0
	var windup: float = 0.4
	## CHARGE and DIVE: how fast and how long.
	var speed: float = 150.0
	var time: float = 0.4
	## SWIPE and KICK: how far past the body, and how wide.
	var reach: float = 16.0
	var arc: float = 120.0
	var damage: int = 1
	## How hard it throws the hero (px/s).
	var knockback: float = 160.0
	## Stands still for this long after, then waits this long until the next one.
	var rest: float = 0.6
	var cooldown: float = 0.8


## Where it turns up.
class Lives:
	extends RefCounted
	## Kinds of zone and of ground (empty = any).
	var lands: Array[String] = []
	var grounds: Array[String] = []
	## "water" or "ledge": only close to one. "" = anywhere.
	var near: String = ""
	## The easiest and the hardest zone it is in.
	var difficulty: Vector2i = Vector2i(1, 1)
	## How common it is there; ten together fill the land.
	var weight: float = 1.0
	## No more of them come once this many are around the hero (0 = no limit).
	var most: int = 0
	## One of those put out along the way from the first neighbor's home to the ruins, besides those
	## that turn up by themselves (David, Dec 24: something slow and easy to hit on the way to the boss).
	var on_the_way: bool = false
	## How many come together, fewest and most.
	var group: Vector2i = Vector2i.ONE
	## Another animal that comes along, and how many of it.
	var brings: String = ""
	var brings_count: Vector2i = Vector2i.ZERO


var temper: Temper = Temper.SHY
## Notices the hero this close (px).
var sees: float = 60.0
## Running away or after the hero (px/s; [member EnemyDef.speed] is its stroll).
var run_speed: float = 90.0
## Calms down once the hero is this far away.
var safe: float = 170.0
## Where it runs to: "water" (dives in and is gone), "tall_grass" (hides in it) or "".
var refuge: String = ""
## How far it swerves while running (radians).
var zigzag: float = 0.0
## Runs sideways, like a crab.
var sideways: bool = false
## Moves in hops.
var hops: bool = false
## Never runs, whatever happens to it.
var placid: bool = false
## Sits this long (s, least and most) between short moves of [member moves] s. Zero = as any animal.
var sits: Vector2 = Vector2.ZERO
var moves: Vector2 = Vector2(0.8, 2.0)
## A hit makes it pull into its shell for this long (s), then look out for [member peeks] s
## before it goes on (0 = has none).
var tucks: float = 0.0
var peeks: float = 0.0
## Nothing hurts it while it is in there.
var hard_shell: bool = false
## Rolls up when the hero comes this close (px) and stays so while they are; bumping into it then
## stings (0 = doesn't).
var curls: float = 0.0
## Hides in tall grass when nobody is near, until the hero comes this close (0 = doesn't hide).
var hides: float = 0.0
## Others like it this close run when it does.
var alarm: float = 0.0
## Waits in the sand, unseen, in a ring with its pack until the hero walks in among them.
var buried: bool = false
## What it is once a blow has moved it from its place: another animal's id ("" = the same).
var wakes_as: String = ""
## Flies this high (px), always or, with [member perches], only to get away.
var flies: float = 0.0
var perches: bool = false
## Warns for this long before it attacks (0 = doesn't).
var warns: float = 0.0
## Attacks only when the hero is this close (px), and warns them from [member sees] on for as long as
## they stay in between (0 = attacks as its temper says).
var attacks: float = 0.0
## Loses interest when the hero is this far away, or this far from its home (0 = no home).
var gives_up: float = 180.0
var territory: float = 0.0
## Circles the hero this far away between attacks (0 = walks at them).
var circle: float = 0.0
## The last one left of its pack runs.
var needs_pack: bool = false
## Water shakes it off.
var hates_water: bool = false
## Dies of its sting.
var stings_once: bool = false
## Hits don't interrupt it.
var stubborn: bool = false
## Knocks the hero off ledges.
var butts: bool = false
## Leaves after this many attacks (0 = stays).
var leaves_after: int = 0
## The first hit lets out this many of another animal.
var spills: String = ""
var spill_count: int = 0
## Moment ("call", "warn", "flee", "attack", "hurt", "death") -> sound (sfx.json).
var sounds: Dictionary = {}
## Null: it can't attack other than by touch.
var strike: Strike = null
## Null: it never turns up by itself.
var lives: Lives = null


## Null if [param d] is invalid.
static func parse(d: Dictionary) -> WildDef:
	var w := WildDef.new()
	var temper_at := ["shy", "steady", "wary", "fierce"].find(str(d.get("temper", "shy")))
	if temper_at < 0:
		return null
	w.temper = temper_at as Temper
	w.sees = float(d.get("sees", w.sees))
	w.run_speed = float(d.get("run", w.run_speed))
	w.safe = float(d.get("safe", w.safe))
	w.refuge = str(d.get("refuge", ""))
	w.zigzag = float(d.get("zigzag", 0.0))
	w.sideways = bool(d.get("sideways", false))
	w.hops = bool(d.get("hops", false))
	w.placid = bool(d.get("placid", false))
	w.sits = _span(d, "sits", w.sits)
	w.moves = _span(d, "moves", w.moves)
	w.tucks = float(d.get("tucks", 0.0))
	w.peeks = float(d.get("peeks", 0.0))
	w.hard_shell = bool(d.get("hardShell", false))
	w.curls = float(d.get("curls", 0.0))
	w.hides = float(d.get("hides", 0.0))
	w.alarm = float(d.get("alarm", 0.0))
	w.buried = bool(d.get("buried", false))
	w.wakes_as = str(d.get("wakesAs", ""))
	w.flies = float(d.get("flies", 0.0))
	w.perches = bool(d.get("perches", false))
	w.warns = float(d.get("warns", 0.0))
	w.attacks = float(d.get("attacks", 0.0))
	w.gives_up = float(d.get("givesUp", w.gives_up))
	w.territory = float(d.get("territory", 0.0))
	w.circle = float(d.get("circle", 0.0))
	w.needs_pack = bool(d.get("needsPack", false))
	w.hates_water = bool(d.get("hatesWater", false))
	w.stings_once = bool(d.get("stingsOnce", false))
	w.stubborn = bool(d.get("stubborn", false))
	w.butts = bool(d.get("butts", false))
	w.leaves_after = int(d.get("leavesAfter", 0))
	var spill: Dictionary = d.get("spills", {})
	w.spills = str(spill.get("id", ""))
	w.spill_count = int(spill.get("count", 0))
	w.sounds = d.get("sounds", {})
	if d.has("strike") and not w._parse_strike(d["strike"]):
		return null
	if d.has("lives") and not w._parse_lives(d["lives"]):
		return null
	return w if w.run_speed > 0.0 and w.attacks < w.sees and w.refuge in ["", "water", "tall_grass"] else null


func _parse_strike(d: Dictionary) -> bool:
	var kind := ["charge", "swipe", "kick", "pounce", "dive"].find(str(d.get("kind", "charge")))
	if kind < 0:
		return false
	strike = Strike.new()
	strike.kind = kind as Attack
	strike.strike_range = float(d.get("range", strike.strike_range))
	strike.windup = float(d.get("windup", strike.windup))
	strike.speed = float(d.get("speed", strike.speed))
	strike.time = float(d.get("time", strike.time))
	strike.reach = float(d.get("reach", strike.reach))
	strike.arc = float(d.get("arc", strike.arc))
	strike.damage = int(d.get("damage", strike.damage))
	strike.knockback = float(d.get("knockback", strike.knockback))
	strike.rest = float(d.get("rest", strike.rest))
	strike.cooldown = float(d.get("cooldown", strike.cooldown))
	return strike.time > 0.0 and strike.damage >= 0


func _parse_lives(d: Dictionary) -> bool:
	lives = Lives.new()
	for id: Variant in d.get("lands", []):
		lives.lands.append(str(id))
	for id: Variant in d.get("grounds", []):
		lives.grounds.append(str(id))
	lives.near = str(d.get("near", ""))
	lives.difficulty = _pair(d, "difficulty", lives.difficulty)
	lives.weight = float(d.get("weight", lives.weight))
	lives.most = int(d.get("most", lives.most))
	lives.on_the_way = bool(d.get("onTheWay", false))
	lives.group = _pair(d, "group", lives.group)
	var along: Dictionary = d.get("brings", {})
	lives.brings = str(along.get("id", ""))
	lives.brings_count = _pair(along, "count", Vector2i.ZERO)
	return lives.weight > 0.0 and lives.group.x >= 1 and lives.group.y >= lives.group.x and lives.near in ["", "water", "ledge"]


static func _span(d: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var a: Array = d.get(key, [fallback.x, fallback.y])
	return Vector2(float(a[0]), float(a[1]))


static func _pair(d: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var a: Array = d.get(key, [fallback.x, fallback.y])
	return Vector2i(int(a[0]), int(a[1]))
