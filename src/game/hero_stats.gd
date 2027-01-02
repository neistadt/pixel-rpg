class_name HeroStats
extends RefCounted
## The points the hero gets for each level (TUNE Levels says how many) and what they went into:
## the body (health, stamina, mana, speed) and fighting (melee, ranged, magic, critical hits). What a point does is data
## ([StatDef]). How many there are follows from the level, so only the ones placed are kept.

const IDS: Array[String] = ["health", "stamina", "mana", "speed", "melee", "ranged", "magic", "crit"]
## What a hit is made with, each with a stat of its own.
const MELEE := "melee"
const RANGED := "ranged"
const MAGIC := "magic"
## So many points in Magic and the ward takes one more hit.
const WARD_POINTS := 10
## Grows when the stats change so much that every hero gets their points back ([SavedGame]).
const EDITION := 2

## What there is to put points into (empty: none, every stat as it starts).
var defs: Array[StatDef] = []
## Stat id -> points in it.
var placed: Dictionary = {}
## The points left when the player last looked at them: only newer ones are announced on the character screen.
var seen: int = 0


func reset() -> void:
	placed.clear()
	seen = 0


func points(id: String) -> int:
	return int(placed.get(id, 0))


## Points not placed yet.
func left(level: int, t: Tuning) -> int:
	var used := 0
	for id: String in placed:
		used += points(id)
	return maxi(0, (level - 1) * t.points_per_level - used)


func find(id: String) -> StatDef:
	for d: StatDef in defs:
		if d.id == id:
			return d
	return null


## What the points in [param id] add up to (see [member StatDef.each]).
func bonus(id: String, t: Tuning) -> float:
	var d := find(id)
	return 0.0 if d == null else points(id) * d.each * t.point_strength


# ------------------------------------------------------------------ what they do

func max_hp(t: Tuning) -> int:
	return Actors.Player.MAX_HP + roundi(bonus("health", t))


func max_stamina(t: Tuning) -> float:
	return Stamina.MAX + bonus("stamina", t)


func max_mana(t: Tuning) -> float:
	return Magic.MOST_MANA + bonus("mana", t)


## Times the normal running speed.
func speed(t: Tuning) -> float:
	return 1.0 + bonus("speed", t) / 100.0


## Times the normal damage of what is made with [param kind].
func power(kind: String, t: Tuning) -> float:
	return 1.0 + bonus(kind, t) / 100.0


func ward_hits(t: Tuning) -> int:
	return maxi(1, t.ward_hits) + points(MAGIC) / WARD_POINTS


## Chance of a critical hit, 0-1.
func crit_chance(t: Tuning) -> float:
	return clampf(bonus("crit", t) / 100.0, 0.0, 1.0)


## The value of [param id] as the screen shows it.
func text(id: String, t: Tuning) -> String:
	var n := bonus(id, t)
	match id:
		"health":
			n = max_hp(t)
		"stamina":
			n = max_stamina(t)
		"mana":
			n = max_mana(t)
	var shown := find(id).shows.replace("{n}", str(roundi(n)))
	# No sign in front of nothing.
	return shown.trim_prefix("+").trim_prefix("-") if roundi(n) == 0 else shown


## The same with one point more.
func text_after(id: String, t: Tuning) -> String:
	var then := HeroStats.new()
	then.defs = defs
	then.placed = {id: points(id) + 1}
	return then.text(id, t)


# ------------------------------------------------------------------ placing them

## Puts a point into [param id]. What it adds to health, stamina and mana is there at once. False if
## there is none left, or no room in it.
func place(w: GameWorld, id: String) -> bool:
	var d := find(id)
	if d == null or points(id) >= d.most or left(w.leveling.level, w.tuning()) <= 0:
		return false
	_change(w, id, 1)
	return true


## Takes a point back out of [param id], with what it added.
func take_back(w: GameWorld, id: String) -> bool:
	if points(id) <= 0:
		return false
	_change(w, id, -1)
	return true


func take_all_back(w: GameWorld) -> void:
	for id: String in placed.keys():
		while take_back(w, id):
			pass


## Never more placed than the level gives.
func fit(w: GameWorld) -> void:
	var used := 0
	for id: String in placed:
		used += points(id)
	if used > (w.leveling.level - 1) * w.tuning().points_per_level:
		take_all_back(w)


func _change(w: GameWorld, id: String, by: int) -> void:
	var p := w.player
	var hp_before := p.max_hp
	var stamina_before := w.stamina.most
	placed[id] = points(id) + by
	var mana_before := w.magic.most_mana
	w.note("point", id, by)
	var hp := p.hp
	var breath := w.stamina.value
	apply(w)
	p.hp = clampi(hp + p.max_hp - hp_before, 1, p.max_hp)
	w.stamina.value = clampf(breath + w.stamina.most - stamina_before, 0.0, w.stamina.most)
	w.magic.mana = clampf(w.magic.mana + maxf(0.0, w.magic.most_mana - mana_before), 0.0, w.magic.most_mana)
	w.save_wanted = true


## Sets how much health, stamina and mana the hero can have.
func apply(w: GameWorld) -> void:
	w.player.max_hp = max_hp(w.tuning())
	w.player.hp = mini(w.player.hp, w.player.max_hp)
	w.stamina.most = max_stamina(w.tuning())
	w.stamina.value = minf(w.stamina.value, w.stamina.most)
	w.magic.most_mana = max_mana(w.tuning())
	w.magic.mana = minf(w.magic.mana, w.magic.most_mana)
