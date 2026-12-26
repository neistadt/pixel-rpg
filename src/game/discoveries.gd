class_name Discoveries
extends RefCounted
## What the hero of this game has found, each worth some experience once (David, Dec 24): zones, and what
## stands in them, like dungeons, forts and towns. Harder zones are worth more. How much is data (`discovery`
## and the features' `xp` in `world.json`). Unlike the map ([WorldAtlas]) it starts over with every game.

## This close (tiles) to a way in it counts as found.
const NEAR := 7.0
## Looks around every so many seconds.
const EVERY := 0.25

## Zone -> true, and plan cell of a feature -> true.
var zones: Dictionary = {}
var places: Dictionary = {}
var _wait: float = 0.0


func reset() -> void:
	zones.clear()
	places.clear()


## A game from before discoveries counted: what its map shows was found long ago.
func from_atlas(atlas: WorldAtlas) -> void:
	zones = atlas.visited.duplicate()
	for cell: Vector2i in atlas.entrances:
		places[cell] = true


static func worth(base: int, difficulty: int, w: GameWorld) -> int:
	return roundi(base * (1.0 + w.land.store.world.discovery_harder * (difficulty - 1)) * w.tuning().discovery_xp)


## The hero came to zone [param id]. Returns the experience it gives: none for where they woke up.
func came_to(w: GameWorld, id: int) -> int:
	if zones.has(id):
		return 0
	var first := zones.is_empty()
	zones[id] = true
	if first:
		return 0
	var zone := w.land.atlas.plan.zones[id]
	return _give(w, "zone", worth(w.land.store.world.discovery_zone, zone.difficulty, w))


static func _give(w: GameWorld, kind: String, amount: int) -> int:
	w.note("discovered", kind, amount)
	w.leveling.add(w, amount)
	w.save_wanted = true
	return amount


func update(w: GameWorld, dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or w.land == null or not w.map.windowed or w.below != null:
		return
	_wait = EVERY
	var tile := Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin
	var plan := w.land.atlas.plan
	for f: WorldPlan.Placed in plan.features:
		if places.has(f.cell) or not _is_found(w, f, tile):
			continue
		places[f.cell] = true
		var def := w.land.store.world.feature(f.feature)
		var amount := _give(w, f.feature, worth(def.xp if def != null else 0, plan.zones[f.zone].difficulty, w))
		var called := w.land.store.names.of(f.cell)
		w.log_event("hero found %s, %d XP" % [called if called != "" else f.feature, amount])
		if amount > 0 and w.tuning().xp_numbers:
			var gain := Actors.Gain.new(w.player.x, w.player.y + 14.0, "%s found: +%d XP" % [called if called != "" else def.name, amount], Actors.Gain.Kind.XP)
			gain.lasts = 2.4
			w.gains.append(gain)


static func _is_found(w: GameWorld, f: WorldPlan.Placed, tile: Vector2i) -> bool:
	if WaypointSites.is_town(f):
		return w.land.atlas.plan.site_of(f).has_point(tile)
	for s: Stairwell in w.map.stairs:
		if s.site != null and s.site.cell == f.cell:
			for mouth: DungeonSite.Mouth in s.site.mouths():
				if Vector2(s.site.front_of(mouth) - tile).length() < NEAR:
					return true
	return false


func to_dict() -> Dictionary:
	return {"zones": zones.keys(), "places": places.keys()}


func apply_dict(d: Dictionary) -> void:
	reset()
	for id: int in d.get("zones", []):
		zones[id] = true
	for cell: Vector2i in d.get("places", []):
		places[cell] = true
