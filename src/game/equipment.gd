class_name Equipment
extends RefCounted
## What the hero has in each slot, picked from the data's variants and tweakable for testing
## (the gear screen). Holds its own copies, so tweaks never change the loaded data.
##
## Any two weapons, two of a kind too (David, Jan 1): swords, a bow, a staff or a wand. One is in hand; the SWAP button
## above ATK switches. The shield goes along and is used with whichever leaves a hand free, the quiver with a bow.

## Every slot, in the order the gear screen lists them. 
const SLOTS: Array[String] = ["Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots", "Right hand", "Left hand", "Quiver"]
## Where armor is worn, a piece in each (the slot in armors.json; David, Dec 24).
const ARMOR_SLOTS: Array[String] = ["Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots"]
## What [method kind_of] calls every weapon, and where the two are.
const WEAPON := "Weapon"
const WEAPON_PLACES: Array[String] = ["Weapon 1", "Weapon 2"]
## Where the inventory's items go: one in each.
const PLACES: Array[String] = ["Weapon 1", "Weapon 2", "Shield", "Quiver", "Helmet", "Amulet", "Coat", "Shirt", "Gloves", "Belt", "Leggings", "Boots"]
const NO_PROPS: Array[String] = []
const SHIELD_PROPS: Array[String] = ["arc_degrees", "bounce"]
const ARROW_PROPS: Array[String] = ["element", "aoe_radius", "pierce", "damage"]

## Nothing at all, as a new game starts ([method apply_dict]).
const NOTHING: Dictionary = {"hands": ["", ""], "second": false, "shield": "", "arrows": "",
	"clothes": {"Shirt": "ragged_shirt", "Leggings": "ragged_leggings"}, "found": ["ragged_shirt", "ragged_leggings"]}
## What it was called in games saved before.
const RENAMED: Dictionary = {"padded_coat": "padded_tunic"}
## How empty hands were saved when there was a place for a sword and one for a bow.
const OLD_BARE := "fists"

var weapons: Array[WeaponDef] = []
var shields: Array[ShieldDef] = []
var arrows: Array[ArrowDef] = []
## Which of [member weapons] are in the two places (-1: nothing there), and whether the second one is in hand.
var carried: Array[int] = [-1, -1]
var second_active: bool = false
## Ids of what the hero found, oldest first. What is equipped may be missing here (games saved before
## there was a bag, the gear screen), so ask [method items].
var found: Array[String] = []
## Which item is in which pocket of the bag; ask [method pocketed].
var pockets: Array[String] = []
## -1: nothing in that slot (no shield, no arrows in the quiver).
var shield_index: int = 0
var arrow_index: int = 0
## What they wear: place (one of [constant ARMOR_SLOTS]) -> [ArmorDef].
var clothes: Dictionary = {}
## What can be told about items, and what was told about the hero's own: id -> text. Each keeps the one it got (David, Jan 2).
var stories: ItemStories = null
var told: Dictionary = {}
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
	carried = [_first("melee"), _first("ranged")]
	second_active = false
	shield_index = 0
	arrow_index = 0


## The one in hand: a weapon, or the bare fists.
func weapon() -> WeaponDef:
	var w := weapon_at(in_use())
	return w if w != null else bare_hands()


## What is in the first (0) or second (1) place, or null.
func weapon_at(at: int) -> WeaponDef:
	return weapons[carried[at]] if carried[at] >= 0 else null


## Which place is in hand: 0 or 1.
func in_use() -> int:
	return int(second_active)


func bare_hands() -> WeaponDef:
	for w: WeaponDef in weapons:
		if w.unarmed:
			return w
	return weapons[0]


## What SWAP goes to (shown on its button), or null if there is nothing to swap to.
func other_weapon() -> WeaponDef:
	if not can_swap():
		return null
	var w := weapon_at(1 - in_use())
	return w if w != null else bare_hands()


## With two weapons, or with a single one that can run out of arrows or mana: that one swaps with the fists.
func can_swap() -> bool:
	var a := weapon_at(0)
	var b := weapon_at(1)
	if a != null and b != null:
		return true
	return _runs_dry(a) or _runs_dry(b)


static func _runs_dry(w: WeaponDef) -> bool:
	return w != null and (w.ranged or w.magic)


