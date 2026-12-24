class_name ArmorDef
extends RefCounted
## Something to wear, defined as data (assets/content/armors.json).

var id: String = ""
var display_name: String = ""
## One of [constant Equipment.ARMOR_SLOTS].
var slot: String = ""
## Its picture; the cloth letters of ramps.json take the color of the hero's clothes.
var icon_path: String = ""
## What it adds to the hero's defense, which is held against the strength of an attack (David, Dec 24: never health).
var defense: int = 0
## Kilograms: the more the hero carries, the faster swimming tires them.
var weight: float = 0.0
## Sex -> the part of characters/parts.json it is worn as.
var looks: Dictionary = {}


## Returns all armor, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[ArmorDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[ArmorDef] = []
	for item: Dictionary in d.get("armors", []):
		var a := ArmorDef.new()
		a.id = str(item.get("id", ""))
		a.display_name = str(item.get("name", a.id))
		a.slot = str(item.get("slot", ""))
		a.icon_path = str(item.get("icon", ""))
		a.defense = int(item.get("defense", 0))
		a.weight = float(item.get("weight", 0.0))
		a.looks = item.get("looks", {})
		if a.id == "" or a.icon_path == "" or not Equipment.ARMOR_SLOTS.has(a.slot) or a.defense < 0 or a.weight < 0.0:
			PixelAssets.last_error = "Armor '%s' is invalid" % a.id
			return []
		result.append(a)
	return result
