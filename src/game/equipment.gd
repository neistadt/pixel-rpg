class_name Equipment
extends RefCounted
## What the hero has in each slot, picked from the data's variants and tweakable for testing
## (the gear screen). Holds its own copies, so tweaks never change the loaded data.
##
## Two weapon sets: a melee set (a sword, plus a shield when it leaves a hand free) and a ranged
## set (a bow and the quiver's arrows). A staff or a wand takes the sword's place (David, Dec 31). One is in use; the SWAP button above ATK switches.

## Every slot, in the order the gear screen lists them. 
const SLOTS: Array[String] = ["Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots", "Right hand", "Left hand", "Quiver"]
## Where armor is worn, a piece in each (the slot in armors.json; David, Dec 24).
const ARMOR_SLOTS: Array[String] = ["Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots"]
## Where the inventory's items go: one of each.
const PLACES: Array[String] = ["Weapon", "Shield", "Bow", "Quiver", "Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots"]
const NO_PROPS: Array[String] = []
const SHIELD_PROPS: Array[String] = ["arc_degrees", "bounce"]
const ARROW_PROPS: Array[String] = ["element", "aoe_radius", "pierce", "damage"]

## Nothing at all, as a new game starts ([method apply_dict]).
const NOTHING: Dictionary = {"weapon": "fists", "melee": "fists", "ranged": "", "rangedActive": false, "shield": "", "arrows": "",
	"clothes": {"Shirt": "ragged_shirt", "Leggings": "ragged_leggings"}, "found": ["ragged_shirt", "ragged_leggings"]}
## What it was called in games saved before.
const RENAMED: Dictionary = {"padded_coat": "padded_tunic"}

var weapons: Array[WeaponDef] = []
var shields: Array[ShieldDef] = []
var arrows: Array[ArrowDef] = []
## Which of [member weapons] each set holds (-1: no ranged weapon in the data), and whether
## the ranged set is the one in use.
var melee_index: int = 0
var ranged_index: int = -1
var ranged_active: bool = false
## Ids of what the hero found, oldest first. What is equipped may be missing here (games saved before
## there was a bag, the gear screen), so ask [method items].
var found: Array[String] = []
## Which item is in which pocket of the bag; ask [method pocketed].
var pockets: Array[String] = []
## The weapon in use. Setting it picks that weapon into its own set and makes the set active.
var weapon_index: int:
	get:
		return ranged_index if ranged_active and ranged_index >= 0 else melee_index
	set(value):
		if value < 0 or value >= weapons.size():
			return
		ranged_active = weapons[value].ranged
		if ranged_active:
			ranged_index = value
		else:
			melee_index = value
## -1: nothing in that slot (no shield, no arrows in the quiver).
var shield_index: int = 0
var arrow_index: int = 0
## What they wear: place (one of [constant ARMOR_SLOTS]) -> [ArmorDef].
var clothes: Dictionary = {}
var _armor_data: Array[ArmorDef] = []
var _weapon_data: Array[WeaponDef] = []
var _shield_data: Array[ShieldDef] = []
var _arrow_data: Array[ArrowDef] = []


func _init(weapon_data: Array[WeaponDef], shield_data: Array[ShieldDef], arrow_data: Array[ArrowDef] = [], armor_data: Array[ArmorDef] = []) -> void:
	_armor_data = armor_data
	_weapon_data = weapon_data
	_shield_data = shield_data
	_arrow_data = arrow_data
	reset()
	_put_on_rags()


## Back to the data's variants, untweaked, with the first of each equipped. The bag keeps what was found.
func reset() -> void:
	if not weapons.is_empty():
		_keep()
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
	melee_index = _first(false)
	ranged_index = _first(true)
	ranged_active = false
	shield_index = 0
	arrow_index = 0


func weapon() -> WeaponDef:
	return weapons[weapon_index]


func melee_weapon() -> WeaponDef:
	return weapons[melee_index]


