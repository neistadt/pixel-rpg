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
			var rows: Array[String] = []
			for row: Variant in from.get("rows", []):
				rows.append(str(row))
			if rows.is_empty() or rows.any(func(r: String) -> bool: return r.length() != rows[0].length()):
				PixelAssets.last_error = "Home '%s' has rows of different lengths" % kind
				return null
			var l := Layout.new()
			l.plan = FortPlan.from_rows(rows)
			l.plan.style = str(home.get("walls", ""))
			l.plan.face = str(home.get("face", ""))
			l.plan.face_left = int(home.get("faceLeft", 0))
			for item: Array in from.get("things", []):
				var piece: FortDef.Piece = h.pieces.get(str(item[0]), forts.pieces.get(str(item[0])))
				if piece == null:
					PixelAssets.last_error = "Home '%s' wants an unknown '%s'" % [kind, item[0]]
					return null
				var t := FortPlan.Thing.new()
				t.piece = piece
				t.at = Vector2i(int(item[1]), int(item[2]))
				l.plan.things.append(t)
			for at: Array in from.get("torches", []):
				l.plan.torches.append(Vector3i(int(at[0]), int(at[1]), 0))
			layouts.append(l)
		if layouts.is_empty():
			PixelAssets.last_error = "Home '%s' has no layouts" % kind
			return null
		h.kinds[kind] = layouts
	if h.kinds.is_empty():
		PixelAssets.last_error = "No homes"
		return null
	return h
