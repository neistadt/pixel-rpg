class_name Fallen
extends RefCounted
## Killed monsters stay dead around the hero (David, Dec 23: in a broad region, nothing special for
## forts or dungeons). Where each one fell is kept until the hero is TUNE "Stay dead" tiles away
## from it, and until then it takes up its place: [GameWorld] puts nobody new there. Saved with the
## game, so closing it brings nobody back either.
##
## A dungeon under the land is where its entrance is, on whatever floor: going up and down its
## stairs is not going away.

## Ground this close (tiles) to where one fell counts as cleared: nobody new settles there.
const CLEARED := 40

## One that was killed.
class Spot:
	extends RefCounted
	## Tile in the world.
	var at: Vector2i = Vector2i.ZERO
	## Which map it lived on (see [method GameWorld.place_key]) and in which zone of it.
	var place: Variant = null
	var zone: int = 0


var spots: Array[Spot] = []
## Zone -> how many places are taken on [member _map]. Worked out when something changes, since the
## rules ask every step.
var _counts: Dictionary = {}
var _map: DungeonMap = null
## Where the hero was when the far ones were last let go.
var _hero: Vector2i = Vector2i.MAX


func clear() -> void:
	_set_spots([])


func _set_spots(list: Array[Spot]) -> void:
	spots = list
	_map = null
	_hero = Vector2i.MAX


## [param e] was killed. Whoever is not one of those that live here (bosses, what they or a nest let
## out, the crabs of the first beach) leaves no place behind.
func add(w: GameWorld, e: Actors.Enemy) -> void:
	if not w.tuning().stay_dead or e.lives_in.is_empty():
		return
	var s := Spot.new()
	s.at = tile_of(w, e.x, e.y)
	s.place = e.lives_in[0]
	s.zone = int(e.lives_in[1])
	spots.append(s)
	_map = null


## Where a point of the current map is in the world, in tiles.
static func tile_of(w: GameWorld, x: float, y: float) -> Vector2i:
	if w.below != null:
		return w.below.front()
	return Vector2i(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE)) + w.map.origin


## Lets go of those the hero has left far behind.
func update(w: GameWorld) -> void:
	if spots.is_empty():
		return
	if not w.tuning().stay_dead:
		clear()
		return
	var hero := tile_of(w, w.player.x, w.player.y)
	if hero == _hero:
		return
	_hero = hero
	var near: Array[Spot] = []
	for s: Spot in spots:
		var d := (s.at - hero).abs()
		if maxi(d.x, d.y) < w.tuning().stay_dead_tiles:
			near.append(s)
	if near.size() < spots.size():
		w.note("left behind", "killed", spots.size() - near.size())
		spots = near
		_map = null


## Has the hero cleared the ground around tile [param tile] of the world?
func cleared(tile: Vector2i) -> bool:
	for s: Spot in spots:
		var d := (s.at - tile).abs()
		if maxi(d.x, d.y) < CLEARED:
			return true
	return false


## How many places in zone [param z] of the current map are taken by the dead.
func count(w: GameWorld, z: int) -> int:
	if _map != w.map:
		_map = w.map
		_counts.clear()
		var key: Variant = w.place_key()
		var here := Rect2i(w.map.origin, Vector2i(w.map.width, w.map.height))
		for s: Spot in spots:
			# Only a part of the land is on the map.
			if is_same(s.place, key) and (key != null or here.has_point(s.at)):
				_counts[s.zone] = int(_counts.get(s.zone, 0)) + 1
	return int(_counts.get(z, 0))


## The map moved by [param cells] (see [method GameWorld.join]).
func shift(cells: Vector2i) -> void:
	for s: Spot in spots:
		s.at += cells
	_set_spots(spots)


func to_data() -> Array:
	var out: Array = []
	for s: Spot in spots:
		out.append([s.at, s.place, s.zone])
	return out


func apply_data(data: Array) -> void:
	var list: Array[Spot] = []
	for d: Array in data:
		var s := Spot.new()
		s.at = d[0]
		s.place = d[1]
		s.zone = int(d[2])
		list.append(s)
	_set_spots(list)
