class_name Reef
extends RefCounted
## Half-sunken rocks where the cliffs around the first beach run into the sea (David, Dec 24): boulders and low
## rocks in the shallows that the current covers ([Cove]), thinning out to pebbles in the deep water beside
## them, where the current alone holds. They show that there is no way past the cliffs.

## Boulders stand from this far out (tiles), where the current is strong; nearer in are only low rocks.
const BOULDERS_FROM := 2
## Part of the things in the shallows there that are boulders.
const BOULDERS := 0.55
## Part of the tiles of deep water right beside the shallows with something on them.
const DEEP := 0.5


## The rocks on the window [param map], which has [param cove] on it already. The same land always gives the same ones.
static func of(cove: Cove, scenery: SceneryDef, map: DungeonMap) -> Array[Scenery.Prop]:
	var out: Array[Scenery.Prop] = []
	var def := scenery.cove.reef
	var room := Rect2i(Vector2i.ZERO, Vector2i(map.width, map.height)).intersection(Rect2i(cove.corner - map.origin, cove.size))
	for y: int in range(room.position.y, room.end.y):
		for x: int in range(room.position.x, room.end.x):
			var c := Vector2i(x, y)
			var tile := c + map.origin
			if cove.at(tile) != Cove.SEA:
				continue
			var far := _from_shallows(cove, map, c, def.reach)
			if far > def.reach:
				continue
			var roll: int = absi(int(rand_from_seed(hash([cove.corner, tile]))[0]))
			var part := def.thick if far == 0 else DEEP * (1.0 - float(far - 1) / def.reach)
			if roll % 1000 >= part * 1000.0:
				continue
			var ids := def.rocks if far <= 1 else def.pebbles
			if far == 0 and cove.steps_out(tile) >= BOULDERS_FROM and roll / 1000 % 100 < BOULDERS * 100.0:
				ids = def.boulders
			elif far == 0 and roll / 1000 % 3 == 0:
				ids = def.pebbles
			if ids.is_empty():
				continue
			var p := Scenery.Prop.new()
			p.def = scenery.prop(ids[roll / 100000 % ids.size()])
			# Not in rows. A boulder stays on the tile it blocks.
			var aside := Vector2(roll / 200000 % 16, roll / 3200000 % 16) / 16.0
			p.at = Vector2(tile) + (aside * 0.3 if not p.def.blocks.is_empty() else (aside - Vector2(0.5, 0.5)) * 0.7)
			out.append(p)
	return out


## How far (tiles) [param c] is from water of the current one can wade in, looking up to [param reach] away; 0 = it is.
static func _from_shallows(cove: Cove, map: DungeonMap, c: Vector2i, reach: int) -> int:
	var best := reach + 1
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var n := c + Vector2i(dx, dy)
			var far := maxi(absi(dx), absi(dy))
			if far < best and cove.at(n + map.origin) == Cove.SEA:
				var g := map.ground_at(n.x, n.y)
				if g != null and g.wade:
					best = far
	return best
