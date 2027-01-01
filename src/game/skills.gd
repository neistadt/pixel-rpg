class_name Skills
extends RefCounted
## The hero's three skill trees, melee, ranged and magic (David, Jan 1): one point a level (TUNE) to learn skills and upgrade
## passives with. A tree's tiers open with the points spent in it, and the higher a skill the more it costs. What there is
## to learn is data ([SkillDef]); what a skill does is where it happens, in [GameWorld] and [Magic], which ask [method knows]
## and [method worth]. How many points there are follows from the level, so only what was learned is kept.

## Without trees (recordings from before there were any, tips, tests) the hero can do what everybody could then.
const ALWAYS: Array[String] = ["shockwave", "lightning", "frost_ring", "ward"]
const LONG_AGO := 99.0
## Ways to fight, one for each tree, and what to call the weapon.
const WAYS: Dictionary[String, String] = {"sword": "a sword", "bow": "a bow", "magic": "a wand"}

## Null: none.
var book: SkillDef.Book = null
## Skill id -> how often it was learned (passives up to three times).
var learned: Dictionary = {}
## The points left when the player last looked at the trees: the button for it is there for newer ones.
var seen: int = 0
## The ways to fight the hero has used, in that order, of [constant WAYS].
var used: Array[String] = []
## What was learned can be undone for free until the hero leaves the first town they come to (David, Jan 1): they were there,
## and it is over.
var _was_in_town: bool = false
var is_settled: bool = false

# What the skills are in the middle of.
## Quick swings in a row, and seconds since the last one.
var combo: int = 0
var since_swing: float = LONG_AGO
## Seconds left to strike back after a block, and to shoot fully drawn after a dash.
var riposte: float = 0.0
var rolling: float = 0.0


func reset() -> void:
	learned.clear()
	seen = 0
	used.clear()
	_was_in_town = false
	is_settled = false
	rest()


func rest() -> void:
	combo = 0
	since_swing = LONG_AGO
	riposte = 0.0
	rolling = 0.0


func update(dt: float) -> void:
	since_swing = minf(since_swing + dt, LONG_AGO)
	riposte = maxf(0.0, riposte - dt)
	rolling = maxf(0.0, rolling - dt)


## The hero fights with a [param way] of [constant WAYS].
func use(w: GameWorld, way: String) -> void:
	if not used.has(way):
		used.append(way)
		w.note("weapon", "met " + way, w.leveling.level)


## The name of a weapon they have never used, "" = none.
func missing() -> String:
	for way: String in WAYS:
		if not used.has(way):
			return WAYS[way]
	return ""


## Watches whether the hero has come to a town, and left it. What they learned stays from then on.
func watch(w: GameWorld) -> void:
	if is_settled:
		return
	if w.townsfolk.town() != null:
		_was_in_town = true
	elif _was_in_town and w.below == null:
		# Whoever had learned nothing yet still has the next one.
		_was_in_town = false
		is_settled = not learned.is_empty()
		if is_settled:
			w.note("skill", "settled")


# ------------------------------------------------------------------ what was learned

func rank(id: String) -> int:
	return int(learned.get(id, 0))


func knows(id: String) -> bool:
	return rank(id) > 0 if book != null else ALWAYS.has(id)


## The number of a passive as it is now (0 = not learned).
func worth(id: String) -> float:
	var n := rank(id)
	var d := book.find(id) if book != null and n > 0 else null
	return d.steps[mini(n, d.steps.size()) - 1] if d != null else 0.0


## Times as much, with a passive that adds percents.
func more(id: String) -> float:
	return 1.0 + worth(id) / 100.0


## Can the hero cast [param spell]? Those that no tree teaches are free.
func knows_spell(spell: String) -> bool:
	if book == null:
		return true
	for t: SkillDef.SkillTree in book.trees:
		for d: SkillDef in t.skills:
			if d.spell == spell:
				return knows(d.id)
	return true


## "third_strike battle_hunger:2": for lists of runs.
func summary() -> String:
	var out := PackedStringArray()
	for id: String in learned:
		out.append(id if rank(id) == 1 else "%s:%d" % [id, rank(id)])
	return " ".join(out)


# ------------------------------------------------------------------ points

static func total(level: int, t: Tuning) -> int:
	return (level - 1) * t.skill_points_per_level


## Points in the tree [param tree_id] ("" = in all of them).
func spent(tree_id: String = "") -> int:
	var sum := 0
	for id: String in learned:
		var d := book.find(id) if book != null else null
		if d != null and (tree_id == "" or d.tree == tree_id):
			for n: int in range(1, rank(id) + 1):
				sum += _price(d, n)
	return sum


func left(level: int, t: Tuning) -> int:
	return maxi(0, total(level, t) - spent())


## What the next time of [param d] costs.
func cost(d: SkillDef) -> int:
	return _price(d, rank(d.id) + 1)


## A passive's first upgrade costs 1, the second 2...
func _price(d: SkillDef, nth: int) -> int:
	return nth if d.is_passive() else book.costs[d.tier - 1]


func is_full(d: SkillDef) -> bool:
	return rank(d.id) >= d.most()


## Points still missing in its tree until the tier of [param d] opens.
func short_of(d: SkillDef) -> int:
	return 0 if d.is_passive() else maxi(0, book.opens[d.tier - 1] - spent(d.tree))


## Nothing but points to spend is missing for [param d].
func is_open(d: SkillDef) -> bool:
	return not d.later and not is_full(d) and short_of(d) == 0 and (d.needs == "" or knows(d.needs))


