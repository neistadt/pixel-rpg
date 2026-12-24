class_name ArrowDef
extends RefCounted
## Arrows for the quiver, defined as data (assets/content/arrows.json). The arrows carry the
## element and pierce; the bow that fires them sets speed, momentum and charge.

const SPRITE := "sprites/arrow.json"
## A bundle of them, for the inventory.
const ICON := "sprites/pickup_arrows.json"
const DIAGONAL_SPRITE := "sprites/arrow_diag.json"

var id: String = ""
var display_name: String = ""
## One of [constant WeaponDef.ELEMENTS]. Direct hits carry it; a fully drawn shot bursts.
var element: String = "none"
## How far a burst reaches, world px.
var aoe_radius: float = 40.0
## Enemies an arrow passes through before it stops.
var pierce: int = 0
var damage: int = 1
## Kilograms per arrow: the more the hero carries, the faster swimming tires them.
var weight: float = 0.0
var palette_override: Dictionary = {}


static func basic() -> ArrowDef:
	var a := ArrowDef.new()
	a.id = "arrows"
	a.display_name = "Arrows"
	return a


func duplicate_def() -> ArrowDef:
	var a := ArrowDef.new()
	for prop: String in ["id", "display_name", "element", "aoe_radius", "pierce", "damage", "weight"]:
		a.set(prop, get(prop))
	a.palette_override = palette_override.duplicate()
	return a


## Returns all arrows, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[ArrowDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[ArrowDef] = []
	var entries: Array = d.get("arrows", [])
	for item: Dictionary in entries:
		var a := ArrowDef.new()
		a.id = str(item.get("id", ""))
		a.display_name = str(item.get("name", a.id))
		a.element = str(item.get("element", "none"))
		a.aoe_radius = float(item.get("aoeRadius", 40.0))
		a.pierce = int(item.get("pierce", 0))
		a.damage = int(item.get("damage", 1))
		a.weight = maxf(0.0, float(item.get("weight", 0.0)))
		a.palette_override = PixelAssets.parse_palette(item.get("palette", {}))
		if a.id == "" or not WeaponDef.ELEMENTS.has(a.element) or a.aoe_radius <= 0.0 or a.pierce < 0 or a.damage < 1:
			PixelAssets.last_error = "Arrows '%s' are invalid" % a.id
			return []
		result.append(a)
	return result
