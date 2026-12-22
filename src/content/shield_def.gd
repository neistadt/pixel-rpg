class_name ShieldDef
extends RefCounted
## A shield defined as data (assets/content/shields.json).

var id: String = ""
var display_name: String = ""
var sprite_path: String = ""
## Kilograms: the more the hero carries, the faster swimming tires them.
var weight: float = 0.0
var palette_override: Dictionary = {}
## How wide the shield covers, centered on where you steer.
var arc_degrees: float = 120.0
## Bounciness of a block (0 = dead stop, 1 = perfectly elastic).
var bounce: float = 0.9


## Used when no shield data is loaded.
static func basic() -> ShieldDef:
	var s := ShieldDef.new()
	s.id = "basic"
	s.display_name = "Shield"
	return s


func duplicate_def() -> ShieldDef:
	var s := ShieldDef.new()
	for prop: String in ["id", "display_name", "sprite_path", "arc_degrees", "bounce", "weight"]:
		s.set(prop, get(prop))
	s.palette_override = palette_override.duplicate()
	return s


## Returns all shields, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[ShieldDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[ShieldDef] = []
	var entries: Array = d.get("shields", [])
	for item: Dictionary in entries:
		var s := ShieldDef.new()
		s.id = str(item.get("id", ""))
		s.display_name = str(item.get("name", s.id))
		s.sprite_path = str(item.get("sprite", ""))
		s.weight = maxf(0.0, float(item.get("weight", 0.0)))
		s.palette_override = PixelAssets.parse_palette(item.get("palette", {}))
		s.arc_degrees = float(item.get("blockArcDegrees", 120.0))
		s.bounce = float(item.get("bounce", 0.9))
		if s.id == "" or s.arc_degrees <= 0.0 or s.bounce < 0.0:
			PixelAssets.last_error = "Shield '%s' is invalid" % s.id
			return []
		result.append(s)
	return result
