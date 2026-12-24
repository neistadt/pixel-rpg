class_name TownDef
extends RefCounted
## What the towns of the three peoples are made of (assets/content/towns.json, which explains itself).
## [TownSite] lays one out.


## A thing and where it stands (tiles).
class Item:
	extends RefCounted
	var prop: SceneryDef.PropDef
	var at: Vector2 = Vector2.ZERO


class People:
	extends RefCounted
	var id: String = ""
	## Kinds of house ([HomeDef]): the inn, one that may stand behind a shop ("" = none), the homes, and by
	## role the shops.
	var inn: String = ""
	var far: String = ""
	var homes: Array[String] = []
	var shops: Dictionary[String, String] = {}
	## Job ("street", "square", "near", "stones", "patches") -> ground id.
	var ground: Dictionary[String, String] = {}
	var wobble: float = 0.0
	var gap: int = 1
	## What lies in the middle of the square.
	var plaza: SceneryDef.PropDef = null
	var square: Array[Item] = []
	var site: Array[Item] = []
	## Role -> what stands beside the door.
	var doors: Dictionary = {}
	var gardens: int = 0
	var garden: Array[Item] = []
	## Indices into [member TerrainDef.trees].
	var trees: Array[int] = []
	var tree_count: int = 0
	var flowers: int = 0
	## Null: no wall around it.
	var wall_along: SceneryDef.PropDef = null
	var wall_up: SceneryDef.PropDef = null
	var wall_post: SceneryDef.PropDef = null


var size: Vector2i = Vector2i.ZERO
var peoples: Dictionary[String, People] = {}
var homes: HomeDef = null
var flowers: SceneryDef.PropDef = null
## Role ("town" too) -> its sign.
var signs: Dictionary[String, SceneryDef.PropDef] = {}


## Null if anything is invalid (see PixelAssets.last_error).
static func parse(text: String, scenery: SceneryDef, home_def: HomeDef, terrain: TerrainDef) -> TownDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var t := TownDef.new()
	t.homes = home_def
	t.size = Vector2i(_pair(d.get("size", [0, 0])))
	t.flowers = scenery.by_id("flowers")
	var wrong: Array[String] = []
	var towns: Dictionary = d.get("towns", {})
	for id: String in towns:
		var from: Dictionary = towns[id]
		var p := People.new()
		p.id = id
		p.inn = str(from.get("inn", ""))
		p.far = str(from.get("far", ""))
		p.homes.assign(from.get("homes", []))
		p.shops.assign(from.get("shops", {}))
		for kind: String in [p.inn] + p.homes + p.shops.values():
			if not home_def.kinds.has(kind):
				wrong.append(kind)
		p.ground.assign(from.get("ground", {}))
		for ground: String in p.ground.values():
			if terrain.ground_index(ground) < 0:
				wrong.append(ground)
		p.wobble = float(from.get("wobble", 0.0))
		p.gap = int(from.get("gap", 1))
		p.plaza = _prop(scenery, from.get("plaza", ""), wrong)
		p.square = _items(scenery, from.get("square", []), wrong)
		p.site = _items(scenery, from.get("site", []), wrong)
		p.garden = _items(scenery, from.get("garden", []), wrong)
		p.gardens = int(from.get("gardens", 0))
		var doors: Dictionary = from.get("doors", {})
		for role: String in doors:
			var beside: Array[SceneryDef.PropDef] = []
			for what: Variant in doors[role]:
				beside.append(_prop(scenery, what, wrong))
			p.doors[role] = beside
		for tree: Variant in from.get("trees", []):
			var index := -1
			for i: int in terrain.trees.size():
				if terrain.trees[i].id == str(tree):
					index = i
			if index < 0:
				wrong.append(str(tree))
			p.trees.append(index)
		p.tree_count = int(from.get("treeCount", 0))
		p.flowers = int(from.get("flowers", 0))
		if from.has("wall"):
			var wall: Dictionary = from["wall"]
			p.wall_along = _prop(scenery, wall.get("along", ""), wrong)
			p.wall_up = _prop(scenery, wall.get("up", ""), wrong)
			p.wall_post = _prop(scenery, wall.get("post", ""), wrong)
		for role: String in ["inn", "town"] + p.shops.keys():
			t.signs[role] = _prop(scenery, "town_sign_" + role, wrong)
		t.peoples[id] = p
	if t.peoples.is_empty() or t.size.x < 1 or not wrong.is_empty():
		PixelAssets.last_error = "Towns want unknown " + ", ".join(wrong)
		return null
	return t


static func _prop(scenery: SceneryDef, id: Variant, wrong: Array[String]) -> SceneryDef.PropDef:
	var prop := scenery.by_id(str(id))
	if prop == null:
		wrong.append(str(id))
	return prop


static func _items(scenery: SceneryDef, from: Array, wrong: Array[String]) -> Array[Item]:
	var out: Array[Item] = []
	for entry: Array in from:
		var item := Item.new()
		item.prop = _prop(scenery, entry[0], wrong)
		item.at = Vector2(float(entry[1]), float(entry[2]))
		out.append(item)
	return out


static func _pair(from: Array) -> Vector2:
	return Vector2(float(from[0]), float(from[1]))
