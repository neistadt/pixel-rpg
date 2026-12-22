class_name SceneryDef
extends RefCounted
## Things that stand or lie about in the world, and scenes made of them
## (assets/content/scenery.json). [Scenery] finds places for them.


class PropDef:
	extends RefCounted
	var id: String = ""
	var sprite_path: String = ""
	## Tiles it stands on and nobody walks through, from its lower left corner.
	var blocks: Array[Vector2i] = []
	## Its size in tiles, if it stands on any; without, it lies flat and is walked over.
	var size: Vector2i = Vector2i.ZERO


class Item:
	extends RefCounted
	var prop: PropDef
	## Its lower left corner, in tiles from the scene's.
	var at: Vector2 = Vector2.ZERO


class Scene:
	extends RefCounted
	var size: Vector2i = Vector2i.ONE
	## Where the hero is in it.
	var hero: Vector2i = Vector2i.ZERO
	## The ground it should be on.
	var ground: String = ""
	var items: Array[Item] = []


var props: Array[PropDef] = []
## Name -> [Scene].
var scenes: Dictionary = {}


## Null if anything is invalid (see PixelAssets.last_error).
static func parse(text: String) -> SceneryDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var s := SceneryDef.new()
	var by_id: Dictionary = {}
	for entry: Dictionary in d.get("props", []):
		var p := PropDef.new()
		p.id = str(entry.get("id", ""))
		p.sprite_path = str(entry.get("sprite", ""))
		var rows: Array = entry.get("blocks", [])
		for r: int in rows.size():
			var row := str(rows[r])
			p.size = Vector2i(maxi(p.size.x, row.length()), rows.size())
			for x: int in row.length():
				if row[x] == "#":
					p.blocks.append(Vector2i(x, rows.size() - 1 - r))
		if p.id == "" or p.sprite_path == "":
			PixelAssets.last_error = "Prop '%s' is invalid" % p.id
			return null
		by_id[p.id] = p
		s.props.append(p)
	var named: Dictionary = d.get("scenes", {})
	for id: String in named:
		var from: Dictionary = named[id]
		var scene := Scene.new()
		scene.size = Vector2i(_pair(from.get("size", [])))
		scene.hero = Vector2i(_pair(from.get("hero", [])))
		scene.ground = str(from.get("ground", ""))
		var valid := scene.size.x > 0 and scene.size.y > 0
		for entry: Dictionary in from.get("items", []):
			var item := Item.new()
			item.prop = by_id.get(str(entry.get("prop", "")))
			item.at = _pair(entry.get("at", []))
			valid = valid and item.prop != null
			scene.items.append(item)
		if not valid:
			PixelAssets.last_error = "Scene '%s' is invalid" % id
			return null
		s.scenes[id] = scene
	return s


static func _pair(from: Array) -> Vector2:
	return Vector2(float(from[0]), float(from[1])) if from.size() == 2 else Vector2.ZERO
