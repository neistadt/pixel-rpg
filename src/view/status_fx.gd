class_name StatusFx
extends RefCounted
## Elemental status looks drawn on an enemy: flames engulfing a burning one, a stylized
## ice block around a frozen one, lightning wrapping a stunned one. Every effect is fitted
## to the enemy's [PixelAssets.Outline] and sprite scale, so it hugs any size or shape.
## World coordinates, y up; one art pixel per world unit, like the other effects.

var _canvas: CanvasItem
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Sweetie 16 palette.
var c_white := Color.html("#f4f4f4")
var c_gold := Color.html("#ffcd75")
var c_orange := Color.html("#ef7d57")
var c_red := Color.html("#b13e53")
var c_ice := Color.html("#94d4f6")
var c_cyan := Color.html("#73eff7")
var c_sky := Color.html("#41a6f6")
var c_blue := Color.html("#3b5dc9")
var c_blood := Color.html("#e0304a")
var c_blood_dark := Color.html("#8a1c32")


## Where an enemy's sprite sits in the world and its outline, for fitting effects to it.
class Shape:
	extends RefCounted
	var outline: PixelAssets.Outline
	## World position of the sprite's bottom-left corner.
	var left: float
	var bottom: float
	var scale: int
	var flip: bool
	## Opaque bounds in world units: x0..x1 across, y0 (feet) .. y1 (top).
	var x0: float
	var x1: float
	var y0: float
	var y1: float

	func _init(o: PixelAssets.Outline, sprite_left: float, sprite_bottom: float, sprite_scale: int, flip_x: bool) -> void:
		outline = o
		left = sprite_left
		bottom = sprite_bottom
		scale = sprite_scale
		flip = flip_x
		var bx := o.width - o.bounds.end.x if flip else o.bounds.position.x
		x0 = left + bx * scale
		x1 = x0 + o.bounds.size.x * scale
		y0 = bottom + (o.height - o.bounds.end.y) * scale
		y1 = bottom + (o.height - o.bounds.position.y) * scale

	func width() -> float:
		return x1 - x0

	func height() -> float:
		return y1 - y0

	## The body's top and bottom at world column [param wx] (Vector2(top, bottom)), or
	## Vector2.ZERO where the sprite has no pixels.
	func column(wx: float) -> Vector2:
		var c := int(floorf((wx - left) / scale))
		if flip:
			c = outline.width - 1 - c
		if c < 0 or c >= outline.width or outline.top[c] < 0:
			return Vector2.ZERO
		var top := bottom + (outline.height - outline.top[c]) * scale
		var low := bottom + (outline.height - outline.bottom[c] - 1) * scale
		return Vector2(top, low)


func _init(canvas: CanvasItem) -> void:
	_canvas = canvas


## Effects behind the sprite: the back of the flames, the far side of the lightning.
func draw_behind(element: String, shape: Shape, time: float, remaining: float, seed_value: int) -> void:
	match element:
		"fire":
			_fire(shape, time, remaining, seed_value, false)
		"electric":
			_electric(shape, time, remaining, seed_value, false)


## Effects over the sprite: see-through flames, the ice block, the near side of the lightning.
func draw_front(element: String, shape: Shape, time: float, remaining: float, seed_value: int) -> void:
	match element:
		"fire":
			_fire(shape, time, remaining, seed_value, true)
		"ice":
			_ice(shape, time, remaining, seed_value)
		"electric":
			_electric(shape, time, remaining, seed_value, true)


