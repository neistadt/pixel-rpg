class_name FortSite
extends DungeonSite
## A fort standing by itself in a larger world, laid out by [FortPlan]: one gate, a yard, rooms
## all round it, towers and roofs to walk on, and stairs down to a basement like any dungeon's.
##
## Its ground floor is part of the land. Every storey above is a map of its own that covers the
## same land, cell for cell ([method raise]), so the hero keeps their place when they climb and
## sees the country around from up there.

const SHAPE := "fort"
## Forts look this far (tiles) from the planned place for level, open land.
const FAR := 40
## Tiles in front of the gate that have to be open, dry and level with it.
const APPROACH := 5
## How many levels of the land a storey is high, for looking over cliffs.
const LEVELS := 3
## The ground inside: the first can be shot and looked over even where something stands on it,
## the other is wall.
const LOW := "pebbles"

var plan: FortPlan = null
var _crowd: float = 0.0


func mouths() -> Array[Mouth]:
	return [Mouth.new(Vector2i(plan.gate, 0), Vector2i(0, 1))]


func search() -> int:
	return FAR


func size() -> Vector2i:
	return plan.size


func covers(c: Vector2i) -> bool:
	return plan.at(c, 0) != FortPlan.VOID


func _inside() -> Rect2i:
	return Rect2i(Vector2i.ZERO, plan.size)


func _within(c: Vector2i) -> bool:
	return plan.is_inside(c, 0)


## Is that tile of the world within its walls, the yard too?
func holds(tile: Vector2i) -> bool:
	return covers(tile - corner)


func _enemies() -> float:
	return _crowd


func open_cells() -> Dictionary:
	return plan.walkable(0)


func stairs() -> Stairwell:
	var s := Stairwell.new()
	s.site = self
	s.flip = flip
	s.upper = corner + plan.well
	s.lower = s.upper
	return s


func _cost(land: Around, at: Vector2i) -> int:
	var foot := land.tier[(at.y - 1) * land.side + at.x + plan.gate]
	for y: int in range(at.y - APPROACH, at.y):
		for x: int in range(at.x + plan.gate - 1, at.x + plan.gate + 3):
			var i := y * land.side + x
			if land.open[i] == 0 or land.water[i] == 1 or land.tier[i] != foot:
				return -1
	# A look at some of the tiles will do. It belongs on level ground.
	var cost := 0
	for y: int in range(at.y - 2, at.y + plan.size.y + 2, 3):
		for x: int in range(at.x - 2, at.x + plan.size.x + 2, 3):
			var i := y * land.side + x
			cost += land.water[i] * 12 + absi(land.tier[i] - foot) * 4
	return cost


# ------------------------------------------------------------------ in the land

## Its towers hide what is right behind them, and what stands before the gate needs room.
func clearing() -> Rect2i:
	return area().grow(3).grow_individual(0, APPROACH, 0, plan.levels() * FortPlan.STOREY)


func stamp(window: DungeonMap) -> void:
	_make_zones(window)
	window.floors[0].enemies += _enemies()
	var at := corner - window.origin
	var room := Rect2i(0, 0, window.width, window.height)
	window.halls.append(Rect2i(at, plan.size).intersection(room))
	window.stairs.append(stairs().moved(-window.origin))
	_lay_out(window, at, room)


## Its rooms and what is in them.
func _lay_out(window: DungeonMap, at: Vector2i, room: Rect2i) -> void:
	window.forts.append(self)
	var stone := _low(window.terrain)
	var open := plan.walkable(0)
	for y: int in plan.size.y:
		for x: int in plan.size.x:
			var c := Vector2i(x, y)
			if not room.has_point(at + c) or not covers(c):
				continue
			var i := (at.y + y) * window.width + at.x + x
			window.rise[i] = 0
			window.heights[i] = level + 0.5
			window.cover_ground[i] = stone
			window.cover_tiers[i] = level
			_cell(window, i, c, 0, open)
	# What stands in front of the gate, where the land lets it.
	for t: FortPlan.Thing in plan.things:
		if t.level > 0:
			continue
		var fits := true
		for b: Vector2i in t.piece.blocks:
			var n := at + t.at + b
			fits = fits and room.has_point(n)
			if fits and t.at.y < 0:
				var g := window.ground_at(n.x, n.y)
				var i := n.y * window.width + n.x
				fits = window._solid[i] == 0 and window.tiers[i] == level and window.rise[i] == 0 and g.walkable and not g.wade and not g.mire
		if fits:
			_stand(window, t)
			for b: Vector2i in t.piece.blocks if t.at.y < 0 else ([] as Array[Vector2i]):
				window._solid[(at.y + t.at.y + b.y) * window.width + at.x + t.at.x + b.x] = 1


