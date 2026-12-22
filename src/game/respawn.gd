class_name Respawn
extends RefCounted
## What happens after the hero dies: where they come back and in what state. Everything about
## it is here, because David will revisit these decisions (Dec 22). [GameWorld] calls
## [method revive] when hit points run out, and only tells it which stairs were used.
##
## For now: full hit points, quiver and stamina, on the floor you died on by the stairs you
## came down (TUNE "Respawn on the floor you died on"; off, or on the ground floor: at the
## dungeon's start; in a larger world: on the beach where they woke up). Enemies and loot stay as they were.

## Nothing hurts the hero for this long after coming back (seconds).
const SAFE_TIME := 1.5

## Where the hero last came onto each floor by the stairs (depth -> world px).
var _entrances: Dictionary = {}


## A new world: no stairs used yet.
func reset() -> void:
	_entrances.clear()


## The hero took the stairs onto level [param depth], coming out at [param at].
func arrived(depth: int, at: Vector2) -> void:
	_entrances[depth] = at


## The dungeon moved on the map (see [method GameWorld.join]).
func shift(by: Vector2) -> void:
	for depth: int in _entrances:
		_entrances[depth] += by


## The hero went under while swimming: back at [param at], where they went into the water, with
## the [param hp] they had then, so drowning never heals (David, Dec 22). Still out of breath.
func after_drowning(w: GameWorld, at: Vector2, hp: int) -> void:
	_calm(w)
	w.player.hp = hp
	w.log_event("hero back at the shore, hp %d" % hp)
	var cell := Vector2i(floori(at.x / GridPhysics.TILE), floori(at.y / GridPhysics.TILE))
	if w.land != null and w.map.ground_at(cell.x, cell.y) == null:
		# Swam so far that the shore is out of the land around the hero.
		w.land.go_to(cell + w.map.origin)
		return
	w.player.x = at.x
	w.player.y = at.y
	w.camera = at


## Shakes off clingers and momentum, and keeps the hero safe for a moment.
func _calm(w: GameWorld) -> void:
	var p := w.player
	for e: Actors.Enemy in w.enemies:
		if e.attached():
			Clingers.unstick(w, e)
	w.swim.reset()
	p.vx = 0.0
	p.vy = 0.0
	p.stagger = 0.0
	p.invulnerable = SAFE_TIME


## Brings the hero back, as good as new.
func revive(w: GameWorld) -> void:
	var p := w.player
	_calm(w)
	p.hp = Actors.Player.MAX_HP
	w.refill_quiver()
	w.stamina.refill()
	if w.land != null and not (w.below != null and w.tuning().respawn_on_floor):
		# Back where they woke up, which may be far from here.
		w.land.go_to(w.land.home)
		return
	var at := point(w)
	p.x = at.x
	p.y = at.y
	w.camera = at


## Where the hero would come back if they died now (world px).
func point(w: GameWorld) -> Vector2:
	var depth := w.hero_depth()
	if depth > 0 and w.tuning().respawn_on_floor:
		return entrance(w.map, depth)
	return start(w.map)


## Where the hero last came onto level [param depth], or the first stairs leading down to it.
func entrance(map: DungeonMap, depth: int) -> Vector2:
	if _entrances.has(depth):
		return _entrances[depth]
	for s: Stairwell in map.stairs:
		if s.depth == depth - 1:
			return s.outside(true)
	return start(map)


## The dungeon's start, in the middle of its ground floor.
static func start(map: DungeonMap) -> Vector2:
	return (Vector2(map.start_x, map.start_y) + Vector2(0.5, 0.5)) * GridPhysics.TILE
