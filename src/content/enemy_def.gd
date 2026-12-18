class_name EnemyDef
extends RefCounted
## An enemy type defined as data (assets/content/enemies.json). Palette overrides make
## recolored variants of one sprite.
##
## Besides how it moves ([member behavior]), an enemy can have any mix of traits, each
## optional and independent, so later random enemies can combine them:
## armor (immune to hits from the front), leap (jumps onto you, past the shield) and
## explode on death.

enum Behavior { WANDER, CHARGE, CHASE }


## Armored front: hits from within [member arc_degrees] of where it faces only push it.
## It turns toward the player at [member turn_speed] degrees a second, so a dash or a
## quick step gets you behind it.
class Armor:
	extends RefCounted
	var arc_degrees: float = 150.0
	var turn_speed: float = 120.0


## Jumps at the player once they are within [member jump_range]: crouches for
## [member windup] seconds, flies [member air_time] seconds to where the player stood at
## takeoff, and hurts whoever is under it on landing. The shield can't stop it; a dash can.
class Leap:
	extends RefCounted
	var jump_range: float = 80.0
	var windup: float = 0.5
	var air_time: float = 0.55
	var cooldown: float = 1.5
	var damage: int = 1
	## How close to the landing spot still gets hit (world px, added to both radii).
	var land_radius: float = 4.0


## On death it doesn't vanish: it swells for [member fuse] seconds (and can still be knocked
## around), then bursts, hurting the player and other enemies within [member blast_radius].
class Explode:
	extends RefCounted
	var fuse: float = 0.8
	var blast_radius: float = 28.0
	var damage: int = 1

var id: String = ""
var display_name: String = ""
var sprite_path: String = ""
var palette_override: Dictionary = {}
var hp: int = 1
var speed: float = 0.0
var behavior: Behavior = Behavior.WANDER
var charge_speed: float = 0.0
## Spawn weight: how often this enemy appears relative to others.
var weight: int = 1
## Physical mass for collisions. Ignored when [member immovable].
var mass: float = 2.0
## Never pushed by anything; the player rebounds off it instead.
var immovable: bool = false
## Collision radius in world px.
var radius: float = 6.0
## Whole-number sprite scale, so big enemies look big.
var scale: int = 1
## Optional traits (null when absent).
var armor: Armor = null
var leap: Leap = null
var explode: Explode = null


func inv_mass() -> float:
	return 0.0 if immovable else 1.0 / mass


## Returns all enemies, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[EnemyDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[EnemyDef] = []
	var entries: Array = d.get("enemies", [])
	for item: Dictionary in entries:
		var e := EnemyDef.new()
		e.id = str(item.get("id", ""))
		e.display_name = str(item.get("name", e.id))
		e.sprite_path = str(item.get("sprite", ""))
		e.palette_override = PixelAssets.parse_palette(item.get("palette", {}))
		e.hp = int(item.get("hp", 0))
		e.speed = float(item.get("speed", 0.0))
		e.behavior = _behavior(str(item.get("behavior", "wander")))
		e.charge_speed = float(item.get("chargeSpeed", 0.0))
		e.weight = int(item.get("weight", 1))
		e.mass = float(item.get("mass", 2.0))
		e.immovable = bool(item.get("immovable", false))
		e.radius = float(item.get("radius", 6.0))
		e.scale = int(item.get("scale", 1))
		_parse_traits(e, item)
		var valid := e.hp > 0 and e.weight > 0 and (e.immovable or e.mass > 0.0) and e.radius > 0.0 and e.scale >= 1
		if e.behavior == Behavior.CHARGE and e.charge_speed <= 0.0:
			valid = false
		if e.leap != null and (e.leap.jump_range <= 0.0 or e.leap.air_time <= 0.0):
			valid = false
		if e.explode != null and (e.explode.fuse < 0.0 or e.explode.blast_radius <= 0.0):
			valid = false
		if not valid:
			PixelAssets.last_error = "Enemy '%s' is invalid" % e.id
			return []
		result.append(e)
	return result


static func _behavior(name: String) -> Behavior:
	match name.to_lower():
		"charge":
			return Behavior.CHARGE
		"chase":
			return Behavior.CHASE
	return Behavior.WANDER


static func _parse_traits(e: EnemyDef, item: Dictionary) -> void:
	if item.has("armor"):
		var d: Dictionary = item["armor"]
		e.armor = Armor.new()
		e.armor.arc_degrees = float(d.get("arcDegrees", e.armor.arc_degrees))
		e.armor.turn_speed = float(d.get("turnSpeed", e.armor.turn_speed))
	if item.has("leap"):
		var d: Dictionary = item["leap"]
		e.leap = Leap.new()
		e.leap.jump_range = float(d.get("range", e.leap.jump_range))
		e.leap.windup = float(d.get("windup", e.leap.windup))
		e.leap.air_time = float(d.get("airTime", e.leap.air_time))
		e.leap.cooldown = float(d.get("cooldown", e.leap.cooldown))
		e.leap.damage = int(d.get("damage", e.leap.damage))
		e.leap.land_radius = float(d.get("landRadius", e.leap.land_radius))
	var on_death: Dictionary = item.get("onDeath", {})
	if on_death.has("explode"):
		var d: Dictionary = on_death["explode"]
		e.explode = Explode.new()
		e.explode.fuse = float(d.get("fuse", e.explode.fuse))
		e.explode.blast_radius = float(d.get("radius", e.explode.blast_radius))
		e.explode.damage = int(d.get("damage", e.explode.damage))
