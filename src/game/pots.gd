class_name Pots
extends RefCounted
## Things that break at one blow, whatever it comes from: pots, and any prop with "breaks" in scenery.json, wherever one
## stands ([member DungeonMap.pots]). There may be something in it that the hero needs (David, Dec 24: hearts near the
## guardian). Once the hero has been far away, as after a death, they are whole again.

## Tile of the world -> the time it broke.
var broken: Dictionary[Vector2i, float] = {}
var _map: DungeonMap = null


func is_broken(tile: Vector2i) -> bool:
	return broken.has(tile)


## A swing at whatever lies within [param reach] and the arc around [param dir]. True if something broke.
func strike(w: GameWorld, dir: Vector2, arc: float, reach: float) -> bool:
	var hit := false
	for tile: Vector2i in _near(w, reach):
		if Woods.reaches(Vector2(w.player.x, w.player.y), tile - w.map.origin, dir, arc, reach):
			hit = smash(w, tile) or hit
	return hit


## A dash through whatever it runs into. True if something broke.
func dash(w: GameWorld) -> bool:
	var hit := false
	for tile: Vector2i in _near(w, w.player.radius + Woods.DASH_PAD):
		hit = smash(w, tile) or hit
	return hit


## The whole ones within [param reach] px of the hero.
func _near(w: GameWorld, reach: float) -> Array[Vector2i]:
	const T := GridPhysics.TILE
	var out: Array[Vector2i] = []
	if w.map.pots.is_empty():
		return out
	var at := Vector2(w.player.x, w.player.y)
	for y: int in range(floori((at.y - reach) / T), floori((at.y + reach) / T) + 1):
		for x: int in range(floori((at.x - reach) / T), floori((at.x + reach) / T) + 1):
			var tile := Vector2i(x, y) + w.map.origin
			if w.map.pots.has(tile) and not broken.has(tile):
				out.append(tile)
	return out


## Breaks what stands on [param tile] (of the world). False: nothing does, or it is broken already.
func smash(w: GameWorld, tile: Vector2i) -> bool:
	if not w.map.pots.has(tile) or broken.has(tile):
		return false
	broken[tile] = w.time
	_clear(w.map, tile)
	w.sound("potBreak")
	var def := w.map.pots[tile].def
	var at := (Vector2(tile - w.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE
	# What lies about already counts as picked up.
	var need := w.loot_need()
	for k: Actors.Pickup in w.pickups:
		need.take(k.def)
	var t := w.tuning()
	var got := Loot.roll_of(1, def.drop_chance, def.drops, need, w.pickup_defs, t.drop_rate_factor, t.drop_need_boost, w._rng) if def.drops != "" else [] as Array[PickupDef]
	for p: PickupDef in got:
		w.pickups.append(Actors.Pickup.new(p, at.x, at.y, Vector2.from_angle(w._rng.randf() * TAU) * 14.0, 4.0, 70.0))
	w.note("pot", got[0].id if not got.is_empty() else "empty", w.player.hp)
	return true


static func _clear(map: DungeonMap, tile: Vector2i) -> void:
	var c := tile - map.origin
	map._solid[c.y * map.width + c.x] = 0


func update(w: GameWorld) -> void:
	if _map == w.map:
		return
	_map = w.map
	if not _map.windowed:
		return
	# Another piece of the land: what is still on it stays broken.
	for tile: Vector2i in broken.keys():
		if _map.pots.has(tile):
			_clear(_map, tile)
		else:
			broken.erase(tile)


## For recorded runs: which are broken right now.
func to_data() -> Dictionary:
	return broken.duplicate()


func apply_data(w: GameWorld, d: Dictionary) -> void:
	for tile: Vector2i in broken.keys():
		if not d.has(tile) and w.map.pots.has(tile):
			var c := tile - w.map.origin
			w.map._solid[c.y * w.map.width + c.x] = 1
	broken.clear()
	broken.assign(d)
	for tile: Vector2i in broken:
		if w.map.pots.has(tile):
			_clear(w.map, tile)
