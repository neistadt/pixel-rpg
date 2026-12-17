class_name EnemyDef
extends RefCounted
## An enemy type defined as data (assets/content/enemies.json). Palette overrides make
## recolored variants of one sprite.

enum Behavior { WANDER, CHARGE }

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
		e.behavior = Behavior.CHARGE if str(item.get("behavior", "wander")).to_lower() == "charge" else Behavior.WANDER
		e.charge_speed = float(item.get("chargeSpeed", 0.0))
		e.weight = int(item.get("weight", 1))
		e.mass = float(item.get("mass", 2.0))
		e.immovable = bool(item.get("immovable", false))
		e.radius = float(item.get("radius", 6.0))
		e.scale = int(item.get("scale", 1))
		var valid := e.hp > 0 and e.weight > 0 and (e.immovable or e.mass > 0.0) and e.radius > 0.0 and e.scale >= 1
		if e.behavior == Behavior.CHARGE and e.charge_speed <= 0.0:
			valid = false
		if not valid:
			PixelAssets.last_error = "Enemy '%s' is invalid" % e.id
			return []
		result.append(e)
	return result
