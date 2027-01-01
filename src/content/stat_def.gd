class_name StatDef
extends RefCounted
## Something the hero's points can go into (assets/content/stats.json, see [HeroStats]).

var id: String = ""
var display_name: String = ""
var does: String = ""
## The heading it is under, and its picture.
var group: String = ""
var icon_path: String = ""
var shows: String = "{n}"
## What one point adds, and how many points it takes at most.
var each: float = 1.0
var most: int = 20


## Returns all stats, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[StatDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[StatDef] = []
	var entries: Array = d.get("stats", [])
	for item: Dictionary in entries:
		var s := StatDef.new()
		s.id = str(item.get("id", ""))
		s.display_name = str(item.get("name", s.id))
		s.does = str(item.get("does", ""))
		s.group = str(item.get("group", ""))
		s.icon_path = str(item.get("icon", ""))
		s.shows = str(item.get("shows", "{n}"))
		s.each = float(item.get("each", 0.0))
		s.most = int(item.get("most", 0))
		if s.id not in HeroStats.IDS or s.each <= 0.0 or s.most <= 0:
			PixelAssets.last_error = "Stat '%s' is invalid" % s.id
			return []
		result.append(s)
	return result
