class_name MagicLook
extends RefCounted
## How magic looks: what flies through the world, the ward around the hero, and the wheel of spells on the attack
## button. Drawn by [GameView] (world y up, screen y down).

## The colors of a ward, light to dark.
const WARD: Array[Color] = [Color("#f4f4f4"), Color("#c9b6ff"), Color("#8b76e8"), Color("#5b4bb0")]
const FIRE: Array[Color] = [Color("#f4f4f4"), Color("#ffcd75"), Color("#ef7d57"), Color("#b13e53")]
const ZAP: Array[Color] = [Color("#ffffff"), Color("#ffe9a8"), Color("#73eff7")]
const ICE: Array[Color] = [Color("#f4f4f4"), Color("#73eff7"), Color("#41a6f6")]
const EDGE := Color("#3b5dc9")
const BUBBLE := Vector2(13.0, 15.0)
const MANA := Color("#41a6f6")
## A spell that can't be cast yet: its slice, and the part of it that has recharged.
const GREY := Color("#45464d")
const GREY_LIT := Color("#6d6e76")

var _rng := RandomNumberGenerator.new()
## Icons without their colors, by their icons.
var _greys: Dictionary[Texture2D, Texture2D] = {}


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


## A splinter of ice with its glitter.
func draw_lance(view: GameView, a: Actors.Arrow, time: float) -> void:
	_rng.seed = int(time * 30.0) + int(a.range_left)
	var at := Vector2(a.x, a.y)
	var side := a.dir.orthogonal()
	for i: int in 18:
		for k: int in range(-2, 3):
			if absi(k) <= (2 if i > 3 and i < 11 else 1 if i < 15 else 0):
				view._pixel(at + a.dir * (4.0 - i) + side * float(k), ICE[0 if k == 0 and i < 9 else 1 if absi(k) < 2 else 2])
	for _i: int in 6:
		view._pixel(at - a.dir * _rng.randf_range(10.0, 24.0) + side * _rng.randf_range(-4.0, 4.0), ICE[_rng.randi_range(0, 1)])


## Arms that wind inward, faster and tighter.
func draw_vortex(view: GameView, w: Actors.Wave, fade: float) -> void:
	var t := w.age / Actors.Wave.DURATION
	for arm: int in 6:
		for k: int in 26:
			var along := k / 26.0
			var out := w.max_radius * (1.0 - t * 0.75) * along
			var at := Vector2(w.x, w.y) + Vector2.from_angle(TAU * arm / 6.0 - along * 2.6 + t * 5.0) * out
			var thick := 2.0 if k % 3 != 0 else 1.0
			view.draw_rect(Rect2(floorf(at.x), -(floorf(at.y) + thick), thick, thick), Color(WARD[1 + arm % 3], minf(1.0, fade * 2.2) * (1.0 - along * 0.6)))


## Gusts going round and outward.
func draw_wind(view: GameView, w: Actors.Wave, r: float, fade: float) -> void:
	_rng.seed = int(w.x * 7.0) + int(w.y)
	for i: int in 22:
		var a := TAU * i / 22.0 + _rng.randf_range(-0.1, 0.1) + w.age * 2.5
		var out := r * _rng.randf_range(0.55, 1.0)
		var long := _rng.randi_range(14, 26)
		var c: Color = [Color("#f4f4f4"), Color("#bfeee0"), Color("#73c9b4")][i % 3]
		for k: int in long:
			# Each streak curls in behind itself.
			var at := Vector2(w.x, w.y) + Vector2.from_angle(a - k * 1.3 / maxf(out, 8.0)) * (out - k * k * 0.03)
			var thick := 2.0 if k < long * 0.6 else 1.0
			view.draw_rect(Rect2(floorf(at.x), -(floorf(at.y) + thick), thick, thick), Color(c, minf(1.0, fade * 1.8) * (1.0 - float(k) / long)))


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

