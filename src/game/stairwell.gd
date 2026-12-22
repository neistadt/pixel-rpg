class_name Stairwell
extends RefCounted
## Stairs joining two floors of a dungeon, walked with no loading and no visible jump.
##
## Every floor lives on the one world map, away from the others (see [DungeonBuilder]), and
## the same stairwell is built into both floors it joins: a flight down, a landing around the
## corner, and a second flight down. From the middle of the landing neither end is in view, so
## stepping past it carries the hero (and whatever is on the stairs) to the same spot of
## the other floor's copy, and nothing on screen changes.
##
## Cells of one copy, y up (mirrored when [member flip]); A opens on the upper floor, B on
## the lower one, L is the landing:
##   #AA#######   opening of the upper copy (row 11)
##   #AA#######   rows 7-10: the first flight
##   #LLLLLLLL#   rows 5-6: the landing
##   #######BB#   rows 1-4: the second flight
##   #######BB#   opening of the lower copy (row 0)

const SIZE := Vector2i(10, 12)
const FLIGHT := 4
const LANDING_ROW := FLIGHT + 1
## The hero changes floors this far (world px) past the middle of the landing, so standing
## on the line doesn't switch back and forth.
const PAST_MIDDLE := 4.0
## Remembered places fade out over this many tiles toward the middle of the landing.
const FADE_TILES := 2.5

## The floor it goes down from (0 = ground floor).
var depth: int = 0
## Each copy's lowest left cell on the map.
var upper: Vector2i = Vector2i.ZERO
var lower: Vector2i = Vector2i.ZERO
var flip: bool = false
## The dungeon in a larger world these stairs lead into. Then the copies are on two maps, the
## upper one in the land and the lower one on [member DungeonSite.map].
var site: DungeonSite = null


func moved(by: Vector2i) -> Stairwell:
	var s := Stairwell.new()
	s.depth = depth
	s.upper = upper + by
	s.lower = lower + by
	s.flip = flip
	s.site = site
	return s


## One copy's cells, walls included.
func rect(on_lower: bool) -> Rect2i:
	return Rect2i(lower if on_lower else upper, SIZE)


## Every open cell of a copy (from its corner) -> how far down it is: 1 to 4 on the first
## flight, 5 on the landing, 6 to 9 on the second.
static func steps(mirrored: bool) -> Dictionary:
	var out: Dictionary = {}
	for k: int in FLIGHT:
		for dx: int in 2:
			out[_cell(1 + dx, SIZE.y - 2 - k, mirrored)] = 1 + k
			out[_cell(SIZE.x - 3 + dx, FLIGHT - k, mirrored)] = FLIGHT + 2 + k
	for x: int in range(1, SIZE.x - 1):
		for dy: int in 2:
			out[_cell(x, LANDING_ROW + dy, mirrored)] = FLIGHT + 1
	return out


## The two cells in a copy's edge that open onto its floor (map cells), left one first.
func opening(on_lower: bool) -> Array[Vector2i]:
	var x := SIZE.x - 3 if on_lower != flip else 1
	var y := 0 if on_lower else SIZE.y - 1
	var at := rect(on_lower).position + Vector2i(x, y)
	return [at, at + Vector2i.RIGHT]


## Where you stand (world px) just off the stairs on that floor.
func outside(on_lower: bool) -> Vector2:
	var at := opening(on_lower)[1]
	return Vector2(at.x, at.y + (-0.5 if on_lower else 1.5)) * GridPhysics.TILE


## The wall tile over the middle of the landing, where its torch hangs.
func torch(on_lower: bool) -> Vector2i:
	return rect(on_lower).position + Vector2i(SIZE.x / 2, LANDING_ROW + 2)


## From the upper copy to the lower one, in world px.
func shift() -> Vector2:
	return Vector2(lower - upper) * GridPhysics.TILE


## The walkable inside of a copy in world px, less [param margin] on every side.
func inside(on_lower: bool, margin: float = 0.0) -> Rect2:
	var r := rect(on_lower).grow(-1)
	return Rect2(Vector2(r.position) * GridPhysics.TILE, Vector2(r.size) * GridPhysics.TILE).grow(-margin)


## How far past the middle of the landing [param x] is on the way down (px; negative before).
func past_middle(x: float, on_lower: bool) -> float:
	var middle := (rect(on_lower).position.x + SIZE.x / 2.0) * GridPhysics.TILE
	return (middle - x) if flip else (x - middle)


static func _cell(x: int, y: int, mirrored: bool) -> Vector2i:
	return Vector2i(SIZE.x - 1 - x if mirrored else x, y)


# ------------------------------------------------------------------ rules

## Carries the hero to the other floor once they pass the middle of a landing. Whatever else
## is on the stairs always shares the hero's copy, so an enemy at your heels follows you.
static func update(world: GameWorld) -> void:
	var p := world.player
	for s: Stairwell in world.map.stairs:
		for on_lower: bool in [false, true]:
			if not s.inside(on_lower).has_point(Vector2(p.x, p.y)):
				continue
			if s.site != null:
				_between_maps(world, s)
				return
			var down := s.past_middle(p.x, on_lower)
			var now_lower := on_lower
			if not on_lower and down > PAST_MIDDLE:
				now_lower = true
			elif on_lower and down < -PAST_MIDDLE:
				now_lower = false
			var by := s.shift() if now_lower else -s.shift()
			if now_lower != on_lower:
				world.carry_hero(by)
				world.respawn.arrived(s.depth + (1 if now_lower else 0), s.outside(now_lower))
			world.carry_things(s, not now_lower, by)
			return


## The same between the land and the dungeon [param s] leads into.
static func _between_maps(world: GameWorld, s: Stairwell) -> void:
	var here := world.below != null
	var down := s.past_middle(world.player.x, here)
	if not here and down > PAST_MIDDLE:
		world.go_below(s)
	elif here and down < -PAST_MIDDLE:
		world.go_above(s)


## How strongly places seen before show, 0-1: they fade toward the middle of a landing,
## where one floor's memories give way to the other's.
static func memory_level(world: GameWorld) -> float:
	var at := Vector2(world.player.x, world.player.y)
	for s: Stairwell in world.map.stairs:
		for on_lower: bool in [false, true]:
			if s.inside(on_lower).has_point(at):
				return clampf((absf(s.past_middle(at.x, on_lower)) - PAST_MIDDLE) / (FADE_TILES * GridPhysics.TILE), 0.0, 1.0)
	return 1.0
