class_name Equipment
extends RefCounted
## What the hero has in each slot, picked from the data's variants and tweakable for testing
## (the gear screen). Holds its own copies, so tweaks never change the loaded data.

## Every slot, in the order the gear screen lists them. Armor slots are empty for now.
const SLOTS: Array[String] = ["Head", "Body", "Hands", "Feet", "Right hand", "Left hand", "Quiver"]
const SHIELD_PROPS: Array[String] = ["arc_degrees", "bounce"]
const ARROW_PROPS: Array[String] = ["element", "aoe_radius", "pierce", "damage"]

var weapons: Array[WeaponDef] = []
var shields: Array[ShieldDef] = []
var arrows: Array[ArrowDef] = []
var weapon_index: int = 0
var shield_index: int = 0
var arrow_index: int = 0
var _weapon_data: Array[WeaponDef] = []
var _shield_data: Array[ShieldDef] = []
var _arrow_data: Array[ArrowDef] = []


func _init(weapon_data: Array[WeaponDef], shield_data: Array[ShieldDef], arrow_data: Array[ArrowDef] = []) -> void:
	_weapon_data = weapon_data
	_shield_data = shield_data
	_arrow_data = arrow_data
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
	arrows.clear()
	for a: ArrowDef in _arrow_data:
		arrows.append(a.duplicate_def())
	if arrows.is_empty():
		arrows.append(ArrowDef.basic())
	weapon_index = 0
	shield_index = 0
	arrow_index = 0


func weapon() -> WeaponDef:
	return weapons[weapon_index]


func shield() -> ShieldDef:
	return shields[shield_index]


func quiver() -> ArrowDef:
	return arrows[arrow_index]


## The left hand is free unless the weapon takes both hands.
func shield_free() -> bool:
	return not weapon().two_handed


## What a slot holds, for the gear screen.
func slot_item(slot: String) -> String:
	match slot:
		"Right hand":
			return weapon().display_name + (" (both hands)" if weapon().two_handed else "")
		"Left hand":
			return shield().display_name if shield_free() else "(held by the %s)" % weapon().display_name
		"Quiver":
			return quiver().display_name
	return "(empty)"


func cycle_weapon(step: int) -> void:
	weapon_index = posmod(weapon_index + step, weapons.size())


func cycle_shield(step: int) -> void:
	shield_index = posmod(shield_index + step, shields.size())


func cycle_arrows(step: int) -> void:
	arrow_index = posmod(arrow_index + step, arrows.size())


## The equipped weapon's tweakable properties, in the order the gear screen lists them.
func weapon_props() -> Array[String]:
	if weapon().ranged:
		return ["arrow_speed", "momentum", "shot_range", "aim_cone", "charge_levels", "charge_time"]
	return ["element", "aoe_radius", "reach", "charge_levels", "charge_time"]


## Steps a weapon property up (+1) or down (-1), within sensible limits.
func adjust_weapon(prop: String, step: int) -> void:
	var w := weapon()
	match prop:
		"element":
			w.element = _next_element(w.element, step)
		"aoe_radius":
			w.aoe_radius = clampf(w.aoe_radius + 8.0 * step, 16.0, 160.0)
		"reach":
			w.reach = clampf(snappedf(w.reach + 0.1 * step, 0.1), 0.5, 3.0)
		"charge_levels":
			var top := WeaponDef.RANGED_LEVELS if w.ranged else w.charged.size()
			w.charge_levels = clampi(w.charge_levels + step, 1, top)
		"charge_time":
			w.charge_time = clampf(snappedf(w.charge_time + 0.05 * step, 0.05), 0.2, 2.0)
		"arrow_speed":
			w.arrow_speed = clampf(w.arrow_speed + 20.0 * step, 80.0, 600.0)
		"momentum":
			w.momentum = clampf(snappedf(w.momentum + 0.2 * step, 0.1), 0.0, 4.0)
		"shot_range":
			w.shot_range = clampf(w.shot_range + 16.0 * step, 48.0, 400.0)
		"aim_cone":
			w.aim_cone = clampf(w.aim_cone + 10.0 * step, 0.0, 180.0)


func adjust_shield(prop: String, step: int) -> void:
	var s := shield()
	match prop:
		"arc_degrees":
			s.arc_degrees = clampf(s.arc_degrees + 10.0 * step, 30.0, 360.0)
		"bounce":
			s.bounce = clampf(snappedf(s.bounce + 0.1 * step, 0.1), 0.0, 1.5)


