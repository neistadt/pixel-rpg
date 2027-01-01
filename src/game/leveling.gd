class_name Leveling
extends RefCounted
## The hero's level and experience (XP). Beaten enemies give XP (`xp` in their data); enough of
## it is a new level, each one asking for more than the last (TUNE Levels sets the pace).
##
## The XP toward the next level is kept apart from all XP ever earned ([member total]), so that
## a checkpoint can remember the total and a death take back what was earned since, but never a
## level.

const MAX_LEVEL := 50
## Seconds the light around the hero lasts after a new level.
const GLOW_TIME := 1.3

var level: int = 1
## XP toward the next level, and all of it since the game began.
var xp: int = 0
var total: int = 0
## Seconds since the last new level was celebrated (negative = not glowing).
var glow: float = -1.0
## Seconds since the bar last grew, so the view can flash it.
var since_gain: float = 1000.0
## A new level waits to be celebrated until a dying boss is done.
var _to_celebrate: bool = false


func reset() -> void:
	restore(1, 0, 0)


## Back to a saved state.
func restore(at_level: int, toward_next: int, all: int) -> void:
	level = clampi(at_level, 1, MAX_LEVEL)
	xp = maxi(0, toward_next)
	total = maxi(0, all)
	glow = -1.0
	since_gain = 1000.0
	_to_celebrate = false


## XP it takes to get from [param from_level] to the next.
static func cost(from_level: int, t: Tuning) -> int:
	return maxi(1, roundi(t.xp_first_level * pow(from_level, t.xp_curve)))


## How far along to the next level, 0-1 (full at the highest level).
func fraction(t: Tuning) -> float:
	return 1.0 if level >= MAX_LEVEL else clampf(float(xp) / cost(level, t), 0.0, 1.0)


## Adds [param amount] XP; one gain can be worth several levels. Returns how many.
func gain(amount: int, t: Tuning) -> int:
	if amount <= 0:
		return 0
	total += amount
	since_gain = 0.0
	if level >= MAX_LEVEL:
		return 0
	xp += amount
	var before := level
	while level < MAX_LEVEL and xp >= cost(level, t):
		xp -= cost(level, t)
		level += 1
	if level >= MAX_LEVEL:
		xp = 0
	return level - before


## What beating [param def] is worth.
static func worth(def: EnemyDef, t: Tuning) -> int:
	if def.xp <= 0 or t.xp_factor <= 0.0:
		return 0
	if def.wild != null and def.wild.temper == WildDef.Temper.SHY and not t.shy_animals_xp:
		return 0
	return maxi(1, roundi(def.xp * t.xp_factor))


## The hero of [param w] beat [param e].
func reward(w: GameWorld, e: Actors.Enemy) -> void:
	var amount := 0 if e.stung_out else worth(e.def, w.tuning())
	if not e.stung_out:
		w.note("beaten", e.def.id, amount)
		w.skills.beaten(w)
	if amount <= 0:
		return
	if w.tuning().xp_numbers:
		w.gains.append(Actors.Gain.new(e.x, e.y + e.radius, "+%d XP" % amount, Actors.Gain.Kind.XP))
	w.log_event("%s gives %d XP" % [e.tag(), amount])
	add(w, amount)


## Gives the hero of [param w] XP, whatever it is for.
func add(w: GameWorld, amount: int) -> void:
	if gain(amount, w.tuning()) > 0:
		w.log_event("hero reaches level %d" % level)
		w.note("level", "", level)
		w.save_wanted = true
		_to_celebrate = true


## TUNE: exactly the XP missing for the next level.
func skip_ahead(w: GameWorld) -> void:
	if level < MAX_LEVEL:
		add(w, maxi(1, cost(level, w.tuning()) - xp))


## For the dev tools: straight to a level, up or down, with the points for it. Points placed or spent beyond what it gives
## all come back.
func jump_to(w: GameWorld, to: int) -> void:
	to = clampi(to, 1, MAX_LEVEL)
	var all := 0
	for n: int in range(1, to):
		all += cost(n, w.tuning())
	restore(to, 0, all)
	w.stats.fit(w)
	w.skills.fit(w)
	w.player.hp = w.player.max_hp
	w.log_event("hero set to level %d" % to)
	w.note("debug", "level", to)
	w.save_wanted = true


func update(w: GameWorld, dt: float) -> void:
	since_gain += dt
	if glow >= 0.0:
		glow += dt
		if glow >= GLOW_TIME:
			glow = -1.0
	if _to_celebrate and w.boss_fall == null and w.swim.drowning < 0.0:
		_celebrate(w)


## The big moment: light, sound, the level in large letters, and (TUNE) a fresh start.
func _celebrate(w: GameWorld) -> void:
	_to_celebrate = false
	glow = 0.0
	w.sound("levelUp")
	w.cue("level:%d" % level)
	w.cue("zoom:0.5")
	if not w.tuning().level_up_heals:
		return
	w.player.hp = w.player.max_hp
	# Never in the water: there stamina only drains.
	if not w.swim.active:
		w.stamina.refill()