## Null when the data has no ranged weapon.
func ranged_weapon() -> WeaponDef:
	return weapons[ranged_index] if ranged_index >= 0 else null


## The weapon of the set not in use (shown on the SWAP button), or null if there is none.
func other_weapon() -> WeaponDef:
	if ranged_active:
		return melee_weapon()
	return ranged_weapon()


func can_swap() -> bool:
	return ranged_index >= 0 and melee_index != ranged_index


## Switches to the other weapon set. False when there is no other set.
func swap_set() -> bool:
	if not can_swap():
		return false
	ranged_active = not ranged_active
	return true


## Puts the weapon [param id] into its set and in hand; the one before goes in the bag. False if
## there is no such weapon.
func take(id: String) -> bool:
	for i: int in weapons.size():
		if weapons[i].id == id:
			_keep()
			weapon_index = i
			_keep()
			return true
	return false


## Puts the shield [param id] on the arm, like [method take].
func take_shield(id: String) -> bool:
	for i: int in shields.size():
		if shields[i].id == id:
			_keep()
			shield_index = i
			_keep()
			return true
	return false


## Puts on the armor [param id], like [method take].
func take_armor(id: String) -> bool:
	var a := _armor(id)
	if a == null:
		return false
	_keep()
	clothes[a.slot] = a
	_keep()
	return true


## The ragged clothes everybody starts in, where nothing else is worn.
func _put_on_rags() -> void:
	for id: String in (NOTHING["clothes"] as Dictionary).values():
		var a := _armor(id)
		if a != null:
			found.append(id)
			if not clothes.has(a.slot):
				clothes[a.slot] = a


static func _now(id: String) -> String:
	return str(RENAMED.get(id, id))


func _armor(id: String) -> ArmorDef:
	for a: ArmorDef in _armor_data:
		if a.id == id:
			return a
	return null


## The hero of [param w] finds an item. It goes on by itself only if it replaces nothing, else in the bag: what is
## better is for the player to say (David, Dec 24). The first armor waits in the bag anyway while the tutorial has its lesson to give.
## False if there is no such item.
func find(w: GameWorld, id: String) -> bool:
	var place := place_of(id)
	if place == "":
		return false
	if items().has(id):
		return true
	var goes_on := worn(place) == "" and not (_armor(id) != null and not _is_rag(id) and w.tips.waits_for_gear())
	if goes_on:
		if not take(id) and not take_shield(id):
			take_armor(id)
		give_to(w)
		w.gear_changed = true
	else:
		found.append(id)
		w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, "%s: IN YOUR BAG" % str(item(id).get("display_name")).to_upper(), Actors.Gain.Kind.ARROWS))
	w.note("gear", ("found, on " if goes_on else "found, bag ") + id)
	w.save_wanted = true
	return true


# ------------------------------------------------------------------ the inventory

## Everything the hero has, worn or in the bag, oldest first.
func items() -> Array[String]:
	var out := found.duplicate()
	for place: String in PLACES:
		var id := worn(place)
		if id != "" and not out.has(id):
			out.append(id)
	return out


## What is in the bag: found, but not worn.
func bag() -> Array[String]:
	return items().filter(func(id: String) -> bool: return not is_worn(id))


## The item in [param place] (one of [constant PLACES]), or "".
func worn(place: String) -> String:
	match place:
		"Weapon":
			return melee_weapon().id if not melee_weapon().unarmed else ""
		"Shield":
			return shield().id if shield_equipped() else ""
		"Bow":
			return ranged_weapon().id if ranged_weapon() != null else ""
		"Quiver":
			return quiver().id if arrows_equipped() else ""
	return (clothes[place] as ArmorDef).id if clothes.has(place) else ""


## Place -> id of the armor there.
func clothes_ids() -> Dictionary:
	var out: Dictionary = {}
	for place: String in clothes:
		out[place] = worn(place)
	return out


