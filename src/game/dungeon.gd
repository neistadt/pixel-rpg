class_name DungeonMap
extends RefCounted
## Grid of solid (rock/wall) and open (floor) cells. Outside the grid counts as solid.

var width: int
var height: int
var start_x: int
var start_y: int
## The boss arena's floor in tiles (empty when the map has none), and its door: open
## floor cells in the arena wall that [member door_locked] closes.
var boss_room: Rect2i = Rect2i()
var door_cells: PackedInt32Array = PackedInt32Array()
var door_locked: bool = false
## Doors to the other area (the dungeon's way outdoors, the outdoors' cave back in): walking
## into one of these cells travels. [member arrival] is where you appear coming through it
## from the other side (world px).
var exit_cells: PackedInt32Array = PackedInt32Array()
var arrival: Vector2 = Vector2.ZERO
## Outdoor maps (see [Terrain]) carry ground types per cell and a height field; the
## dungeon has none of these.
var outdoor: bool = false
var grounds: Array[GroundDef] = []
## Index into [member grounds] per cell.
var ground: PackedByteArray = PackedByteArray()
## Height level per cell (0 = lowest); cliffs separate levels and ramps join them.
var tiers: PackedByteArray = PackedByteArray()
## Smooth height per cell, in tiers, for slopes within a level.
var heights: PackedFloat32Array = PackedFloat32Array()
## Hill pieces: 1 where land is raised a half step within its level, and 1 on the banks
## that slope up to it (see [method bank_slope]).
var rise: PackedByteArray = PackedByteArray()
var banks: PackedByteArray = PackedByteArray()
## Where the ocean's waves come in, two bytes per cell (see [method ShoreWaves.field]). Empty:
## no ocean beach on this map.
var shore: PackedByteArray = PackedByteArray()
## Spots along that beach (in cells), to find the nearest one quickly.
var shore_spots: PackedVector2Array = PackedVector2Array()
## How steep a bank is for walking and sliding (tiers per tile).
const BANK_SLOPE := 0.4
## Zones: parts of one world map with their own look, light and sight range (see
## [Overworld]). Later villages, castles and houses get their own.
const ZONE_OUTDOORS := 0
## The dungeon's ground floor; its floors further down follow (B1 is 2, B2 is 3, ...).
const ZONE_DUNGEON := 1
## Solid rock between the dungeon's lower floors, part of no place.
const ZONE_ROCK := 255
## Zone per cell (one world map holding several). Empty: the whole map is one zone, the
## dungeon, or the outdoors when it has ground types ([member tiers]).
var zone: PackedByteArray = PackedByteArray()


## One floor of a dungeon. All floors are on the same map: the ground floor in its real place,
## the ones below it as blocks of rows past everything else (see [DungeonBuilder]).
class Floor:
	extends RefCounted
	## 0 = ground floor, 1 = B1, ...
	var depth: int = 0
	## Its cells on the map, and where its corner really is: over (under) which cell of the
	## ground floor's level.
	var rect: Rect2i = Rect2i()
	var over: Vector2i = Vector2i.ZERO
	## How many enemies live here (1 = TUNE "Enemy count"), and how strongly spawns favor
	## tough ones.
	var enemies: float = 1.0
	var tough: float = 0.0