## Tongues of flame rising from every column of the body, tallest behind it; the front
## layer is see-through so the enemy shows inside the fire. Embers drift up.
func _fire(shape: Shape, time: float, remaining: float, seed_value: int, front: bool) -> void:
	var strength := clampf(remaining / 0.6, 0.35, 1.0)
	var body := shape.height()
	var phase := float(seed_value % 97)
	# Hottest at the root; the see-through front layer stays bright so it reads as fire.
	var colors: Array[Color] = [c_white, c_gold, c_gold, c_orange, c_orange, c_red]
	if front:
		colors = [c_white, c_gold, c_gold, c_gold, c_orange, c_orange]
	var alpha := 0.6 if front else 0.95
	# Tongues a few pixels wide (wider on bigger enemies), each with its own flickering height.
	var tongue_w := 3.0 + shape.scale
	for xi: int in range(int(shape.x0) - 1, int(shape.x1) + 1):
		var fx := float(xi)
		var col := shape.column(fx + 0.5)
		if col == Vector2.ZERO:
			col = shape.column(fx - 0.5)
		if col == Vector2.ZERO:
			col = shape.column(fx + 1.5)
		if col == Vector2.ZERO:
			continue
		var tongue_i := floorf((fx + (0.0 if front else tongue_w / 2.0)) / tongue_w)
		var across := (fx + (0.0 if front else tongue_w / 2.0)) / tongue_w - tongue_i
		var taper := 1.0 - absf(across - 0.5) * 1.6
		# The front layer is every other tongue, narrower, so the enemy shows between them.
		if front and (int(tongue_i) % 2 == 0 or taper < 0.45):
			continue
		var wave := 0.55 + 0.25 * sin(tongue_i * 2.3 + time * 11.0 + phase) + 0.2 * sin(tongue_i * 5.1 - time * 17.0)
		var tongue := maxf(3.0, body * (0.35 + 0.6 * wave)) * strength * taper
		var base := col.y
		var tip: float
		if front:
			# Over the body: from the feet up past the middle, licking over the top.
			tip = col.y + (col.x - col.y) * 0.5 + tongue * 0.8
		else:
			tip = col.x + tongue
		var span := maxf(1.0, tip - base)
		var y := base
		while y < tip:
			var f := (y - base) / span
			var sway := roundf(sin(y * 0.4 - time * 9.0 + tongue_i) * 1.5 * f)
			var c := colors[mini(int(f * colors.size()), colors.size() - 1)]
			_pixel(Vector2(fx + sway, y), Color(c, alpha))
			y += 1.0
	if front:
		return
	# Embers: rise above the flames and fade out.
	var embers := int(3 + shape.width() / 6.0)
	for i: int in embers:
		var p := fposmod(time * 0.9 + i * 0.37 + phase * 0.01, 1.0)
		var across := fposmod(sin(i * 12.9898 + phase) * 43758.5453, 1.0)
		var ex := shape.x0 + across * shape.width() + sin(time * 5.0 + i) * 2.0
		var ey := shape.y1 + p * body * 0.9 * strength
		_pixel(Vector2(ex, ey), Color(c_gold if i % 2 == 0 else c_orange, 1.0 - p))


