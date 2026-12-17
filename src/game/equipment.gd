class_name Equipment
extends RefCounted
## What the hero has in each slot, picked from the data's variants and tweakable for testing
## (the gear screen). Holds its own copies, so tweaks never change the loaded data.

## Every slot, in the order the gear screen lists them. Armor slots are empty for now.
const SLOTS: Array[String] = ["Head", "Body", "Hands", "Feet", "Right hand", "Left hand"]
## Tweakable properties, in the order the gear screen lists them.
const WEAPON_PROPS: Array[String] = ["element", "aoe_radius", "charge_levels", "charge_time"]
const SHIELD_PROPS: Array[String] = ["arc_degrees", "bounce"]

var weapons: Array[WeaponDef] = []
var shields: Array[ShieldDef] = []
var weapon_index: int = 0
var shield_index: int = 0
var _weapon_data: Array[WeaponDef] = []
var _shield_data: Array[ShieldDef] = []


func _init(weapon_data: Array[WeaponDef], shield_data: Array[ShieldDef]) -> void:
	_weapon_data = weapon_data
	_shield_data = shield_data
	reset()


## Back to the data's variants, untweaked, with the first of each equipped.
func reset() -> void:
	weapons.clear()
	for w: WeaponDef in _weapon_data:
		weapons.append(w.duplicate_def())
	if weapons.is_empty():
		weapons.append(WeaponDef.basic())
	shields.clear()
	for s: ShieldDef in _shield_data:
		shields.append(s.duplicate_def())
	if shields.is_empty():
		shields.append(ShieldDef.basic())
	weapon_index = 0
	shield_index = 0


func weapon() -> WeaponDef:
	return weapons[weapon_index]


func shield() -> ShieldDef:
	return shields[shield_index]


## What a slot holds, for the gear screen.
func slot_item(slot: String) -> String:
	match slot:
		"Right hand":
			return weapon().display_name
		"Left hand":
			return shield().display_name
	return "(empty)"


func cycle_weapon(step: int) -> void:
	weapon_index = posmod(weapon_index + step, weapons.size())


func cycle_shield(step: int) -> void:
	shield_index = posmod(shield_index + step, shields.size())


## Steps a weapon property up (+1) or down (-1), within sensible limits.
func adjust_weapon(prop: String, step: int) -> void:
	var w := weapon()
	match prop:
		"element":
			var i := WeaponDef.ELEMENTS.find(w.element)
			w.element = WeaponDef.ELEMENTS[posmod(i + step, WeaponDef.ELEMENTS.size())]
		"aoe_radius":
			w.aoe_radius = clampf(w.aoe_radius + 8.0 * step, 16.0, 160.0)
		"charge_levels":
			w.charge_levels = clampi(w.charge_levels + step, 1, w.charged.size())
		"charge_time":
			w.charge_time = clampf(snappedf(w.charge_time + 0.05 * step, 0.05), 0.2, 2.0)


func adjust_shield(prop: String, step: int) -> void:
	var s := shield()
	match prop:
		"arc_degrees":
			s.arc_degrees = clampf(s.arc_degrees + 10.0 * step, 30.0, 360.0)
		"bounce":
			s.bounce = clampf(snappedf(s.bounce + 0.1 * step, 0.1), 0.0, 1.5)


func describe_weapon(prop: String) -> String:
	var w := weapon()
	match prop:
		"element":
			return "Element: %s" % w.element.capitalize()
		"aoe_radius":
			return "AoE radius: %d px (%.1f tiles)" % [roundi(w.aoe_radius), w.aoe_radius / 16.0]
		"charge_levels":
			return "Charge levels: %d" % w.levels()
		"charge_time":
			return "Charge time per level: %.2f s" % w.charge_time
	return prop


func describe_shield(prop: String) -> String:
	var s := shield()
	match prop:
		"arc_degrees":
			return "Block arc: %d degrees" % roundi(s.arc_degrees)
		"bounce":
			return "Block bounce: %.1f" % s.bounce
	return prop


## What's equipped and every tweak, for saving on the device.
func to_dict() -> Dictionary:
	var tweaks: Dictionary = {}
	for w: WeaponDef in weapons:
		tweaks[w.id] = {"element": w.element, "aoeRadius": w.aoe_radius, "chargeLevels": w.charge_levels, "chargeTime": w.charge_time}
	var shield_tweaks: Dictionary = {}
	for s: ShieldDef in shields:
		shield_tweaks[s.id] = {"blockArcDegrees": s.arc_degrees, "bounce": s.bounce}
	return {"weapon": weapon().id, "shield": shield().id, "weapons": tweaks, "shields": shield_tweaks}


## Restores [method to_dict]'s output. Unknown ids are skipped, so old saves keep working.
func apply_dict(d: Dictionary) -> void:
	var tweaks: Dictionary = d.get("weapons", {})
	for i: int in weapons.size():
		var w := weapons[i]
		if w.id == str(d.get("weapon", "")):
			weapon_index = i
		if tweaks.has(w.id):
			var t: Dictionary = tweaks[w.id]
			var element := str(t.get("element", w.element))
			if WeaponDef.ELEMENTS.has(element):
				w.element = element
			w.aoe_radius = float(t.get("aoeRadius", w.aoe_radius))
			w.charge_levels = int(t.get("chargeLevels", w.charge_levels))
			w.charge_time = float(t.get("chargeTime", w.charge_time))
	var shield_tweaks: Dictionary = d.get("shields", {})
	for i: int in shields.size():
		var s := shields[i]
		if s.id == str(d.get("shield", "")):
			shield_index = i
		if shield_tweaks.has(s.id):
			var t: Dictionary = shield_tweaks[s.id]
			s.arc_degrees = float(t.get("blockArcDegrees", s.arc_degrees))
			s.bounce = float(t.get("bounce", s.bounce))
