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
	## Which kind of country it is, and other kinds it can be instead: they have the same id.
	var look: String = ""
	var looks: Array[Piece] = []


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
	## Not ground but an outcrop of rock.
	var rock: bool = false
	## How far (tiles) it winds to and fro along the piece, for a brook or a path. Those of one piece wind alike.
	var wind: float = 0.0
	## It lies up to this far (tiles) from there, differently in every world.
	var roam: float = 0.0
	## Where they wait counts from its middle.
	var foes: Array[Foe] = []


## A kind of beach.
class Shore:
	extends RefCounted
	var id: String = ""
	## See [member CoveDef.beach].
	var beach: Vector2 = Vector2.ZERO
	var patches: Array[Patch] = []


## Something that lies here and there on the beach, clear of the wreck and the way out.
class Patch:
	extends RefCounted
	var count: int = 1
	## How far one reaches (tiles), along the shore and inland.
	var reach: Vector2 = Vector2.ONE
	var rock: bool = false
	var ground: String = ""
	var trees: String = ""
	var grown: float = 0.0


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
## The kinds of beach there are, and the one it has (null = bare sand).
var shores: Array[Shore] = []
var shore: Shore = null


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
		var p := _piece(entry)
		if p == null:
			return null
		for other: Dictionary in entry.get("looks", []):
			var q := _piece(other)
			if q == null or q.look == "":
				return null
			q.id = p.id
			q.open = p.open
			p.looks.append(q)
		c.way.append(p)
	for entry: Dictionary in d.get("shores", []):
		var shore_kind := Shore.new()
		shore_kind.id = str(entry.get("id", ""))
		shore_kind.beach = SceneryDef._pair(entry.get("beach", []))
		for f: Dictionary in entry.get("patches", []):
			var patch := Patch.new()
			patch.count = int(f.get("count", 1))
			patch.reach = SceneryDef._pair(f.get("reach", []))
			patch.rock = bool(f.get("rock", false))
			patch.ground = str(f.get("ground", ""))
			patch.trees = str(f.get("trees", ""))
			patch.grown = float(f.get("grown", 0.0))
			if patch.reach.x <= 0.0 or patch.reach.y <= 0.0 or patch.rock == (patch.ground != ""):
				return null
			shore_kind.patches.append(patch)
		if shore_kind.id == "" or shore_kind.beach.x <= 0.0 or shore_kind.beach.y <= 0.0:
			return null
		c.shores.append(shore_kind)
	return c if c.beach.x > 0.0 and c.beach.y > 0.0 and c.wall >= 3 and not c.way.is_empty() else null


static func _piece(entry: Dictionary) -> Piece:
	var p := Piece.new()
	p.id = str(entry.get("id", ""))
	p.look = str(entry.get("look", ""))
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
		spot.rock = bool(f.get("rock", false))
		spot.wind = float(f.get("wind", 0.0))
		spot.roam = float(f.get("roam", 0.0))
		if spot.id == "" or spot.rock == (spot.ground != "") or spot.reach.x <= 0.0 or spot.reach.y <= 0.0:
			return null
		p.spots.append(spot)
	return p if p.length >= 1 and p.width >= 1 and p.ground != "" else null


static func _foes(entry: Dictionary) -> Array[Foe]:
	var out: Array[Foe] = []
	for f: Dictionary in entry.get("foes", []):
		var foe := Foe.new()
		foe.enemy = str(f.get("enemy", ""))
		foe.at = SceneryDef._pair(f.get("at", []))
		out.append(foe)
	return out


## The one of a world (David, Dec 24: variety also in the starting area): [param pick] (any number) decides the kind of beach
## and of open country. [param only] = their names, "lake,rocky", instead (tests and pictures).
func varied(pick: int, only: String = "") -> CoveDef:
	var c := smaller(1.0)
	c.way.clear()
	var names := only.split(",")
	for k: int in way.size():
		var all: Array[Piece] = [way[k]]
		all.append_array(way[k].looks)
		var p := all[absi(hash([pick, k, "look"])) % all.size()]
		for other: Piece in all:
			if other.look != "" and names.has(other.look):
				p = other
		c.way.append(p)
	if not shores.is_empty():
		c.shore = shores[absi(hash([pick, "shore"])) % shores.size()]
		for other: Shore in shores:
			if names.has(other.id):
				c.shore = other
		c.beach = c.shore.beach
	return c


## What kind it is, for the log: "lake,rocky".
func kind() -> String:
	var out := PackedStringArray()
	for p: Piece in way:
		if p.look != "":
			out.append(p.look)
	if shore != null:
		out.append(shore.id)
	return ",".join(out)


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
	c.shores = shores
	c.shore = shore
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
		q.look = p.look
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
			spot.rock = s.rock
			spot.wind = s.wind
			spot.roam = s.roam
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
