class_name CrumbleLook
extends RefCounted
## A boss of stone falling to pieces: its body, arms and all, sinks into the ground block by block, and every block
## that comes down is a part of the rubble it leaves (its corpse sprite). Picked with "crumbles" in enemies.json.

const CELL := 8


## A block of the body and the place in the rubble it falls to. Px from the middle of the body, y down.
class Piece:
	extends RefCounted
	var from: Vector2 = Vector2.ZERO
	var body: Rect2 = Rect2()
	var to: Vector2 = Vector2.ZERO
	var rubble: Rect2 = Rect2()
	## How much sooner than the others it breaks away.
	var loose: float = 0.0


var pieces: Array[Piece] = []
## How far the highest block falls, and where the ground is (px).
var height: float = 0.0
var ground: float = 0.0
var _half: float = 0.0
var _body: ImageTexture = null
var _white: ImageTexture = null
var _rubble: ImageTexture = null


## [param body]: the picture of the boss with [param middle] on its middle; [param tall]: how high its sprite is.
func _init(body: Image, middle: Vector2, rubble: Image, tall: float) -> void:
	ground = floorf(tall / 2.0)
	_half = rubble.get_width() / 2.0
	_body = ImageTexture.create_from_image(body)
	_rubble = ImageTexture.create_from_image(rubble)
	var white := body.duplicate() as Image
	for y: int in white.get_height():
		for x: int in white.get_width():
			white.set_pixel(x, y, Color(1, 1, 1, white.get_pixel(x, y).a))
	_white = ImageTexture.create_from_image(white)
	var blocks := _cells(body)
	var places := _cells(rubble)
	var corner := Vector2(-floorf(_half), ground - rubble.get_height())
	for i: int in blocks.size():
		var p := Piece.new()
		p.body = blocks[i]
		p.from = blocks[i].position - middle
		if not places.is_empty():
			p.rubble = places[i * places.size() / blocks.size()]
			p.to = p.rubble.position + corner
		p.loose = float(absi(hash(Vector2i(i, 7))) % 100) / 100.0
		height = maxf(height, p.to.y - p.from.y)
		pieces.append(p)


## The filled blocks of [param image], the lowest first.
static func _cells(image: Image) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var size := image.get_size()
	for y: int in range(size.y - CELL, -CELL, -CELL):
		for x: int in range(0, size.x, CELL):
			var r := Rect2i(x, y, CELL, CELL).intersection(Rect2i(Vector2i.ZERO, size))
			if not image.get_region(r).is_invisible():
				out.append(Rect2(r))
	return out


## How far [param p] still is above its place in the rubble (px; 0 or less: it lies there), [param done] (0-1) of the way.
func above(p: Piece, done: float) -> float:
	return p.to.y - p.from.y - height * pow(minf(1.0, done / 0.9), 1.8) * (1.0 + 0.3 * p.loose)


func draw(on: Node2D, at: Vector2, done: float, flash: bool) -> void:
	if done <= 0.0:
		for p: Piece in pieces:
			on.draw_texture_rect_region(_white if flash else _body, Rect2(at + p.from, p.body.size), p.body)
		return
	for p: Piece in pieces:
		if above(p, done) <= 0.0:
			on.draw_texture_rect_region(_rubble, Rect2(at + p.to, p.rubble.size), p.rubble)
	for p: Piece in pieces:
		var up := above(p, done)
		if up > 0.0:
			var near := 1.0 - clampf(up / 18.0, 0.0, 1.0)
			var x := roundf(lerpf(p.from.x, p.to.x, near) + sin(done * 40.0 + p.loose * 9.0) * done)
			on.draw_texture_rect_region(_body, Rect2(at + Vector2(x, roundf(p.to.y - up)), p.body.size), p.body)
	# Dust rolls out along the ground.
	for i: int in 12:
		var k := fmod(done * 2.6 + i / 12.0, 1.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var puff := at + Vector2(side * (_half * 0.55 + k * 20.0 + i % 5), ground - 2.0 - k * (4.0 + i % 4 * 2.0)).round()
		var r := 2.0 + roundf(k * 3.0)
		on.draw_rect(Rect2(puff - Vector2(r, r * 0.5), Vector2(r * 2.0, r)), Color(0.72, 0.69, 0.63, 0.55 * (1.0 - k) * sin(PI * minf(1.0, done))))
