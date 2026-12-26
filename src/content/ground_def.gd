class_name GroundDef
extends RefCounted
## One outdoor ground type (a tile kind) defined as data (assets/content/terrain.json).
## The rules read its attributes, so new tile behaviors are new attributes here, not code
## spread around the world.

var id: String = ""
var display_name: String = ""
## Sprite variants (paths under assets/); the view picks one per tile.
var sprites: Array[String] = []
## Bodies can stand on it. Tiles you can't walk on are solid to movement.
var walkable: bool = true
## Walking speed multiplier while standing on it.
var speed: float = 1.0
## Share of a body's height it covers (tall grass, shallow water), drawn over the feet.
var hides: float = 0.0
## Water you wade through (ripples instead of blades over the feet).
var wade: bool = false
## Deep water: nobody walks on it, but the hero can hop in and swim (see [Swimming]).
var swim: bool = false
## Deep mud: walked into, but only swum through, slowly and tiring (see [Mud]).
var mire: bool = false
## How much hills pull you downhill on it: 0 = sure footing (most ground), 1 = the full
## TUNE "Hills pull downhill" (mud).
var slide: float = 0.0
## Arrows and slime balls stop at it. Only matters for tiles you can't walk on: deep water
## lets shots fly over, rock stops them.
var blocks_shots: bool = false
## Edge blending: where two ground types meet, the higher layer frays over the lower one
## (grass over dirt over sand over water). -1 = hard edge (rock, stairs, doors).
var layer: int = -1
## Pixels this ground overhangs a neighbor on a lower layer, or a cliff lip below it, as
## a thin ragged layer (grass a little; 0 = ends cleanly at the cell edge, like dirt).
var overhang: int = 0
## The sound of a footstep on it (id in assets/audio/sfx.json), "" = none.
var step: String = ""
## Index of the ground it is remembered as on the player's map: itself, unless "map" names another.
var on_map: int = 0


## Returns all ground types, or an empty array if any entry is invalid (see
## PixelAssets.last_error).
static func parse_all(entries: Array) -> Array[GroundDef]:
	var result: Array[GroundDef] = []
	for item: Dictionary in entries:
		var g := GroundDef.new()
		g.id = str(item.get("id", ""))
		g.display_name = str(item.get("name", g.id))
		var paths: Array = item.get("sprites", [])
		for p: Variant in paths:
			g.sprites.append(str(p))
		g.walkable = bool(item.get("walkable", true))
		g.speed = float(item.get("speed", 1.0))
		g.hides = float(item.get("hides", 0.0))
		g.wade = bool(item.get("wade", false))
		g.swim = bool(item.get("swim", false))
		g.mire = bool(item.get("mire", false))
		g.slide = float(item.get("slide", 0.0))
		g.blocks_shots = bool(item.get("blocksShots", false))
		g.layer = int(item.get("layer", -1))
		g.overhang = int(item.get("overhang", 0))
		g.step = str(item.get("step", ""))
		if g.id == "" or g.sprites.is_empty() or g.speed <= 0.0 or (g.swim and g.walkable) or g.hides < 0.0 or g.hides > 1.0 or g.overhang < 0 or g.overhang > 8:
			PixelAssets.last_error = "Ground '%s' is invalid" % g.id
			return []
		result.append(g)
	for i: int in result.size():
		var like := str((entries[i] as Dictionary).get("map", result[i].id))
		result[i].on_map = result.find_custom(func(o: GroundDef) -> bool: return o.id == like)
		if result[i].on_map < 0:
			PixelAssets.last_error = "Ground '%s' is on the map as '%s', which there is none of" % [result[i].id, like]
			return []
	return result
