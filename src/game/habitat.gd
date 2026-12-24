class_name Habitat
extends RefCounted
## Which enemies turn up in the open land of a larger world: the animals that live in the
## zone (its land and difficulty), on ground they like, in herds and packs. Zones where no
## animal lives hold the other monsters, as everywhere else.

## Weights are out of this many: where the animals of a spot add up to less, some spots
## stay empty, so rare ones stay rare.
const FULL := 10.0
## New animals keep this far from the hero (px), so none pops up in view.
const OUT_OF_VIEW := 280.0
## How far around "near water" and "near a ledge" look, in tiles.
const NEAR := 3
## How far from the middle a pack buries itself (px).
const RING := 80.0
## How far around its spot one on the way to the ruins looks for room (tiles), and one of its kind
## with its home this close (px) already has that spot.
const ROOM := 6
const SAME_SPOT := 160.0

## The map the share of animal zones was worked out for.
var _map: DungeonMap = null
var _share: float = 0.0


## True if [param z] of the current place is open land in a larger world, with animals.
static func is_wild(w: GameWorld, z: int) -> bool:
	if w.land == null or w.below != null or w.map.fort != null or not w.map.windowed or z != DungeonMap.ZONE_OUTDOORS:
		return false
	return w.tuning().animals and w.tuning().spawn_only == "" and hardest(w) > 0


## The hardest zone an animal lives in.
static func hardest(w: GameWorld) -> int:
	var most := 0
	for def: EnemyDef in w.enemy_defs():
		if def.wild != null and def.wild.lives != null:
			most = maxi(most, def.wild.lives.difficulty.y)
	return most


## How many enemies the land around the hero holds: TUNE "Animals around you" as far as it is
## animal zones, "Enemy count" for the rest.
func quota(w: GameWorld) -> int:
	if w.tuning().enemy_count <= 0:
		return 0
	if _map != w.map:
		_map = w.map
		_share = _wild_share(w)
	return roundi(lerpf(w.tuning().enemy_count, w.tuning().animal_count, _share))


func _wild_share(w: GameWorld) -> float:
	var plan := w.land.atlas.plan
	var most := hardest(w)
	var all := 0
	var wild := 0
	for y: int in range(0, w.map.height, plan.cell_tiles):
		for x: int in range(0, w.map.width, plan.cell_tiles):
			var z := plan.zone_at((Vector2i(x, y) + w.map.origin) / plan.cell_tiles)
			if z != WorldPlan.NO_ZONE:
				all += 1
				wild += int(plan.zones[z].difficulty <= most)
	return float(wild) / all if all > 0 else 1.0


## Who turns up on cell [param cell] of the current map: null = nobody (try another spot).
static func pick(w: GameWorld, cell: Vector2i) -> EnemyDef:
	var plan := w.land.atlas.plan
	var zone := _zone_near(plan, (cell + w.map.origin) / plan.cell_tiles)
	if zone == null:
		return null
	var t := w.tuning()
	var rng := w.rng()
	var most := maxf(t.animal_count, t.enemy_count)
	if zone.difficulty > hardest(w) or rng.randf() < t.monster_share:
		return w._pick_def() if rng.randf() * most < t.enemy_count else null
	if rng.randf() * most >= t.animal_count:
		return null
	var land := w.land.store.world.lands[zone.land].id
	var fits: Array[EnemyDef] = []
	var total := 0.0
	for def: EnemyDef in w.enemy_defs():
		if def.wild != null and def.wild.lives != null and not _enough(w, def) \
				and lives_here(def.wild.lives, w.map, cell, land, zone.difficulty):
			fits.append(def)
			total += def.wild.lives.weight
	var roll := rng.randf() * maxf(FULL, total)
	for def: EnemyDef in fits:
		roll -= def.wild.lives.weight
		if roll < 0.0:
			return def
	return null


## Puts slow animals out along the way to the ruins of the first mission, outside [param known]
## cells: a heart or two before the guardian, for whoever needs one.
static func line_the_way(w: GameWorld, z: int, known: Rect2i) -> void:
	if w.map.home == null:
		return
	var kinds: Array[EnemyDef] = []
	for def: EnemyDef in w.enemy_defs():
		if def.wild != null and def.wild.lives != null and def.wild.lives.on_the_way:
			kinds.append(def)
	if kinds.is_empty():
		return
	var spots := w.map.home.along_the_way()
	for i: int in spots.size():
		var def := kinds[i % kinds.size()]
		var at := _room_near(w, spots[i] - w.map.origin, def.radius)
		var there := Vector2(at) * GridPhysics.TILE + Vector2.ONE * GridPhysics.TILE * 0.5
		if at.x < 0 or known.has_point(at) or w.fallen.cleared(at + w.map.origin) or there.distance_to(Vector2(w.player.x, w.player.y)) < OUT_OF_VIEW:
			continue
		if w.enemies.any(func(e: Actors.Enemy) -> bool: return e.def == def and e.home.distance_to(there) < SAME_SPOT):
			continue
		var e := Actors.Enemy.new(def, there.x, there.y)
		w.enemies.append(e)
		settle(w, e)
		e.lives_in = [w.place_key(), z]


