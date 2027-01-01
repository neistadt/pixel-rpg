class_name Loot
extends RefCounted
## What a beaten enemy drops: hearts and arrows, kept rare on purpose so fighting on low health
## and switching to melee stay part of the game.
##
## Each of the enemy's [member EnemyDef.drop_rolls] tries drops one pickup at its
## [member EnemyDef.drop_chance], scaled by TUNE "Drop rate" and raised by how much the hero
## needs something ("Need boost": 1 doubles the chance with an empty quiver or one hit point
## left). A kind the hero has no room for (full health, full quiver) never drops, and the kind
## they need more is the likelier one.


## How much the hero has of each thing a pickup gives, and how much fits.
class Need:
	extends RefCounted
	var hp: int = 0
	var max_hp: int = 1
	var arrows: int = 0
	var max_arrows: int = 0
	var mana: float = 0.0
	var max_mana: float = 0.0

	func _init(hp_now: int, hp_max: int, arrows_now: int, arrows_max: int, mana_now: float = 0.0, mana_max: float = 0.0) -> void:
		hp = hp_now
		max_hp = hp_max
		arrows = arrows_now
		max_arrows = arrows_max
		mana = mana_now
		max_mana = mana_max

	## 0 (has all it can hold, or the pickup gives nothing it lacks) to 1 (has none).
	func of(p: PickupDef) -> float:
		var need := 0.0
		if p.heal > 0 and max_hp > 0:
			need = maxf(need, 1.0 - clampf(float(hp) / max_hp, 0.0, 1.0))
		if p.arrows > 0 and max_arrows > 0:
			need = maxf(need, 1.0 - clampf(float(arrows) / max_arrows, 0.0, 1.0))
		if p.mana > 0 and max_mana > 0.0:
			need = maxf(need, 1.0 - clampf(mana / max_mana, 0.0, 1.0))
		return need

	## As if [param p] had been picked up.
	func take(p: PickupDef) -> void:
		hp = mini(max_hp, hp + p.heal)
		arrows = mini(max_arrows, arrows + p.arrows)
		mana = minf(max_mana, mana + p.mana)


## The chance that one roll drops something, for a hero whose top need is [param need].
static func chance(base: float, rate: float, boost: float, need: float) -> float:
	return clampf(base * rate * (1.0 + boost * need), 0.0, 1.0)


## Rolls an enemy's drops. [param need] is updated as each drop is rolled, so a big enemy
## never drops more than the hero has room for.
static func roll(def: EnemyDef, need: Need, pickups: Array[PickupDef], rate: float, boost: float, rng: RandomNumberGenerator) -> Array[PickupDef]:
	return roll_of(def.drop_rolls, def.drop_chance, def.drop_only, need, pickups, rate, boost, rng)


## The bottles of mana an enemy drops besides, [param often] times as likely as its other drops: who fights with spells
## needs them all the time. None from animals, or from what drops one kind only.
static func roll_mana(def: EnemyDef, need: Need, pickups: Array[PickupDef], often: float, rate: float, boost: float, rng: RandomNumberGenerator) -> Array[PickupDef]:
	if def.drop_only != "":
		return []
	return roll_of(def.drop_rolls, def.drop_chance * often, "mana_bottle", need, pickups, rate, boost, rng)


## [param rolls] tries at [param base] each. [param only]: the one kind it can be ("" = any with a weight).
static func roll_of(rolls: int, base: float, only: String, need: Need, pickups: Array[PickupDef], rate: float, boost: float, rng: RandomNumberGenerator) -> Array[PickupDef]:
	var dropped: Array[PickupDef] = []
	for _i: int in rolls:
		var wanted: Array[PickupDef] = []
		var needs: Array[float] = []
		var top := 0.0
		for p: PickupDef in pickups:
			var n := need.of(p)
			if n > 0.0 and (p.weight > 0.0 if only == "" else only == p.id):
				wanted.append(p)
				needs.append(n)
				top = maxf(top, n)
		if wanted.is_empty():
			break
		if rng.randf() >= chance(base, rate, boost, top):
			continue
		var total := 0.0
		for k: int in wanted.size():
			total += wanted[k].weight * (1.0 + boost * needs[k])
		var pick := rng.randf() * total
		var got := wanted[wanted.size() - 1]
		for k: int in wanted.size():
			pick -= wanted[k].weight * (1.0 + boost * needs[k])
			if pick < 0.0:
				got = wanted[k]
				break
		dropped.append(got)
		need.take(got)
	return dropped
