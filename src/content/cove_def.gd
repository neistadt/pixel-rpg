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
	var ground: String = ""
	var uneven: bool = false
	var foes: Array[Foe] = []


## How far the beach reaches from the wreck: along the shore, and inland (tiles).
var beach: Vector2 = Vector2(10.0, 8.0)
var wall: int = 5
## Going inland.
var way: Array[Piece] = []


## Null if [param d] is invalid.
static func parse(d: Dictionary) -> CoveDef:
	var c := CoveDef.new()
	c.beach = SceneryDef._pair(d.get("beach", []))
	c.wall = int(d.get("wall", c.wall))
	for entry: Dictionary in d.get("way", []):
		var p := Piece.new()
		p.id = str(entry.get("id", ""))
		p.length = int(entry.get("length", 0))
		p.width = int(entry.get("width", 0))
		p.ground = str(entry.get("ground", ""))
		p.uneven = bool(entry.get("uneven", false))
		for f: Dictionary in entry.get("foes", []):
			var foe := Foe.new()
			foe.enemy = str(f.get("enemy", ""))
			foe.at = SceneryDef._pair(f.get("at", []))
			p.foes.append(foe)
		if p.length < 1 or p.width < 1 or p.ground == "":
			return null
		c.way.append(p)
	return c if c.beach.x > 0.0 and c.beach.y > 0.0 and c.wall >= 3 and not c.way.is_empty() else null


## How long the whole way out is.
func way_length() -> int:
	var n := 0
	for p: Piece in way:
		n += p.length
	return n