## Slot -> the part that [param sex] wears there (see [method PaperDoll.dressed]).
func looks(sex: String) -> Dictionary:
	var out: Dictionary = {}
	for slot: String in ARMOR_SLOTS:
		if clothes.has(slot):
			out[slot] = str((clothes[slot] as ArmorDef).looks.get(sex, ""))
	return out


func is_worn(id: String) -> bool:
	return id != "" and worn(place_of(id)) == id


## Where the item goes ("" = no such item).
func place_of(id: String) -> String:
	for w: WeaponDef in weapons:
		if w.id == id and not w.unarmed:
			return "Bow" if w.ranged else "Weapon"
	for s: ShieldDef in shields:
		if s.id == id:
			return "Shield"
	for a: ArrowDef in arrows:
		if a.id == id:
			return "Quiver"
	var armor := _armor(id)
	return armor.slot if armor != null else ""


## The item's data: a [WeaponDef], [ShieldDef], [ArrowDef] or [ArmorDef] (null = no such item).
func item(id: String) -> RefCounted:
	var place := place_of(id)
	var all: Array = weapons if place in ["Weapon", "Bow"] else shields if place == "Shield" else arrows if place == "Quiver" else _armor_data
	for def: RefCounted in all:
		if str(def.get("id")) == id:
			return def
	return null


## What there is to know about an item: [what, how much, how good (null = no better or worse)] each.
func details(id: String) -> Array[Array]:
	var def := item(id)
	var place := place_of(id)
	var out: Array[Array] = [["Worn as", place, null]]
	if def is ArmorDef:
		out.append(["Defense", "+%d" % (def as ArmorDef).defense, float((def as ArmorDef).defense)])
	elif def is ShieldDef:
		out.append(["Arc", "%d degrees" % roundi((def as ShieldDef).arc_degrees), (def as ShieldDef).arc_degrees])
		if is_worn(id) and not melee_shield_free():
			out.append(["No hand free", "", null])
	elif def is ArrowDef:
		var a := def as ArrowDef
		out.append(["Damage", str(a.damage), float(a.damage)])
		if a.element != "none":
			out.append(["Element", a.element.capitalize(), null])
		if a.pierce > 0:
			out.append(["Pierces", str(a.pierce), float(a.pierce)])
	elif def is WeaponDef:
		var w := def as WeaponDef
		out.append(["Hands", "Both" if w.two_handed else "One", null])
		if w.magic:
			out.append(["Spells", str(w.spell_slots), float(w.spell_slots)])
			out.append(["Weight", "%.1f kg" % w.weight, -w.weight])
			return out
		if w.element != "none":
			out.append(["Element", w.element.capitalize(), null])
		out.append(["Range", "%.0f tiles" % (w.shot_range / GridPhysics.TILE), w.shot_range] if w.ranged else ["Reach", "x%.1f" % w.reach, w.reach])
		out.append(["Charge", "%d levels" % w.levels(), float(w.levels())])
	if def != null:
		out.append(["Weight", "%.1f kg" % float(def.get("weight")), -float(def.get("weight"))])
	return out


## An item held against what is worn in its place: [what, how much there, how much here, 1 better / -1 worse / 0] each.
## Empty if nothing is worn there, or it is that item.
func compare(id: String) -> Array[Array]:
	var other := worn(place_of(id))
	var out: Array[Array] = []
	if other == "" or other == id:
		return out
	var here := details(id).filter(func(row: Array) -> bool: return str(row[0]) != "Worn as")
	var there := details(other).filter(func(row: Array) -> bool: return str(row[0]) != "Worn as")
	var names: Array[String] = []
	for row: Array in there + here:
		if not names.has(str(row[0])):
			names.append(str(row[0]))
	# What both have comes first, weight last.
	names.erase("Weight")
	names.append("Weight")
	for what: String in names:
		var a: Array = _row(there, what)
		var b: Array = _row(here, what)
		var better := 0
		if a[2] != null or b[2] != null:
			better = int(signf(float(b[2] if b[2] != null else 0.0) - float(a[2] if a[2] != null else 0.0)))
		out.append([what, a[1], b[1], better])
	return out


