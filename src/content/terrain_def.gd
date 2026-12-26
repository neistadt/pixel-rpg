class_name TerrainDef
extends RefCounted
## Outdoor ground types and the outdoor generator's settings (assets/content/terrain.json).

## Roles the generator needs a ground type for (the JSON's generator.roles keys).
const ROLES: Array[String] = ["land", "beach", "shallow", "deep", "face", "top", "rampNS", "rampEW", "door", "crag", "cave"]

## Ground for open land: the first patch whose noise channel passes wins.
class Patch:
	extends RefCounted
	var ground: int = 0
	## Noise channel name; each name gets its own noise field.
	var noise: String = ""
	var above: float = 2.0
	var below: float = -2.0
	## Or this close to 0, on either side: strips that wind along.
	var near: float = 0.0
	## Its pattern is this much finer (above 1) or broader.
	var scale: float = 1.0

	func matches(value: float) -> bool:
		return value > above or value < below or absf(value) < near


var grounds: Array[GroundDef] = []
## What can grow on the land of a larger world.
var trees: Array[TreeDef] = []
## Height tiers (levels joined by cliffs and ramps).
var tiers: int = 4
## Hill size: lower is broader hills.
var height_frequency: float = 0.028
var octaves: int = 3
## Passes that clean up single-tile tier specks, so cliffs outline real shapes.
var smooth_passes: int = 2
## Depressions at least this deep (in tiers) below their rim fill with water.
var lake_depth: float = 0.12
## Share of the lowest land that is water too.
var lowland_water: float = 0.07
## Sand this many tiles around water on the same level.
var beach_width: int = 2
var patch_frequency: float = 0.09
var patches: Array[Patch] = []
## Role name -> index into [member grounds].
var roles: Dictionary = {}
## The mountain the dungeon sits in, seen from outside (generator.mountain): the rock face
## over the cave mouth (rows), the ledges going up (ground index per step) and how deep each
## ledge is, the rock faces between them (rows) and how far their edges wander (rows).
var mountain_foot_rows: int = 2
var mountain_face_rows: int = 2
var mountain_band_rows: int = 6
var mountain_wobble: int = 2
var mountain_arch_rock: int = 3
var mountain_ledges: PackedInt32Array = PackedInt32Array()


func role(name: String) -> int:
	return int(roles.get(name, 0))


func ground_index(id: String) -> int:
	for i: int in grounds.size():
		if grounds[i].id == id:
			return i
	return -1


## Ground id -> its index.
func ground_ids() -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for i: int in grounds.size():
		out[grounds[i].id] = i
	return out


func tree_index(id: String) -> int:
	for i: int in trees.size():
		if trees[i].id == id:
			return i
	return -1


## Null (and PixelAssets.last_error) if the data is invalid.
static func parse(text: String) -> TerrainDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var t := TerrainDef.new()
	t.grounds = GroundDef.parse_all(d.get("ground", []))
	if t.grounds.is_empty():
		return null
	var growing: Array = d.get("trees", [])
	t.trees = TreeDef.parse_all(growing)
	if t.trees.size() != growing.size():
		return null
	var g: Dictionary = d.get("generator", {})
	t.tiers = int(g.get("tiers", t.tiers))
	t.height_frequency = float(g.get("heightFrequency", t.height_frequency))
	t.octaves = int(g.get("octaves", t.octaves))
	t.smooth_passes = int(g.get("smoothPasses", t.smooth_passes))
	t.lake_depth = float(g.get("lakeDepth", t.lake_depth))
	t.lowland_water = float(g.get("lowlandWater", t.lowland_water))
	t.beach_width = int(g.get("beachWidth", t.beach_width))
	t.patch_frequency = float(g.get("patchFrequency", t.patch_frequency))
	var roles: Dictionary = g.get("roles", {})
	for r: String in ROLES:
		var i := t.ground_index(str(roles.get(r, "")))
		if i < 0:
			PixelAssets.last_error = "Terrain role '%s' names no ground type" % r
			return null
		t.roles[r] = i
	var patches: Array = g.get("patches", [])
	for item: Dictionary in patches:
		var p := Patch.new()
		p.ground = t.ground_index(str(item.get("ground", "")))
		p.noise = str(item.get("noise", ""))
		p.above = float(item.get("above", 2.0))
		p.below = float(item.get("below", -2.0))
		if p.ground < 0 or p.noise == "":
			PixelAssets.last_error = "Terrain patch for '%s' is invalid" % str(item.get("ground", ""))
			return null
		t.patches.append(p)
	var m: Dictionary = g.get("mountain", {})
	t.mountain_foot_rows = maxi(1, int(m.get("footRows", t.mountain_foot_rows)))
	t.mountain_face_rows = maxi(1, int(m.get("faceRows", t.mountain_face_rows)))
	t.mountain_band_rows = maxi(1, int(m.get("bandRows", t.mountain_band_rows)))
	t.mountain_wobble = maxi(0, int(m.get("wobble", t.mountain_wobble)))
	t.mountain_arch_rock = maxi(0, int(m.get("archRock", t.mountain_arch_rock)))
	var ledges: Array = m.get("ledges", [])
	for id: Variant in ledges:
		var i := t.ground_index(str(id))
		if i < 0:
			PixelAssets.last_error = "Mountain ledge '%s' names no ground type" % str(id)
			return null
		t.mountain_ledges.append(i)
	if t.tiers < 1 or t.tiers > 8:
		PixelAssets.last_error = "Terrain tiers must be 1 to 8"
		return null
	return t
