class_name MagicLook
extends RefCounted
## How magic looks: what flies through the world, the ward around the hero, and the wheel of spells on the attack
## button. Drawn by [GameView] (world y up, screen y down).

## The wheel, in radii of the attack button: how far out its spells are, and how big.
const OUT := 1.36
const SPELL := 0.56
const MIDDLE := 0.72
## The colors of a ward, light to dark.
const WARD: Array[Color] = [Color("#f4f4f4"), Color("#c9b6ff"), Color("#8b76e8"), Color("#5b4bb0")]
const FIRE: Array[Color] = [Color("#f4f4f4"), Color("#ffcd75"), Color("#ef7d57"), Color("#b13e53")]
const ZAP: Array[Color] = [Color("#ffffff"), Color("#ffe9a8"), Color("#73eff7")]
const EDGE := Color("#3b5dc9")
const BUBBLE := Vector2(13.0, 15.0)

var _rng := RandomNumberGenerator.new()


## The middle of the hero's ward.
static func heart(p: Actors.Player) -> Vector2:
	return Vector2(p.x, p.y + 5.0)


## A ball of fire with its tail.
func draw_fireball(view: GameView, a: Actors.Arrow, time: float) -> void:
	_rng.seed = int(time * 30.0) + int(a.range_left)
	var at := Vector2(a.x, a.y)
	var side := a.dir.orthogonal()
	for i: int in 16:
		var back := _rng.randf_range(3.0, 15.0)
		var wide := (15.0 - back) * 0.28
		view._pixel(at - a.dir * back + side * _rng.randf_range(-wide, wide), FIRE[clampi(int(back / 4.0), 1, 3)])
	for y: int in range(-4, 5):
		for x: int in range(-4, 5):
			var d := Vector2(x, y).length() + _rng.randf_range(0.0, 0.7)
			if d < 4.4:
				view._pixel(at + Vector2(x, y), FIRE[0 if d < 1.6 else 1 if d < 3.0 else 2])


## Lightning from enemy to enemy: jagged, and another shape every frame.
func draw_bolts(view: GameView, m: Magic, time: float) -> void:
	for b: Actors.Bolt in m.bolts:
		var t := b.age / Actors.Bolt.DURATION
		var fade := 1.0 - t * t
		_rng.seed = int(time * 24.0)
		for i: int in b.way.size() - 1:
			for strand: int in 2:
				_zap(view, b.way[i], b.way[i + 1], 5.0 if strand == 0 else 9.0, Color(ZAP[2 if strand == 0 else 1], fade * (1.0 if strand == 0 else 0.6)), strand == 0 and t < 0.6)
			for _k: int in 5:
				view._pixel(b.way[i + 1] + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0)), Color(ZAP[0], fade))


func _zap(view: GameView, from: Vector2, to: Vector2, wild: float, color: Color, thick: bool) -> void:
	var n := maxi(2, int(from.distance_to(to) / 8.0))
	var side := (to - from).normalized().orthogonal()
	var last := from
	for i: int in range(1, n + 1):
		var next := from.lerp(to, float(i) / n)
		if i < n:
			next += side * _rng.randf_range(-wild, wild)
		if thick:
			# A dark edge, so that it stands out in daylight as well.
			for d: Vector2 in [Vector2(-2.0, 0.0), Vector2(2.0, 0.0), Vector2(0.0, -2.0), Vector2(0.0, 2.0)]:
				view._pixel_line(last + d, next + d, Color(EDGE, color.a * 0.8))
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				view._pixel_line(last + d, next + d, color)
			view._pixel_line(last, next, Color(ZAP[0], color.a))
		else:
			view._pixel_line(last, next, color)
		last = next


## The ward: a bubble, with a shard going round it for every blow it still takes. Its back goes behind the hero.
func draw_ward(view: GameView, w: GameWorld, behind: bool) -> void:
	var m := w.magic
	var at := heart(w.player)
	if m.ward > 0:
		var lit := m.glint > 0.0
		var steps := 88
		if behind:
			for y: int in range(-int(BUBBLE.y) + 1, int(BUBBLE.y)):
				var half := floorf(BUBBLE.x * sqrt(1.0 - (y * y) / (BUBBLE.y * BUBBLE.y)))
				view.draw_rect(Rect2(floorf(at.x) - half, -(floorf(at.y) + y + 1.0), half * 2.0 + 1.0, 1.0), Color(WARD[2], 0.5 if lit else 0.24))
		for i: int in steps:
			var a := TAU * i / steps
			if (sin(a) > 0.0) != behind:
				continue
			# Light runs round its rim.
			var near := 0.5 + 0.5 * cos(a - w.time * 2.0)
			var c := WARD[0] if lit else WARD[2].lerp(WARD[1], near)
			view._pixel(at + Vector2(cos(a) * (BUBBLE.x + 1.0), sin(a) * (BUBBLE.y + 1.0)), Color(WARD[3], 0.8))
			view._pixel(at + Vector2(cos(a) * BUBBLE.x, sin(a) * BUBBLE.y), c)
		if not behind:
			for k: int in 7:
				view._pixel(at + Vector2(-8.0 + k * 0.5, 5.0 + k), Color(WARD[0], 0.55))
		for i: int in m.ward:
			var a := w.time * 1.8 + TAU * i / m.ward
			if (sin(a) > 0.0) == behind:
				_shard(view, at + Vector2(cos(a) * (BUBBLE.x + 3.0), sin(a) * 7.0 - 2.0), 1.0)
	elif not behind and m.shattered < Magic.SHATTER:
		var k := m.shattered / Magic.SHATTER
		for i: int in 18:
			var a := TAU * i / 18.0 + (i % 3) * 0.15
			var out := Vector2(cos(a) * BUBBLE.x, sin(a) * BUBBLE.y) * (1.0 + (0.8 + (i % 4) * 0.35) * (1.0 - (1.0 - k) * (1.0 - k)))
			_shard(view, at + out - Vector2(0.0, 12.0 * k * k), 1.0 - k)