## The rules of the cell [param c] of storey [param storey], cell [param i] of [param map].
func _cell(map: DungeonMap, i: int, c: Vector2i, storey: int, open: Dictionary) -> void:
	var is_open := open.has(c)
	var is_in := plan.is_inside(c, storey)
	var kind := plan.at(c, storey)
	map._solid[i] = 0 if is_open else 1
	map.zone[i] = DungeonMap.ZONE_DUNGEON if is_in else DungeonMap.ZONE_OUTDOORS
	map.roof[i] = 1 if is_in else 0
	map.tiers[i] = level + storey * LEVELS if is_open or not is_in else Terrain.HIGH
	# Furniture and battlements are low; walls aren't.
	var tall := kind in [FortPlan.WALL, FortPlan.PILLAR, FortPlan.TIMBER, FortPlan.CHIMNEY] or (kind == FortPlan.STAIRS and not is_open)
	map.ground[i] = map.terrain.role("crag") if tall and not _glazed(c, storey) else _low(map.terrain)


static func _low(def: TerrainDef) -> int:
	for i: int in def.grounds.size():
		if def.grounds[i].id == LOW:
			return i
	return 0


## You see (and shoot) through its windows.
func _glazed(c: Vector2i, storey: int) -> bool:
	if _panes.is_empty():
		for w: FortPlan.Pane in plan.windows:
			_panes[Vector3i(w.at.x, w.at.y, w.level)] = true
	return _panes.has(Vector3i(c.x, c.y, storey))


var _panes: Dictionary = {}


func _stand(map: DungeonMap, t: FortPlan.Thing) -> void:
	var p := Scenery.Prop.new()
	p.def = t.piece
	p.at = Vector2(corner + t.at)
	map.props.append(p)


## The storeys above the ground as maps like [param window], which is on the same land; none if
## part of the fort is outside of it.
func raise(window: DungeonMap) -> Array[DungeonMap]:
	var out: Array[DungeonMap] = []
	var at := corner - window.origin
	if not Rect2i(0, 0, window.width, window.height).grow(-1).encloses(Rect2i(at, plan.size)):
		return out
	for storey: int in range(1, plan.levels()):
		out.append(_raised(window, storey, at))
	return out


func _raised(window: DungeonMap, storey: int, at: Vector2i) -> DungeonMap:
	var n := window.width * window.height
	var solid := PackedByteArray()
	solid.resize(n)
	solid.fill(1)
	var m := DungeonMap.new(window.width, window.height, solid, window.start_x, window.start_y)
	m.windowed = true
	m.outdoor = true
	m.origin = window.origin
	m.terrain = window.terrain
	m.grounds = window.grounds
	m.ground = window.ground.duplicate()
	m.tiers = window.tiers.duplicate()
	m.zone = window.zone.duplicate()
	m.roof = window.roof.duplicate()
	m.heights = window.heights
	m.rise = window.rise
	m.banks = window.banks
	m.cover_ground = window.cover_ground
	m.cover_tiers = window.cover_tiers
	m.shore = window.shore
	m.shore_spots = window.shore_spots
	m.surface = window.surface
	m.trees = window.trees
	m.crowns = window.crowns
	m.seen.resize(n)
	m.halls = [Rect2i(at, plan.size)]
	m.fort = self
	# Seen from up here, but nothing to walk into.
	m.forts = window.forts
	m.towns = window.towns
	m.storey = storey
	var open := plan.walkable(storey)
	var cells := PackedInt32Array()
	for c: Vector2i in FortPlan._of(Rect2i(Vector2i.ZERO, plan.size)):
		var i := (at.y + c.y) * m.width + at.x + c.x
		_cell(m, i, c, storey, open)
		if open.has(c):
			cells.append(i)
	m.set_floor_cells(cells)
	var level_floor := DungeonMap.Floor.new()
	level_floor.enemies = 0.0
	m.floors = [level_floor]
	for t: FortPlan.Thing in plan.things:
		if t.level == storey:
			_stand(m, t)
	# What stands on the land outside is that much lower.
	for p: Scenery.Prop in window.props:
		if not holds(Vector2i(p.at.floor())):
			var below := Scenery.Prop.new()
			below.def = p.def
			below.at = p.at - Vector2(0.0, storey * FortPlan.STOREY)
			m.props.append(below)
	Sight.prepare_storey(m, window, m.halls[0])
	return m


