class_name WorldDef
extends RefCounted
## What worlds are made of (assets/content/world.json): how heights turn into land, the
## kinds of zone, the features placed in them, the ones every world must have, and the words
## zones are named with. [WorldPlanner] makes a [WorldPlan] from it.

## What part of a zone a [Land] rule measures.
const MEASURES: Array[String] = ["mountain", "hill", "lake", "shore", "any"]


## A kind of zone.
class Land:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var color: Color = Color.WHITE
	## A zone is this land when at least [member at_least] of its cells are [member measure].
	var measure: String = "any"
	var at_least: float = 0.0
	var first: PackedStringArray = []
	var second: PackedStringArray = []
	var places: PackedStringArray = []


## Something placed in the world: a dungeon today; villages, towers, mines later.
class Feature:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	## Share of the zones that get one.
	var per_zone: float = 0.0
	## Land ids it may be in (empty = any).
	var lands: PackedStringArray = []
	## "high", "low" or "" (no preference) ground.
	var likes: String = ""


## A feature every world has, this far from the start (shares of the farthest walk).
class Required:
	extends RefCounted
	var feature: String = ""
	var nearest: float = 0.0
	var farthest: float = 1.0


## Tiles per side of one plan cell.
var cell_tiles: int = 16
var sea: float = 0.0
var hills: float = 0.0
var mountains: float = 0.0
## A dip this deep, and at least this many cells big, holds a lake.
var lake_depth: float = 0.0
var lake_cells: int = 1
## The largest lake, as a share of a typical zone's area.
var lake_share: float = 0.0
## How much higher the side across from an ocean lies.
var tilt: float = 0.0
## Rounds of running water shaping the land, how strongly each carves, and how much of a dip
## each fills in.
var erosion_rounds: int = 0
var erosion: float = 0.0
var silting: float = 0.0
## The world's edges shape the land (coast or mountains) this far in, as a share of its size.
var edge_share: float = 0.0
## Cells of impassable rock along a mountain edge.
var rim_cells: int = 1
var start_land: String = ""
var difficulty_levels: int = 1
var pocket_extra: int = 0
var lands: Array[Land] = []
var features: Array[Feature] = []
var required: Array[Required] = []


## The parsed world data, or null if it is invalid (see PixelAssets.last_error).
static func parse(text: String) -> WorldDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var w := WorldDef.new()
	w.cell_tiles = int(d.get("cellTiles", 0))
	var ground: Dictionary = d.get("ground", {})
	w.sea = float(ground.get("sea", 0.0))
	w.hills = float(ground.get("hills", 0.0))
	w.mountains = float(ground.get("mountains", 0.0))
	w.lake_depth = float(ground.get("lakeDepth", 0.0))
	w.lake_cells = int(ground.get("lakeCells", 1))
	w.lake_share = float(ground.get("lakeShare", 0.0))
	w.tilt = float(ground.get("tilt", 0.0))
	w.erosion_rounds = int(ground.get("erosionRounds", 0))
	w.erosion = float(ground.get("erosion", 0.0))
	w.silting = float(ground.get("silting", 0.0))
	w.edge_share = float(ground.get("edgeShare", 0.0))
	w.rim_cells = int(ground.get("rimCells", 1))
	w.start_land = str(d.get("startLand", ""))
	var difficulty: Dictionary = d.get("difficulty", {})
	w.difficulty_levels = int(difficulty.get("levels", 1))
	w.pocket_extra = int(difficulty.get("pocketExtra", 0))
	if w.cell_tiles < 1 or not (0.0 < w.sea and w.sea < w.hills and w.hills < w.mountains) or w.edge_share <= 0.0 or w.rim_cells < 1 or w.difficulty_levels < 1:
		return _bad("its sizes or heights are out of order")
	var names: Dictionary = d.get("names", {})
	for item: Dictionary in d.get("lands", []):
		var l := Land.new()
		l.id = str(item.get("id", ""))
		l.name = str(item.get("name", l.id))
		l.color = Color.html(str(item.get("color", "#ffffff")))
		l.measure = str(item.get("measure", ""))
		l.at_least = float(item.get("atLeast", 0.0))
		var words: Dictionary = names.get(l.id, {})
		l.first = _strings(words.get("first", []))
		l.second = _strings(words.get("second", []))
		l.places = _strings(words.get("places", []))
		if l.id == "" or not MEASURES.has(l.measure) or l.first.is_empty() or l.second.is_empty() or l.places.is_empty():
			return _bad("land '%s' needs a known measure and name words" % l.id)
		w.lands.append(l)
	if w.lands.is_empty() or w.lands[-1].measure != "any":
		return _bad("the last land must fit any zone")
	if w.land_index(w.start_land) < 0:
		return _bad("unknown start land '%s'" % w.start_land)
	for item: Dictionary in d.get("features", []):
		var f := Feature.new()
		f.id = str(item.get("id", ""))
		f.name = str(item.get("name", f.id))
		f.per_zone = float(item.get("perZone", 0.0))
		f.lands = _strings(item.get("lands", []))
		f.likes = str(item.get("likes", ""))
		for id: String in f.lands:
			if w.land_index(id) < 0:
				return _bad("feature '%s' wants unknown land '%s'" % [f.id, id])
		if f.id == "" or f.per_zone < 0.0 or not ["", "high", "low"].has(f.likes):
			return _bad("feature '%s' is invalid" % f.id)
		w.features.append(f)
	for item: Dictionary in d.get("required", []):
		var r := Required.new()
		r.feature = str(item.get("feature", ""))
		var span: Array = item.get("distance", [0.0, 1.0])
		if span.size() != 2 or w.feature(r.feature) == null:
			return _bad("required feature '%s' is unknown or has no distance" % r.feature)
		r.nearest = float(span[0])
		r.farthest = float(span[1])
		w.required.append(r)
	return w


## Where the land called [param id] is in [member lands] (-1 = no such land).
func land_index(id: String) -> int:
	for i: int in lands.size():
		if lands[i].id == id:
			return i
	return -1


func feature(id: String) -> Feature:
	for f: Feature in features:
		if f.id == id:
			return f
	return null


static func _strings(list: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for s: Variant in list:
		out.append(str(s))
	return out


static func _bad(why: String) -> WorldDef:
	PixelAssets.last_error = "World data is invalid: %s" % why
	return null