static func _row(rows: Array, what: String) -> Array:
	for row: Array in rows:
		if str(row[0]) == what:
			return row
	return [what, "-", null]


## The bag's pockets, "" where one is empty. What is new in the bag goes in the first empty one.
func pocketed() -> Array[String]:
	var inside := bag()
	for i: int in pockets.size():
		if not inside.has(pockets[i]) or pockets.find(pockets[i]) < i:
			pockets[i] = ""
	for id: String in inside:
		if not pockets.has(id):
			var free := pockets.find("")
			if free >= 0:
				pockets[free] = id
			else:
				pockets.append(id)
	while not pockets.is_empty() and pockets.back() == "":
		pockets.pop_back()
	return pockets


## Puts an item in a pocket of the bag, from another one or off the hero of [param w]. It changes places with what is in there;
## what can't go where it came from goes in the first empty pocket. False if nothing changed.
func put_in(w: GameWorld, id: String, pocket: int) -> bool:
	if pocket < 0 or not items().has(id):
		return false
	var there := pocketed()[pocket] if pocket < pocketed().size() else ""
	if there == id:
		return false
	if is_worn(id):
		if there != "" and place_of(there) == place_of(id):
			return wear(w, there, true)
		if not wear(w, id, false):
			return false
	var from := pocketed().find(id)
	while pockets.size() <= pocket:
		pockets.append("")
	pockets[from] = pockets[pocket]
	pockets[pocket] = id
	w.save_wanted = true
	return true


## Equips [param id] from the bag, or puts it back there, for the hero of [param w]. False if they
## don't have it or it is that way already.
func wear(w: GameWorld, id: String, on: bool) -> bool:
	if not items().has(id) or is_worn(id) == on:
		return false
	_keep()
	var pocket := pocketed().find(id)
	var before := worn(place_of(id))
	match place_of(id):
		"Weapon":
			var empty := _unarmed()
			if not on and empty < 0:
				return false
			melee_index = weapons.find(item(id)) if on else empty
		"Shield":
			shield_index = shields.find(item(id)) if on else -1
		"Bow":
			ranged_index = weapons.find(item(id)) if on else -1
			ranged_active = ranged_active and on
		"Quiver":
			arrow_index = arrows.find(item(id)) if on else -1
		var place:
			if on:
				clothes[place] = _armor(id)
			else:
				clothes.erase(place)
	if pocket >= 0:
		# They change places.
		pockets[pocket] = before
	give_to(w)
	w.gear_changed = true
	w.note("gear", ("on " if on else "off ") + id)
	w.log_event("hero %s the %s" % ["equips" if on else "puts away", str(item(id).get("display_name"))])
	w.save_wanted = true
	return true


## What everything worn adds to the hero's defense.
func defense() -> float:
	var sum := 0.0
	for a: ArmorDef in clothes.values():
		sum += a.defense
	return sum


## Whether something for [param place] was found, worn or not.
func has_any(place: String) -> bool:
	return items().any(func(id: String) -> bool: return place_of(id) == place and not _is_rag(id))


## Whether they have a staff or a wand, in hand or in the bag.
func has_magic() -> bool:
	return items().any(func(id: String) -> bool: return item(id) is WeaponDef and (item(id) as WeaponDef).magic)


## The defense of what is worn in one place.
func defense_at(place: String) -> int:
	return (clothes[place] as ArmorDef).defense if clothes.has(place) else 0


## Whether they wear any armor.
func is_armored() -> bool:
	return clothes.values().any(func(a: ArmorDef) -> bool: return not _is_rag(a.id))


## What the lesson about the inventory is about: the newest thing in the bag that could take the place of what is worn, or
## armor for an empty place; "" = nothing yet. Rags are nothing to change into.
func to_try() -> String:
	var inside := bag()
	inside.reverse()
	for id: String in inside:
		if not _is_rag(id) and (worn(place_of(id)) != "" or _armor(id) != null):
			return id
	return ""