## Switches to the other weapon. False when there is none.
func swap_set() -> bool:
	if not can_swap():
		return false
	second_active = not second_active
	return true


## Nobody stands there with bare hands and a sword that SWAP doesn't offer.
func _settle() -> void:
	if weapon_at(in_use()) == null and weapon_at(1 - in_use()) != null and not can_swap():
		second_active = not second_active


func has_two_weapons() -> bool:
	return carried[0] >= 0 and carried[1] >= 0


## Whether one of the two is a bow.
func has_bow() -> bool:
	return WEAPON_PLACES.any(func(place: String) -> bool: return item(worn(place)) != null and (item(worn(place)) as WeaponDef).ranged)


## The staff or wand they carry, the one in hand first, or null.
func magic_weapon() -> WeaponDef:
	for at: int in [in_use(), 1 - in_use()]:
		var w := weapon_at(at)
		if w != null and w.magic:
			return w
	return null


## The newest staff or wand in the bag, or "".
func magic_in_bag() -> String:
	var inside := bag()
	inside.reverse()
	for id: String in inside:
		if item(id) is WeaponDef and (item(id) as WeaponDef).magic:
			return id
	return ""


## "melee", "ranged" or "magic".
static func fights_as(w: WeaponDef) -> String:
	return "ranged" if w.ranged else "magic" if w.magic else "melee"


## The place for weapon number [param i]: where it is, else the empty hand, the empty place, the one of its kind, the one in hand.
func _place_for(i: int) -> int:
	if carried.has(i):
		return carried.find(i)
	var order: Array[int] = [in_use(), 1 - in_use()]
	for at: int in order:
		if carried[at] < 0:
			return at
	for at: int in order:
		if fights_as(weapon_at(at)) == fights_as(weapons[i]):
			return at
	return in_use()


func _index_of(id: String) -> int:
	for i: int in weapons.size():
		if weapons[i].id == id and not weapons[i].unarmed:
			return i
	return -1


## Puts the weapon [param id] in its place and in hand; the one before goes in the bag. False if
## there is no such weapon.
func take(id: String) -> bool:
	var i := _index_of(id)
	if i < 0:
		return false
	_keep()
	var at := _place_for(i)
	carried[at] = i
	second_active = at == 1
	_keep()
	return true


## Exactly these two, the second one in hand or not ("" = nothing in that place).
func carry(first: String, other: String = "", second: bool = false) -> void:
	_keep()
	carried = [_index_of(first), _index_of(other) if other != first else -1]
	second_active = second
	_settle()
	_keep()


## The two change places; the one in hand stays there.
func trade_places(w: GameWorld) -> void:
	carried.reverse()
	second_active = not second_active
	_settle()
	give_to(w)
	w.gear_changed = true
	_note_pair(w)
	w.save_wanted = true


## For the play log: what they fight with from now on.
func _note_pair(w: GameWorld) -> void:
	var ids: Array[String] = []
	for place: String in WEAPON_PLACES:
		ids.append(worn(place) if worn(place) != "" else "none")
	w.note("gear", "pair " + " ".join(ids))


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
		if kind_of(id) == WEAPON:
			# What is in hand stays there.
			carried[WEAPON_PLACES.find(place)] = _index_of(id)
			_settle()
			_keep()
		elif place == "Quiver":
			arrow_index = arrows.find(item(id))
			_keep()
		elif not take_shield(id):
			take_armor(id)
		give_to(w)
		w.gear_changed = true
	else:
		found.append(id)
		w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, "%s: IN YOUR BAG" % str(item(id).get("display_name")).to_upper(), Actors.Gain.Kind.ARROWS))
	_remember(w)
	w.note("gear", ("found, on " if goes_on else "found, bag ") + id)
	if goes_on and kind_of(id) == WEAPON:
		_note_pair(w)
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
	if WEAPON_PLACES.has(place):
		var w := weapon_at(WEAPON_PLACES.find(place))
		return w.id if w != null else ""
	match place:
		"Shield":
			return shield().id if shield_equipped() else ""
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


## Where the item is, or would go by itself ("" = no such item).
func place_of(id: String) -> String:
	var kind := kind_of(id)
	return WEAPON_PLACES[_place_for(_index_of(id))] if kind == WEAPON else kind