## A crystal of ice grown around the enemy: its top follows the body's outline in angular
## facets, tapering down at the sides, with a dark rim, a bright edge, facet lines like a cut
## gem, glints and a twinkle. See-through, so the enemy shows inside. Cracks as it thaws.
func _ice(shape: Shape, time: float, remaining: float, seed_value: int) -> void:
	var tops := _ice_vertices(shape, seed_value)
	var base := floorf(shape.y0 - 1.0)
	var rim := Color(c_blue, 0.95)
	var first := tops[0]
	var last := tops[tops.size() - 1]
	# Fill, column by column under the faceted top edge: clear ice, lighter near the top.
	for xi: int in range(int(first.x), int(last.x) + 1):
		var top := floorf(_ice_top(tops, float(xi)))
		var h := top - base
		_rect(float(xi), base, 1.0, h, Color(c_ice, 0.32))
		_rect(float(xi), base, 1.0, maxf(1.0, roundf(h * 0.2)), Color(c_sky, 0.3))
		_rect(float(xi), top - 3.0, 1.0, 2.0, Color(c_white, 0.35))
		_pixel(Vector2(xi, top - 1.0), Color(c_white, 0.85))
		_pixel(Vector2(xi, top), rim)
	# Sides and base.
	_rect(first.x, base, 1.0, first.y - base, rim)
	_rect(last.x, base, 1.0, last.y - base, rim)
	_rect(first.x, base - 1.0, last.x - first.x + 1.0, 1.0, rim)
	# Facets: a zigzag girdle under the top, lines from each peak down to it, and from the
	# girdle to a point low in the middle, like a cut crystal.
	var cx := (first.x + last.x) / 2.0
	var heart := Vector2(cx, base + (shape.height()) * 0.15)
	var girdle: Array[Vector2] = []
	for i: int in tops.size():
		var v := tops[i]
		var dip := 0.55 if i % 2 == 0 else 0.7
		girdle.append(Vector2(v.x + (1.0 if v.x < cx else -1.0) * (0.0 if i == 0 or i == tops.size() - 1 else 1.0), base + (v.y - base) * dip))
	var facet := Color(c_white, 0.45)
	var facet_dim := Color(c_cyan, 0.4)
	for i: int in tops.size():
		if i > 0:
			_line(girdle[i - 1], girdle[i], facet)
			_line(tops[i] + Vector2.DOWN, girdle[i - 1], facet_dim)
		if i < tops.size() - 1:
			_line(tops[i] + Vector2.DOWN, girdle[i + 1], facet_dim)
		if i > 0 and i < tops.size() - 1:
			_line(girdle[i], heart, Color(c_white, 0.25))
	# Glint: a diagonal streak on the left side.
	var glint := maxf(3.0, roundf(shape.height() * 0.3))
	for i: int in int(glint):
		_pixel(Vector2(first.x + 2.0 + i, base + 2.0 + i), Color(c_white, 0.6))
	# Frost creeping along the floor at its base.
	for xi: int in int(last.x - first.x) + 3:
		if (xi + seed_value) % 3 != 0:
			_pixel(Vector2(first.x - 1.0 + xi, base - 2.0), Color(c_white if xi % 2 == 0 else c_ice, 0.55))
	# A twinkle hopping between peaks.
	if fposmod(time * 1.7, 1.0) < 0.6:
		var peak := tops[(int(time * 1.7) + seed_value) % tops.size()]
		_sparkle(peak + Vector2(0.0, -2.0), c_white)
	# Cracks as it's about to thaw.
	if remaining < 0.8:
		_rng.seed = seed_value
		var p := tops[tops.size() / 2] + Vector2.DOWN
		var steps := 4 if remaining < 0.4 else 2
		for _i: int in steps:
			var q := p + Vector2(_rng.randf_range(-3.0, 3.0), -(p.y - base) / 4.0)
			_line(p, q, Color(c_white, 0.9))
			p = q


## The ice crystal's top edge as peaks across the body: each a little above the tallest part
## of the body under it, jagged, the outer ones low so the crystal tapers in at the sides.
func _ice_vertices(shape: Shape, seed_value: int) -> Array[Vector2]:
	var pad := 2.0 + shape.scale
	var x0 := floorf(shape.x0 - pad)
	var x1 := ceilf(shape.x1 + pad)
	var count := maxi(4, roundi((x1 - x0) / (4.0 + shape.scale * 2.0)))
	var tops: Array[Vector2] = []
	for i: int in count + 1:
		var x := roundf(lerpf(x0, x1, float(i) / count))
		var high := shape.y0
		var half := (x1 - x0) / count / 2.0 + 1.0
		var sx := x - half
		while sx <= x + half:
			var col := shape.column(sx)
			if col != Vector2.ZERO:
				high = maxf(high, col.x)
			sx += 1.0
		var y := high + pad
		# Alternate peaks and notches, so the edge reads as crystal rather than a blob.
		y += 1.5 if (i + seed_value) % 2 == 0 else -0.5
		if i == 0 or i == count:
			# Tapered: the sides only come partway up.
			y = shape.y0 + shape.height() * 0.55
		tops.append(Vector2(x, roundf(y)))
	return tops


