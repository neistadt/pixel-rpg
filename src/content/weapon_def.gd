class_name WeaponDef
extends RefCounted
## A weapon defined as data (assets/content/weapons.json): its sprites and the moves it gives
## the hero. Reach and knockback are multiples of the TUNE attack range and knockback.

enum Kind { SWING, SPIN, SHOCKWAVE }

const KINDS: Dictionary = {"swing": Kind.SWING, "spin": Kind.SPIN, "shockwave": Kind.SHOCKWAVE}
## What a weapon's area attack is made of. "none" is a plain shockwave.
const ELEMENTS: Array[String] = ["none", "electric", "fire", "ice"]
const MAX_LEVELS := 3
## A ranged weapon's levels: 1 is a power shot, 2 bursts the arrows' element on impact.
const RANGED_LEVELS := 2


class Move:
	extends RefCounted
	var kind: int = 0
	## Swing width; a spin always covers all the way around. The basic swing uses TUNE's arc.
	var arc_degrees: float = 120.0
	var reach: float = 1.0
	var damage: int = 1
	var knockback: float = 1.0


var id: String = ""
var display_name: String = ""
## Points up; the hand holds [member grip].
var sprite_path: String = ""
var grip: Vector2i = Vector2i.ZERO
## Points up-right, for the diagonal directions.
var diagonal_sprite_path: String = ""
## Optional sprite for the SWAP button (otherwise the diagonal sprite, else the sprite).
var icon_path: String = ""
var diagonal_grip: Vector2i = Vector2i.ZERO
var swing: Move = Move.new()
## What a held attack releases at charge level 1, 2, 3...
var charged: Array[Move] = []
var dash_strike: Move = Move.new()
## Kilograms: the more the hero carries, the faster swimming tires them.
var weight: float = 0.0
## Recolors the sprites (palette letter -> color), so variants share art.
var palette_override: Dictionary = {}
## One of [constant ELEMENTS]. An element's area attack hits with extra effects, and a
## fully charged elemental weapon releases one even if its top move isn't a shockwave.
var element: String = "none"
## How far the area attack (shockwave) reaches, world px.
var aoe_radius: float = 64.0
## Seconds of holding per charge level.
var charge_time: float = 0.7
## How many of [member charged] this weapon can reach (some stop at 2).
var charge_levels: int = MAX_LEVELS
## Takes both hands, so no shield.
var two_handed: bool = false
## Multiplies every melee move's range (a longsword reaches farther).
var reach: float = 1.0
## Fires arrows from the quiver instead of swinging.
var ranged: bool = false
## Casts spells instead of swinging (a staff or a wand, see [Magic]), from this many slots.
var magic: bool = false
var spell_slots: int = 0
## Nothing in hand (Fists): weak punches that can't charge.
var unarmed: bool = false
## Ranged: arrow speed (world px/s), knockback multiplier, how far arrows fly (world px), and
## the cone around where you steer in which auto-aim locks onto an enemy.
var arrow_speed: float = 260.0
var momentum: float = 1.0
var shot_range: float = 180.0
var aim_cone: float = 60.0


## Charge levels this weapon can actually reach.
func levels() -> int:
	if unarmed:
		return 0
	return clampi(charge_levels, 0, RANGED_LEVELS if ranged else charged.size())


## A full copy, so a variant can be tweaked (gear screen) without touching the original.
func duplicate_def() -> WeaponDef:
	var w := WeaponDef.new()
	for prop: String in ["id", "display_name", "sprite_path", "grip", "diagonal_sprite_path", "icon_path", "diagonal_grip",
			"swing", "dash_strike", "element", "aoe_radius", "charge_time", "charge_levels", "two_handed", "reach",
			"ranged", "unarmed", "magic", "spell_slots", "arrow_speed", "momentum", "shot_range", "aim_cone", "weight"]:
		w.set(prop, get(prop))
	w.charged = charged.duplicate()
	w.palette_override = palette_override.duplicate()
	return w


