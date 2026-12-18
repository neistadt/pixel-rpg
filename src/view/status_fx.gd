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


## A stylized block of ice: a see-through front face with the enemy inside, a lighter top
## face, chipped corners, a dark rim, white glints and a twinkle. Cracks show as it thaws.
func _ice(shape: Shape, time: float, remaining: float, seed_value: int) -> void:
	var pad := 2.0
	var x0 := floorf(shape.x0 - pad)
	var x1 := ceilf(shape.x1 + pad)
	var y0 := floorf(shape.y0 - 1.0)
	var y1 := ceilf(shape.y1 + pad)
	var w := x1 - x0
	var h := y1 - y0
	var depth := maxf(3.0, roundf(h * 0.22))
	var top := y1 + depth
	var rim := Color(c_blue, 0.95)
	# Faces.
	_rect(x0, y0, w, h, Color(c_ice, 0.38))
	_rect(x0, y1, w, depth, Color(0.86, 0.96, 1.0, 0.7))
	# Inner shading: a darker band at the bottom, a light streak down the left side.
	_rect(x0 + 1.0, y0 + 1.0, w - 2.0, maxf(1.0, roundf(h * 0.18)), Color(c_sky, 0.35))
	_rect(x0 + 1.0, y0 + 2.0, 1.0, h - 3.0, Color(c_white, 0.5))
	# Rim, with the corners chipped off.
	_rect(x0 + 1.0, y0, w - 2.0, 1.0, rim)
	_rect(x0 + 1.0, top - 1.0, w - 2.0, 1.0, rim)
	_rect(x0, y0 + 1.0, 1.0, depth + h - 2.0, rim)
	_rect(x1 - 1.0, y0 + 1.0, 1.0, depth + h - 2.0, rim)
	# The edge between the top and front faces catches the light.
	_rect(x0 + 1.0, y1, w - 2.0, 1.0, Color(c_white, 0.9))
	# Glints: two diagonal streaks across the front face.
	var glint := maxf(3.0, roundf(minf(w, h) * 0.35))
	for i: int in int(glint):
		_pixel(Vector2(x0 + 2.0 + i, y0 + h * 0.4 + i), Color(c_white, 0.6))
		if i < glint - 2.0:
			_pixel(Vector2(x0 + 4.0 + i, y0 + h * 0.4 + i), Color(c_white, 0.35))
	# Frost creeping along the floor at its base.
	for xi: int in int(w):
		if (xi + seed_value) % 3 != 0:
			_pixel(Vector2(x0 + xi, y0 - 1.0), Color(c_white if xi % 2 == 0 else c_ice, 0.6))
	# A twinkle that hops between corners.
	var corners: Array[Vector2] = [Vector2(x1 - 3.0, top - 2.0), Vector2(x0 + 2.0, y1 - 2.0), Vector2(x1 - 3.0, y0 + 3.0)]
	var which := int(time * 1.7 + seed_value) % corners.size()
	if fposmod(time * 1.7, 1.0) < 0.6:
		_sparkle(corners[which], c_white)
	# Cracks as it's about to thaw.
	if remaining < 0.8:
		_rng.seed = seed_value
		var p := Vector2(x0 + w * _rng.randf_range(0.3, 0.7), top - 1.0)
		var steps := int(remaining < 0.4) + 3
		for _i: int in steps:
			var q := p + Vector2(_rng.randf_range(-3.0, 3.0), -h / 4.0)
			_line(p, q, Color(c_white, 0.9))
			p = q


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