## The first piece of armor in the bag, or "".
func armor_in_bag() -> String:
	for id: String in bag():
		if _armor(id) != null and not _is_rag(id):
			return id
	return ""


## Clothes that protect from nothing.
func _is_rag(id: String) -> bool:
	var a := _armor(id)
	return a != null and a.defense == 0


## What is equipped is remembered as found.
func _keep() -> void:
	found = items()


## Index of the bare hands (-1: not in the data).
func _unarmed() -> int:
	for i: int in weapons.size():
		if weapons[i].unarmed:
			return i
	return -1


## Puts what is equipped in the hands of the hero of [param w], which drops any charge.
func give_to(w: GameWorld) -> void:
	w.gear = self
	w.weapon = weapon()
	w.shield = shield()
	w.quiver = quiver()
	w.shield_equipped = shield_equipped()
	w.arrows_equipped = arrows_equipped()
	w.gear_weight = weight()
	w.arrow_weight = arrow_weight()
	w.cancel_charge()


## Index of the first melee or ranged weapon (melee falls back to the first weapon).
func _first(ranged: bool) -> int:
	for i: int in weapons.size():
		if weapons[i].ranged == ranged:
			return i
	return -1 if ranged else 0


func shield() -> ShieldDef:
	return shields[maxi(0, shield_index)]


func shield_equipped() -> bool:
	return shield_index >= 0


func arrows_equipped() -> bool:
	return arrow_index >= 0


func quiver() -> ArrowDef:
	return arrows[maxi(0, arrow_index)]


## The left hand is free unless the weapon takes both hands.
func shield_free() -> bool:
	return not weapon().two_handed


## The melee set has a hand free for the shield (not with the longsword).
func melee_shield_free() -> bool:
	return not melee_weapon().two_handed


## What the hero carries weighs, in kg, without the arrows: both weapon sets, what they wear and
## what is in the bag.
func weight() -> float:
	var kg := melee_weapon().weight
	if melee_shield_free() and shield_equipped():
		kg += shield().weight
	if ranged_weapon() != null:
		kg += ranged_weapon().weight
	for a: ArmorDef in clothes.values():
		kg += a.weight
	for id: String in bag():
		if place_of(id) != "Quiver":
			kg += float(item(id).get("weight"))
	return kg


## What one arrow weighs, in kg (0 when none are carried).
func arrow_weight() -> float:
	return quiver().weight if ranged_weapon() != null and arrows_equipped() else 0.0


## What a slot holds, for the gear screen.
func slot_item(slot: String) -> String:
	match slot:
		"Right hand":
			return weapon().display_name + (" (both hands)" if weapon().two_handed else "")
		"Left hand":
			if not shield_free():
				return "(held by the %s)" % weapon().display_name
			return shield().display_name if shield_equipped() else "(empty)"
		"Quiver":
			return quiver().display_name if arrows_equipped() else "(empty)"
	if clothes.has(slot):
		var a := clothes[slot] as ArmorDef
		return "%s (+%d defense)" % [a.display_name, a.defense]
	return "(empty)"


## Switches the weapon in use to the next one of its kind (swords stay in the melee set).
func cycle_weapon(step: int) -> void:
	if ranged_active and ranged_index >= 0:
		cycle_ranged(step)
	else:
		cycle_melee(step)


func cycle_melee(step: int) -> void:
	melee_index = _cycle(melee_index, false, step)


func cycle_ranged(step: int) -> void:
	# Includes "none" (-1): an empty ranged set, so there is nothing to swap to.
	var kind: Array[int] = [-1]
	for i: int in weapons.size():
		if weapons[i].ranged:
			kind.append(i)
	ranged_index = kind[posmod(kind.find(ranged_index) + step, kind.size())]
	if ranged_index < 0:
		ranged_active = false