## A plain weapon with only the basic swing, for when no weapon data is loaded.
static func basic() -> WeaponDef:
	var w := WeaponDef.new()
	w.id = "basic"
	return w


## Returns all weapons, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[WeaponDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[WeaponDef] = []
	var entries: Array = d.get("weapons", [])
	for item: Dictionary in entries:
		var w := WeaponDef.new()
		w.id = str(item.get("id", ""))
		w.display_name = str(item.get("name", w.id))
		w.sprite_path = str(item.get("sprite", ""))
		w.grip = _vec(item.get("grip", []))
		w.diagonal_sprite_path = str(item.get("diagonalSprite", ""))
		w.icon_path = str(item.get("icon", ""))
		w.diagonal_grip = _vec(item.get("diagonalGrip", []))
		w.weight = maxf(0.0, float(item.get("weight", 0.0)))
		w.palette_override = PixelAssets.parse_palette(item.get("palette", {}))
		w.element = str(item.get("element", "none"))
		w.aoe_radius = float(item.get("aoeRadius", 64.0))
		w.charge_time = float(item.get("chargeTime", 0.7))
		w.charge_levels = int(item.get("chargeLevels", MAX_LEVELS))
		w.two_handed = int(item.get("hands", 1)) == 2
		w.reach = float(item.get("reach", 1.0))
		w.ranged = str(item.get("type", "melee")) == "ranged"
		w.magic = str(item.get("type", "melee")) == "magic"
		w.spell_slots = clampi(int(item.get("spellSlots", 0)), 0, Magic.SLOTS)
		w.unarmed = str(item.get("type", "melee")) == "unarmed"
		w.arrow_speed = float(item.get("arrowSpeed", 260.0))
		w.momentum = float(item.get("momentum", 1.0))
		w.shot_range = float(item.get("range", 180.0))
		w.aim_cone = float(item.get("aimConeDegrees", 60.0))
		var valid := w.id != "" and ELEMENTS.has(w.element) and w.aoe_radius > 0.0 and w.charge_time > 0.0 and w.reach > 0.0
		if w.ranged and (w.arrow_speed <= 0.0 or w.shot_range <= 0.0):
			valid = false
		if w.magic and w.spell_slots < 1:
			valid = false
		var swing_data: Dictionary = item.get("swing", {})
		w.swing = _move(swing_data, "swing")
		var dash_data: Dictionary = item.get("dashStrike", {})
		w.dash_strike = _move(dash_data, "swing")
		var charged: Array = item.get("charged", [])
		for move_data: Dictionary in charged:
			var m := _move(move_data, str(move_data.get("kind", "")))
			if m == null:
				valid = false
				break
			w.charged.append(m)
		if w.swing == null or w.dash_strike == null:
			valid = false
		if not valid:
			PixelAssets.last_error = "Weapon '%s' is invalid" % w.id
			return []
		result.append(w)
	return result


static func find(weapons: Array[WeaponDef], weapon_id: String) -> WeaponDef:
	for w: WeaponDef in weapons:
		if w.id == weapon_id:
			return w
	return basic()


static func _move(d: Dictionary, kind_name: String) -> Move:
	if not KINDS.has(kind_name):
		return null
	var m := Move.new()
	m.kind = KINDS[kind_name]
	m.arc_degrees = float(d.get("arcDegrees", 120.0))
	m.reach = float(d.get("reach", 1.0))
	m.damage = int(d.get("damage", 1))
	m.knockback = float(d.get("knockback", 1.0))
	if m.damage < 1 or m.reach <= 0.0 or m.arc_degrees <= 0.0 or m.knockback < 0.0:
		return null
	return m


static func _vec(value: Variant) -> Vector2i:
	if typeof(value) != TYPE_ARRAY:
		return Vector2i.ZERO
	var a: Array = value
	if a.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(a[0]), int(a[1]))
