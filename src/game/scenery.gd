class_name Scenery
extends RefCounted
## Finds places in a larger world for scenes from [SceneryDef]. For now one: the wreck the
## hero washed ashore with, on the ocean beach where they start.

## The wreck is looked for this far (tiles) from the planned start...
const SEARCH := 24
## ...with the ocean at most this far from its first item, the wreck itself.
const OCEAN_NEAR := 9
const SHALLOW := -2
## Farther from the ocean than this (tiles) the waves don't come.
const DRY := 2
## The find lies about this far from the hero (tiles).
const FIND_FROM_HERO := 3.5
## Once the view moves back after waking up, it reaches this far from the hero along the screen's short side
## (tiles): the find lies within that, so that it is seen then.
const SEEN_THEN := 6.0
## Looks for a place for it up to this far (tiles).
const FIND_REACH := 8
## A tree outside the view still shows in it from this far to the side and below: its crown.
const CROWN := Vector2i(2, 4)
## Each tile between the wreck and the water counts for this many between it and the planned
## start: it lies right at the waterline where the shore allows (David, Dec 22).
const BY_WATER := 4.0
## The beach under it reaches this far (tiles) from its middle, give or take.
const BEACH := Vector2(11.0, 8.0)


## A thing at its place in the world.
class Prop:
	extends RefCounted
	var def: SceneryDef.PropDef
	## Lower left corner, in tiles of the world.
	var at: Vector2

	## The tiles it stands on.
	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for c: Vector2i in def.blocks:
			out.append(Vector2i(at.floor()) + c)
		return out

	## Nobody stands behind or in front of it: it lies on the ground, or hangs on a wall.
	func lies_flat() -> bool:
		var piece := def as FortDef.Piece
		return def.blocks.is_empty() or (piece != null and piece.hangs)

	## How far up it stands (tiles, y up): what is farther up is behind.
	func middle() -> float:
		return at.y + def.size.y / 2.0


## [param props] in the order to draw them: what lies flat as it came, one on the other, then what stands, the furthest first.
static func back_to_front(props: Array[Prop]) -> Array[Prop]:
	var out: Array[Prop] = []
	var standing: Array[Prop] = []
	for p: Prop in props:
		if p.lies_flat():
			out.append(p)
		else:
			standing.append(p)
	standing.sort_custom(func(a: Prop, b: Prop) -> bool: return a.middle() > b.middle() if a.middle() != b.middle() else a.at.x < b.at.x)
	out.append_array(standing)
	return out


## A scene at its place. Empty [member props]: there was no room for it.
class Placed:
	extends RefCounted
	var props: Array[Prop] = []
	## Tile of the hero in it.
	var hero: Vector2i = Vector2i.ZERO
	## Tile -> true where the ground becomes [member ground]: the beach is as wide here as
	## the scene needs, however narrow it was.
	var beach: Dictionary = {}
	var ground: String = ""
	## The tile in its middle, and those that have to stay open around its things.
	var center: Vector2i = Vector2i.ZERO
	var kept: Array[Vector2i] = []
	## A pickup in it ([member SceneryDef.Find.pickup]; "" = none) and where (tiles of the world).
	var loot: String = ""
	var loot_at: Vector2 = Vector2.ZERO
	## What is seen while the hero wakes up, on a phone held sideways and upright (tiles of the world).
	var views: Array[Rect2] = []

	## [param far]: how far one sees along the long and the short side of the screen.
	func look(far: Vector2) -> void:
		if far == Vector2.ZERO:
			return
		var middle := Vector2(hero) + Vector2(0.5, 0.5)
		for reach: Vector2 in [far, Vector2(far.y, far.x)]:
			views.append(Rect2(middle - reach, reach * 2.0))

	## Where no tree may stand, so that none shows in there.
	func treeless() -> Array[Rect2i]:
		var out: Array[Rect2i] = [Rect2i(hero, Vector2i.ONE)]
		for v: Rect2 in views:
			var from := Vector2i(v.position.floor()) - CROWN
			out.append(Rect2i(from, Vector2i(v.end.ceil()) + Vector2i(CROWN.x, 0) - from))
		return out