## The cell nearest [param cell] where something [param radius] px wide can stand on dry land, or (-1, -1).
static func _room_near(w: GameWorld, cell: Vector2i, radius: float) -> Vector2i:
	for r: int in ROOM:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var at := cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != r or at.x < 0 or at.y < 0 or at.x >= w.map.width or at.y >= w.map.height:
					continue
				var g := w.map.ground_at(at.x, at.y)
				var middle := (Vector2(at) + Vector2.ONE * 0.5) * GridPhysics.TILE
				if g != null and g.walkable and not g.wade and not g.mire and not GridPhysics.overlaps(w.map, middle.x, middle.y, radius, radius):
					return at
	return Vector2i(-1, -1)


static func _enough(w: GameWorld, def: EnemyDef) -> bool:
	if def.wild.lives.most <= 0:
		return false
	var there := 0
	for e: Actors.Enemy in w.enemies:
		there += int(e.def == def)
	return there >= def.wild.lives.most


## Would an animal that [param l] lives on that cell, in a zone of that land and difficulty?
static func lives_here(l: WildDef.Lives, map: DungeonMap, cell: Vector2i, land: String, difficulty: int) -> bool:
	if difficulty < l.difficulty.x or difficulty > l.difficulty.y or not (l.lands.is_empty() or l.lands.has(land)):
		return false
	var g := map.ground_at(cell.x, cell.y)
	if g == null or g.wade or not (l.grounds.is_empty() or l.grounds.has(g.id)):
		return false
	return l.near == "" or _is_near(map, cell, l.near)


static func _is_near(map: DungeonMap, cell: Vector2i, what: String) -> bool:
	var here := int(map.tiers[cell.y * map.width + cell.x])
	for dy: int in range(-NEAR, NEAR + 1):
		for dx: int in range(-NEAR, NEAR + 1):
			var at := cell + Vector2i(dx, dy)
			var g := map.ground_at(at.x, at.y)
			if g == null:
				continue
			if what == "water" and (g.wade or g.swim):
				return true
			# Open ground one level down.
			if what == "ledge" and g.walkable and int(map.tiers[at.y * map.width + at.x]) == here - 1:
				return true
	return false


## The zone of plan cell [param cell], or of one beside it (beaches reach into the ocean's cells).
static func _zone_near(plan: WorldPlan, cell: Vector2i) -> WorldPlan.Zone:
	for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var z := plan.zone_at(cell + d)
		if z != WorldPlan.NO_ZONE:
			return plan.zones[z]
	return null


## The rest of the herd or pack of [param e], which was just put down.
static func settle(w: GameWorld, e: Actors.Enemy) -> void:
	var l := e.def.wild.lives
	if l == null:
		return
	var rng := w.rng()
	e.pack = e.uid
	e.pack_size = 1
	var herd: Array[Actors.Enemy] = [e]
	if e.def.wild.buried:
		_bury(w, e, rng.randi_range(l.group.x, l.group.y))
		return
	for _i: int in rng.randi_range(l.group.x, l.group.y) - 1:
		_join(w, e, e.def, herd)
	var other := w.def_by_id(l.brings)
	if other != null:
		for _i: int in rng.randi_range(l.brings_count.x, l.brings_count.y):
			_join(w, e, other, herd)
	for m: Actors.Enemy in herd:
		m.pack_size = herd.size()


## [param e] and its pack in a ring in the sand, around where it was put down.
static func _bury(w: GameWorld, e: Actors.Enemy, count: int) -> void:
	var middle := Vector2(e.x, e.y)
	var ring: Array[Actors.Enemy] = []
	var turn := w.rng().randf() * TAU
	for k: int in count:
		var at := middle + Vector2.from_angle(turn + TAU * k / count) * w.rng().randf_range(0.85, 1.1) * RING
		var g := w.map.ground_at(floori(at.x / GridPhysics.TILE), floori(at.y / GridPhysics.TILE))
		if g == null or not e.def.wild.lives.grounds.has(g.id) or not _is_free(w, at, e.radius):
			continue
		var m := e if ring.is_empty() else Actors.Enemy.new(e.def, at.x, at.y)
		m.x = at.x
		m.y = at.y
		m.home = middle
		m.pack = e.uid
		m.mood = Actors.Enemy.Mood.HIDDEN
		if m != e:
			w.enemies.append(m)
		ring.append(m)
	if ring.is_empty():
		e.mood = Actors.Enemy.Mood.HIDDEN
		ring.append(e)
	for m: Actors.Enemy in ring:
		m.pack_size = ring.size()


## Room for a body, and not on the first beach.
static func _is_free(w: GameWorld, at: Vector2, radius: float) -> bool:
	var tile := Vector2i(floori(at.x / GridPhysics.TILE), floori(at.y / GridPhysics.TILE)) + w.map.origin
	return not GridPhysics.overlaps(w.map, at.x, at.y, radius, radius) and (w.map.cove == null or not w.map.cove.is_inside(tile))


static func _join(w: GameWorld, e: Actors.Enemy, def: EnemyDef, herd: Array[Actors.Enemy]) -> void:
	for _attempt: int in 8:
		var by := Vector2.from_angle(w.rng().randf() * TAU) * w.rng().randf_range(e.radius + def.radius, 44.0)
		if not _is_free(w, Vector2(e.x, e.y) + by, def.radius):
			continue
		var m := Actors.Enemy.new(def, e.x + by.x, e.y + by.y)
		m.pack = e.uid
		herd.append(m)
		w.enemies.append(m)
		return