func _shard(view: GameView, at: Vector2, fade: float) -> void:
	for d: Vector2 in [Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2.LEFT * 2.0, Vector2.RIGHT * 2.0, Vector2.UP * 3.0, Vector2.DOWN * 3.0]:
		view._pixel(at + d, Color(WARD[3], fade))
	for d: Vector2 in [Vector2.UP * 2.0, Vector2.DOWN * 2.0, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		view._pixel(at + d, Color(WARD[1 if d.x <= 0.0 else 2], fade))
	view._pixel(at, Color(WARD[0], fade))


# ------------------------------------------------------------------ the wheel

## The spells around the attack button at [param at], [param r] big, the one that lifting the thumb casts
## ([param picked], -1 = none) bigger and named. [param face]: draws a round button, as [method GameView._draw_face].
func draw_wheel(hud: CanvasItem, w: GameWorld, at: Vector2, r: float, inward: float, picked: int, u: float, safe: Rect2, font: PixelAssets.PixelFont, icon: Callable, face: Callable) -> void:
	var m := w.magic
	var ids := m.usable(w.weapon)
	var up := clampf((m.held - Magic.WHEEL_AFTER) / 0.08, 0.0, 1.0)
	hud.draw_circle(at, r * (OUT + SPELL + 0.06), Color(0.1, 0.11, 0.17, 0.55 * up))
	var ways := Gestures.SpellFlick.ways_for(ids.size(), inward)
	for i: int in ids.size():
		var d := m.find(ids[i])
		var on := i == picked
		var size := r * SPELL * (1.16 if on else 1.0) * up
		var spot := at + ways[i] * r * OUT * up
		if size < 2.0:
			continue
		var ready := m.is_ready(ids[i], w.tuning())
		face.call(spot, size, Color("#ffcd75") if on and ready else Color("#566c86") if ready else Color("#333c57"), icon.call(ids[i]) if d != null else null)
		draw_recharge(hud, spot, size - u, m.recharge(ids[i], w.tuning()))
		if on:
			hud.draw_arc(spot, size + u, 0.0, TAU, 40, Color("#f4f4f4"), u * 1.5)
	if picked < 0 or m.find(ids[picked]) == null:
		return
	var label := m.find(ids[picked]).display_name.to_upper()
	# Above the wheel, where no thumb is, and never off the screen.
	var wide := PixelText.width(font, label) * u
	var x := clampf(at.x - wide / 2.0, safe.position.x + 3.0 * u, maxf(safe.position.x + 3.0 * u, safe.end.x - wide - 3.0 * u))
	var line := Vector2(x, at.y - r * (OUT + SPELL + 0.2) - font.height * u).round()
	hud.draw_rect(Rect2(line - Vector2(3.0, 2.0) * u, Vector2(wide + 6.0 * u, (font.height + 4.0) * u)), Color(0.1, 0.11, 0.17, 0.9))
	PixelText.draw(hud, font, label, line, u, Color("#ffcd75") if m.is_ready(ids[picked], w.tuning()) else Color("#94b0c2"))


## A shade over a round button that goes round and off as its spell recharges ([param left]: 1 = just cast).
static func draw_recharge(hud: CanvasItem, at: Vector2, r: float, left: float) -> void:
	if left <= 0.0:
		return
	if left >= 1.0:
		hud.draw_circle(at, r, Color(0.1, 0.11, 0.17, 0.65))
		return
	var points := PackedVector2Array([at])
	var steps := maxi(3, int(40.0 * left))
	for i: int in steps + 1:
		points.append(at + Vector2.from_angle(-PI / 2.0 - TAU * left * i / steps) * r)
	hud.draw_colored_polygon(points, Color(0.1, 0.11, 0.17, 0.65))
