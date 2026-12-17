class_name WeaponDef
extends RefCounted
## A weapon defined as data (assets/content/weapons.json): its sprites and the moves it gives
## the hero. Reach and knockback are multiples of the TUNE attack range and knockback.

enum Kind { SWING, SPIN, SHOCKWAVE }

const KINDS: Dictionary = {"swing": Kind.SWING, "spin": Kind.SPIN, "shockwave": Kind.SHOCKWAVE}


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
var diagonal_grip: Vector2i = Vector2i.ZERO
var swing: Move = Move.new()
## What a held attack releases at charge level 1, 2, 3...
var charged: Array[Move] = []
var dash_strike: Move = Move.new()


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
		w.diagonal_grip = _vec(item.get("diagonalGrip", []))
		var valid := w.id != ""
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