func adjust_arrows(prop: String, step: int) -> void:
	var a := quiver()
	match prop:
		"element":
			a.element = _next_element(a.element, step)
		"aoe_radius":
			a.aoe_radius = clampf(a.aoe_radius + 8.0 * step, 16.0, 160.0)
		"pierce":
			a.pierce = clampi(a.pierce + step, 0, 5)
		"damage":
			a.damage = clampi(a.damage + step, 1, 5)


func describe_weapon(prop: String) -> String:
	var w := weapon()
	match prop:
		"element":
			return "Element: %s" % w.element.capitalize()
		"aoe_radius":
			return "AoE radius: %d px (%.1f tiles)" % [roundi(w.aoe_radius), w.aoe_radius / 16.0]
		"reach":
			return "Reach: x%.1f" % w.reach
		"charge_levels":
			return "Charge levels: %d" % w.levels()
		"charge_time":
			return "Charge time per level: %.2f s" % w.charge_time
		"arrow_speed":
			return "Arrow speed: %d px/s" % roundi(w.arrow_speed)
		"momentum":
			return "Momentum (knockback): x%.1f" % w.momentum
		"shot_range":
			return "Range: %d px (%.1f tiles)" % [roundi(w.shot_range), w.shot_range / 16.0]
		"aim_cone":
			return "Auto-aim cone: %d degrees" % roundi(w.aim_cone)
	return prop


func describe_shield(prop: String) -> String:
	var s := shield()
	match prop:
		"arc_degrees":
			return "Block arc: %d degrees" % roundi(s.arc_degrees)
		"bounce":
			return "Block bounce: %.1f" % s.bounce
	return prop


func describe_arrows(prop: String) -> String:
	var a := quiver()
	match prop:
		"element":
			return "Element: %s" % a.element.capitalize()
		"aoe_radius":
			return "Burst radius: %d px (%.1f tiles)" % [roundi(a.aoe_radius), a.aoe_radius / 16.0]
		"pierce":
			return "Pierce: %d" % a.pierce
		"damage":
			return "Damage: %d" % a.damage
	return prop


static func _next_element(element: String, step: int) -> String:
	var i := WeaponDef.ELEMENTS.find(element)
	return WeaponDef.ELEMENTS[posmod(i + step, WeaponDef.ELEMENTS.size())]


## What's equipped and every tweak, for saving on the device.
func to_dict() -> Dictionary:
	var tweaks: Dictionary = {}
	for w: WeaponDef in weapons:
		tweaks[w.id] = {"element": w.element, "aoeRadius": w.aoe_radius, "chargeLevels": w.charge_levels,
			"chargeTime": w.charge_time, "reach": w.reach, "arrowSpeed": w.arrow_speed, "momentum": w.momentum,
			"range": w.shot_range, "aimConeDegrees": w.aim_cone}
	var shield_tweaks: Dictionary = {}
	for s: ShieldDef in shields:
		shield_tweaks[s.id] = {"blockArcDegrees": s.arc_degrees, "bounce": s.bounce}
	var arrow_tweaks: Dictionary = {}
	for a: ArrowDef in arrows:
		arrow_tweaks[a.id] = {"element": a.element, "aoeRadius": a.aoe_radius, "pierce": a.pierce, "damage": a.damage}
	return {"weapon": weapon().id, "shield": shield().id, "arrows": quiver().id,
		"weapons": tweaks, "shields": shield_tweaks, "quivers": arrow_tweaks}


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
			w.reach = float(t.get("reach", w.reach))
			w.arrow_speed = float(t.get("arrowSpeed", w.arrow_speed))
			w.momentum = float(t.get("momentum", w.momentum))
			w.shot_range = float(t.get("range", w.shot_range))
			w.aim_cone = float(t.get("aimConeDegrees", w.aim_cone))
	var shield_tweaks: Dictionary = d.get("shields", {})
	for i: int in shields.size():
		var s := shields[i]
		if s.id == str(d.get("shield", "")):
			shield_index = i
		if shield_tweaks.has(s.id):
			var t: Dictionary = shield_tweaks[s.id]
			s.arc_degrees = float(t.get("blockArcDegrees", s.arc_degrees))
			s.bounce = float(t.get("bounce", s.bounce))
	var arrow_tweaks: Dictionary = d.get("quivers", {})
	for i: int in arrows.size():
		var a := arrows[i]
		if a.id == str(d.get("arrows", "")):
			arrow_index = i
		if arrow_tweaks.has(a.id):
			var t: Dictionary = arrow_tweaks[a.id]
			var element := str(t.get("element", a.element))
			if WeaponDef.ELEMENTS.has(element):
				a.element = element
			a.aoe_radius = float(t.get("aoeRadius", a.aoe_radius))
			a.pierce = int(t.get("pierce", a.pierce))
			a.damage = int(t.get("damage", a.damage))
