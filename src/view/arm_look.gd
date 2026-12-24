class_name ArmLook
extends RefCounted
## Stone arms that punch ([EnemyDef.Fist]): an upper arm, a forearm and a fist, joined to the body at the shoulder.
## They hang at its sides; the one on the side of the hero draws back, elbow first, and is thrust out while the body
## leans into it and the other arm comes up as a guard. Where a punch lands is decided by
## [method Actors.Enemy.fist_pos]; the arm follows that.

enum Part { UPPER, FORE, FIST }

const TURNS := 48
## Straight down (y up).
const HANGING := Vector2(0.0, -1.0)
## How long an arm takes to rise from rest, or to sink back (s).
const RAISE := 0.3
const SINK := 0.3
## The fist is drawn this far short of the furthest spot it hits (px): its knuckles reach there.
const KNUCKLES := 4.0
## Where the fists of one that sits rest (px from its middle, y up).
const SITS_ON := -20.0


## One arm: joints from the middle of the body (px, y up).
class Arm:
	extends RefCounted
	var shoulder: Vector2 = Vector2.ZERO
	var elbow: Vector2 = Vector2.ZERO
	var fist: Vector2 = Vector2.ZERO
	## Where the knuckles point.
	var way: Vector2 = HANGING
	var behind: bool = false
	var blinks: bool = false
	## Fists coming at us look bigger, those going away smaller (px).
	var grown: int = 0


class Drawn:
	extends RefCounted
	var texture: ImageTexture = null
	var white: ImageTexture = null
	var middle: Vector2 = Vector2.ZERO


var _drawn: Dictionary[String, Drawn] = {}


## How far the punch is out, 0-1.
static func thrust(e: Actors.Enemy) -> float:
	if e.def.fist == null or e.fist_state != Actors.Enemy.FistState.SWING:
		return 0.0
	return clampf(e.fist_extent() / maxf(1.0, e.def.fist.reach), 0.0, 1.0)


## How far the body leans back before a punch and into it (px, y up).
static func lean(e: Actors.Enemy) -> Vector2:
	if e.def.fist == null:
		return Vector2.ZERO
	if e.fist_state == Actors.Enemy.FistState.WINDUP:
		return -e.fist_dir * 3.0 * smoothstep(0.0, RAISE, e.fist_time)
	return e.fist_dir * 6.0 * thrust(e)


