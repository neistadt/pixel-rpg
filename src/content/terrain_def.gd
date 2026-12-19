class_name TerrainDef
extends RefCounted
## Outdoor ground types and the outdoor generator's settings (assets/content/terrain.json).

## Roles the generator needs a ground type for (the JSON's generator.roles keys).
const ROLES: Array[String] = ["land", "beach", "shallow", "deep", "face", "top", "rampNS", "rampEW", "door"]

## Ground for open land: the first patch whose noise channel passes wins.
class Patch:
	extends RefCounted
	var ground: int = 0
	## Noise channel name; each name gets its own noise field.
	var noise: String = ""
	var above: float = 2.0
	var below: float = -2.0

	func matches(value: float) -> bool:
		return value > above or value < below


var grounds: Array[GroundDef] = []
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


func role(name: String) -> int:
	return int(roles.get(name, 0))


func ground_index(id: String) -> int:
	for i: int in grounds.size():
		if grounds[i].id == id:
			return i
	return -1


## Null (and PixelAssets.last_error) if the data is invalid.
static func parse(text: String) -> TerrainDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var t := TerrainDef.new()
	t.grounds = GroundDef.parse_all(d.get("ground", []))
	if t.grounds.is_empty():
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
	if t.tiers < 1 or t.tiers > 8:
		PixelAssets.last_error = "Terrain tiers must be 1 to 8"
		return null
	return t
