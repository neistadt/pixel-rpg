class_name TreeDef
extends RefCounted
## Something that grows on the land of a larger world: a tree, a bush, a stump (the "trees" of
## assets/content/terrain.json). Where it grows and how much of it is up to each kind of land
## ([WorldDef.Trees]).

var id: String = ""
## Looks (paths under assets/); the view picks one per tree.
var sprites: Array[String] = []
## Its trunk stops arrows and shots, and its crown covers who is behind it.
var tall: bool = false
## Broken branches: they fill their whole tile, stop arrows, and only a blade clears them away ([Woods]).
var breakable: bool = false
## They lie across a narrow way ([method LandMaker._shut_ways]) instead of out in the open.
var across: bool = false


## Empty (and PixelAssets.last_error) if any entry is invalid.
static func parse_all(entries: Array) -> Array[TreeDef]:
	var result: Array[TreeDef] = []
	for item: Dictionary in entries:
		var t := TreeDef.new()
		t.id = str(item.get("id", ""))
		for path: Variant in item.get("sprites", []):
			t.sprites.append(str(path))
		t.tall = bool(item.get("tall", false))
		t.breakable = bool(item.get("breakable", false))
		t.across = bool(item.get("across", false))
		if t.id == "" or t.sprites.is_empty():
			PixelAssets.last_error = "Tree '%s' is invalid" % t.id
			return []
		result.append(t)
	return result
