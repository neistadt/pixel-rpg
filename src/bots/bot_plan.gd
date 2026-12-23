class_name BotPlan
extends RefCounted
## What a bot is up to on a journey, and when something is too hard for it (David, Dec 23). It
## remembers what it has lost to: after a few losses it leaves that be until it is a level
## stronger, and does something else that makes it stronger meanwhile. The first of these it can do:
## 1. (missions, once the game has them)
## 2. exploring: the rest of this dungeon, other dungeons, new land
## 3. grinding: the same easy places over and over, only when exploring is too hard as well.

## What can be too hard, besides each dungeon (its cell).
const BOSS := "boss"
const LAND := "land"
## What it spends its time on.
const GOAL := "goal"
const EXPLORE := "explore"
const GRIND := "grind"

## Remembers a place about this far from the last one (tiles).
const TRAIL := 10.0

## Dungeon cell -> a tile of the world in its doorway: the ones it has come across.
var known: Dictionary = {}
## Seconds spent on each of [constant GOAL], [constant EXPLORE] and [constant GRIND]. Exploring
## counts only while something else is too hard.
var spent: Dictionary = {GOAL: 0.0, EXPLORE: 0.0, GRIND: 0.0}
## When it gave up on something: [seconds, what, level].
var given_up: Array[Array] = []
## Losses to something before it gives up.
var _patience: int
## What -> [losses, at what level].
var _losses: Dictionary = {}
## What -> the level to try it again at.
var _again_at: Dictionary = {}
## Floors it has seen all of that it can: Vector3i(dungeon cell, depth) -> true.
var _seen_all: Dictionary = {}
## Where the hero is, before the rules move on: what a death now would be a loss to.
var _facing: Variant = LAND
## Places outdoors it has walked through (tiles of the world), and which lead to which.
var _trail: Array[Vector2i] = []
var _next: Array[Dictionary] = []
var _last: int = -1
## Patches of land it walked over ([method patch_of]) -> when it was last there.
var _trod: Dictionary[Vector2i, float] = {}


func _init(patience: int) -> void:
	_patience = maxi(1, patience)


## Notes where the hero is, for [param seconds].
func at(w: GameWorld, seconds: float) -> void:
	if w.below == null:
		_facing = LAND
		if w.land != null and not w.land.loading:
			var tile := Vector2i((Vector2(w.player.x, w.player.y) / GridPhysics.TILE).floor()) + w.map.origin
			walked(tile)
			_trod[patch_of(tile)] = w.time
	elif w.map.in_boss_room(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)):
		_facing = BOSS
	else:
		_facing = w.below.cell
	spent[doing(w)] += seconds


## The hero came to [param tile] outdoors.
func walked(tile: Vector2i) -> void:
	if _last >= 0 and Vector2(tile).distance_to(_trail[_last]) < TRAIL:
		return
	var here := _nearest(tile)
	if here < 0 or Vector2(tile).distance_to(_trail[here]) >= TRAIL:
		here = _trail.size()
		_trail.append(tile)
		_next.append({})
	# Farther than that, they were carried off (back on the beach after a death).
	if _last >= 0 and Vector2(tile).distance_to(_trail[_last]) < TRAIL * 2.0:
		_next[here][_last] = true
		_next[_last][here] = true
	_last = here


static func patch_of(tile: Vector2i) -> Vector2i:
	return Vector2i((Vector2(tile) / BotTracks.PATCH).floor())


## Did it walk over the patch around [param tile] in the last [param seconds] before [param now]?
func trod(tile: Vector2i, now: float, seconds: float) -> bool:
	return now - float(_trod.get(patch_of(tile), -INF)) < seconds


## The places it went through before that lead from [param tile] to [param to], or nothing.
func way_back(tile: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var way: Array[Vector2i] = []
	var goal := _nearest(tile)
	var start := _nearest(to)
	if start < 0:
		return way
	# From the far end, so that following it is in order.
	var came: Dictionary = {start: -1}
	var queue: Array[int] = [start]
	var k := 0
	while k < queue.size() and not came.has(goal):
		for j: int in _next[queue[k]]:
			if not came.has(j):
				came[j] = queue[k]
				queue.append(j)
		k += 1
	var i := goal if came.has(goal) else -1
	while i >= 0:
		way.append(_trail[i])
		i = int(came[i])
	return way


## Has it walked near [param tile] before (not just now)?
func was_near(tile: Vector2i) -> bool:
	var i := _nearest(tile)
	return i >= 0 and absi(i - _last) > 3 and Vector2(tile).distance_to(_trail[i]) < TRAIL * 2.0


func _nearest(tile: Vector2i) -> int:
	var best := -1
	for i: int in _trail.size():
		if best < 0 or tile.distance_squared_to(_trail[i]) < tile.distance_squared_to(_trail[best]):
			best = i
	return best


## The hero died where [method at] saw them last. True if that is once too often.
func lost(w: GameWorld) -> bool:
	return lost_to(_facing, w.leveling.level, w.time)


func lost_to(what: Variant, level: int, time: float) -> bool:
	var before: Array = _losses.get(what, [0, level])
	# Stronger since: that is worth new tries.
	var n := (int(before[0]) if int(before[1]) == level else 0) + 1
	_losses[what] = [n, level]
	if n < _patience or too_hard(what, level):
		return false
	_again_at[what] = level + 1
	given_up.append([time, name_of(what), level])
	return true


func too_hard(what: Variant, level: int) -> bool:
	return level < int(_again_at.get(what, 0))


static func name_of(what: Variant) -> String:
	return str(what) if what is String else "dungeon"


## One of [constant GOAL], [constant EXPLORE] and [constant GRIND].
func doing(w: GameWorld) -> String:
	var level := w.leveling.level
	if w.below == null and too_hard(LAND, level):
		return GRIND
	if too_hard(BOSS, level) or (w.below != null and too_hard(w.below.cell, level)):
		return EXPLORE
	if w.below == null and not known.is_empty() and known.keys().all(func(cell: Vector2i) -> bool: return too_hard(cell, level)):
		return EXPLORE
	return GOAL


## Nothing to look for in the dungeon at [param cell] for now.
func avoids(cell: Vector2i, level: int) -> bool:
	return too_hard(cell, level) or (too_hard(BOSS, level) and saw_all(cell, 1))


func saw_all(cell: Vector2i, depth: int) -> bool:
	return _seen_all.has(Vector3i(cell.x, cell.y, depth))


## There is nothing new on the floor the hero is on.
func nothing_new(w: GameWorld) -> void:
	if w.below != null:
		_seen_all[Vector3i(w.below.cell.x, w.below.cell.y, w.hero_depth())] = true


## On stairs down from the floor at [param depth]: is there something to go down for?
func goes_down(w: GameWorld, depth: int) -> bool:
	if w.below == null:
		return true
	var level := w.leveling.level
	return not too_hard(w.below.cell, level) and not (too_hard(BOSS, level) and saw_all(w.below.cell, depth + 1))


## Should the hero go up from here rather than on down?
func leaves(w: GameWorld) -> bool:
	if w.below == null:
		return false
	var level := w.leveling.level
	return too_hard(w.below.cell, level) or (too_hard(BOSS, level) and saw_all(w.below.cell, w.hero_depth())
		and (w.hero_depth() >= w.map.floors.size() - 1 or saw_all(w.below.cell, w.hero_depth() + 1)))


## "boss@612s:lv3 dungeon@800s:lv3", for runs.csv.
func decisions() -> String:
	return " ".join(given_up.map(func(g: Array) -> String: return "%s@%ds:lv%d" % [g[1], roundi(float(g[0])), int(g[2])]))
