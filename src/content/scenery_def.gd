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
	## A blow breaks it ([Pots]); then it drops [member drops] at this chance (raised by how much the hero needs it).
	var breaks: bool = false
	var drops: String = ""
	var drop_chance: float = 0.0


class Item:
	extends RefCounted
	var prop: PropDef
	## Its lower left corner, in tiles from the scene's.
	var at: Vector2 = Vector2.ZERO


## A prop on dry sand near the hero, and beside it a pickup ([PickupDef]) that lies there until
## the hero has a weapon.
class Find:
	extends RefCounted
	var prop: PropDef
	var pickup: String = ""
	## The pickup, from the prop's lower left corner (tiles).
	var at: Vector2 = Vector2.ZERO
	## The room both take (tiles).
	var size: Vector2i = Vector2i.ONE


## Another ground around [member at] in a scene.
class Patch:
	extends RefCounted
	var ground: String = ""
	## Its middle, and how far it reaches from there (tiles).
	var at: Vector2 = Vector2.ZERO
	var reach: Vector2 = Vector2.ONE
	## Straight edges, not a ragged oval.
	var square: bool = false


## Somebody who waits in a scene.
class Foe:
	extends RefCounted
	var enemy: String = ""
	## Tiles from the scene's lower left corner.
	var at: Vector2 = Vector2.ZERO


class Scene:
	extends RefCounted
	var size: Vector2i = Vector2i.ONE
	## Where the hero is in it.
	var hero: Vector2i = Vector2i.ZERO
	## The lower left corner of the house, if one stands in it ([HomeDef]).
	var house: Vector2i = Vector2i.ZERO
	## How far the view reaches from the hero while they wake up (tiles): along the screen's long side and its
	## short one. The find and trees stay out of it, whichever way the phone is held.
	var view: Vector2 = Vector2.ZERO
	## The ground it should be on.
	var ground: String = ""
	var items: Array[Item] = []
	var patches: Array[Patch] = []
	var foes: Array[Foe] = []
	## Null: nothing.
	var find: Find = null


var props: Array[PropDef] = []
## Name -> [Scene].
var scenes: Dictionary = {}
## What shuts in the beach a new world starts on, or null.
var cove: CoveDef = null


func by_id(id: String) -> PropDef:
	for p: PropDef in props:
		if p.id == id:
			return p
	return null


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
		p.breaks = bool(entry.get("breaks", false))
		var drops: Dictionary = entry.get("drops", {})
		p.drops = str(drops.get("only", ""))
		p.drop_chance = float(drops.get("chance", 0.0))
		if p.id == "" or p.sprite_path == "" or (p.breaks and p.blocks.size() != 1):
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
		scene.house = Vector2i(_pair(from.get("house", [])))
		scene.view = _pair(from.get("view", []))
		var valid := scene.size.x > 0 and scene.size.y > 0
		for entry: Dictionary in from.get("items", []):
			var item := Item.new()
			item.prop = by_id.get(str(entry.get("prop", "")))
			item.at = _pair(entry.get("at", []))
			valid = valid and item.prop != null
			scene.items.append(item)
		for entry: Dictionary in from.get("patches", []):
			var patch := Patch.new()
			patch.ground = str(entry.get("ground", ""))
			patch.at = _pair(entry.get("at", []))
			patch.reach = _pair(entry.get("reach", []))
			patch.square = bool(entry.get("square", false))
			valid = valid and patch.ground != "" and patch.reach.x > 0.0 and patch.reach.y > 0.0
			scene.patches.append(patch)
		for entry: Dictionary in from.get("foes", []):
			var foe := Foe.new()
			foe.enemy = str(entry.get("enemy", ""))
			foe.at = _pair(entry.get("at", []))
			valid = valid and foe.enemy != ""
			scene.foes.append(foe)
		if from.has("find"):
			var d_find: Dictionary = from["find"]
			scene.find = Find.new()
			scene.find.prop = by_id.get(str(d_find.get("prop", "")))
			scene.find.pickup = str(d_find.get("pickup", ""))
			scene.find.at = _pair(d_find.get("at", []))
			scene.find.size = Vector2i(_pair(d_find.get("size", [])))
			valid = valid and scene.find.prop != null
		if not valid:
			PixelAssets.last_error = "Scene '%s' is invalid" % id
			return null
		s.scenes[id] = scene
	if d.has("cove"):
		s.cove = CoveDef.parse(d["cove"])
		if s.cove == null:
			PixelAssets.last_error = "The cove is invalid"
			return null
		var reef := s.cove.reef
		for id: String in reef.boulders + reef.rocks + reef.pebbles if reef != null else PackedStringArray():
			if s.prop(id) == null:
				PixelAssets.last_error = "The cove's reef has no prop '%s'" % id
				return null
	return s


func prop(id: String) -> PropDef:
	for p: PropDef in props:
		if p.id == id:
			return p
	return null


static func _pair(from: Array) -> Vector2:
	return Vector2(float(from[0]), float(from[1])) if from.size() == 2 else Vector2.ZERO
