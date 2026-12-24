class_name KeyDef
extends RefCounted
## A key, defined as data (assets/content/keys.json, which explains the entries).

var id: String = ""
var display_name: String = ""
var icon_path: String = ""
## Where it was found, and what it opens ("" = not known); with words of the story in {}.
var from: String = ""
var opens: String = ""


## Returns all keys, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[KeyDef]:
	var result: Array[KeyDef] = []
	for item: Dictionary in PixelAssets.parse_json(text).get("keys", []):
		var k := KeyDef.new()
		k.id = str(item.get("id", ""))
		k.display_name = str(item.get("name", ""))
		k.icon_path = str(item.get("icon", ""))
		k.from = str(item.get("from", ""))
		k.opens = str(item.get("opens", ""))
		if k.id == "" or k.display_name == "" or k.icon_path == "" or k.from == "":
			PixelAssets.last_error = "Key '%s' is invalid" % k.id
			return []
		result.append(k)
	return result
