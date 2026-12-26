class_name FoodDef
extends RefCounted
## Food or drink, defined as data (assets/content/foods.json, which explains the entries).

var id: String = ""
## Words in braces are picked for each town ([method TownTales.food_name]).
var name: String = ""
## What a town may be known for that this is ("brew"), or "".
var word: String = ""
## Roles of the shops that hand it out.
var by: Array[String] = []
var sprite_path: String = ""
var heal: int = 0
## Seconds the healing takes (0 = at once).
var over: float = 0.0
## Share of the full stamina bar it gives back.
var stamina: float = 0.0
var tipsy: float = 0.0
var sobers: bool = false
var give: Array[String] = []


## Returns all foods, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[FoodDef]:
	var result: Array[FoodDef] = []
	for item: Dictionary in PixelAssets.parse_json(text).get("foods", []):
		var f := FoodDef.new()
		f.id = str(item.get("id", ""))
		f.name = str(item.get("name", ""))
		f.word = str(item.get("word", ""))
		f.by.assign(item.get("by", []))
		f.sprite_path = str(item.get("sprite", ""))
		f.heal = int(item.get("heal", 0))
		f.over = float(item.get("over", 0.0))
		f.stamina = float(item.get("stamina", 0.0))
		f.tipsy = float(item.get("tipsy", 0.0))
		f.sobers = bool(item.get("sobers", false))
		f.give.assign(item.get("give", []))
		if f.id == "" or f.name == "" or f.sprite_path == "" or f.by.is_empty() or f.give.is_empty() or f.heal < 0 or f.over < 0.0:
			PixelAssets.last_error = "Food '%s' is invalid" % f.id
			return []
		result.append(f)
	return result


## What it does, a line for each thing.
func effects() -> PackedStringArray:
	var out: PackedStringArray = []
	if heal > 0:
		out.append("+%d health %s" % [heal, "over %d seconds" % roundi(over) if over > 0.0 else "at once"])
	var rest: PackedStringArray = []
	if stamina > 0.0:
		rest.append("full stamina" if stamina >= 1.0 else "+%d%% stamina" % roundi(stamina * 100.0))
	if sobers:
		rest.append("sobers up")
	if not rest.is_empty():
		out.append(", ".join(rest))
	if tipsy > 0.0:
		out.append("Too many: you sway")
	return out