## The dungeon's floors, ground floor first (empty = just a ground floor), and the stairs
## joining them.
var floors: Array[Floor] = []
var stairs: Array[Stairwell] = []
## Rows of the map at ground level; the floors below come after them (0 = all of them).
var plan_rows: int = 0
## Where you appear inside the dungeon coming in from outdoors (world px, dev shortcut).
var inside_arrival: Vector2 = Vector2.ZERO
var _zone_floor: Dictionary = {}
## One world map: 1 on the dungeon's cells that the mountain covers when seen from outside
## (all but the floor just inside the cave mouth).
var roof: PackedByteArray = PackedByteArray()
## One world map: how the mountain looks from outside, where it covers the dungeon and
## around it (ground index and level per cell, [constant NO_COVER] where nothing covers).
## Empty when the world wasn't built from [Terrain] data.
var cover_ground: PackedByteArray = PackedByteArray()
var cover_tiers: PackedByteArray = PackedByteArray()
const NO_COVER := 255
## The outdoor ground data this map was made from (null for dungeons).
var terrain: TerrainDef = null
## Where in a larger world this map's cell (0, 0) is, in tiles (see [LandWindow]).
var origin: Vector2i = Vector2i.ZERO
## Larger world: not 0 for cells the hero had seen when this window was made, or when they
## were last in this dungeon (empty: nothing is kept).
var seen: PackedByteArray = PackedByteArray()
## What blocks sight, worked out ahead of time (see [method Sight.prepare]).
var sight_flight: PackedByteArray = PackedByteArray()
var sight_top: PackedByteArray = PackedByteArray()
## Open land: level -> the cells that rise at least that high and block sight (240 = yes, top
## row first).
var sight_blocks: Array[PackedByteArray] = []
## Outdoors: the cells that block sight from low enough, so nobody has to go over them all.
var sight_rocks: PackedInt32Array = PackedInt32Array()
## Part of a larger world (see [LandWindow]), with a dungeon's [DungeonSite] hall in each of
## [member halls] (its cells, walls included), and how it looks from above with their hills
## over them ([method Overworld.surface]; null without any).
var windowed: bool = false
var halls: Array[Rect2i] = []
var surface: DungeonMap = null
## Forts on it, and the storeys above their ground floor by [member DungeonSite.cell], the first
## one first ([method FortSite.raise]).
var forts: Array[FortSite] = []
var storeys: Dictionary = {}
## This is storey [member storey] of [member fort] (null and 0: the land itself).
var fort: FortSite = null
var storey: int = 0
## Things standing or lying about, back to front (their tiles are solid already).
var props: Array[Scenery.Prop] = []
## The shut-in beach the world starts on, if it is around here.
var cove: Cove = null
## The home of the hero's first neighbor, wherever it is in this world.
var home: Homestead = null
## The waypoints on it or beside it.
var waypoints: Array[WaypointSites.Site] = []
## The towns that reach into it.
var towns: Array[TownSite] = []
## Signposts along the roads.
var road_signs: Array[TownSite.Sign] = []
## Larger world: what grows on each cell (0 = nothing, else 1 + its index in
## [member TerrainDef.trees]) and which cells are under the crown of a tree. Laid by [Woods]; a
## tree's cell is solid, but only its trunk stops anyone ([method trunk_hits]).
var trees: PackedByteArray = PackedByteArray()
## Tile of the world -> what stands there and breaks at a blow ([Pots]).
var pots: Dictionary[Vector2i, Scenery.Prop] = {}
var crowns: PackedByteArray = PackedByteArray()
## Half a trunk (px). With the hero's radius it is more than half a cell: nobody as big as the
## hero gets their middle into a tree's cell.
const TRUNK := 4.0
## The bridges, per cell (empty: there are none): which way they lead, with [constant DECK_GAP] where a piece has fallen in and
## [constant DECK_WET] where there is water under them.
var decks: PackedByteArray = PackedByteArray()
const DECK_NS := 1
const DECK_EW := 2
const DECK_GAP := 4
const DECK_WET := 8
var _solid: PackedByteArray
var _floor_cells: PackedInt32Array = PackedInt32Array()
var _floor_cached: bool = false


func _init(w: int, h: int, solid: PackedByteArray, sx: int, sy: int) -> void:
	width = w
	height = h
	_solid = solid
	start_x = sx
	start_y = sy


