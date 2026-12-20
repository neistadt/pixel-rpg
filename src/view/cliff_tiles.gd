class_name CliffTiles
extends RefCounted
## Connected cliff pieces and layered ground edges, worked out per 16x16 cell from what
## surrounds it (TUNE "Cliff style" 3 and "Layered ground edges").
##
## Cliffs (David, Dec 20): one rock piece per cell, picked by its 8 neighbors, so a run
## of cliff cells reads as one wall: a straight west-to-east drop, a straight north-to-south
## drop, an outer corner, an inner corner, and their mirrors. Each piece is drawn from the
## distance to the higher and lower ground around it, so the rock on both sides of a
## shared cell edge comes from the same shape and pieces always join with no seam. In this
## three-quarter view a drop to the south shows a full rock wall, a drop east or west
## shows a narrower strip under the higher ground, and a drop to the north only a rim.
## The rock has no grass tufts; the higher ground overhangs the lip by its own "overhang"
## attribute (grass a little, dirt not at all), with a dark line under it, and the rock is
## lit at the top of the drop and dark at its foot.
##
## Ground edges: where two ground types meet, the one on the higher "layer" overhangs the
## other by its "overhang" pixels (data), as a thin ragged layer with a soft shadow under
## it. Ground with no overhang (dirt, pebbles) just ends at the cell edge.

const T := 16

## What a neighbor is to a cliff cell.
enum Side { SAME, LOW, HIGH_GROUND, HIGH_ROCK }


## One cliff cell's look for one arrangement of neighbors.
class Piece:
	extends RefCounted
	## The rock, transparent where higher ground shows.
	var rock: Image
	## Neighbor index (in [constant Terrain.N8]) -> mask (opaque pixels) of where that
	## neighbor's ground overhangs this cell.
	var masks: Dictionary = {}


## One ground cell's overlay for one arrangement of neighbors.
class Edge:
	extends RefCounted
	## Neighbor index -> mask of where that neighbor's ground lies over this cell.
	var masks: Dictionary = {}
	## Shadow under the overhanging ground, to blend over the cell (null if none).
	var shadow: Image


## How far (pixels) higher ground covers a cliff cell, by the drop's direction [param v]
## (unit, image y down, pointing from the higher ground to the pixel): a wall dropping
## south keeps just a lip, east or west a strip, north only a rim.
static func reach(v: Vector2) -> float:
	return 5.0 - 4.0 * v.y


## A stable 0..1 value per local pixel and variant.
static func noise(x: int, y: int, variant: int) -> float:
	var h := (x * 374761393 + y * 668265263 + variant * 982451653) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h >> 8) & 255) / 255.0


## From the nearest point of neighbor [param i]'s cell to [param p] (local image pixels).
static func from_neighbor(p: Vector2, i: int) -> Vector2:
	var d: Vector2i = Terrain.N8[i]
	var x0 := float(d.x * T)
	var y0 := float(-d.y * T)
	return p - Vector2(clampf(p.x, x0, x0 + T), clampf(p.y, y0, y0 + T))


## A cliff piece. [param sides]: a [enum Side] per neighbor in [constant Terrain.N8] order;
## [param overhangs]: each neighbor ground's overhang; [param ramp]: rock colors from dark
## to light; [param bevel]: shade the rock from the top of the drop to its foot.
static func make_piece(sides: Array[int], overhangs: Array[int], ramp: Array[Color], bevel: bool, variant: int) -> Piece:
	var piece := Piece.new()
	piece.rock = Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	for i: int in 8:
		if sides[i] == Side.HIGH_GROUND:
			piece.masks[i] = Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	var top := ramp.size() - 1
	for y: int in T:
		for x: int in T:
			var p := Vector2(x + 0.5, y + 0.5)
			var below := INF
			var high := -1
			var drop := Vector2(0.0, 1.0)
			for i: int in 8:
				if sides[i] != Side.HIGH_GROUND and sides[i] != Side.HIGH_ROCK:
					continue
				var v := from_neighbor(p, i)
				var dist := v.length()
				var dir := v / dist if dist > 0.0 else Vector2(0.0, 1.0)
				var r := 0.0
				if sides[i] == Side.HIGH_GROUND:
					r = reach(dir) + overhangs[i] * noise(x, y, variant)
				if dist - r < below:
					below = dist - r
					high = i
					drop = dir
			if below < 0.0:
				var mask: Image = piece.masks[high]
				mask.set_pixel(x, y, Color.WHITE)
				continue
			var foot := float(T)
			for i: int in 8:
				if sides[i] == Side.LOW:
					foot = minf(foot, from_neighbor(p, i).length())
			var t := 1.0 - foot / T
			if high >= 0:
				t = below / (below + foot)
			# Lit at the top of the drop, dark at its foot; drops facing west catch the sun.
			var level := lerpf(top + 0.2, 0.9, t) if bevel else top * 0.6
			level -= drop.x * 0.6
			# Rock strata: a light seam along each band, vertical cracks staggered by band.
			var band := y / 5
			if y % 5 == 0:
				level += 0.5
			if (x + band * 5 + variant * 3) % 7 == 0:
				level -= 1.3
			level += (noise(x, y, variant + 7) - 0.5) * 0.35
			if (high >= 0 and below < 1.0) or foot < 1.0:
				level = 0.0
			elif foot < 2.5:
				level = minf(level, 1.0)
			piece.rock.set_pixel(x, y, ramp[clampi(roundi(level), 0, top)])
	return piece


