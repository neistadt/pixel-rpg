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
	## Ground ids: what it is mostly covered in ("" = the terrain's land) and what its
	## cliffs are made of ("" = the terrain's own faces and tops).
	var base: String = ""
	var cliff: String = ""
	## Ground for parts of it, as [member TerrainDef.patches] (empty = those).
	var patches: Array[LandPatch] = []
	## Above 0: not measured, but this share of all zones ([constant WorldPlanner.FORESTS] is the
	## usual one), taken from zones of the lands [member from].
	var share: float = 0.0
	var from: PackedStringArray = []
	## Null: nothing grows there.
	var trees: Trees = null


## Ground of its own where a noise channel is above or below a value.
class LandPatch:
	extends RefCounted
	var ground: String = ""
	var noise: String = ""
	var above: float = 2.0
	var below: float = -2.0
	var near: float = 0.0
	var scale: float = 1.0


## What grows on a land, and where.
class Trees:
	extends RefCounted
	## Chance per tile outside and inside the woods, which are where the patch noise "woods" is
	## above [member woods_from].
	var open: float = 0.0
	var dense: float = 0.0
	var woods_from: float = 0.0
	## Chance per tile of broken branches lying about.
	var branches: float = 0.0
	## Only on these grounds.
	var grounds: PackedStringArray = []
	## Tree ids and how common each is. Neighbors in the list are often found together.
	var ids: PackedStringArray = []
	var weights: PackedFloat32Array = []


## How the tiles you walk on are made from the plan (see [LandMaker]).
class Walk:
	extends RefCounted
	## Chance per chunk that broken branches lie across a narrow way, where it has one.
	var shut_ways: float = 0.0
	## Plan height -> cliff level, as points of a line going up.
	var levels: PackedVector2Array = []
	## Levels the hills stray up and down, in low land, hills and mountains.
	var rough_low: float = 0.0
	var rough_hill: float = 0.0
	var rough_mountain: float = 0.0
	## How often the hills go up and down (lower = broader).
	var hills: float = 0.02
	## Tiles that shores and borders stray from the plan.
	var wander: float = 0.0
	## Half a river's width in tiles: the smallest, how much it grows, the largest.
	var river_least: float = 1.0
	var river_growth: float = 0.0
	var river_most: float = 4.0
	## This many tiles from the bank a river is too deep to wade.
	var deep_from: float = 1.5
	var ocean_sand: float = 0.0
	var ocean_shallows: float = 0.0
	var lake_sand: float = 0.0
	var lake_shallows: float = 0.0
	var rises: float = 0.0


	func level(height: float) -> float:
		for k: int in range(1, levels.size()):
			if height <= levels[k].x or k == levels.size() - 1:
				return remap(height, levels[k - 1].x, levels[k].x, levels[k - 1].y, levels[k].y)
		return 0.0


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
	## No other feature is this close (cells).
	var room: int = 1


## A feature every world has, this far from the start (shares of the farthest walk).
class Required:
	extends RefCounted
	var feature: String = ""
	var nearest: float = 0.0
	var farthest: float = 1.0


