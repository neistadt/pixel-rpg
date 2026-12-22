class_name LandChunk
extends RefCounted
## One square piece of a larger world's land, [constant SIZE] tiles a side: made once by
## [LandMaker], then kept in storage ([LandStore]) so that it never changes again, also when
## a later version of the game makes land differently.
##
## Everything you can stand on in a chunk is joined inside that chunk, and so is each pair of
## neighbors that share a border you can cross. So the whole land can be walked, and no
## place in it is a trap.

const SIZE := 32
const CELLS := SIZE * SIZE
## Goes up when chunks are stored differently.
const FORMAT := 1

## [constant LandMaker.VERSION] of the maker that made it.
var version: int = 0
## Per cell (y * SIZE + x, y up), as in [DungeonMap]: ground index, level, solid, raised.
var ground: PackedByteArray = []
var tiers: PackedByteArray = []
var solid: PackedByteArray = []
var rise: PackedByteArray = []
## Smooth height in 1/32 levels.
var heights: PackedByteArray = []
## Not 0 for every cell the hero has seen.
var seen: PackedByteArray = []
## Something changed since it was last stored.
var changed: bool = false


func _init() -> void:
	ground.resize(CELLS)
	tiers.resize(CELLS)
	solid.resize(CELLS)
	rise.resize(CELLS)
	heights.resize(CELLS)
	seen.resize(CELLS)


## [param grounds] turns ground indexes into ids: stored chunks name their ground, so new
## ground types can be added to the data in any order.
func to_bytes(grounds: Array[GroundDef]) -> PackedByteArray:
	var ids: PackedStringArray = []
	var local: Dictionary = {}
	var named := PackedByteArray()
	named.resize(CELLS)
	for i: int in CELLS:
		var g := int(ground[i])
		if not local.has(g):
			local[g] = ids.size()
			ids.append(grounds[g].id)
		named[i] = int(local[g])
	var raw := PackedByteArray()
	for a: PackedByteArray in [named, tiers, solid, rise, heights, seen]:
		raw.append_array(a)
	return var_to_bytes([FORMAT, version, ids, raw.compress(FileAccess.COMPRESSION_ZSTD)])


## Null if [param bytes] isn't a stored chunk. Ground that is no longer in the data turns into
## plain land, or rock where you couldn't walk.
static func from_bytes(bytes: PackedByteArray, def: TerrainDef) -> LandChunk:
	if bytes.size() < 8:
		return null
	var parts: Variant = bytes_to_var(bytes)
	if not parts is Array or (parts as Array).size() != 4 or int((parts as Array)[0]) != FORMAT:
		return null
	var list: Array = parts
	var raw := (list[3] as PackedByteArray).decompress(CELLS * 6, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != CELLS * 6:
		return null
	var known := PackedInt32Array()
	for id: String in list[2] as PackedStringArray:
		known.append(def.ground_index(id))
	var c := LandChunk.new()
	c.version = int(list[1])
	for i: int in CELLS:
		var g := known[raw[i]]
		c.ground[i] = g if g >= 0 else def.role("land" if raw[CELLS * 2 + i] == 0 else "top")
	c.tiers = raw.slice(CELLS, CELLS * 2)
	c.solid = raw.slice(CELLS * 2, CELLS * 3)
	c.rise = raw.slice(CELLS * 3, CELLS * 4)
	c.heights = raw.slice(CELLS * 4, CELLS * 5)
	c.seen = raw.slice(CELLS * 5, CELLS * 6)
	return c


## The chunk that tile is in.
static func of_tile(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / SIZE), floori(float(tile.y) / SIZE))