## A bank piece (hills in half steps): a light and shade overlay for a bank cell's own
## ground. [param sides]: [enum Side] per neighbor, HIGH_GROUND for the raised land it climbs
## to, LOW for the land at its foot. The whole piece takes one clear tone by which way it
## faces (sunlit up and left, shaded down and right), with hatch lines running downhill,
## a bright crest line along the raised land and a dark toe line at its foot. The lines
## fall on a fixed 4-pixel grid and the edges come from distances, so pieces join.
static func make_bank(sides: Array[int]) -> Image:
	var out := Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	# Downhill, image y down: away from the raised neighbors.
	var down := Vector2.ZERO
	for i: int in 8:
		if sides[i] == Side.HIGH_GROUND:
			var d: Vector2i = Terrain.N8[i]
			down -= Vector2(d.x, -d.y) * (1.0 if d.x == 0 or d.y == 0 else 0.7)
	if down.length_squared() < 0.0001:
		return out
	down = down.normalized()
	var facing := -(down.x + down.y) * 0.7071
	var tone := 0.12 if facing > 0.35 else (-0.2 if facing < -0.35 else -0.05)
	for y: int in T:
		for x: int in T:
			var p := Vector2(x + 0.5, y + 0.5)
			var dh := INF
			var foot := float(T)
			for i: int in 8:
				var v := from_neighbor(p, i)
				if sides[i] == Side.HIGH_GROUND:
					dh = minf(dh, v.length())
				elif sides[i] == Side.LOW:
					foot = minf(foot, v.length())
			var t := dh / (dh + foot)
			# Lighter at the crest, darker toward the foot, in clear steps.
			var value := tone + snappedf(lerpf(0.1, -0.14, t), 0.08)
			var hatch := 0
			if absf(down.y) > 2.0 * absf(down.x):
				hatch = x
			elif absf(down.x) > 2.0 * absf(down.y):
				hatch = y
			elif down.x * down.y > 0.0:
				hatch = x - y + T
			else:
				hatch = x + y
			if dh < 1.0:
				value = maxf(value, 0.0) + 0.22
			elif foot < 1.0:
				value = minf(value, 0.0) - 0.3
			elif hatch % 4 == 1 and t > 0.3 and t < 0.75:
				value -= 0.16
			if value > 0.0:
				out.set_pixel(x, y, Color(1.0, 1.0, 0.85, value))
			elif value < 0.0:
				out.set_pixel(x, y, Color(0.0, 0.02, 0.0, -value))
	return out


## A ground cell's edge overlay. [param layers]/[param overhangs]: each neighbor's ground
## layer and overhang (layer -1 = not ground); [param mine]: this cell's layer.
static func make_edge(layers: Array[int], overhangs: Array[int], mine: int, variant: int) -> Edge:
	var edge := Edge.new()
	var most := 0
	var over: Array[int] = []
	for i: int in 8:
		if layers[i] > mine and overhangs[i] > 0:
			over.append(i)
			most = maxi(most, overhangs[i])
	for y: int in T:
		for x: int in T:
			# Nothing reaches past the widest overhang (+1 for its shadow) from the cell's sides.
			if mini(mini(x, y), mini(T - 1 - x, T - 1 - y)) > most + 1:
				continue
			var p := Vector2(x + 0.5, y + 0.5)
			var near := INF
			var best := -1
			var best_layer := mine
			var n := 0.35 + 0.65 * noise(x, y, variant)
			for i: int in over:
				var d: Vector2i = Terrain.N8[i]
				var ax := absf(p.x - clampf(p.x, d.x * T, d.x * T + T))
				var ay := absf(p.y - clampf(p.y, -d.y * T, -d.y * T + T))
				var s := sqrt(ax * ax + ay * ay) - overhangs[i] * n
				near = minf(near, s)
				if s < 0.0 and layers[i] > best_layer:
					best_layer = layers[i]
					best = i
			if best >= 0:
				if not edge.masks.has(best):
					edge.masks[best] = Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
				var mask: Image = edge.masks[best]
				mask.set_pixel(x, y, Color.WHITE)
			elif near < 1.0:
				if edge.shadow == null:
					edge.shadow = Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
				edge.shadow.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.22))
	return edge