## The left and the right arm of [param e] right now.
static func arms(e: Actors.Enemy, time: float) -> Array[Arm]:
	var f := e.def.fist
	var out: Array[Arm] = []
	var body := lean(e)
	if e.sitting():
		# Lower shoulders, the fists on the ground beside it.
		body.y -= e.def.sits.drops[e.def.sits.stage(e.risen)]
	var state := e.fist_state
	var dir := e.fist_dir
	for side: float in [-1.0, 1.0]:
		var a := Arm.new()
		a.shoulder = Vector2(f.shoulder.x * side, f.shoulder.y) + body
		# At rest: hanging, elbows out, swinging a little as it walks.
		var sway := sin(time * 5.0) * side * minf(2.0, Vector2(e.vx, e.vy).length() * 0.1)
		var rest := a.shoulder + Vector2(side * f.arm * 0.35, -f.arm * 1.45 + sway)
		if e.sitting():
			rest.y = maxf(rest.y, SITS_ON)
		var punches := (dir.x >= 0.0) == (side > 0.0)
		# Drawn back: the fist by the shoulder, away from the hero.
		var back := a.shoulder - dir * f.arm * 0.75 + Vector2(side * f.arm * 0.45, 0.0)
		var guard := a.shoulder + Vector2(side * f.arm * 0.2, -f.arm * 0.35) + dir * f.arm * 0.45
		var up := 0.0
		if state == Actors.Enemy.FistState.WINDUP:
			up = smoothstep(0.0, RAISE, e.fist_time)
		elif state == Actors.Enemy.FistState.SWING:
			up = 1.0 - smoothstep(0.6, 1.0, e.fist_time / f.swing_time) * 0.5
		elif e.fist_cooldown > 0.0:
			up = 0.5 * (1.0 - smoothstep(0.0, SINK, f.cooldown - e.fist_cooldown))
		a.fist = rest.lerp(back if punches else guard, up)
		var length := f.arm
		var on := 0.0
		if punches:
			a.behind = dir.y > 0.4 and state != Actors.Enemy.FistState.READY
			a.blinks = state == Actors.Enemy.FistState.WINDUP
			on = smoothstep(0.0, 0.7, thrust(e))
			if on > 0.0:
				# The shoulder comes round with the punch.
				a.shoulder += Vector2(-side * 4.0, 0.0) * on + dir * 2.0 * on
				a.fist = a.fist.lerp(e.fist_pos() - Vector2(e.x, e.y) - dir * KNUCKLES, on)
				a.grown = roundi(-dir.y * 2.0 * thrust(e))
			a.way = HANGING.slerp(dir, up) if absf(HANGING.angle_to(dir)) < 3.0 else dir
		else:
			a.way = Vector2(side * 0.15, -1.0).slerp(Vector2(-side * 0.5, 0.85).normalized(), up * 0.8)
		var to := a.fist - a.shoulder
		var far := maxf(to.length(), 0.01)
		# An arm coming at us or going away looks longer once it is stretched.
		length = maxf(lerpf(length, far * 0.51, on), far * 0.505)
		var bend := sqrt(maxf(0.0, length * length - far * far / 4.0))
		var across := to.orthogonal() / far
		# The elbow points away from the body; drawing back, away from the hero.
		var out_way := Vector2(side, 0.0).lerp(-dir, up if punches else 0.0) + Vector2(side * 0.01, 0.0)
		if across.dot(out_way) < 0.0:
			across = -across
		a.elbow = a.shoulder + to / 2.0 + across * minf(bend, f.arm * 0.75)
		out.append(a)
	return out


## Arms reaching up the screen are drawn [param behind] the body, the rest in front.
func draw(on: Node2D, e: Actors.Enemy, time: float, behind: bool) -> void:
	for a: Arm in arms(e, time):
		if a.behind != behind:
			continue
		var white := a.blinks and int(time * 14.0) % 2 == 0
		_put(on, e, Part.UPPER, a.shoulder, a.elbow, 0, false)
		_put(on, e, Part.FORE, a.elbow, a.fist, 0, false)
		_put(on, e, Part.FIST, a.fist, a.fist + a.way * 4.0, a.grown, white)


## The same arms, painted into [param image] with the body's middle at [param middle].
func paint(image: Image, middle: Vector2, e: Actors.Enemy, time: float, behind: bool) -> void:
	for a: Arm in arms(e, time):
		if a.behind == behind:
			_paint(image, middle, _part(e, Part.UPPER, a.shoulder, a.elbow, 0), a.shoulder)
			_paint(image, middle, _part(e, Part.FORE, a.elbow, a.fist, 0), a.elbow)
			_paint(image, middle, _part(e, Part.FIST, a.fist, a.fist + a.way * 4.0, a.grown), a.fist)


static func _paint(image: Image, middle: Vector2, d: Drawn, from: Vector2) -> void:
	var part := d.texture.get_image()
	image.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(middle + Vector2(roundf(from.x), -roundf(from.y)) - d.middle))


func _put(on: Node2D, e: Actors.Enemy, part: Part, from: Vector2, to: Vector2, grown: int, white: bool) -> void:
	var d := _part(e, part, from, to, grown)
	on.draw_texture(d.white if white else d.texture, Vector2(roundf(e.x) + roundf(from.x), -roundf(e.y) - roundf(from.y)) - d.middle)


