class_name CoveDef
extends RefCounted
## What the shut-in beach at the start of a larger world is made of ("cove" in
## assets/content/scenery.json). [Cove] finds a place for it.


## Someone who waits in a piece of the way out: along it, and off its middle (tiles).
class Foe:
	extends RefCounted
	var enemy: String = ""
	var at: Vector2 = Vector2.ZERO


## A piece of the way out.
class Piece:
	extends RefCounted
	var id: String = ""
	var length: int = 1
	var width: int = 1
	## Ground id, or several with commas between: in patches.
	var ground: String = ""
	## Ids of what grows there, with commas between.
	var trees: String = ""
	## Wide open country between two narrower pieces, with ragged edges. It may be made smaller where
	## there is no room for all of it.
	var open: bool = false
	## How far (tiles) the edge where it begins wanders to and fro; its sides are ragged then.
	var wander: float = 0.0
	## Part of its tiles something grows on.
	var grown: float = 0.09
	var foes: Array[Foe] = []
	## Places in it.
	var spots: Array[Spot] = []


## A place in an open piece: around [member at] (along the piece and off its middle, tiles).
class Spot:
	extends RefCounted
	var id: String = ""
	var at: Vector2 = Vector2.ZERO
	## How far it reaches from there, along and across.
	var reach: Vector2 = Vector2.ONE
	var ground: String = ""
	var trees: String = ""
	var grown: float = 0.09
	## Where they wait counts from its middle.
	var foes: Array[Foe] = []


## How far the beach reaches from the wreck: along the shore, and inland (tiles).
var beach: Vector2 = Vector2(10.0, 8.0)
var wall: int = 5
## How much farther it reaches where there is sea (tiles).
var sea: int = 0
## How far to one side of the middle the way out starts, where that fits (tiles).
var gate: int = 0
## Open beach in front of the way out: how far to both sides, and out from it (tiles).
var landing: Vector2 = Vector2.ZERO
## Going inland.
var way: Array[Piece] = []


## Rocks in the water where the cliffs run into the sea, to show that there is no way past them (null = none).
class Rocks:
	extends RefCounted
	## Prop ids: ones nobody walks through, low ones, and hardly more than pebbles.
	var boulders: PackedStringArray = []
	var rocks: PackedStringArray = []
	var pebbles: PackedStringArray = []
	## How far from where one can wade they go on into deep water (tiles), fewer and fewer.
	var reach: int = 3
	## Part of the tiles with something on them where one can wade.
	var thick: float = 0.6


var reef: Rocks = null


## Null if [param d] is invalid.
static func parse(d: Dictionary) -> CoveDef:
	var c := CoveDef.new()
	c.beach = SceneryDef._pair(d.get("beach", []))
	c.wall = int(d.get("wall", c.wall))
	c.gate = int(d.get("gate", 0))
	if d.has("landing"):
		c.landing = SceneryDef._pair(d["landing"])
	c.sea = int(d.get("sea", 0))
	if d.has("reef"):
		var from: Dictionary = d["reef"]
		c.reef = Rocks.new()
		c.reef.boulders = PackedStringArray(from.get("boulders", []))
		c.reef.rocks = PackedStringArray(from.get("rocks", []))
		c.reef.pebbles = PackedStringArray(from.get("pebbles", []))
		c.reef.reach = int(from.get("reach", c.reef.reach))
		c.reef.thick = float(from.get("thick", c.reef.thick))
	for entry: Dictionary in d.get("way", []):
		var p := Piece.new()
		p.id = str(entry.get("id", ""))
		p.length = int(entry.get("length", 0))
		p.width = int(entry.get("width", 0))
		p.ground = str(entry.get("ground", ""))
		p.trees = str(entry.get("trees", ""))
		p.open = bool(entry.get("open", false))
		p.wander = float(entry.get("wander", 0.0))
		p.grown = float(entry.get("grown", p.grown))
		p.foes = _foes(entry)
		for f: Dictionary in entry.get("spots", []):
			var spot := Spot.new()
			spot.id = str(f.get("id", ""))
			spot.at = SceneryDef._pair(f.get("at", []))
			spot.reach = SceneryDef._pair(f.get("reach", []))
			spot.ground = str(f.get("ground", ""))
			spot.trees = str(f.get("trees", ""))
			spot.grown = float(f.get("grown", spot.grown))
			spot.foes = _foes(f)
			if spot.id == "" or spot.ground == "" or spot.reach.x <= 0.0 or spot.reach.y <= 0.0:
				return null
			p.spots.append(spot)
		if p.length < 1 or p.width < 1 or p.ground == "":
			return null
		c.way.append(p)
	return c if c.beach.x > 0.0 and c.beach.y > 0.0 and c.wall >= 3 and not c.way.is_empty() else null


static func _foes(entry: Dictionary) -> Array[Foe]:
	var out: Array[Foe] = []
	for f: Dictionary in entry.get("foes", []):
		var foe := Foe.new()
		foe.enemy = str(f.get("enemy", ""))
		foe.at = SceneryDef._pair(f.get("at", []))
		out.append(foe)
	return out


## The same with less open country: [param part] of its length and width. The places in it move
## closer together but stay as big as they are.
func smaller(part: float) -> CoveDef:
	var c := CoveDef.new()
	c.beach = beach
	c.wall = wall
	c.gate = gate
	c.landing = landing
	c.sea = sea
	c.reef = reef
	for p: Piece in way:
		if not p.open:
			c.way.append(p)
			continue
		var q := Piece.new()
		q.id = p.id
		q.length = roundi(p.length * part)
		q.width = roundi(p.width * part)
		q.ground = p.ground
		q.trees = p.trees
		q.open = true
		q.grown = p.grown
		for f: Foe in p.foes:
			var foe := Foe.new()
			foe.enemy = f.enemy
			foe.at = f.at * part
			q.foes.append(foe)
		for s: Spot in p.spots:
			var spot := Spot.new()
			spot.id = s.id
			spot.at = s.at * part
			spot.reach = s.reach
			spot.ground = s.ground
			spot.trees = s.trees
			spot.grown = s.grown
			spot.foes = s.foes
			q.spots.append(spot)
		c.way.append(q)
	return c


## How long the whole way out is.
func way_length() -> int:
	var n := 0
	for p: Piece in way:
		n += p.length
	return n