func is_solid(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= width or ty >= height:
		return true
	var i := ty * width + tx
	return _solid[i] == 1 or (door_locked and door_cells.has(i))


## The bridge on that cell: 0 = none (see [member decks]).
func deck_at(tx: int, ty: int) -> int:
	if decks.is_empty() or tx < 0 or ty < 0 or tx >= width or ty >= height:
		return 0
	return decks[ty * width + tx]


## Are there planks (or stones) of a bridge on that cell?
func is_deck(tx: int, ty: int) -> bool:
	var deck := deck_at(tx, ty)
	return deck > 0 and deck & DECK_GAP == 0


## Water under a bridge, which one can swim through.
func is_under_deck(tx: int, ty: int) -> bool:
	return is_deck(tx, ty) and deck_at(tx, ty) & DECK_WET > 0


## Is the side of a bridge between two cells next to each other? Nobody walks through that (David, Jan 2): a bridge is
## walked onto at its ends. Where it has fallen in there is no side.
func has_rail(a: Vector2i, b: Vector2i) -> bool:
	if decks.is_empty():
		return false
	var way := DECK_EW if a.x == b.x else DECK_NS
	var one := deck_at(a.x, a.y)
	var other := deck_at(b.x, b.y)
	return (one & way > 0 and one & DECK_GAP == 0 and other & way == 0) or (other & way > 0 and other & DECK_GAP == 0 and one & way == 0)


## Is a side of a bridge inside the box of cells from ([param x0], [param y0]) to ([param x1], [param y1])?
func rail_within(x0: int, y0: int, x1: int, y1: int) -> bool:
	if decks.is_empty():
		return false
	for ty: int in range(y0, y1 + 1):
		for tx: int in range(x0, x1 + 1):
			if (tx < x1 and has_rail(Vector2i(tx, ty), Vector2i(tx + 1, ty))) or (ty < y1 and has_rail(Vector2i(tx, ty), Vector2i(tx, ty + 1))):
				return true
	return false


## What grows on that cell: 0 = nothing (see [member trees]).
func tree_at(tx: int, ty: int) -> int:
	if trees.is_empty() or storey > 0 or tx < 0 or ty < 0 or tx >= width or ty >= height:
		return 0
	return trees[ty * width + tx]


## Does a box around (x, y) (world px) touch the trunk on cell ([param tx], [param ty])?
static func trunk_hits(tx: int, ty: int, x: float, y: float, half_w: float, half_h: float) -> bool:
	return absf(x - (tx + 0.5) * GridPhysics.TILE) < half_w + TRUNK and absf(y - (ty + 0.5) * GridPhysics.TILE) < half_h + TRUNK


## Does a tree stop a shot at (x, y) (world px)?
func tree_stops(x: float, y: float) -> bool:
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	var kind := tree_at(tx, ty)
	return kind > 0 and (terrain.trees[kind - 1].breakable or (terrain.trees[kind - 1].tall and trunk_hits(tx, ty, x, y, 1.0, 1.0)))


## Do broken branches fill that cell?
func branches_at(tx: int, ty: int) -> bool:
	var kind := tree_at(tx, ty)
	return kind > 0 and terrain.trees[kind - 1].breakable


## Takes away what grows on [param tile] (of the world), if it is on this map.
func uproot(tile: Vector2i) -> void:
	var at := tile - origin
	if at.x < 0 or at.y < 0 or at.x >= width or at.y >= height or trees.is_empty():
		return
	var i := at.y * width + at.x
	if trees[i] != 0:
		trees[i] = 0
		_solid[i] = 0
	# The same land from outside, and from up in its forts.
	if surface != null:
		surface.uproot(tile)
	for site: Vector2i in storeys:
		for up: DungeonMap in storeys[site]:
			if i < up.trees.size():
				up.trees[i] = 0


## Deep mud, which everybody can walk into.
func is_mire(tx: int, ty: int) -> bool:
	var g := ground_at(tx, ty)
	return g != null and g.mire


## Deep water the hero can swim in (solid to everything else).
func is_swim(tx: int, ty: int) -> bool:
	var g := ground_at(tx, ty)
	return g != null and g.swim


## The zone of a cell (off the map: the nearest edge's).
func zone_at(tx: int, ty: int) -> int:
	if zone.is_empty():
		return ZONE_DUNGEON + depth_at(ty) if tiers.is_empty() else ZONE_OUTDOORS
	return zone[clampi(ty, 0, height - 1) * width + clampi(tx, 0, width - 1)]


## Which level the map's row [param ty] belongs to: 0 = ground (outdoors too), 1 = B1, ...
func depth_at(ty: int) -> int:
	if plan_rows == 0 or ty < plan_rows:
		return 0
	for k: int in range(1, floors.size()):
		if ty < floors[k].rect.end.y:
			return k
	return maxi(0, floors.size() - 1)


## The rows of the map that belong to level [param depth], first and one past the last.
func rows_of(depth: int) -> Vector2i:
	if depth <= 0 or depth >= floors.size():
		return Vector2i(0, ground_rows())
	return Vector2i(floors[depth].rect.position.y, floors[depth].rect.end.y)


## How many rows of the map are ground level (all of them without floors below).
func ground_rows() -> int:
	return plan_rows if plan_rows > 0 else height


## From a cell of level [param depth] to the cell at ground level right above it.
func plan_shift(depth: int) -> Vector2i:
	if depth <= 0 or depth >= floors.size():
		return Vector2i.ZERO
	return floors[depth].over - floors[depth].rect.position


## The level of zone [param z] (see [method depth_at]).
static func zone_depth(z: int) -> int:
	return maxi(0, z - ZONE_DUNGEON) if z != ZONE_ROCK else 0


## The copy of a stairwell that cell is in (walls included): its cells, or an empty rect.
func stairwell_at(tx: int, ty: int) -> Rect2i:
	for s: Stairwell in stairs:
		for on_lower: bool in [false, true]:
			if s.rect(on_lower).has_point(Vector2i(tx, ty)):
				return s.rect(on_lower)
	return Rect2i()


## True when the map holds more than one zone.
func has_zones() -> bool:
	return not zone.is_empty()


## The floor cells (see [method floor_cells]) of one zone.
func zone_floor(z: int) -> PackedInt32Array:
	if zone.is_empty() and floors.is_empty():
		return floor_cells() if z == zone_at(0, 0) else PackedInt32Array()
	if not _zone_floor.has(z):
		var cells := PackedInt32Array()
		for i: int in floor_cells():
			if (zone_at(0, i / width) if zone.is_empty() else zone[i]) == z:
				cells.append(i)
		_zone_floor[z] = cells
	return _zone_floor[z]


## The zones on this map.
func zones() -> Array[int]:
	if zone.is_empty() and floors.is_empty():
		return [zone_at(0, 0)]
	var out: Array[int] = [ZONE_DUNGEON]
	if not zone.is_empty():
		out = [ZONE_OUTDOORS, ZONE_DUNGEON]
	for k: int in range(1, floors.size()):
		out.append(ZONE_DUNGEON + k)
	return out


## The ground type at a cell, or null (indoors, or off the map).
func ground_at(tx: int, ty: int) -> GroundDef:
	if ground.is_empty() or tx < 0 or ty < 0 or tx >= width or ty >= height:
		return null
	return grounds[ground[ty * width + tx]]


## Arrows and shots stop here: solid cells, except ground that lets them fly over (water).
func blocks_flight(tx: int, ty: int) -> bool:
	if not is_solid(tx, ty):
		return false
	var g := ground_at(tx, ty)
	return g == null or g.blocks_shots


func is_exit(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= width or ty >= height:
		return false
	return exit_cells.has(ty * width + tx)


## How the smooth height rises at a cell (tiers per tile, x right and y up), or zero
## indoors. Uphill is along the vector.
func slope_at(tx: int, ty: int) -> Vector2:
	if heights.is_empty() or tx < 1 or ty < 1 or tx >= width - 1 or ty >= height - 1:
		return Vector2.ZERO
	var i := ty * width + tx
	return Vector2(heights[i + 1] - heights[i - 1], heights[i + width] - heights[i - width]) * 0.5


## The slope of a hill piece: on a bank, toward the raised land next to it (x right, y up,
## [constant BANK_SLOPE] long); zero everywhere else, raised or not.
func bank_slope(tx: int, ty: int) -> Vector2:
	if banks.is_empty() or tx < 0 or ty < 0 or tx >= width or ty >= height:
		return Vector2.ZERO
	var i := ty * width + tx
	if banks[i] == 0:
		return Vector2.ZERO
	var up := Vector2.ZERO
	for d: Vector2i in Terrain.N8:
		var x := tx + d.x
		var y := ty + d.y
		if x >= 0 and y >= 0 and x < width and y < height and rise[y * width + x] == 1 and tiers[y * width + x] == tiers[i]:
			up += Vector2(d) * (1.0 if d.x == 0 or d.y == 0 else 0.7)
	if up.length_squared() < 0.0001:
		return Vector2.ZERO
	return up.normalized() * BANK_SLOPE


## Opens a cell while a map is being built.
func dig(tx: int, ty: int) -> void:
	_solid[ty * width + tx] = 0
	_floor_cached = false
	_floor_cells = PackedInt32Array()
	_zone_floor.clear()


## Replaces the cells enemies may spawn on (outdoors: only the ones you can reach).
func set_floor_cells(cells: PackedInt32Array) -> void:
	_floor_cells = cells
	_floor_cached = true
	_zone_floor.clear()


func has_boss_room() -> bool:
	return boss_room.size.x > 0


func in_boss_room(tx: int, ty: int) -> bool:
	return has_boss_room() and boss_room.has_point(Vector2i(tx, ty))


## Indices (y * width + x) of all floor cells.
func floor_cells() -> PackedInt32Array:
	if not _floor_cached:
		for i: int in width * height:
			if _solid[i] == 0:
				_floor_cells.append(i)
		_floor_cached = true
	return _floor_cells


## A solid cell that touches floor is drawn as wall; other solid cells are empty darkness.
func touches_floor(tx: int, ty: int) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if not is_solid(tx + dx, ty + dy):
				return true
	return false


## Carves a cave-like floor with a random walk from the center, plus occasional rooms.
## Everything carved touches the walker's path, so the floor is always connected.
## With [param boss_arena] it also builds the boss room: a walled arena (see
## [method _add_boss_room]) at the far end, reached through one door.
## With [param way_out] a corridor runs from the cave down to a door to the outdoors in
## the bottom wall (see [method _add_way_out]). The cave stays out of [param reserved] (stairs
## built in later, see [DungeonBuilder]); the walker goes around, so the floor still connects.
static func generate(w: int, h: int, seed_value: int, floor_fraction: float = 0.35, boss_arena: bool = false, way_out: bool = false, reserved: Array[Rect2i] = []) -> DungeonMap:
	var solid := PackedByteArray()
	solid.resize(w * h)
	solid.fill(1)
	for r: Rect2i in reserved:
		for ty: int in range(r.position.y, r.end.y):
			for tx: int in range(r.position.x, r.end.x):
				solid[ty * w + tx] = RESERVED
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# The cave stays out of the top band, which the boss room uses.
	var top := h - 3 - (BOSS_BAND if boss_arena else 0)
	var target := int(w * h * floor_fraction * (float(top) / (h - 3)))
	var floors := 0

	var x := w / 2
	var y := h / 2
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			floors += _carve(solid, w, h, x + dx, y + dy)

	var steps := 0
	while floors < target and steps < w * h * 50:
		steps += 1
		var from := Vector2i(x, y)
		match rng.randi_range(0, 3):
			0:
				x += 1
			1:
				x -= 1
			2:
				y += 1
			_:
				y -= 1
		x = clampi(x, 2, w - 3)
		y = clampi(y, 2, top)
		if solid[y * w + x] == RESERVED:
			x = from.x
			y = from.y
			continue
		# Two-wide paths so the player and enemies never squeeze through single cells.
		floors += _carve(solid, w, h, x, y)
		floors += _carve(solid, w, h, x + 1, y)
		floors += _carve(solid, w, h, x, y + 1)
		floors += _carve(solid, w, h, x + 1, y + 1)
		if rng.randf() < 0.02:
			var rw := 3 + rng.randi_range(0, 5)
			var rh := 3 + rng.randi_range(0, 5)
			for ry: int in rh:
				for rx: int in rw:
					var cy := y + ry - rh / 2
					if cy <= top + 1:
						floors += _carve(solid, w, h, x + rx - rw / 2, cy)
	for i: int in w * h if not reserved.is_empty() else 0:
		if solid[i] == RESERVED:
			solid[i] = 1
	var map := DungeonMap.new(w, h, solid, w / 2, h / 2)
	if boss_arena:
		map._add_boss_room()
	if way_out:
		map._add_way_out()
	return map


## Marks cells the cave may not dig while it is being made.
const RESERVED := 2

## Arena size in tiles (floor), and the band at the top of the map kept for it.
const ARENA_W := 20
const ARENA_H := 16
const BOSS_BAND := ARENA_H + 6


## A rectangular arena near the top edge with a two-wide door in its bottom wall and a
## corridor from the door down to the cave, so it is reached only through the door.
func _add_boss_room() -> void:
	var x0 := width / 2 - ARENA_W / 2
	var y0 := height - 2 - ARENA_H
	boss_room = Rect2i(x0, y0, ARENA_W, ARENA_H)
	for ty: int in range(y0, y0 + ARENA_H):
		for tx: int in range(x0, x0 + ARENA_W):
			_solid[ty * width + tx] = 0
	# The door: two cells in the wall row just below the arena.
	var door_y := y0 - 1
	for dx: int in [-1, 0]:
		var i := door_y * width + width / 2 + dx
		_solid[i] = 0
		door_cells.append(i)
	# Corridor straight down until it meets the cave.
	var ty := door_y - 1
	while ty > 0:
		var reached := false
		for dx: int in [-1, 0]:
			var i := ty * width + width / 2 + dx
			reached = reached or _solid[i] == 0
			_solid[i] = 0
		if reached:
			break
		ty -= 1
	_floor_cached = false
	_floor_cells = PackedInt32Array()


## A two-wide corridor from the bottom wall straight up into the cave, at least
## [constant WAY_OUT_MIN] cells long. Its bottom cells are the door outdoors.
const WAY_OUT_MIN := 5


func _add_way_out() -> void:
	var cx := width / 2
	var ty := 1
	while ty < height - 1:
		var reached := false
		for dx: int in [-1, 0]:
			var i := ty * width + cx + dx
			reached = reached or _solid[i] == 0
			_solid[i] = 0
		if reached and ty >= WAY_OUT_MIN:
			break
		ty += 1
	for dx: int in [-1, 0]:
		exit_cells.append(width + cx + dx)
	arrival = Vector2(cx * GridPhysics.TILE, 3.5 * GridPhysics.TILE)
	_floor_cached = false
	_floor_cells = PackedInt32Array()


## Opens one interior cell. Returns 1 if it was solid before, else 0.
static func _carve(solid: PackedByteArray, w: int, h: int, cx: int, cy: int) -> int:
	if cx < 1 or cy < 1 or cx >= w - 1 or cy >= h - 1:
		return 0
	var i := cy * w + cx
	if solid[i] != 1:
		return 0
	solid[i] = 0
	return 1