func _part(e: Actors.Enemy, part: Part, from: Vector2, to: Vector2, grown: int) -> Drawn:
	var way := Vector2(to.x - from.x, from.y - to.y)
	var turn := posmod(roundi(way.angle() / TAU * TURNS), TURNS)
	var length := roundi(way.length())
	var key := "%s:%d:%d:%d:%d" % [e.def.id, part, turn, length, grown]
	if not _drawn.has(key):
		_drawn[key] = _make(e.def.fist, part, turn * TAU / TURNS, length, grown)
	return _drawn[key]


## Half as wide as a part is at [param u] along it (px), or below 0 past its ends.
static func _half(part: Part, u: float, length: float, size: float) -> float:
	match part:
		Part.UPPER:
			if u < -size * 0.42 or u > length + size * 0.3:
				return -1.0
			return size * 0.42 - maxf(0.0, absf(u - length / 2.0) - length / 2.0) * 0.5
		Part.FORE:
			if u < -size * 0.32 or u > length:
				return -1.0
			# Thicker toward the wrist, with a band around it.
			return size * (0.34 + 0.12 * clampf(u / maxf(1.0, length), 0.0, 1.0)) + (1.0 if u > length - size * 0.75 else 0.0)
	var half := size * 0.62
	if u < -half or u > half:
		return -1.0
	return half - maxf(0.0, absf(u) - half * 0.55) * 0.7


static func _make(f: EnemyDef.Fist, part: Part, angle: float, length: int, grown: int) -> Drawn:
	var size := f.size + grown
	var r := ceili((float(length) if part != Part.FIST else 0.0) + size + 3.0)
	var image := Image.create_empty(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)
	var white := Image.create_empty(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)
	var along := Vector2.from_angle(angle)
	var across := along.orthogonal()
	var inside := func(x: int, y: int) -> bool:
		var q := Vector2(x, y)
		return absf(q.dot(across)) <= _half(part, q.dot(along), length, size)
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			var c := Color.TRANSPARENT
			var w := Color.TRANSPARENT
			if inside.call(x, y):
				c = _stone(f, part, Vector2(x, y), along, across, length, size)
				w = Color.WHITE
			elif inside.call(x - 1, y) or inside.call(x + 1, y) or inside.call(x, y - 1) or inside.call(x, y + 1):
				c = f.colors[0]
				w = c
			image.set_pixel(x + r, y + r, c)
			white.set_pixel(x + r, y + r, w)
	var d := Drawn.new()
	d.texture = ImageTexture.create_from_image(image)
	d.white = ImageTexture.create_from_image(white)
	d.middle = Vector2(r, r)
	return d


## Lit from the top left, whichever way the arm points.
static func _stone(f: EnemyDef.Fist, part: Part, q: Vector2, along: Vector2, across: Vector2, length: float, size: float) -> Color:
	var u := q.dot(along)
	var v := q.dot(across)
	var half := maxf(1.0, _half(part, u, length, size))
	var facing := across * (v / half)
	if part == Part.FIST:
		facing += along * (u / half)
		# Fingers curled at the front, a thumb across them.
		if u > half * 0.25 and (absf(v - half * 0.33) < 0.5 or absf(v + half * 0.33) < 0.5):
			return f.colors[1]
		if absf(u - half * 0.2) < 0.5 and absf(v) < half * 0.8:
			return f.colors[1]
	elif part == Part.FORE and absf(u - (length - size * 0.75)) < 0.5:
		return f.colors[0]
	var spot := Vector2i(floori(u / 2.0), floori(v / 2.0))
	var rough := float(absi(hash(spot)) % 100) / 100.0
	if part == Part.UPPER and f.colors.size() > 4 and u < length * 0.5 and rough > 0.62:
		return f.colors[4]
	var light := facing.dot(Vector2(-0.55, -0.8)) + (rough - 0.5) * 0.45
	return f.colors[3] if light > 0.38 else f.colors[1] if light < -0.5 else f.colors[2]
