class_name RoadWear
extends RefCounted
## What state the roads and bridges are in (David, Dec 26). Close to a people's capital they are paved and bridges are of
## stone; the farther from it, the rougher the road, and bridges are of wood, then with planks missing. In land nobody owns
## nobody looks after them: weeds and loose stones, and bridges that may have fallen in. It all follows from the plan and
## the tile, so nothing is stored. How far each goes: [member WorldDef.Territories.wear].

## [method at] in land nobody owns.
const LAPSED := 2.0
## How far the grounds of a road reach into each other where one turns into the next (of [method at]).
const MIXED := 0.12

## How a bridge has held up. BATTERED: pieces are missing, but one can still walk over it. BROKEN: its middle has fallen in.
## RUINED: only its two ends stand.
enum { WHOLE, BATTERED, BROKEN, RUINED }

var _plan: WorldPlan
var _wear: Dictionary[String, float] = {}
## People -> the plan cell of their capital, and how many cells from it their roads go.
var _capitals: Dictionary[String, Vector2i] = {}
var _reach: Dictionary[String, float] = {}
var _mix: FastNoiseLite = FastNoiseLite.new()


func _init(plan: WorldPlan, wear: Dictionary[String, float]) -> void:
	_plan = plan
	_wear = wear
	_mix.seed = hash([plan.world_seed, "wear"])
	_mix.frequency = 0.16
	_mix.fractal_octaves = 1
	for f: WorldPlan.Placed in plan.features:
		# Without a capital their first town is the best they have.
		if f.site != Vector2i.ZERO and (f.feature == "capital" or not _capitals.has(f.people)):
			_capitals[f.people] = f.cell
	for road: PackedInt32Array in plan.roads:
		for i: int in road:
			var who := plan.owner_at(i)
			if _capitals.has(who):
				_reach[who] = maxf(_reach.get(who, 1.0), _capitals[who].distance_to(plan.cell_at(i)))


## How far gone roads are at [param tile]: 0 = as in the capital, 1 = at the far end of a people's land, or [constant LAPSED].
func at(tile: Vector2) -> float:
	var cell := Vector2i((tile / _plan.cell_tiles).floor()).clampi(0, _plan.size - 1)
	var who := _plan.owner_at(_plan.index(cell))
	if not _capitals.has(who):
		return LAPSED
	return minf(1.0, Vector2(_plan.tile_of(_capitals[who])).distance_to(tile) / _plan.cell_tiles / float(_reach.get(who, 1.0)))


## The ground of a road at [param tile], or "" where nothing of it is left.
func ground_at(tile: Vector2i) -> String:
	if _capitals.is_empty():
		return "road"
	var wear := at(Vector2(tile))
	var mix := clampf(_mix.get_noise_2d(tile.x, tile.y) * 2.0, -1.0, 1.0)
	if wear == LAPSED:
		return "" if mix > 0.62 else "road_old" if mix > -0.35 else "road_rough"
	wear += mix * MIXED
	if wear < _wear["stone"]:
		return "road_stone"
	if wear < _wear["worn"]:
		return "road_worn"
	return "road" if wear < _wear["rough"] else "road_rough"


## Is [param b] of stone rather than wood?
func is_stone(b: LandMaker.Bridge) -> bool:
	var wear := _wear_of(b)
	return _luck(b, 1) < 0.5 if wear == LAPSED else wear < _wear["stoneBridge"]


## WHOLE, BATTERED, BROKEN or RUINED.
func state_of(b: LandMaker.Bridge) -> int:
	if _capitals.is_empty():
		return WHOLE
	var wear := _wear_of(b)
	if wear != LAPSED:
		return WHOLE if wear < _wear["battered"] else BATTERED
	var luck := _luck(b, 2) / maxf(_wear["broken"], 0.001)
	return BATTERED if luck >= 1.0 else BROKEN if luck > 0.4 else RUINED


## The ground of [param b] at [param tile] of it, or "" where it has fallen in. Along its sides there is a beam or a wall.
func bridge_at(b: LandMaker.Bridge, tile: Vector2i) -> String:
	var at_tile := tile - b.deck.position
	var along := at_tile.x if b.ew else at_tile.y
	var over := at_tile.y if b.ew else at_tile.x
	var long := b.deck.size.x if b.ew else b.deck.size.y
	var last := (b.deck.size.y if b.ew else b.deck.size.x) - 1
	var kind := "bridge_stone" if is_stone(b) else "bridge"
	kind += "_ew" if b.ew else "_ns"
	if over == 0 or over == last:
		kind += ("_s" if over == 0 else "_n") if b.ew else ("_w" if over == 0 else "_e")
	var state := state_of(b)
	# Its ramps stand on land, and hold.
	if state == WHOLE or along < 0 or along >= long:
		return kind
	if state == BATTERED:
		# At most one hole beside the other, and never in the middle, so one gets over it dry.
		var side := 0 if _luck(b, 10 + along) < 0.5 else last
		return kind + "_broken" if over == side and over != last / 2 and _luck(b, 60 + along) < 0.45 else kind
	# From each end so many tiles still stand, not everywhere alike.
	var left := 2 if state == RUINED else maxi(2, long / 2 - 2)
	var ragged := int(_luck(b, 110 + over + (10 if along * 2 >= long else 0)) * 2.0)
	var from_end := mini(along, long - 1 - along)
	if from_end >= left + ragged:
		return ""
	return kind + "_broken" if from_end >= left + ragged - 1 or _luck(b, 160 + along * 4 + over) < 0.2 else kind


func _wear_of(b: LandMaker.Bridge) -> float:
	return at(Vector2(b.deck.get_center()))


## 0 to 1, always the same for [param b] and [param what].
func _luck(b: LandMaker.Bridge, what: int) -> float:
	return absi(hash([_plan.world_seed, b.deck.position, what])) % 10007 / 10007.0