## Lands shut off from all others by rock, but for a few passes.
class Borders:
	extends RefCounted
	## Land ids.
	var lands: PackedStringArray = []
	## Tiles the rock is thick on either side of the border, and strays from it.
	var rock: float = 2.0
	var wander: float = 4.0
	## Levels the rock stands above the land.
	var height: float = 1.0
	## Tiles a pass is wide, and the ground its trail is made of.
	var width: int = 6
	var trail: String = ""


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
var walk: Walk = null
var difficulty_levels: int = 1
var pocket_extra: int = 0
var lands: Array[Land] = []
var borders: Borders = Borders.new()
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
	w.walk = _parse_walk(d.get("walk", {}))
	if w.walk == null:
		return null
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
		l.base = str(item.get("base", ""))
		l.cliff = str(item.get("cliff", ""))
		for p: Dictionary in item.get("patches", []):
			var patch := LandPatch.new()
			patch.ground = str(p.get("ground", ""))
			patch.noise = str(p.get("noise", ""))
			patch.above = float(p.get("above", 2.0))
			patch.below = float(p.get("below", -2.0))
			patch.near = float(p.get("near", 0.0))
			patch.scale = float(p.get("scale", 1.0))
			l.patches.append(patch)
		l.share = float(item.get("share", 0.0))
		l.from = _strings(item.get("from", []))
		if item.has("trees"):
			l.trees = _parse_trees(item["trees"])
			if l.trees == null:
				return _bad("the trees of land '%s'" % l.id)
		var words: Dictionary = names.get(l.id, {})
		l.first = _strings(words.get("first", []))
		l.second = _strings(words.get("second", []))
		l.places = _strings(words.get("places", []))
		if l.id == "" or not MEASURES.has(l.measure) or l.first.is_empty() or l.second.is_empty() or l.places.is_empty():
			return _bad("land '%s' needs a known measure and name words" % l.id)
		w.lands.append(l)
	if w.lands.is_empty() or w.lands[-1].measure != "any" or w.lands[-1].share > 0.0:
		return _bad("the last land must fit any zone")
	if w.land_index(w.start_land) < 0:
		return _bad("unknown start land '%s'" % w.start_land)
	for l: Land in w.lands:
		for id: String in l.from:
			if w.land_index(id) < 0 or w.lands[w.land_index(id)].share > 0.0:
				return _bad("land '%s' can't be taken from '%s'" % [l.id, id])
	var closed: Dictionary = d.get("borders", {})
	w.borders.lands = _strings(closed.get("lands", []))
	w.borders.rock = float(closed.get("rock", w.borders.rock))
	w.borders.wander = float(closed.get("wander", w.borders.wander))
	w.borders.height = float(closed.get("height", w.borders.height))
	w.borders.width = int(closed.get("width", w.borders.width))
	w.borders.trail = str(closed.get("trail", ""))
	for id: String in w.borders.lands:
		if w.land_index(id) < 0:
			return _bad("borders name unknown land '%s'" % id)
	# The middle two tiles of a cell's side stay clear of rock, so the land can always be joined.
	if w.borders.rock < 2.0 or w.borders.rock + w.borders.wander > w.cell_tiles / 2 - 2 or w.borders.width < 2 or w.borders.width > w.cell_tiles / 2:
		return _bad("borders need rock 2 or more, room beside it, and a width that fits a cell")
	for item: Dictionary in d.get("features", []):
		var f := Feature.new()
		f.id = str(item.get("id", ""))
		f.name = str(item.get("name", f.id))
		f.per_zone = float(item.get("perZone", 0.0))
		f.lands = _strings(item.get("lands", []))
		f.likes = str(item.get("likes", ""))
		f.room = int(item.get("room", 1))
		for id: String in f.lands:
			if w.land_index(id) < 0:
				return _bad("feature '%s' wants unknown land '%s'" % [f.id, id])
		if f.id == "" or f.per_zone < 0.0 or f.room < 1 or not ["", "high", "low"].has(f.likes):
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


static func _parse_trees(d: Dictionary) -> Trees:
	var t := Trees.new()
	t.open = float(d.get("open", 0.0))
	t.dense = float(d.get("dense", 0.0))
	t.woods_from = float(d.get("woodsFrom", 0.0))
	t.branches = float(d.get("branches", 0.0))
	t.grounds = _strings(d.get("grounds", []))
	for entry: Array in d.get("mix", []):
		t.ids.append(str(entry[0]))
		t.weights.append(float(entry[1]))
		if t.weights[-1] <= 0.0:
			return null
	return t if not t.ids.is_empty() and t.open >= 0.0 and t.dense >= t.open else null


static func _parse_walk(d: Dictionary) -> Walk:
	var w := Walk.new()
	for point: Array in d.get("levels", []):
		w.levels.append(Vector2(float(point[0]), float(point[1])))
	var rough: Dictionary = d.get("rough", {})
	w.rough_low = float(rough.get("low", 0.0))
	w.rough_hill = float(rough.get("hill", 0.0))
	w.rough_mountain = float(rough.get("mountain", 0.0))
	w.hills = float(d.get("hills", w.hills))
	w.wander = float(d.get("wander", 0.0))
	w.deep_from = float(d.get("deepFrom", w.deep_from))
	w.rises = float(d.get("rises", 0.0))
	w.shut_ways = float(d.get("shutWays", 0.0))
	var river: Array = d.get("river", [])
	var shore: Array = d.get("shore", [])
	if w.levels.size() < 2 or river.size() != 3 or shore.size() != 4:
		_bad("walk needs levels, river and shore")
		return null
	w.river_least = float(river[0])
	w.river_growth = float(river[1])
	w.river_most = float(river[2])
	w.ocean_sand = float(shore[0])
	w.ocean_shallows = float(shore[1])
	w.lake_sand = float(shore[2])
	w.lake_shallows = float(shore[3])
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
