class_name MeltLook
extends RefCounted
## A boss of slime melting down into the corpse it leaves: its outline sinks and spreads into the corpse's, some of it
## faster than the rest, and what is on it goes along, until it has become the corpse pixel by pixel (David, Dec 25: the
## squashed body turned into another picture all at once). Loose bits of the corpse come tumbling down beside it.

const STEPS := 40
## How much sooner the quickest columns sink than the slowest (share of the melting), and how wide such a drip is (px).
const DRIPS := 0.3
const DRIP := 5
## The body's colors make way for the corpse's from here on.
const TURNS := 0.45
## Loose bits fall from this high (px), the first of them from here on.
const TUMBLE := 22.0
const BITS_FROM := 0.35

## Both on canvases of this size, standing on the same line.
var size: Vector2i = Vector2i.ZERO
var _body: Image
## The corpse in one piece, and the bits around it: where each is.
var _corpse: Image
var _bits: Array[Array] = []
## Column -> its uppermost and lowest filled pixel, or (-1, -1).
var _body_columns: Array[Vector2i] = []
var _corpse_columns: Array[Vector2i] = []
var _whole: Image
var _made: Dictionary[int, ImageTexture] = {}


func _init(body: Image, corpse: Image) -> void:
	size = Vector2i(maxi(body.get_width(), corpse.get_width()), maxi(body.get_height(), corpse.get_height()))
	_body = _on_canvas(body)
	_whole = _on_canvas(corpse)
	_corpse = _whole.duplicate()
	var parts := _parts(_whole)
	for i: int in range(1, parts.size()):
		_bits.append(parts[i])
		for at: Vector2i in parts[i]:
			_corpse.set_pixelv(at, Color.TRANSPARENT)
	_body_columns = _columns(_body)
	_corpse_columns = _columns(_corpse)


func _on_canvas(image: Image) -> Image:
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var from := image.duplicate() as Image
	from.convert(Image.FORMAT_RGBA8)
	out.blit_rect(from, Rect2i(Vector2i.ZERO, from.get_size()), Vector2i((size.x - from.get_width()) / 2, size.y - from.get_height()))
	return out


## The filled pixels that hang together, the biggest part first.
static func _parts(image: Image) -> Array[Array]:
	var out: Array[Array] = []
	var seen: Dictionary[Vector2i, bool] = {}
	var all := Rect2i(Vector2i.ZERO, image.get_size())
	for y: int in all.size.y:
		for x: int in all.size.x:
			if seen.has(Vector2i(x, y)) or image.get_pixel(x, y).a < 0.5:
				continue
			var part: Array[Vector2i] = [Vector2i(x, y)]
			seen[part[0]] = true
			var k := 0
			while k < part.size():
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var to := part[k] + d
					if all.has_point(to) and not seen.has(to) and image.get_pixelv(to).a >= 0.5:
						seen[to] = true
						part.append(to)
				k += 1
			out.append(part)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	return out


static func _columns(image: Image) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x: int in image.get_width():
		var column := Vector2i(-1, -1)
		for y: int in image.get_height():
			if image.get_pixel(x, y).a >= 0.5:
				column = Vector2i(y if column.x < 0 else column.x, y)
		out.append(column)
	return out


## The first and last column with anything in it.
static func _sides(columns: Array[Vector2i]) -> Vector2:
	var out := Vector2(-1.0, -1.0)
	for x: int in columns.size():
		if columns[x].x >= 0:
			out = Vector2(x if out.x < 0.0 else out.x, x)
	return out


## The picture [param done] (0: the body, 1: the corpse) of the way.
func texture(done: float) -> ImageTexture:
	var step := roundi(clampf(done, 0.0, 1.0) * STEPS)
	if not _made.has(step):
		_made[step] = ImageTexture.create_from_image(picture(float(step) / STEPS))
	return _made[step]


func picture(done: float) -> Image:
	if done <= 0.0:
		return _body.duplicate()
	if done >= 1.0:
		return _whole.duplicate()
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var from := _sides(_body_columns)
	var to := _sides(_corpse_columns)
	var spread := smoothstep(0.0, 1.0, done)
	var left := roundi(lerpf(from.x, to.x, spread))
	var right := roundi(lerpf(from.y, to.y, spread))
	var turned := smoothstep(TURNS, 1.0, done)
	for x: int in range(left, right + 1):
		var share := float(x - left) / maxi(1, right - left)
		var body_x := roundi(lerpf(from.x, from.y, share))
		var corpse_x := roundi(lerpf(to.x, to.y, share))
		var was := _body_columns[body_x]
		var will := _corpse_columns[corpse_x]
		if was.x < 0 or will.x < 0:
			continue
		var early := lerpf(_drip(x / DRIP), _drip(x / DRIP + 1), smoothstep(0.0, 1.0, float(x % DRIP) / DRIP))
		var sunk := smoothstep(0.0, 1.0, clampf(done * (1.0 + DRIPS) - DRIPS * early, 0.0, 1.0))
		var top := roundi(lerpf(was.x, will.x, sunk))
		var bottom := roundi(lerpf(was.y, will.y, sunk))
		for y: int in range(top, bottom + 1):
			var down := float(y - top) / maxi(1, bottom - top)
			var is_corpse := _grain(x, y) < turned
			var color := _corpse.get_pixel(corpse_x, roundi(lerpf(will.x, will.y, down))) if is_corpse else _body.get_pixel(body_x, roundi(lerpf(was.x, was.y, down)))
			if color.a >= 0.5:
				out.set_pixel(x, y, color)
	for i: int in _bits.size():
		var fell := (done - BITS_FROM) / (1.0 - BITS_FROM) * (1.0 + 0.5 * float(i) / _bits.size()) - 0.5 * float(i) / _bits.size()
		if fell <= 0.0:
			continue
		var above := roundi(TUMBLE * (1.0 - fell * fell)) if fell < 1.0 else 0
		for at: Vector2i in _bits[i]:
			if at.y >= above:
				out.set_pixel(at.x, at.y - above, _whole.get_pixelv(at))
	return out


static func _drip(column: int) -> float:
	return float(absi(hash(Vector2i(column, 5))) % 100) / 100.0


## When the pixel at ([param x], [param y]) turns: evenly spread over 0-1, neighbors far apart.
static func _grain(x: int, y: int) -> float:
	return (float(absi(hash(Vector2i(x, y))) % 97) + 0.5) / 97.0