# ------------------------------------------------------------------ its shape

func _plan(def: DungeonDef, seed_value: int) -> void:
	_crowd = def.ground_enemies
	plan = FortPlan.make(def.fort, seed_value, flip)


func _store_shape(out: Dictionary) -> void:
	out["shape"] = SHAPE
	out["crowd"] = _crowd
	out["plan"] = var_to_bytes(plan.to_dict()).compress(FileAccess.COMPRESSION_ZSTD)
	out["planSize"] = var_to_bytes(plan.to_dict()).size()


func _restore_shape(stored: Dictionary, def: FortDef) -> bool:
	_crowd = float(stored["crowd"])
	var raw := (stored["plan"] as PackedByteArray).decompress(int(stored["planSize"]), FileAccess.COMPRESSION_ZSTD)
	var d: Variant = bytes_to_var(raw) if raw.size() >= 8 else null
	if not d is Dictionary or def == null:
		return false
	plan = FortPlan.from_dict(d, def)
	return plan != null


# ------------------------------------------------------------------ climbing

## From world px on [param map] to cells from its lower left corner.
func cell_of(map: DungeonMap, at: Vector2) -> Vector2:
	return at / GridPhysics.TILE + Vector2(map.origin - corner)


## The fort around the hero of [param w], or null.
static func around(w: GameWorld) -> FortSite:
	if w.below != null or not w.map.windowed:
		return null
	if w.map.fort != null:
		return w.map.fort
	var tile := Vector2i((Vector2(w.player.x, w.player.y) / GridPhysics.TILE).floor()) + w.map.origin
	for site: FortSite in w.map.forts:
		if site.holds(tile):
			return site
	return null


## Keeps someone walking [param from] one spot [param to] another (world px) from climbing over the
## sides of the stairs.
static func fence(map: DungeonMap, from: Vector2, to: Vector2) -> Vector2:
	var forts: Array[FortSite] = map.forts if map.fort == null else ([map.fort] as Array[FortSite])
	for site: FortSite in forts:
		var here := site.cell_of(map, from)
		if not Rect2(Vector2.ZERO, site.plan.size).has_point(here):
			continue
		for f: FortFlight in site.plan.flights:
			if (f.level == map.storey or f.level == map.storey - 1) and Rect2(f.rect).grow(1.0).has_point(here):
				var kept := f.fence(here, site.cell_of(map, to), f.level < map.storey)
				to = (kept - Vector2(map.origin - site.corner)) * GridPhysics.TILE
	return to


## Halfway up or down a flight the hero goes on on the other storey.
static func update(w: GameWorld) -> void:
	var site := around(w)
	if site == null:
		return
	var here := site.cell_of(w.map, Vector2(w.player.x, w.player.y))
	for f: FortFlight in site.plan.flights:
		if not Rect2(f.rect).has_point(here):
			continue
		var past := f.past_middle(here) * GridPhysics.TILE
		if f.level == w.map.storey and past > FortFlight.PAST_MIDDLE:
			w.climb(site, f, f.level + 1)
			return
		if f.level == w.map.storey - 1 and past < -FortFlight.PAST_MIDDLE:
			w.climb(site, f, f.level)
			return