## What can change places with the item: [constant WEAPON], or the one place for its kind ("" = no such item).
func kind_of(id: String) -> String:
	if _index_of(id) >= 0:
		return WEAPON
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
	var place := kind_of(id)
	var all: Array = weapons if place == WEAPON else shields if place == "Shield" else arrows if place == "Quiver" else _armor_data
	for def: RefCounted in all:
		if str(def.get("id")) == id:
			return def
	return null


## What there is to know about an item: [what, how much, how good (null = no better or worse)] each.
func details(id: String) -> Array[Array]:
	var def := item(id)
	var out: Array[Array] = [["Worn as", kind_of(id), null]]
	if def is ArmorDef:
		out.append(["Defense", "+%d" % (def as ArmorDef).defense, float((def as ArmorDef).defense)])
	elif def is ShieldDef:
		out.append(["Arc", "%d degrees" % roundi((def as ShieldDef).arc_degrees), (def as ShieldDef).arc_degrees])
		var with := shield_goes_with()
		if is_worn(id) and with.is_empty():
			out.append(["No hand free", "", null])
		elif is_worn(id) and with.size() == 1 and has_two_weapons():
			out.append(["Only with", "", null])
			out.append([with[0].display_name, "", null])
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


## The place whose item [param id] is held against: where it would go, or, if that is free, the other weapon's.
func place_to_compare(id: String) -> String:
	var place := place_of(id)
	return WEAPON_PLACES[1 - WEAPON_PLACES.find(place)] if kind_of(id) == WEAPON and worn(place) == "" else place


## An item held against what is worn in [param place] ("" = [method place_to_compare]): [what, how much there, how much here,
## 1 better / -1 worse / 0] each. Empty if nothing is worn there, or it is that item.
func compare(id: String, place: String = "") -> Array[Array]:
	var other := worn(place if place != "" else place_to_compare(id))
	var out: Array[Array] = []
	if other == "" or other == id:
		return out
	var here := details(id).filter(func(row: Array) -> bool: return str(row[0]) != "Worn as")
	var there := details(other).filter(func(row: Array) -> bool: return str(row[0]) != "Worn as")
	# A bow's range is no better or worse than a sword's reach.
	var alike := kind_of(id) != WEAPON or fights_as(item(id) as WeaponDef) == fights_as(item(other) as WeaponDef)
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
		if (a[2] != null or b[2] != null) and (alike or (a[2] != null and b[2] != null)):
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
		if there != "" and kind_of(there) == kind_of(id):
			return wear(w, there, true, place_of(id))
		if not wear(w, id, false):
			return false
	var from := pocketed().find(id)
	while pockets.size() <= pocket:
		pockets.append("")
	pockets[from] = pockets[pocket]
	pockets[pocket] = id
	w.save_wanted = true
	return true


## Equips [param id] from the bag, or puts it back there, for the hero of [param w]. [param place]: which of the two a
## weapon goes in ("" = see [method place_of]). False if they don't have it or it is that way already.
func wear(w: GameWorld, id: String, on: bool, place: String = "") -> bool:
	if not items().has(id) or is_worn(id) == on:
		return false
	_keep()
	var pocket := pocketed().find(id)
	var kind := kind_of(id)
	var where := place if on and kind == WEAPON and WEAPON_PLACES.has(place) else place_of(id)
	var before := worn(where)
	match kind:
		WEAPON:
			var at := WEAPON_PLACES.find(where)
			carried[at] = _index_of(id) if on else -1
			if not on and at == in_use() and carried[1 - at] >= 0:
				second_active = not second_active
			_settle()
		"Shield":
			shield_index = shields.find(item(id)) if on else -1
		"Quiver":
			arrow_index = arrows.find(item(id)) if on else -1
		_:
			if on:
				clothes[kind] = _armor(id)
			else:
				clothes.erase(kind)
	if pocket >= 0:
		# They change places.
		pockets[pocket] = before
	give_to(w)
	w.gear_changed = true
	w.note("gear", ("on " if on else "off ") + id)
	if kind == WEAPON:
		_note_pair(w)
	w.log_event("hero %s the %s" % ["equips" if on else "puts away", str(item(id).get("display_name"))])
	w.save_wanted = true
	return true


