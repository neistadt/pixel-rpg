class_name Scenery
extends RefCounted
## Finds places in a larger world for scenes from [SceneryDef]. For now one: the wreck the
## hero washed ashore with, on the ocean beach where they start.

## The wreck is looked for this far (tiles) from the planned start...
const SEARCH := 24
## ...with the ocean at most this far from its first item, the wreck itself.
const OCEAN_NEAR := 9
const SHALLOW := -2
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
	for y: int in side:
		for x: int in side:
			var t := corner + Vector2i(x, y)
			var c := store.chunk(LandChunk.of_tile(t))
			var i := posmod(t.y, S) * S + posmod(t.x, S)
			var g := store.terrain.grounds[c.ground[i]]
			open[y * side + x] = c.tiers[i] if c.solid[i] == 0 and g.walkable and not g.wade and c.rise[i] == 0 else -1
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
	for item: SceneryDef.Item in scene.items:
		var p := Prop.new()
		p.def = item.prop
		p.at = Vector2(corner + best_at) + item.at
		placed.props.append(p)
	placed.ground = scene.ground
	var level := open[(best_at.y + scene.hero.y) * side + best_at.x + scene.hero.x]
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
