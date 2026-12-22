class_name DungeonDef
extends RefCounted
## A zone type made of floors stacked downward (assets/content/dungeons.json): how deep it
## goes for a difficulty, how many stairs join its floors and how much harder it gets on the
## way down. [DungeonBuilder] makes the floors.

var id: String = ""
## What it looks like in a larger world: "hill" (a small hall in a hill, see [DungeonSite]) or
## "mountain" (a whole ground floor with several caves, see [MountainSite]) or "fort" ([FortSite]).
var shape: String = "hill"
## Mountains: fewest and most ways in, and how many enemies the ground floor holds (1 = TUNE
## "Enemy count").
var mouths: Vector2i = Vector2i(1, 1)
var ground_enemies: float = 0.0
## What forts are made of (from fort.json, set by [method with_fort]).
var fort: FortDef = null
## Fewest and most floors for difficulty 1, 2, ...
var difficulties: Array[Vector2i] = []
## Fewest and most stairs down from each floor.
var stairs: Vector2i = Vector2i(1, 1)
## What its stairs look like: `assets/sprites/stairs/<name>.json`, the flight going down
## (2 x 4 tiles) and beside it the flight going up.
var stairs_look: String = "worn"
## Cells per side of the floors below the ground floor.
var basement_size: int = 72
## Each floor down holds this share more enemies for its size.
var enemies_per_floor: float = 0.0
## How strongly each floor down favors enemies with more hit points.
var tough_per_floor: float = 0.0


## Returns all zone types, or an empty array if any is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[DungeonDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[DungeonDef] = []
	var entries: Array = d.get("zones", [])
	for item: Dictionary in entries:
		var z := DungeonDef.new()
		z.id = str(item.get("id", ""))
		var ranges: Array = item.get("difficulties", [])
		var valid := z.id != "" and not ranges.is_empty()
		for r: Array in ranges:
			z.difficulties.append(_range(r))
			valid = valid and z.difficulties[-1].x >= 1
		z.stairs = _range(item.get("stairs", [1, 1]))
		z.stairs_look = str(item.get("stairsLook", "worn"))
		z.shape = str(item.get("shape", "hill"))
		z.mouths = _range(item.get("mouths", [1, 1]))
		z.ground_enemies = float(item.get("groundEnemies", 0.0))
		valid = valid and ["hill", MountainSite.SHAPE, FortSite.SHAPE].has(z.shape) and z.mouths.x >= 1 and z.ground_enemies >= 0.0
		z.basement_size = int(item.get("basementSize", 72))
		z.enemies_per_floor = float(item.get("enemiesPerFloor", 0.0))
		z.tough_per_floor = float(item.get("toughPerFloor", 0.0))
		if not valid or z.stairs.x < 1 or z.basement_size < DungeonBuilder.MIN_BASEMENT or z.enemies_per_floor < 0.0 or z.tough_per_floor < 0.0:
			PixelAssets.last_error = "Dungeon '%s' is invalid" % z.id
			return []
		result.append(z)
	return result


## All of [param defs] that can be made: forts need [param fort_def].
static func with_fort(defs: Array[DungeonDef], fort_def: FortDef) -> Array[DungeonDef]:
	var out: Array[DungeonDef] = []
	for def: DungeonDef in defs:
		def.fort = fort_def
		if def.shape != FortSite.SHAPE or fort_def != null:
			out.append(def)
	return out


## How many floors a dungeon of [param difficulty] (1 = easiest) gets.
func floors_for(difficulty: int, rng: RandomNumberGenerator) -> int:
	var r := difficulties[clampi(difficulty, 1, difficulties.size()) - 1]
	return rng.randi_range(r.x, r.y)


## The same in a zone of a larger world, whose zones go from level 1 to [param levels].
func floors_in_zone(level: int, levels: int, rng: RandomNumberGenerator) -> int:
	return floors_for(ceili(float(level * difficulties.size()) / maxi(1, levels)), rng)


static func _range(pair: Array) -> Vector2i:
	if pair.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(pair[0]), maxi(int(pair[0]), int(pair[1])))
