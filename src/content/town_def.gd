class_name TownDef
extends RefCounted
## What the towns of the three peoples are made of (assets/content/towns.json, which explains itself).
## [TownSite] lays one out.


## A thing and where it stands (tiles).
class Item:
	extends RefCounted
	var prop: SceneryDef.PropDef
	var at: Vector2 = Vector2.ZERO


## Room for one house of a [Plan].
class Slot:
	extends RefCounted
	## "inn", "shop", "home", "any" or "far".
	var who: String = ""
	## Where it starts (-1: next to the one before) and which way it grows from there: 1 east, -1 west, 0 both.
	var x: int = -1
	var grows: int = 1
	var y: Vector2i = Vector2i.ZERO
	var top: int = 99
	var lane: float = 0.0
	## The path goes on from there to this x (-1: it ends).
	var along: float = -1.0


## Where the houses and streets of a town go.
class Plan:
	extends RefCounted
	var id: String = ""
	## "straight", "around" or "both".
	var north: String = ""
	var lanes: Array[PackedVector2Array] = []
	var slots: Array[Slot] = []


class People:
	extends RefCounted
	var id: String = ""
	## The ways its towns may be laid out.
	var plans: Array[Plan] = []
	## The ways its towns differ: each is all of this over again, with something of its own (none in those).
	var looks: Array[People] = []
	## What that way is called, for the log.
	var look: String = ""
	## Colors of the houses (RGBA32) -> what they are here.
	var colors: Dictionary[int, Color] = {}
	## How far the square reaches from its middle (tiles), and whether it has corners.
	var reach: Vector2 = Vector2.ZERO
	var is_box: bool = false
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
	var plans: Dictionary[String, Plan] = {}
	for from: Dictionary in d.get("plans", []):
		var plan := _plan(from)
		plans[plan.id] = plan
	var towns: Dictionary = d.get("towns", {})
	for id: String in towns:
		var shared: Dictionary = towns[id]
		var p := t._people(id, shared, scenery, terrain, wrong)
		for look: Dictionary in shared.get("looks", []):
			p.looks.append(t._people(id, _over(shared, look), scenery, terrain, wrong))
		for plan: String in shared.get("plans", []):
			if plans.has(plan):
				p.plans.append(plans[plan])
			else:
				wrong.append(plan)
		if p.plans.is_empty():
			wrong.append("plans of " + id)
		if p.looks.is_empty():
			wrong.append("looks of " + id)
		for role: String in ["inn", "town"] + p.shops.keys():
			t.signs[role] = _prop(scenery, "town_sign_" + role, wrong)
		t.peoples[id] = p
	if t.peoples.is_empty() or t.size.x < 1 or not wrong.is_empty():
		PixelAssets.last_error = "Towns want unknown " + ", ".join(wrong)
		return null
	return t


## [param shared] with what [param look] has instead. Grounds it doesn't name stay.
static func _over(shared: Dictionary, look: Dictionary) -> Dictionary:
	var out := shared.duplicate()
	out.merge(look, true)
	var ground: Dictionary = (shared.get("ground", {}) as Dictionary).duplicate()
	ground.merge(look.get("ground", {}) as Dictionary, true)
	out["ground"] = ground
	return out


func _people(id: String, from: Dictionary, scenery: SceneryDef, terrain: TerrainDef, wrong: Array[String]) -> People:
	var p := People.new()
	p.id = id
	p.look = str(from.get("look", ""))
	p.reach = _pair(from.get("reach", [0, 0]))
	p.is_box = bool(from.get("box", false))
	var ramps: Dictionary = from.get("ramps", {})
	var colors: Dictionary = from.get("colors", {})
	for ramp: String in colors:
		var usual: Array = ramps.get(ramp, [])
		var own: Array = colors[ramp]
		if usual.is_empty() or usual.size() != own.size():
			wrong.append("colors " + ramp)
			continue
		for i: int in usual.size():
			p.colors[Color(str(usual[i])).to_rgba32()] = Color(str(own[i]))
	p.inn = str(from.get("inn", ""))
	p.far = str(from.get("far", ""))
	p.homes.assign(from.get("homes", []))
	p.shops.assign(from.get("shops", {}))
	for kind: String in [p.inn] + p.homes + p.shops.values():
		if not homes.kinds.has(kind):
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
	if from.get("wall") != null:
		var wall: Dictionary = from["wall"]
		p.wall_along = _prop(scenery, wall.get("along", ""), wrong)
		p.wall_up = _prop(scenery, wall.get("up", ""), wrong)
		p.wall_post = _prop(scenery, wall.get("post", ""), wrong)
	return p


static func _plan(from: Dictionary) -> Plan:
	var p := Plan.new()
	p.id = str(from.get("id", ""))
	p.north = str(from.get("north", "straight"))
	for lane: Array in from.get("lanes", []):
		var points := PackedVector2Array()
		for point: Array in lane:
			points.append(_pair(point))
		p.lanes.append(points)
	for house: Dictionary in from.get("houses", []):
		var s := Slot.new()
		s.who = str(house.get("as", "any"))
		s.x = int(house.get("x", -1))
		s.grows = {"east": 1, "west": -1}.get(str(house.get("grow", "east")), 0)
		s.y = Vector2i(_pair(house["y"]))
		s.top = int(house.get("top", s.top))
		s.lane = float(house.get("lane", 0.0))
		s.along = float(house.get("along", s.along))
		p.slots.append(s)
	return p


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
