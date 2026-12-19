class_name PickupDef
extends RefCounted
## Something a beaten enemy can drop, defined as data (assets/content/pickups.json): a heart
## that heals or a bundle of arrows for the quiver.

var id: String = ""
var display_name: String = ""
var sprite_path: String = ""
## Hit points it gives back.
var heal: int = 0
## Arrows it puts in the quiver.
var arrows: int = 0
## How likely this kind is, relative to the others, when an enemy drops something.
var weight: float = 1.0


## Returns all pickups, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[PickupDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[PickupDef] = []
	var entries: Array = d.get("pickups", [])
	for item: Dictionary in entries:
		var p := PickupDef.new()
		p.id = str(item.get("id", ""))
		p.display_name = str(item.get("name", p.id))
		p.sprite_path = str(item.get("sprite", ""))
		p.heal = int(item.get("heal", 0))
		p.arrows = int(item.get("arrows", 0))
		p.weight = float(item.get("weight", 1.0))
		if p.id == "" or p.sprite_path == "" or p.weight <= 0.0 or p.heal < 0 or p.arrows < 0 or p.heal + p.arrows <= 0:
			PixelAssets.last_error = "Pickup '%s' is invalid" % p.id
			return []
		result.append(p)
	return result