func can_learn(d: SkillDef, level: int, t: Tuning) -> bool:
	return is_open(d) and cost(d) <= left(level, t)


## Is there anything to learn with the points that are left?
func any_to_learn(level: int, t: Tuning) -> bool:
	if book != null and left(level, t) > 0:
		for tree: SkillDef.SkillTree in book.trees:
			if tree.all().any(func(d: SkillDef) -> bool: return can_learn(d, level, t)):
				return true
	return false


# ------------------------------------------------------------------ learning

func learn(w: GameWorld, id: String) -> bool:
	var d := book.find(id) if book != null else null
	if d == null or not can_learn(d, w.leveling.level, w.tuning()):
		return false
	learned[id] = rank(id) + 1
	w.note("learn", id, spent(d.tree))
	if d.spell != "":
		w.magic.take_up(d.spell)
	_changed(w)
	return true


## Can learning [param id] be undone? As long as it is free, and nothing else that was learned stands on it.
func can_unlearn(id: String) -> bool:
	if is_settled or rank(id) <= 0:
		return false
	var d := book.find(id)
	var gone := _price(d, rank(id))
	for other: String in learned:
		var o := book.find(other)
		if other == id or o == null or o.is_passive():
			continue
		if o.needs == id:
			return false
		if o.tree == d.tree and (d.is_passive() or d.tier < o.tier) and _under(o) - gone < book.opens[o.tier - 1]:
			return false
	return true


## The points spent in the tree of [param d] that opened its tier: on passives and on what is further down.
func _under(d: SkillDef) -> int:
	var sum := 0
	for id: String in learned:
		var o := book.find(id)
		if o != null and o.tree == d.tree and (o.is_passive() or o.tier < d.tier):
			for n: int in range(1, rank(id) + 1):
				sum += _price(o, n)
	return sum


## Undoes learning [param id] once. See [method can_unlearn]; the one learned last can always be.
func unlearn(w: GameWorld, id: String) -> void:
	if rank(id) <= 0:
		return
	learned[id] = rank(id) - 1
	if rank(id) == 0:
		learned.erase(id)
	w.note("unlearn", id)
	_changed(w)


## Every point back.
func clear(w: GameWorld) -> void:
	if learned.is_empty():
		return
	learned.clear()
	rest()
	w.note("unlearn", "all")
	_changed(w)


## Never more learned than the level gives.
func fit(w: GameWorld) -> void:
	if spent() > total(w.leveling.level, w.tuning()):
		clear(w)


func _changed(w: GameWorld) -> void:
	apply(w)
	w.arrows_left = mini(w.arrows_left, w.quiver_size())
	w.save_wanted = true


## Sets what follows from the skills elsewhere: how much mana there is, and which spells are in the slots.
func apply(w: GameWorld) -> void:
	w.magic.most_mana = Magic.MOST_MANA + worth("deep_well")
	w.magic.mana = minf(w.magic.mana, w.magic.most_mana)
	w.magic.forget(self)


# ------------------------------------------------------------------ fighting

## A quick swing begins: how many times its usual damage it does.
func swing(w: GameWorld) -> int:
	var t := w.tuning()
	var times := 1
	combo = combo + 1 if since_swing <= t.combo_time else 1
	since_swing = 0.0
	if combo >= 3:
		combo = 0
		if knows("third_strike"):
			times += 1
			w.note("skill", "third_strike")
	if riposte > 0.0:
		riposte = 0.0
		times += 1
		w.note("skill", "riposte")
		w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 14.0, "RIPOSTE!", Actors.Gain.Kind.CRIT))
	return times


## The shield stopped something.
func blocked(w: GameWorld) -> void:
	if knows("riposte"):
		riposte = w.tuning().riposte_time


func dashed(w: GameWorld) -> void:
	if knows("rolling_shot"):
		rolling = w.tuning().dash_time + w.tuning().rolling_time


## The hero beat an enemy.
func beaten(w: GameWorld) -> void:
	var gives := worth("battle_hunger")
	if gives > 0.0 and not w.swim.active:
		w.stamina.value = minf(w.stamina.most, w.stamina.value + gives)


# ------------------------------------------------------------------ storage

func to_dict() -> Dictionary:
	return {"learned": learned.duplicate(), "seen": seen, "used": used.duplicate(), "town": _was_in_town, "settled": is_settled}


## What isn't there any more, or not yet, is left out: its points are free again.
func apply_dict(d: Dictionary) -> void:
	reset()
	seen = int(d.get("seen", 0))
	used.assign(d.get("used", []))
	_was_in_town = bool(d.get("town", false))
	is_settled = bool(d.get("settled", false))
	var stored: Dictionary = d.get("learned", {})
	for id: String in stored:
		var def := book.find(id) if book != null else null
		if def != null and not def.later:
			learned[id] = clampi(int(stored[id]), 1, def.most())


## For [WorldSnapshot]: also what a skill is in the middle of.
func to_snapshot() -> Dictionary:
	var d := to_dict()
	d.merge({"combo": combo, "sinceSwing": since_swing, "riposte": riposte, "rolling": rolling})
	return d


func apply_snapshot(d: Dictionary) -> void:
	apply_dict(d)
	combo = int(d.get("combo", 0))
	since_swing = float(d.get("sinceSwing", LONG_AGO))
	riposte = float(d.get("riposte", 0.0))
	rolling = float(d.get("rolling", 0.0))