func _ice_top(tops: Array[Vector2], x: float) -> float:
	for i: int in range(1, tops.size()):
		if x <= tops[i].x:
			var a := tops[i - 1]
			var b := tops[i]
			return lerpf(a.y, b.y, (x - a.x) / maxf(1.0, b.x - a.x))
	return tops[tops.size() - 1].y


## Lightning wrapping around the body: jagged rings at different heights and tilts that
## crawl up it, their far halves behind the sprite and near halves over it, plus sparks.
func _electric(shape: Shape, time: float, remaining: float, seed_value: int, front: bool) -> void:
	var cx := (shape.x0 + shape.x1) / 2.0
	var rx := shape.width() / 2.0 + 2.0
	var ry := maxf(2.0, rx * 0.35)
	var body := shape.height()
	var bands := 3 if remaining > 0.3 else 2
	var steps := maxi(10, int(rx * 1.5))
	# Re-rolled 20 times a second so the bolts flicker.
	_rng.seed = int(time * 20.0) * 7919 + seed_value
	for b: int in bands:
		var level := fposmod(float(b) / bands + time * 0.7, 1.0)
		var yc := shape.y0 + 1.0 + (body - 2.0) * level
		var tilt := sin(time * 3.0 + b * 2.1) * 0.35
		var prev := Vector2.ZERO
		for i: int in steps + 1:
			var a := TAU * i / steps + time * 4.0 * (1.0 if b % 2 == 0 else -1.0)
			var jitter := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.5, 1.5))
			var at := Vector2(cx + rx * cos(a), yc + ry * sin(a) + tilt * rx * cos(a)) + jitter
			if i > 0:
				var mid := a - PI / steps
				var behind := sin(mid) > 0.0
				if behind != front:
					if not behind:
						# A dark-blue edge under the near side makes the bolt pop on any color.
						_line(prev + Vector2.DOWN, at + Vector2.DOWN, Color(c_blue, 0.8))
					var c := c_cyan if behind else (c_white if i % 3 != 0 else c_cyan)
					_line(prev, at, Color(c, 0.6 if behind else 1.0))
			prev = at
	if not front:
		return
	# Sparks jumping off the body.
	for _i: int in 2 + int(shape.width() / 10.0):
		var p := Vector2(_rng.randf_range(shape.x0, shape.x1), _rng.randf_range(shape.y0 + body * 0.4, shape.y1))
		var out := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.2, 1.0)).normalized()
		for _k: int in 2:
			var q := p + out * 3.0 + Vector2(-out.y, out.x) * _rng.randf_range(-2.0, 2.0)
			_line(p, q, Color(c_white, 0.9))
			p = q


## Bleeding (piercing arrows), on top of any element: a pool spreading on the floor under
## the enemy, drawn behind it and peeking out below its feet.
func draw_bleed_behind(shape: Shape, remaining: float, seed_value: int) -> void:
	var w := shape.width()
	var grow := clampf(1.3 - remaining / 3.0, 0.4, 1.0)
	var rx := maxf(3.0, w * 0.5 * grow)
	var ry := maxf(2.0, roundf(rx * 0.3))
	var cx := (shape.x0 + shape.x1) / 2.0 + float(seed_value % 5 - 2)
	var cy := shape.y0 - ry + 1.0
	for yi: int in range(int(-ry), int(ry) + 1):
		var half := roundf(rx * sqrt(maxf(0.0, 1.0 - float(yi * yi) / (ry * ry))))
		if half < 1.0:
			continue
		_rect(cx - half, cy + yi, half * 2.0, 1.0, Color(c_blood, 0.85))
		_rect(cx - half, cy + yi, 1.0, 1.0, Color(c_blood_dark, 0.9))
		_rect(cx + half - 1.0, cy + yi, 1.0, 1.0, Color(c_blood_dark, 0.9))
	# A shine on the pool.
	_rect(cx - roundf(rx * 0.5), cy - roundf(ry * 0.4), maxf(1.0, roundf(rx * 0.3)), 1.0, Color(c_orange, 0.6))


