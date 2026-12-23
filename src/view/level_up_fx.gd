class_name LevelUpFx
extends RefCounted
## The light around the hero on a new level: a column of it from above that narrows away, rings
## running out over the ground, and sparks rising. Whole art pixels, drawn on the game view
## (world x, -world y).

const GOLD := Color("#ffcd75")
const PALE := Color("#fff3c4")
const SPARKS := 18
const COLUMN_HEIGHT := 96.0


## The column and rings, behind the hero whose feet are at [param feet] (x, -y); [param k] is
## how far along it is, 0-1.
static func draw_behind(canvas: CanvasItem, feet: Vector2, k: float) -> void:
	var at := feet.floor()
	for i: int in 2:
		var rk := clampf(k * 1.6 - i * 0.25, 0.0, 1.0)
		if rk > 0.0 and rk < 1.0:
			_ring(canvas, at, 6.0 + 40.0 * (1.0 - pow(1.0 - rk, 2.0)), Color(GOLD if i == 0 else PALE, 1.0 - rk))
	var fade := minf(1.0, k * 10.0) * (1.0 - smoothstep(0.35, 0.85, k))
	if fade <= 0.0:
		return
	var half := roundf(lerpf(13.0, 5.0, smoothstep(0.1, 0.85, k)))
	# Brighter toward the middle, and fading out upward in steps.
	for band: int in 3:
		var w := half - band * roundf(half / 3.0)
		for step: int in 6:
			var h := COLUMN_HEIGHT / 6.0
			var alpha := 0.24 * fade * (1.0 - step / 6.0)
			canvas.draw_rect(Rect2(at.x - w, at.y - h * (step + 1), w * 2.0, h), Color(PALE if band == 2 else GOLD, alpha))


## Sparks rising around the hero, in front of them.
static func draw_front(canvas: CanvasItem, feet: Vector2, k: float) -> void:
	for i: int in SPARKS:
		# Spread by the golden ratio, so they never line up.
		var spread := fmod(i * 0.618, 1.0)
		var t := k * 1.5 - spread * 0.5
		if t <= 0.0 or t >= 1.0:
			continue
		var x := feet.x + (fmod(i * 0.381, 1.0) - 0.5) * 34.0 + sin(t * 9.0 + i) * 2.0
		var y := feet.y + 3.0 - t * (26.0 + 26.0 * fmod(i * 0.271, 1.0))
		var color := Color(PALE if i % 3 == 0 else GOLD, 1.0 - t * t)
		canvas.draw_rect(Rect2(floorf(x), floorf(y), 1.0, 2.0 if i % 2 == 0 else 1.0), color)


## A ring lying on the ground.
static func _ring(canvas: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var steps := int(r * 5.0)
	var last := Vector2.INF
	for i: int in steps:
		var a := TAU * i / steps
		var pt := (at + Vector2(cos(a) * r, sin(a) * r * 0.5)).floor()
		if pt != last:
			canvas.draw_rect(Rect2(pt, Vector2.ONE), color)
		last = pt
