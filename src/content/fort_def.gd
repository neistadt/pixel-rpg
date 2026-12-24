class_name FortDef
extends RefCounted
## What forts are made of (assets/content/fort.json): how large they and their towers get,
## the furniture there is, and what goes into each kind of room. [FortPlan] lays them out.


## Something that stands in a fort. [member SceneryDef.PropDef.blocks] are the tiles it takes.
class Piece:
	extends SceneryDef.PropDef
	## Where it goes: "north", "side" or "wall" (against one), "middle" or "any".
	var place: String = "any"
	## Hangs on the wall behind it, so the floor under it stays free to walk on.
	var hangs: bool = false
	## How far (px) above the tiles it hangs over.
	var lift: int = 0
	## Light it gives (radius in px, 0 = none), and where its fire is, in px from its lower left.
	var glow: float = 0.0
	var fire: Vector2 = Vector2.ZERO
	## A bed: where the chin of whoever sleeps in it is, in px from its picture's upper left (zero = no bed).
	var pillow: Vector2i = Vector2i.ZERO

	## A fire to warm yourself at, not the flame of a candle.
	func is_hearth() -> bool:
		return glow >= 100.0


## [member piece] is put into a room between [member least] and [member most] times, if it fits.
class Want:
	extends RefCounted
	var pieces: Array[Piece] = []
	var least: int = 0
	var most: int = 0


## Tiles across and deep: the smallest and the largest fort.
var smallest: Vector2i = Vector2i.ZERO
var largest: Vector2i = Vector2i.ZERO
## Corner towers: tiles wide, tiles deep and storeys, each [fewest, most].
var tower_width: Vector2i = Vector2i.ZERO
var tower_depth: Vector2i = Vector2i.ZERO
var tower_storeys: Vector2i = Vector2i.ZERO
var gate_storeys: Vector2i = Vector2i.ZERO
## How likely a corner tower has a timber roof instead of a platform.
var timber_roofs: float = 0.0
## Id -> [Piece].
var pieces: Dictionary = {}
## Kind of room -> Array[Want], placed in that order.
var rooms: Dictionary = {}


## Null if anything is invalid (see PixelAssets.last_error).
static func parse(text: String) -> FortDef:
	var d: Dictionary = PixelAssets.parse_json(text)
	var f := FortDef.new()
	var sizes: Dictionary = d.get("size", {})
	f.smallest = _pair(sizes.get("smallest", []))
	f.largest = _pair(sizes.get("largest", []))
	var towers: Dictionary = d.get("towers", {})
	f.tower_width = _pair(towers.get("width", []))
	f.tower_depth = _pair(towers.get("depth", []))
	f.tower_storeys = _pair(towers.get("storeys", []))
	f.gate_storeys = _pair(towers.get("gateStoreys", []))
	f.timber_roofs = float(towers.get("timberRoofs", 0.0))
	if f.smallest.x < FortPlan.LEAST.x or f.smallest.y < FortPlan.LEAST.y or f.largest.x > FortPlan.MOST or f.largest.y > FortPlan.MOST or f.tower_width.x < 8 or f.tower_depth.x < 9 or f.tower_storeys.x < 2 or f.gate_storeys.x < 2:
		PixelAssets.last_error = "The sizes of forts are invalid"
		return null
	for item: Dictionary in d.get("pieces", []):
		var p := parse_piece(item)
		if p == null:
			return null
		f.pieces[p.id] = p
	var named: Dictionary = d.get("rooms", {})
	for kind: String in named:
		var wants: Array[Want] = []
		for item: Array in named[kind]:
			var w := Want.new()
			for id: String in str(item[0]).split("|"):
				if not f.pieces.has(id):
					PixelAssets.last_error = "Fort room '%s' wants an unknown '%s'" % [kind, id]
					return null
				w.pieces.append(f.pieces[id])
			w.least = int(item[1])
			w.most = int(item[2])
			wants.append(w)
		f.rooms[kind] = wants
	if not f.pieces.has("pillar"):
		PixelAssets.last_error = "Forts need a pillar"
		return null
	for kind: String in FortPlan.ROOMS:
		if not f.rooms.has(kind):
			PixelAssets.last_error = "Forts have no '%s'" % kind
			return null
	return f


## Null if [param item] is no valid piece.
static func parse_piece(item: Dictionary) -> Piece:
	var p := Piece.new()
	p.id = str(item.get("id", ""))
	p.sprite_path = str(item.get("sprite", ""))
	p.size = _pair(item.get("size", []))
	p.place = str(item.get("place", "any"))
	p.hangs = bool(item.get("hangs", false))
	p.lift = int(item.get("lift", 0))
	p.glow = float(item.get("glow", 0.0))
	p.fire = Vector2(_pair(item.get("fire", [0, 0])))
	p.pillow = _pair(item.get("pillow", [0, 0]))
	if p.id == "" or p.sprite_path == "" or p.size.x < 1 or p.size.y < 1:
		PixelAssets.last_error = "Piece '%s' is invalid" % p.id
		return null
	for y: int in p.size.y:
		for x: int in p.size.x:
			p.blocks.append(Vector2i(x, y))
	return p


static func _pair(from: Array) -> Vector2i:
	return Vector2i(int(from[0]), int(from[1])) if from.size() == 2 else Vector2i.ZERO
