class_name WashedAshore
extends RefCounted
## The start of a new game in a larger world, as far as the rules go (David, Dec 23: learn by
## playing): the hero has nothing, a sword lies on the beach until they take it, and the ones who
## wait in the [Cove] stay in their places until they are beaten. What was beaten is saved with
## the game.

## Beaten: numbers in [member Cove.foes].
var beaten: Dictionary = {}
## The farthest piece of the cove's way out the hero has been in, for the log ("" = none yet).
var _reached: Dictionary = {}
## The current has the hero now.
var _carried: bool = false


func reset() -> void:
	_carried = false
	beaten.clear()
	_reached.clear()


## New land is around the hero: puts there what belongs on the beach and isn't there.
func settle(w: GameWorld) -> void:
	if w.land == null or not w.map.windowed:
		return
	var area := Rect2i(w.map.origin, Vector2i(w.map.width, w.map.height))
	_lay_sword(w, area)
	var cove := w.map.cove
	if cove == null:
		return
	var there: Dictionary = {}
	for e: Actors.Enemy in w.enemies:
		if e.post >= 0:
			there[e.post] = true
	for i: int in cove.foes.size():
		var def := w.def_by_id(cove.foes[i])
		if def == null or beaten.has(i) or there.has(i) or not area.has_point(Vector2i(cove.posts[i].floor())):
			continue
		var at := (cove.posts[i] - Vector2(w.map.origin)) * GridPhysics.TILE
		var e := Actors.Enemy.new(def, at.x, at.y)
		e.post = i
		# One pack: they don't all pinch at once.
		e.pack = -1
		e.pack_size = cove.foes.count(def.id)
		if def.wild != null and def.wild.buried:
			e.mood = Actors.Enemy.Mood.HIDDEN
			e.home = _middle(cove, def.id) - Vector2(w.map.origin) * GridPhysics.TILE
		w.enemies.append(e)


## The middle of where all those of a kind wait (world px).
static func _middle(cove: Cove, id: String) -> Vector2:
	var sum := Vector2.ZERO
	for i: int in cove.foes.size():
		if cove.foes[i] == id:
			sum += cove.posts[i]
	return sum / maxi(1, cove.foes.count(id)) * GridPhysics.TILE


## The sword lies there for whoever has no weapon, in hand or in the bag.
func _lay_sword(w: GameWorld, area: Rect2i) -> void:
	if w.gear == null or w.gear.has_any("Weapon") or w.gear.has_any("Bow"):
		return
	var scene := w.land.store.start_scene()
	if scene.loot == "" or not area.has_point(Vector2i(scene.loot_at.floor())):
		return
	for k: Actors.Pickup in w.pickups:
		if k.def.id == scene.loot:
			return
	for def: PickupDef in w.pickup_defs:
		if def.id == scene.loot:
			var at := (scene.loot_at - Vector2(w.map.origin)) * GridPhysics.TILE
			var k := Actors.Pickup.new(def, at.x, at.y, Vector2.ZERO, 0.0, 0.0)
			k.landed = true
			w.pickups.append(k)


## How the sea carries the hero (px/s): back in, until they have been
## through the deep mud at the end of the way out: then the beach has taught what it had to (David, Dec 24). It is
## stronger than any swimming, wading or dashing, so nobody gets around the stubborn crab and the mud that way.
func current(w: GameWorld) -> Vector2:
	var cove := w.map.cove
	if cove == null or w.mud.crossed:
		return Vector2.ZERO
	var by := cove.current(Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * GridPhysics.TILE)
	if by == Vector2.ZERO:
		_carried = _carried and w.swim.active
		return by
	if not _carried:
		_carried = true
		w.note("cove", "current")
	w.player.dash_timer = 0.0
	return by * w.tuning().move_speed * w.stats.speed(w.tuning())


## Each step: notes how far along the way out the hero has come.
func update(w: GameWorld) -> void:
	var cove := w.map.cove
	if cove == null:
		return
	var tile := Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin
	var piece := cove.piece_at(tile)
	if piece == "" and _reached.has(cove.pieces[-1]) and not _reached.has("out"):
		piece = "out"
	if piece != "" and not _reached.has(piece):
		if _reached.is_empty() and cove.kind != "":
			w.note("cove", "kind " + cove.kind)
		_reached[piece] = true
		w.note("cove", piece)


## The hero beat [param e], or it left its place.
func fell(e: Actors.Enemy) -> void:
	if e.post >= 0:
		beaten[e.post] = true