## Bleeding over the sprite: gashes on the body that spurt droplets and drip, the drops
## running down and falling to the floor. Wounds spread over the outline, more on wider
## enemies, bigger on bigger ones.
func draw_bleed_front(shape: Shape, time: float, remaining: float, seed_value: int) -> void:
	_rng.seed = seed_value * 31 + 7
	var wounds := maxi(1, int(shape.width() / 7.0))
	var size := float(shape.scale)
	var fade := clampf(remaining / 0.5, 0.0, 1.0)
	for i: int in wounds:
		var wx := floorf(lerpf(shape.x0 + 2.0, shape.x1 - 3.0, (i + _rng.randf_range(0.2, 0.8)) / wounds))
		var col := shape.column(wx + 0.5)
		if col == Vector2.ZERO:
			continue
		var wy := floorf(lerpf(col.y, col.x, _rng.randf_range(0.45, 0.75)))
		# The gash: a dark slash with a bright red rim.
		var slant := 1.0 if i % 2 == 0 else -1.0
		for k: int in int(size) + 2:
			_rect(wx + k, floorf(wy + slant * k * 0.5), size, size, Color(c_blood_dark, fade))
			_rect(wx + k, floorf(wy + slant * k * 0.5) + size, size, 1.0, Color(c_blood, fade))
			_rect(wx + k, floorf(wy + slant * k * 0.5) - 1.0, size, 1.0, Color(c_blood, fade))
		# A trickle under it.
		var trickle := floorf((wy - col.y) * 0.5)
		_rect(wx, wy - trickle, size, trickle, Color(c_blood, 0.9 * fade))
		var period := 0.6 + _rng.randf() * 0.4
		var offset := _rng.randf()
		var t := fposmod(time / period + offset, 1.0)
		# A drop swells at the end of the trickle, then falls to the floor.
		var start := wy - trickle
		if t < 0.4:
			if t > 0.2:
				_rect(wx, start - size, size + 1.0, size, Color(c_blood, fade))
		else:
			var f := (t - 0.4) / 0.6
			var y := floorf(lerpf(start - size, shape.y0 - 1.0, f * f))
			_rect(wx, y, size + 1.0, size + 1.0, Color(c_blood, fade))
			_pixel(Vector2(wx, y + size + 1.0), Color(c_blood, 0.5 * fade))
		# Droplets spurting out of the wound in an arc.
		var side := -1.0 if wx < (shape.x0 + shape.x1) / 2.0 else 1.0
		for d: int in 2:
			var u := fposmod(time / period + offset + d * 0.5, 1.0)
			var reach := (5.0 + d * 3.0) * (1.0 + 0.5 * (shape.scale - 1))
			var p := Vector2(wx + side * reach * u, wy + 4.0 * u - 14.0 * u * u)
			_rect(floorf(p.x), floorf(p.y), size + 1.0, size + 1.0, Color(c_blood, fade * (1.0 - u * 0.4)))


func _pixel(at: Vector2, color: Color) -> void:
	_canvas.draw_rect(Rect2(floorf(at.x), -(floorf(at.y) + 1.0), 1.0, 1.0), color)


## A filled box from its bottom-left corner (world, y up).
func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	if w <= 0.0 or h <= 0.0:
		return
	_canvas.draw_rect(Rect2(x, -(y + h), w, h), color)


func _sparkle(at: Vector2, color: Color) -> void:
	_pixel(at, color)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_pixel(at + d, Color(color, 0.6))


func _line(a: Vector2, b: Vector2, color: Color) -> void:
	var steps := maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps + 1:
		_pixel(a.lerp(b, float(i) / steps), color)