## Places [param scene] on the shore as near as possible to [param tile]. The same land
## always gives the same place.
static func on_shore(store: LandStore, scene: SceneryDef.Scene, tile: Vector2i) -> Placed:
	const S := LandChunk.SIZE
	var placed := Placed.new()
	placed.hero = tile
	# The land around as one grid: tier of dry open ground, or a negative number (SHALLOW for
	# the ocean's edge, where you can wade).
	var side := SEARCH * 2 + maxi(scene.size.x, scene.size.y) + OCEAN_NEAR * 2
	var corner := tile - Vector2i.ONE * (SEARCH + OCEAN_NEAR) - scene.size / 2
	var open := PackedInt32Array()
	var fitting := PackedByteArray()
	open.resize(side * side)
	fitting.resize(side * side)
	var ocean: Array[Vector2i] = []
	var wet := PackedByteArray()
	wet.resize(side * side)
	for y: int in side:
		for x: int in side:
			var t := corner + Vector2i(x, y)
			var c := store.chunk(LandChunk.of_tile(t))
			var i := posmod(t.y, S) * S + posmod(t.x, S)
			var g := store.terrain.grounds[c.ground[i]]
			open[y * side + x] = c.tiers[i] if c.solid[i] == 0 and g.walkable and not g.wade and c.rise[i] == 0 else -1
			wet[y * side + x] = int(g.wade or g.swim)
			fitting[y * side + x] = 1 if g.id == scene.ground else 0
			if (g.wade or not g.walkable) and _by_ocean(store.plan, t):
				if g.wade and c.solid[i] == 0:
					open[y * side + x] = SHALLOW
				if g.wade or g.swim:
					ocean.append(Vector2i(x, y))
	var to_ocean := PackedInt32Array()
	to_ocean.resize(side * side)
	to_ocean.fill(OCEAN_NEAR + 1)
	for o: Vector2i in ocean:
		to_ocean[o.y * side + o.x] = 0
	# Counted on from the neighbors already done, once from each corner.
	for back: bool in [false, true]:
		for k: int in side * side:
			var i := side * side - 1 - k if back else k
			var x := i % side
			for step: Vector2i in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
				var n := Vector2i(x, i / side) + (-step if back else step)
				if n.x >= 0 and n.y >= 0 and n.x < side and n.y < side:
					to_ocean[i] = mini(to_ocean[i], to_ocean[n.y * side + n.x] + 1)
	# What has to be level and open: around everything solid (so nothing closes a way off), and
	# the hero's tile. true = dry too: the wreck and the hero.
	var need: Dictionary = {scene.hero: true}
	for item: SceneryDef.Item in scene.items:
		for b: Vector2i in item.prop.blocks:
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var n := Vector2i(item.at.floor()) + b + Vector2i(dx, dy)
					need[n] = bool(need.get(n, false)) or (item == scene.items[0] and dx == 0 and dy == 0)
	var wreck: Array[Vector2i] = []
	for b: Vector2i in scene.items[0].prop.blocks:
		wreck.append(Vector2i(scene.items[0].at.floor()) + b)
	var best := INF
	var best_at := Vector2i.ZERO
	for y: int in range(OCEAN_NEAR, OCEAN_NEAR + SEARCH * 2 + 1):
		for x: int in range(OCEAN_NEAR, OCEAN_NEAR + SEARCH * 2 + 1):
			var at := Vector2i(x, y)
			var middle := at + scene.size / 2
			var water := OCEAN_NEAR + 1
			for b: Vector2i in wreck:
				water = mini(water, to_ocean[(y + b.y) * side + x + b.x])
			var far := Vector2(middle - (tile - corner)).length() + water * BY_WATER
			if far >= best or water > OCEAN_NEAR or not _fits(open, side, at, need, scene.hero):
				continue
			# On sand where there is some.
			var score := far
			for sy: int in scene.size.y:
				for sx: int in scene.size.x:
					score += 0.1 * (1.0 - fitting[(y + sy) * side + x + sx])
			if score < best:
				best = score
				best_at = at
	if best == INF:
		return placed
	placed.hero = corner + best_at + scene.hero
	placed.look(scene.view)
	for item: SceneryDef.Item in scene.items:
		var p := Prop.new()
		p.def = item.prop
		p.at = Vector2(corner + best_at) + item.at
		placed.props.append(p)
	placed.ground = scene.ground
	placed.center = corner + best_at + scene.size / 2
	for n: Vector2i in need:
		placed.kept.append(corner + best_at + n)
	var level := open[(best_at.y + scene.hero.y) * side + best_at.x + scene.hero.x]
	if scene.find != null:
		var dry := func(c: Vector2i) -> bool:
			return Rect2i(0, 0, side, side).has_point(c) and open[c.y * side + c.x] == level and to_ocean[c.y * side + c.x] > DRY
		# The beach around it is made flat (see [Cove]), whatever is there now.
		var flat := store.is_shut_in()
		var land := func(c: Vector2i) -> bool:
			return dry.call(c) or (flat and Rect2i(0, 0, side, side).has_point(c) and wet[c.y * side + c.x] == 0 and to_ocean[c.y * side + c.x] > DRY)
		# Out of sight while they wake up, if there is any such place.
		if not _place_find(placed, scene, corner, best_at, land, true):
			_place_find(placed, scene, corner, best_at, dry, false)
	var center := Vector2(best_at) + Vector2(scene.size) / 2.0
	for y: int in side:
		for x: int in side:
			# Ragged, not an oval.
			var ragged := (absi(hash(Vector2i((corner + Vector2i(x, y)) / 2))) % 5) * 0.08
			if open[y * side + x] == level and ((Vector2(x + 0.5, y + 0.5) - center) / BEACH).length() < 1.0 - ragged:
				placed.beach[corner + Vector2i(x, y)] = true
	# Back to front, as they are drawn.
	placed.props.sort_custom(func(a: Prop, b: Prop) -> bool: return a.at.y > b.at.y)
	return placed