## What everything worn adds to the hero's defense.
func defense() -> float:
	var sum := 0.0
	for a: ArmorDef in clothes.values():
		sum += a.defense
	return sum


## Whether something of a [param kind] ([method kind_of]) was found, worn or not.
func has_any(kind: String) -> bool:
	return items().any(func(id: String) -> bool: return kind_of(id) == kind and not _is_rag(id))


## Whether they have a bow, in hand or in the bag.
func owns_bow() -> bool:
	return items().any(func(id: String) -> bool: return item(id) is WeaponDef and (item(id) as WeaponDef).ranged)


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
	_remember(w)


## What is told about an item in the game of [param w], "" = nothing.
func story_of(w: GameWorld, id: String) -> String:
	return str(told[id]) if told.has(id) else stories.of(id, w.world_seed()) if stories != null else ""


func _remember(w: GameWorld) -> void:
	for id: String in items():
		if not told.has(id) and story_of(w, id) != "":
			told[id] = story_of(w, id)


## Index of the first weapon that fights that way ([method fights_as]), or -1.
func _first(way: String) -> int:
	for i: int in weapons.size():
		if fights_as(weapons[i]) == way and not weapons[i].unarmed:
			return i
	return -1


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


## Which of what they fight with leaves a hand for the shield, the fists too where they are in use or a swap away.
func shield_goes_with() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for w: WeaponDef in [weapon(), other_weapon()]:
		if w != null and not w.two_handed:
			out.append(w)
	return out


## What the hero carries weighs, in kg, without the arrows: both weapons, the shield, what they wear and
## what is in the bag.
func weight() -> float:
	var kg := 0.0
	for id: String in items():
		if kind_of(id) != "Quiver":
			kg += float(item(id).get("weight"))
	return kg


## What one arrow weighs, in kg (0 when none are carried).
func arrow_weight() -> float:
	return quiver().weight if has_bow() and arrows_equipped() else 0.0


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


## The gear screen: the next weapon (or none) in hand.
func cycle_weapon(step: int) -> void:
	cycle_place(in_use(), step)


## The next one in the first (0) or second (1) place, except what the other place has.
func cycle_place(at: int, step: int) -> void:
	var all: Array[int] = [-1]
	for i: int in weapons.size():
		if not weapons[i].unarmed and carried[1 - at] != i:
			all.append(i)
	carried[at] = all[posmod(all.find(carried[at]) + step, all.size())]
	_settle()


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
	return {"found": items(), "told": told.duplicate(), "pockets": pocketed().duplicate(), "clothes": clothes_ids(), "hands": WEAPON_PLACES.map(worn), "second": second_active,
		"shield": shield().id if shield_equipped() else "", "arrows": quiver().id if arrows_equipped() else "",
		"weapons": tweaks, "shields": shield_tweaks, "quivers": arrow_tweaks}


## The ids in the two places ("" = nothing) in [method to_dict]'s output, also from when there was one place for a
## sword or staff and one for a bow: those are the first and the second now.
static func hands_of(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.assign(d["hands"] if d.has("hands") else [d.get("melee", ""), d.get("ranged", "")])
	if out[0] == OLD_BARE:
		out[0] = ""
	return out


func _apply_hands(d: Dictionary) -> void:
	if d.has("hands") or d.has("melee"):
		var ids := hands_of(d)
		carried = [_index_of(ids[0]), _index_of(ids[1]) if ids[1] != ids[0] else -1]
		second_active = bool(d.get("second", d.get("rangedActive", false)))
	else:
		# Saves from before there were two only name the weapon in use.
		var i := _index_of(str(d.get("weapon", "")))
		if i >= 0:
			second_active = weapons[i].ranged
			carried[in_use()] = i
	_settle()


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
	told = (d.get("told", {}) as Dictionary).duplicate()
	# Games from before the ragged clothes were things of their own: everybody had them.
	if d.has("rags") or not d.has("clothes"):
		_put_on_rags()
	pockets.assign((d.get("pockets", []) as Array).map(func(id: Variant) -> String: return _now(str(id))))
	for id: Variant in d.get("found", []):
		if place_of(_now(str(id))) != "":
			found.append(_now(str(id)))
	var tweaks: Dictionary = d.get("weapons", {})
	_apply_hands(d)
	for w: WeaponDef in weapons:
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