func _cycle(from: int, ranged: bool, step: int) -> int:
	var kind: Array[int] = []
	for i: int in weapons.size():
		if weapons[i].ranged == ranged:
			kind.append(i)
	var at := kind.find(from)
	if kind.is_empty() or at < 0:
		return from
	return kind[posmod(at + step, kind.size())]


func cycle_shield(step: int) -> void:
	shield_index = posmod(shield_index + 1 + step, shields.size() + 1) - 1


func cycle_arrows(step: int) -> void:
	arrow_index = posmod(arrow_index + 1 + step, arrows.size() + 1) - 1


## The equipped weapon's tweakable properties, in the order the gear screen lists them.
func weapon_props(target: WeaponDef = null) -> Array[String]:
	var w := target if target != null else weapon()
	if w.magic:
		return NO_PROPS
	if w.ranged:
		return ["arrow_speed", "momentum", "shot_range", "aim_cone", "charge_levels", "charge_time"]
	return ["element", "aoe_radius", "reach", "charge_levels", "charge_time"]


## Steps a weapon property up (+1) or down (-1), within sensible limits.
func adjust_weapon(prop: String, step: int, target: WeaponDef = null) -> void:
	var w := target if target != null else weapon()
	match prop:
		"element":
			w.element = _next_element(w.element, step)
		"aoe_radius":
			w.aoe_radius = clampf(w.aoe_radius + 8.0 * step, 16.0, 160.0)
		"reach":
			w.reach = clampf(snappedf(w.reach + 0.1 * step, 0.1), 0.5, 3.0)
		"charge_levels":
			var top := WeaponDef.RANGED_LEVELS if w.ranged else w.charged.size()
			w.charge_levels = clampi(w.charge_levels + step, mini(1, top), top)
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


func describe_weapon(prop: String, target: WeaponDef = null) -> String:
	var w := target if target != null else weapon()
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
	return {"found": items(), "pockets": pocketed().duplicate(), "clothes": clothes_ids(), "weapon": weapon().id, "melee": melee_weapon().id,
		"ranged": ranged_weapon().id if ranged_weapon() != null else "", "rangedActive": ranged_active,
		"shield": shield().id if shield_equipped() else "", "arrows": quiver().id if arrows_equipped() else "",
		"weapons": tweaks, "shields": shield_tweaks, "quivers": arrow_tweaks}


## Restores [method to_dict]'s output. Unknown ids are skipped, so old saves keep working.
func apply_dict(d: Dictionary) -> void:
	clothes.clear()
	var ids: Array = (d.get("clothes", {}) as Dictionary).values()
	# Games from before there were more places than one for armor.
	ids.append(d.get("body", ""))
	for id: Variant in ids:
		var a := _armor(_now(str(id)))
		if a != null:
			clothes[a.slot] = a
	found.clear()
	# Games from before the ragged clothes were things of their own: everybody had them.
	if d.has("rags") or not d.has("clothes"):
		_put_on_rags()
	pockets.assign((d.get("pockets", []) as Array).map(func(id: Variant) -> String: return _now(str(id))))
	for id: Variant in d.get("found", []):
		if place_of(_now(str(id))) != "":
			found.append(_now(str(id)))
	var tweaks: Dictionary = d.get("weapons", {})
	for i: int in weapons.size():
		var w := weapons[i]
		# Saves from before weapon sets only name the weapon in use.
		if w.id == str(d.get("weapon", "")):
			weapon_index = i
		if w.id == str(d.get("melee", "")) and not w.ranged:
			melee_index = i
		if w.id == str(d.get("ranged", "")) and w.ranged:
			ranged_index = i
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
	if str(d.get("ranged", "-")) == "":
		ranged_index = -1
	if d.has("rangedActive"):
		ranged_active = bool(d["rangedActive"]) and ranged_index >= 0
	if str(d.get("shield", "-")) == "":
		shield_index = -1
	if str(d.get("arrows", "-")) == "":
		arrow_index = -1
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