## The spells around the attack button at [param at], [param r] big: each a slice in its own color. The one that lifting
## the thumb casts ([param picked], -1 = none) comes out of the wheel, bright and named. Grey: can't be cast yet.
func draw_wheel(hud: CanvasItem, w: GameWorld, at: Vector2, r: float, inward: float, picked: int, u: float, safe: Rect2, font: PixelAssets.PixelFont, icon: Callable) -> void:
	var m := w.magic
	var ids := m.usable(w.weapon)
	var up := _open(m)
	var ways := Gestures.SpellFlick.ways_for(ids.size(), inward)
	var wide := PI / maxi(1, ids.size())
	var outer := lerpf(r, r * 1.95, up)
	for i: int in ids.size():
		var d := m.find(ids[i])
		var on := i == picked
		var color := d.color if d != null else Color("#566c86")
		var left := m.recharge(ids[i], w.tuning())
		var ready := m.is_ready(ids[i], w.tuning())
		if not ready:
			color = GREY
		elif on:
			color = color.lightened(0.1)
		elif picked >= 0:
			color = color.darkened(0.2)
		# Apart from each other by the same gap all along.
		var from := at + ways[i] * (u * 1.5 / sin(wide / 2.0) + (r * 0.07 if on else 0.0))
		var way := ways[i].angle()
		hud.draw_colored_polygon(slice(from, outer, way, wide), Color(color, 0.92 * up))
		if ready:
			hud.draw_colored_polygon(crust(from, outer, u * 3.0, way, wide), Color(color.lightened(0.3), up))
		elif left < 1.0:
			# Fills up again from the tip.
			hud.draw_colored_polygon(slice(from, outer * (1.0 - left) + 1.0, way, wide), Color(GREY_LIT, 0.92 * up))
		var rim := slice(from, outer, way, wide)
		rim.append(rim[0])
		hud.draw_polyline(rim, Color("#f4f4f4") if on else Color(0.1, 0.11, 0.17, up), u * (1.5 if on else 1.0), true)
		var tex: Texture2D = icon.call(ids[i]) if d != null else null
		if tex != null:
			if not ready:
				tex = grey(tex)
			var k := maxf(1.0, roundf(r * 0.95 / tex.get_width()))
			var size := tex.get_size() * k
			hud.draw_texture_rect(tex, Rect2((from + ways[i] * outer * 0.68 - size / 2.0).floor(), size), false, Color(1.0, 1.0, 1.0, up * (1.0 if ready else 0.7)))
	if picked < 0 or m.find(ids[picked]) == null:
		return
	var label := m.find(ids[picked]).display_name.to_upper()
	# Above the wheel, where no thumb is, and never off the screen.
	var long := PixelText.width(font, label) * u
	var x := clampf(at.x - long / 2.0, safe.position.x + 3.0 * u, maxf(safe.position.x + 3.0 * u, safe.end.x - long - 3.0 * u))
	var line := Vector2(x, at.y - r * 2.2 - font.height * u).round()
	hud.draw_rect(Rect2(line - Vector2(3.0, 2.0) * u, Vector2(long + 6.0 * u, (font.height + 4.0) * u)), Color(0.1, 0.11, 0.17, 0.9))
	PixelText.draw(hud, font, label, line, u, Color("#ffcd75") if m.is_ready(ids[picked], w.tuning()) else Color("#94b0c2"))


## The wheel at rest, in the menus: a slice for each of the spells in [param ids] ("" = an empty slot), [param picked] stands out.
static func draw_fan(on: CanvasItem, m: Magic, ids: Array[String], at: Vector2, outer: float, inward: float, picked: int, u: float) -> void:
	var ways := Gestures.SpellFlick.ways_for(ids.size(), inward)
	var wide := PI / maxi(1, ids.size())
	for i: int in ids.size():
		var d := m.find(ids[i])
		var color := d.color if d != null else Color("#333c57")
		if picked >= 0 and i != picked:
			color = color.darkened(0.2)
		# Apart from each other by the same gap all along.
		var from := at + ways[i] * (u * 0.5 / sin(wide / 2.0) + (outer * 0.05 if i == picked else 0.0))
		var way := ways[i].angle()
		on.draw_colored_polygon(slice(from, outer, way, wide), color)
		on.draw_colored_polygon(crust(from, outer, outer * 0.07, way, wide), color.lightened(0.3))
		var rim := slice(from, outer, way, wide)
		rim.append(rim[0])
		on.draw_polyline(rim, Color("#f4f4f4") if i == picked else Color("#1a1c2c"), u * (1.5 if i == picked else 0.5), true)


## The slice of a wheel with [param many] under [param to], from its middle, or -1.
static func slice_at(to: Vector2, outer: float, many: int, inward: float) -> int:
	if to.length() > outer:
		return -1
	var ways := Gestures.SpellFlick.ways_for(many, inward)
	for i: int in many:
		if absf(to.angle_to(ways[i])) <= PI / many / 2.0:
			return i
	return -1


## [param tex] without its colors.
func grey(tex: Texture2D) -> Texture2D:
	if tex == null or _greys.has(tex):
		return _greys.get(tex, null)
	var img := tex.get_image()
	img.adjust_bcs(1.0, 1.0, 0.0)
	_greys[tex] = ImageTexture.create_from_image(img)
	return _greys[tex]


## How big the attack button is under the wheel, of its size at rest: it shrinks away under the thumb as the wheel opens.
static func button_size(m: Magic) -> float:
	return lerpf(1.0, 0.42, _open(m))


## How far the wheel has opened (0 to 1).
static func _open(m: Magic) -> float:
	return clampf((m.held - Magic.WHEEL_AFTER) / 0.08, 0.0, 1.0)


## A slice of a pizza around [param at], [param wide] radians of it.
static func slice(at: Vector2, outer: float, way: float, wide: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var steps := maxi(6, int(wide * 16.0))
	for i: int in steps + 1:
		out.append(at + Vector2.from_angle(way + wide * (float(i) / steps - 0.5)) * outer)
	out.append(at)
	return out


## The crust of [method slice], [param thick] of it.
static func crust(at: Vector2, outer: float, thick: float, way: float, wide: float) -> PackedVector2Array:
	var out := slice(at, outer, way, wide)
	out.remove_at(out.size() - 1)
	var inside := slice(at, outer - thick, way, wide)
	inside.remove_at(inside.size() - 1)
	inside.reverse()
	out.append_array(inside)
	return out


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
