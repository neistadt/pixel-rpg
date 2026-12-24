class_name HomeDef
extends RefCounted
## The houses people live in (assets/content/homes.json): how each kind looks from outside, and the ways its
## rooms may be laid out and furnished. [HomeSite] puts one on the land.


## One way to live in it: [member FortPlan.things] are its furniture.
class Layout:
	extends RefCounted
	var plan: FortPlan


## Id -> [FortDef.Piece]: the furniture only homes have. They use that of forts as well.
var pieces: Dictionary = {}
## Kind of home -> Array[Layout].
var kinds: Dictionary = {}


## Null if anything is invalid (see PixelAssets.last_error). [param forts] has the furniture both share.
static func parse(text: String, forts: FortDef) -> HomeDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var h := HomeDef.new()
	for item: Dictionary in d.get("pieces", []):
		var p := FortDef.parse_piece(item)
		if p == null:
			return null
		h.pieces[p.id] = p
	var homes: Dictionary = d.get("homes", {})
	for kind: String in homes:
		var home: Dictionary = homes[kind]
		var layouts: Array[Layout] = []
		for from: Dictionary in home.get("layouts", []):
			var above: Dictionary = from.get("upper", {})
			var rows := _rows(from)
			var upper := _rows(above)
			if rows.is_empty() or (rows + upper).any(func(r: String) -> bool: return r.length() != rows[0].length()) or (not upper.is_empty() and upper.size() != rows.size()):
				PixelAssets.last_error = "Home '%s' has rows of different lengths" % kind
				return null
			var l := Layout.new()
			l.plan = FortPlan.from_rows(rows, upper, _cell(from.get("stairs", [0, 0])))
			l.plan.style = str(home.get("walls", ""))
			l.plan.face = str(home.get("face", ""))
			l.plan.face_left = int(home.get("faceLeft", 0))
			l.plan.face_hides = int(home.get("hides", l.plan.face_hides))
			if not h._furnish(l.plan, from, 0, forts) or not h._furnish(l.plan, above, 1, forts):
				PixelAssets.last_error = "Home '%s': %s" % [kind, PixelAssets.last_error]
				return null
			for item: Array in from.get("people", []):
				var lives := FortPlan.Dweller.new()
				lives.who = str(item[0])
				lives.at = Vector2i(int(item[1]), int(item[2]))
				lives.level = int(item[3])
				l.plan.people.append(lives)
			layouts.append(l)
		if layouts.is_empty():
			PixelAssets.last_error = "Home '%s' has no layouts" % kind
			return null
		h.kinds[kind] = layouts
	if h.kinds.is_empty():
		PixelAssets.last_error = "No homes"
		return null
	return h


static func _rows(from: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for row: Variant in from.get("rows", []):
		out.append(str(row))
	return out


static func _cell(from: Array) -> Vector2i:
	return Vector2i(int(from[0]), int(from[1]))


## Puts the things and torches of [param from] on storey [param level]. False if one of them isn't known.
func _furnish(plan: FortPlan, from: Dictionary, level: int, forts: FortDef) -> bool:
	for item: Array in from.get("things", []):
		var t := FortPlan.Thing.new()
		t.piece = pieces.get(str(item[0]), forts.pieces.get(str(item[0])))
		if t.piece == null:
			PixelAssets.last_error = "unknown thing '%s'" % item[0]
			return false
		t.at = Vector2i(int(item[1]), int(item[2]))
		t.level = level
		plan.things.append(t)
	for at: Array in from.get("torches", []):
		plan.torches.append(Vector3i(int(at[0]), int(at[1]), level))
	return true