## Puts the scene's find near the hero, clear of everything else. [param dry]: func(cell) -> bool. With
## [param unseen] outside of what is seen while they wake up; false if there is no room for it.
static func _place_find(placed: Placed, scene: SceneryDef.Scene, corner: Vector2i, scene_at: Vector2i, dry: Callable, unseen: bool) -> bool:
	var find := scene.find
	var hero := Vector2(scene_at + scene.hero) + Vector2(0.5, 0.5)
	var best := INF
	var best_at := Vector2i.ZERO
	var reach := FIND_REACH if unseen else 7
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var room := Rect2i(scene_at + scene.hero + Vector2i(dx, dy), find.size)
			var far := (Vector2(room.position) + Vector2(find.size) / 2.0).distance_to(hero)
			# Rather beside or below the hero than up behind the wreck.
			var cost := absf(far - FIND_FROM_HERO) + maxf(0.0, dy) * 0.3
			if unseen:
				# Where it comes into view once that moves back.
				var off := (Vector2(room.position) + find.at - hero).abs()
				cost += 3.0 * (maxf(0.0, off.x - SEEN_THEN) + maxf(0.0, off.y - SEEN_THEN))
				var world_room := Rect2(corner + room.position, find.size)
				if placed.views.any(func(v: Rect2) -> bool: return v.intersects(world_room)):
					continue
			if cost >= best or far < 2.0:
				continue
			var clear := true
			for y: int in find.size.y:
				for x: int in find.size.x:
					clear = clear and dry.call(room.position + Vector2i(x, y))
			for item: SceneryDef.Item in scene.items:
				var size := item.prop.size if item.prop.size != Vector2i.ZERO else Vector2i(2, 1)
				clear = clear and not Rect2(Vector2(scene_at) + item.at, size).grow(0.4).intersects(Rect2(room))
			if clear:
				best = cost
				best_at = room.position
	if best == INF and unseen:
		return false
	if best == INF:
		best_at = scene_at + scene.hero + Vector2i(1, -1)
	var p := Prop.new()
	p.def = find.prop
	p.at = Vector2(corner + best_at)
	placed.props.append(p)
	placed.loot = find.pickup
	placed.loot_at = p.at + find.at
	for y: int in range(-1, find.size.y + 1):
		for x: int in range(-1, find.size.x + 1):
			placed.kept.append(corner + best_at + Vector2i(x, y))
	return true


static func _fits(open: PackedInt32Array, side: int, at: Vector2i, need: Dictionary, hero: Vector2i) -> bool:
	var level := open[(at.y + hero.y) * side + at.x + hero.x]
	if level < 0:
		return false
	for n: Vector2i in need:
		var there := open[(at.y + n.y) * side + at.x + n.x]
		if there != level and (need[n] or there != SHALLOW):
			return false
	return true


## Is the ocean planned at or right beside that tile?
static func _by_ocean(plan: WorldPlan, tile: Vector2i) -> bool:
	var cell := Vector2i((Vector2(tile) / plan.cell_tiles).floor())
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c := cell + Vector2i(dx, dy)
			if c.x < 0 or c.y < 0 or c.x >= plan.size or c.y >= plan.size or plan.kind[plan.index(c)] == WorldPlan.OCEAN:
				return true
	return false
