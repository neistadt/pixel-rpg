class_name StormView
extends Node2D
## Draws the storm a new game opens with ([Storm]): the hero in a rowboat on a dark sea, thrown
## about by the waves, in rain, lightning and wild purple and red magic. Seen from the side, unlike
## the game. Painted into a small picture, one pixel per art pixel, that is shown scaled up: so
## all of it stays pixel art and is little work for a phone.

## The boat's pictures, one per [constant PITCH_STEP] degrees from bow down to bow up; its
## middle is at [constant BOAT_MIDDLE].
const BOAT_BACK := "res://assets/sprites/storm/rowboat_storm_back.json"
const BOAT_FRONT := "res://assets/sprites/storm/rowboat_storm_front.json"
const PITCH_STEP := 8.0
const BOAT_MIDDLE := Vector2(39.0, 34.0)
## The boat's wave is this far down the picture.
const SEA_AT := 0.64
## How deep the boat lies in the water (pixels).
const DRAUGHT := 6.0
## The farthest wave; the boat's is 0, nearer ones count up.
const FAR_WAVE := -5
const WISPS := 9
const WISP_LENGTH := 22
const SPARKS := 36

## Same numbers as [method _wave] and [method _wave_base].
const SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform vec2 size = vec2(320.0, 180.0);
uniform float time = 0.0;
uniform float swell = 1.0;
uniform float flash = 0.0;
uniform float strike = 0.0;
uniform float strike_x = 0.0;
uniform float magic = 0.0;
uniform float swallow = 0.0;
uniform float draught = 6.0;
uniform float sea_at = 0.64;
// The waves in front of the boat and the rain, or the sky and the waves behind.
uniform bool front = false;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 3.0) * 0.15;
}

// Ordered dithering: 0 to 1 over 4x4 pixels.
float bayer(vec2 p) {
	vec2 a = mod(p, 2.0);
	vec2 b = mod(floor(p * 0.5), 2.0);
	float v = 4.0 * (abs(a.x - a.y) * 2.0 + a.y) + abs(b.x - b.y) * 2.0 + b.y;
	return (v + 0.5) / 16.0;
}

float wave_base(float j) {
	return j * (14.0 + j);
}

// A wave's height (pixels, up) at x, sharp at the crest.
float wave(float x, float j) {
	float a = x / (115.0 * pow(1.15, j)) * TAU;
	float h = (1.0 - 2.0 * abs(sin(a * 0.5 + time * 0.75 + j * 2.3))) * 0.6;
	h += sin(a * 1.7 - time * 1.1 + j * 4.1) * 0.35 + sin(a * 3.1 + time * 2.3 + j) * 0.12;
	return h * min(12.0 * pow(1.25, j), 24.0) * swell;
}

vec3 sky(vec2 p, float horizon) {
	float up = clamp((horizon - p.y) / 150.0, 0.0, 1.0);
	float cloud = fbm(vec2(p.x * 0.012 + time * 0.11, p.y * 0.03 - time * 0.02));
	cloud += (fbm(vec2(p.x * 0.03 - time * 0.07, p.y * 0.07)) - 0.5) * 0.5;
	float level = cloud * 1.1 - 0.15 + (1.0 - up) * 0.15 + flash * 0.65 + strike * 0.12;
	level = floor(level * 6.0 + bayer(p)) / 6.0;
	vec3 c = mix(vec3(0.035, 0.04, 0.09), vec3(0.17, 0.2, 0.33), clamp(level, 0.0, 1.0));
	c = mix(c, vec3(0.62, 0.68, 0.9), clamp(level - 0.75, 0.0, 1.0) * flash);
	// The magic: a wall of it along the horizon, and veins torn around a whirl in the clouds.
	vec2 eye = vec2(size.x * 0.5 + 34.0, horizon - 62.0);
	vec2 to = (p - eye) * vec2(1.0, 1.5);
	float far = length(to);
	float turn = 90.0 / (far + 24.0) + time * 0.5;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * to * 0.032;
	q += (vec2(noise(q * 2.0 + time * 0.7), noise(q * 2.0 - time * 0.6 + 9.0)) - 0.5) * 1.8;
	float vein = pow(1.0 - abs(noise(q * 1.6 + time * 0.35) * 2.0 - 1.0), 7.0);
	vein += pow(1.0 - abs(noise(q * 3.4 - time * 0.5) * 2.0 - 1.0), 9.0) * 0.6;
	float curtain = noise(vec2(p.x * 0.07 + sin(p.y * 0.08 + time * 2.0) * 0.6, time * 0.9 + p.y * 0.012));
	curtain *= smoothstep(60.0, 0.0, horizon - p.y);
	float haze = smoothstep(130.0, 10.0, far) * 0.3;
	float m = (vein * 0.85 * smoothstep(210.0, 30.0, far) + curtain * 0.75 + haze) * magic * (0.85 + 0.4 * strike);
	m = floor(m * 5.0 + bayer(p + 1.0)) / 5.0;
	float red = smoothstep(0.4, 0.62, noise(p * 0.018 + vec2(time * 0.4, -time * 0.25)));
	vec3 dark = mix(vec3(0.24, 0.06, 0.42), vec3(0.4, 0.04, 0.14), red);
	vec3 bright = mix(vec3(0.72, 0.28, 0.98), vec3(1.0, 0.24, 0.3), red);
	c = mix(c, dark, clamp(m * 2.0, 0.0, 0.85));
	c = mix(c, bright, clamp(m * 1.7 - 0.6, 0.0, 1.0));
	return mix(c, vec3(1.0, 0.82, 0.95), clamp(m * 2.0 - 1.7, 0.0, 1.0));
}

// Water of wave j, this many pixels under its surface.
vec3 water(vec2 p, float j, float under, float high) {
	float near = clamp((j + 5.0) / 9.0, 0.0, 1.0);
	float x = p.x - size.x * 0.5;
	float level = 0.62 - under / (14.0 + 26.0 * near) + high * 0.022;
	// Streaks along the face of the wave.
	level += (noise(vec2(x * 0.05 + j * 7.0 + time * 0.8, under * 0.35 - time * 0.6)) - 0.5) * 0.55;
	level = floor(clamp(level, 0.0, 0.99) * 5.0 + bayer(p) * 0.8) / 5.0;
	vec3 deep = mix(vec3(0.05, 0.08, 0.17), vec3(0.025, 0.045, 0.11), near);
	vec3 lit = mix(vec3(0.12, 0.19, 0.33), vec3(0.11, 0.24, 0.4), near);
	vec3 c = mix(deep, lit, level);
	c = mix(c, c * 1.4 + vec3(0.2, 0.24, 0.32), flash * level);
	// The sky's magic on the slopes, and what struck the water.
	float shine = noise(vec2(x * 0.045 - time * 0.9, j * 3.0 + time * 0.5));
	float red = step(0.35 + 0.3 * bayer(p + 1.0), noise(vec2(x * 0.02 + time * 0.3, j * 1.7)));
	vec3 tint = mix(vec3(0.5, 0.14, 0.8), vec3(0.8, 0.1, 0.24), red);
	c = mix(c, tint, floor(level * shine * magic * 1.3 * 4.0 + bayer(p + 2.0) * 0.7) / 4.0 * 0.55);
	float glow = strike * smoothstep(75.0, 0.0, length(vec2(x - strike_x, (under + wave_base(j) - 6.0) * 1.8)));
	c = mix(c, vec3(0.9, 0.3, 0.9), floor(glow * 4.0 + bayer(p)) / 4.0 * 0.6);
	// Foam on the crests, blown off them, and lines of it down the face.
	float foam = noise(vec2(x * 0.14 + j * 5.0 + time * 1.4, under * 0.5));
	// Thick where the wave stands high, torn to nothing in the troughs.
	float crest = (1.2 + 3.0 * near) * smoothstep(-0.5, 0.9, high / (12.0 * pow(1.25, min(j, 3.0)))) * 1.5;
	bool white = under < crest * (foam * 1.9 - 0.25);
	bool line = under < 20.0 && foam > 0.79 && level > 0.3;
	vec3 spray = mix(vec3(0.3, 0.38, 0.54), vec3(0.58, 0.68, 0.82), near);
	spray = mix(spray, tint + 0.25, magic * 0.35) + flash * 0.3;
	return white ? mix(c, spray, under < 1.0 ? 1.0 : 0.8) : line ? mix(c, spray, 0.45) : c;
}

float rain(vec2 p, vec2 cell, float speed, float len) {
	vec2 q = floor(vec2(p.x + p.y * 0.4, p.y - time * speed));
	vec2 id = floor(q / cell);
	vec2 at = q - id * cell;
	float x = floor(hash(id) * cell.x);
	float y = floor(hash(id + 31.0) * (cell.y - len));
	return at.x == x && at.y >= y && at.y < y + len ? 1.0 : 0.0;
}

void fragment() {
	vec2 p = floor(UV * size);
	float x = p.x - size.x * 0.5;
	float sea = floor(size.y * sea_at);
	vec4 c = front ? vec4(0.0) : vec4(sky(p, sea + wave_base(-5.0)), 1.0);
	int from = front ? 0 : -5;
	int to = front ? 12 : 0;
	// The nearest wave that covers this spot is the one to see.
	for (int i = to; i >= from; i--) {
		float j = float(i);
		float h = wave(x, j);
		float top = sea + wave_base(j) - h;
		if (front) {
			top += i == 0 ? draught : 0.0;
			// The last wave: it rises out of the nearer ones, from the left.
			top -= i > 0 ? swallow * swallow * (sea * 1.1 + 60.0) * smoothstep(-1.0, 0.6, swallow * 2.2 - (x / size.x + 0.5)) : 0.0;
		}
		float under = p.y - floor(top);
		if (under >= 0.0) {
			c = vec4(water(p, j, under, h), 1.0);
			break;
		}
	}
	if (front) {
		float drops = rain(p, vec2(11.0, 46.0), 330.0, 9.0);
		float far_drops = rain(p + 50.0, vec2(7.0, 34.0), 240.0, 5.0);
		float a = max(drops * 0.42, far_drops * 0.22) + flash * 0.2 * drops;
		vec3 wet = mix(vec3(0.62, 0.7, 0.88), vec3(0.95, 0.6, 0.95), magic * 0.35);
		c = vec4(mix(c.rgb, wet, c.a > 0.0 ? a : 1.0), max(c.a, a));
	}
	COLOR = c;
}
"""

var storm: Storm
## The hero, dressed as before the shipwreck.
var _hero: HeroSprites
var _vp: SubViewport
var _behind: ColorRect
var _middle: Middle
var _before: ColorRect
var _boats: Dictionary = {}
var _size: Vector2 = Vector2(320.0, 180.0)
## Screen pixels per art pixel, and where the picture goes on screen.
var _scale: float = 1.0
var _shake: Vector2 = Vector2.ZERO


## The boat, bolts and wisps, between the two halves of the sea.
class Middle:
	extends Node2D
	var view: StormView

	func _draw() -> void:
		view._draw_middle(self)


func _init(plays: Storm, hero: HeroSprites) -> void:
	storm = plays
	_hero = hero
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for path: String in [BOAT_BACK, BOAT_FRONT]:
		var textures: Array[Texture2D] = []
		var frames := PixelAssets.parse_frames(PixelAssets.read_text(path))
		if frames.is_empty():
			push_error("Bad sprite %s: %s" % [path, PixelAssets.last_error])
		for sprite: PixelAssets.IndexedSprite in frames.get("pitch", []):
			textures.append(PixelAssets.make_texture(sprite))
		_boats[path] = textures
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var shader := Shader.new()
	shader.code = SHADER
	_behind = _half(shader, false)
	_middle = Middle.new()
	_middle.view = self
	_vp.add_child(_middle)
	_before = _half(shader, true)


func _half(shader: Shader, front: bool) -> ColorRect:
	var rect := ColorRect.new()
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("front", front)
	look.set_shader_parameter("draught", DRAUGHT)
	look.set_shader_parameter("sea_at", SEA_AT)
	rect.material = look
	_vp.add_child(rect)
	return rect


## Shows the storm as it is now on a screen of [param screen] pixels, where an art pixel is
## usually [param unit] big. [param shake]: how much the picture shakes (TUNE Juice).
func refresh(screen: Vector2, unit: int, shake: float) -> void:
	_scale = maxf(2.0, roundf(unit * storm.closeness()))
	# A little larger than the screen, so shaking never shows an edge.
	_size = (screen / _scale).ceil() + Vector2(8.0, 8.0)
	_vp.size = Vector2i(_size)
	var jolt := (storm.strike() * storm.strike() + storm.flash() * 0.3 + storm.swallow()) * shake
	_shake = Vector2(sin(storm.age * 71.0), cos(storm.age * 57.0)) * minf(jolt, 4.0)
	for rect: ColorRect in [_behind, _before]:
		rect.size = _size
		var look := rect.material as ShaderMaterial
		look.set_shader_parameter("size", _size)
		look.set_shader_parameter("time", storm.age)
		look.set_shader_parameter("swell", storm.swell())
		look.set_shader_parameter("flash", storm.flash())
		look.set_shader_parameter("strike", storm.strike())
		look.set_shader_parameter("strike_x", _strike_x())
		look.set_shader_parameter("magic", storm.magic())
		look.set_shader_parameter("swallow", storm.swallow())
	_middle.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var at := (_shake.round() - Vector2(4.0, 4.0)) * _scale
	draw_texture_rect(_vp.get_texture(), Rect2(at, _size * _scale), false)


## Where a wave lies when the sea is flat (pixels below the boat's).
static func _wave_base(j: int) -> float:
	return j * (14.0 + j)


## A wave's height (pixels, up) at [param x] from the middle.
func _wave(x: float, j: int) -> float:
	var t := storm.age
	var a := x / (115.0 * pow(1.15, j)) * TAU
	var h := (1.0 - 2.0 * absf(sin(a * 0.5 + t * 0.75 + j * 2.3))) * 0.6
	h += sin(a * 1.7 - t * 1.1 + j * 4.1) * 0.35 + sin(a * 3.1 + t * 2.3 + j) * 0.12
	return h * minf(12.0 * pow(1.25, j), 24.0) * storm.swell()


## Left and right of the boat in turn.
func _strike_x() -> float:
	var n := storm.count(storm.strikes)
	return (38.0 + 9.0 * (n % 3)) * (1.0 if n % 2 == 1 else -1.0)


func _draw_middle(on: Node2D) -> void:
	var sea := Vector2(floorf(_size.x * 0.5), floorf(_size.y * SEA_AT))
	var rng := RandomNumberGenerator.new()
	var flash := storm.flash()
	if flash > 0.0:
		var n := storm.count(storm.lightning)
		rng.seed = n * 77
		var x := sea.x + rng.randf_range(0.2, 0.42) * _size.x * (1.0 if n % 2 == 0 else -1.0)
		var foot := Vector2(x, sea.y + _wave_base(FAR_WAVE + 1))
		_bolt(on, rng, Vector2(x + rng.randf_range(-30.0, 30.0), -4.0), foot, 3, Color(0.55, 0.62, 1.0, flash), Color(0.95, 0.97, 1.0, minf(1.0, flash * 1.6)))
	_draw_wisps(on, sea, false)
	_draw_boat(on, sea)
	_draw_wisps(on, sea, true)
	_draw_strike(on, sea)


func _draw_boat(on: Node2D, sea: Vector2) -> void:
	var t := storm.age
	var hit := storm.strike()
	# Slower than the wave under it, as something heavy is.
	var lift := (_wave(-16.0, 0) + _wave(0.0, 0) + _wave(16.0, 0)) / 3.0
	var pitch := rad_to_deg(atan2(_wave(20.0, 0) - _wave(-20.0, 0), 40.0)) * 1.15
	pitch += sin(t * 3.1) * 4.0 + hit * sin(t * 24.0) * 11.0 * -signf(_strike_x())
	var boat := sea + Vector2(roundf(sin(t * 0.9) * 7.0 - hit * hit * signf(_strike_x()) * 6.0), roundf(-lift - hit * hit * 7.0))
	var frames: Array[Texture2D] = _boats[BOAT_BACK]
	if frames.is_empty():
		return
	var frame := clampi(roundi(pitch / PITCH_STEP) + frames.size() / 2, 0, frames.size() - 1)
	var tilt := deg_to_rad((frame - frames.size() / 2) * PITCH_STEP)
	var light := Color(0.46, 0.5, 0.74).lerp(Color(0.8, 0.5, 0.9), storm.magic() * (0.25 + 0.5 * hit)).lerp(Color(1.15, 1.18, 1.3), storm.flash())
	light.a = 1.0
	on.draw_texture(frames[frame], boat - BOAT_MIDDLE, light)
	var hero := _hero.texture("side", 0) if _hero != null else null
	if hero != null:
		# Seated on the back bench, thrown forward and back by the boat.
		var seat := Vector2(-5.0, 7.0).rotated(-tilt) + Vector2(roundf(sin(t * 3.1 + 0.8)), 0.0)
		on.draw_texture(hero, (boat + seat).round() - Vector2(hero.get_width() / 2.0, hero.get_height()), light)
	on.draw_texture((_boats[BOAT_FRONT] as Array[Texture2D])[frame], boat - BOAT_MIDDLE, light)
	# The oar, dragged through the water.
	var pull := sin(t * 2.6)
	var grip := boat + Vector2(-3.0, -2.0).rotated(-tilt)
	var blade := grip + Vector2(15.0 + 7.0 * pull, 13.0 + 4.0 * cos(t * 2.6))
	var wood := Color("#2a1b1e") * light
	pixel_line(on, grip, blade, 3, wood)
	on.draw_rect(Rect2(blade.round() - Vector2(3.0, 2.0), Vector2(7.0, 8.0)), wood)
	pixel_line(on, grip, blade, 1, Color("#ddb583") * light)
	on.draw_rect(Rect2(blade.round() - Vector2(2.0, 1.0), Vector2(5.0, 6.0)), Color("#c08e5c") * light)


## Streaks of magic that whip around the boat, some behind it and some in [param front].
func _draw_wisps(on: Node2D, sea: Vector2, front: bool) -> void:
	var power := storm.magic()
	var hot := [Color("#ffd9f4"), Color("#e36bff"), Color("#8f2be0"), Color("#4a1690")]
	var red := [Color("#ffe0c8"), Color("#ff5a5a"), Color("#c41f4a"), Color("#5e1040")]
	for i: int in WISPS:
		if (i % 2 == 0) != front or power * WISPS <= i:
			continue
		var ramp: Array = red if i % 3 == 2 else hot
		var last := Vector2.ZERO
		for k: int in range(WISP_LENGTH - 1, -1, -1):
			var t := storm.age * (1.5 + 0.17 * i) - k * 0.035 + i * 5.3
			var reach := 34.0 + 5.0 * i + 14.0 * sin(t * 0.7 + i)
			var at := sea + Vector2(cos(t * 1.3 + sin(t * 2.1) * 0.9) * reach * 1.25, -22.0 + sin(t * 1.9 + i) * reach * 0.62 + sin(t * 5.3) * 5.0)
			var along := float(k) / WISP_LENGTH
			if k < WISP_LENGTH - 1:
				pixel_line(on, last, at, 3 if along < 0.2 else 2 if along < 0.55 else 1, ramp[mini(3, floori(along * 4.0))])
			last = at


## Magic hits the water: a torn bolt out of the clouds, and sparks thrown up.
func _draw_strike(on: Node2D, sea: Vector2) -> void:
	var glow := storm.strike()
	if glow <= 0.0:
		return
	var n := storm.count(storm.strikes)
	var foot := sea + Vector2(_strike_x(), 6.0)
	var rng := RandomNumberGenerator.new()
	var edge := Color("#c41f4a") if n % 2 == 0 else Color("#a63bff")
	if glow > 0.45:
		# Writhes: another path every few frames.
		rng.seed = n * 101 + floori(glow * 9.0)
		_bolt(on, rng, Vector2(foot.x + rng.randf_range(-50.0, 50.0), -4.0), foot, 5, edge, Color("#ffe3f6"))
	rng.seed = n * 13
	var since := (1.0 - glow) * Storm.STRIKE
	for i: int in SPARKS:
		var speed := Vector2(rng.randf_range(-70.0, 70.0), rng.randf_range(-150.0, -40.0))
		var at := foot + speed * since + Vector2(0.0, 190.0 * since * since)
		var color := Color("#ffd9f4") if glow > 0.75 else Color("#e36bff") if i % 3 > 0 else Color("#ff5a5a")
		if at.y < foot.y + 8.0 and glow > rng.randf() * 0.5:
			on.draw_rect(Rect2(at.floor(), Vector2.ONE * (2.0 if i % 4 == 0 else 1.0)), color)


## A jagged line of light with branches, [param wide] pixels wide around its bright core.
func _bolt(on: Node2D, rng: RandomNumberGenerator, from: Vector2, to: Vector2, wide: int, edge: Color, core: Color) -> void:
	var points: Array[Vector2] = [from]
	var steps := maxi(4, roundi(from.distance_to(to) / 11.0))
	for i: int in range(1, steps):
		points.append(from.lerp(to, float(i) / steps) + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-3.0, 3.0)))
	points.append(to)
	for i: int in steps:
		pixel_line(on, points[i], points[i + 1], wide, edge)
		if i > 0 and rng.randf() < 0.3:
			var end := points[i] + Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(8.0, 24.0))
			var bend := points[i].lerp(end, 0.5) + Vector2(rng.randf_range(-5.0, 5.0), 0.0)
			pixel_line(on, points[i], bend, maxi(1, wide - 2), edge)
			pixel_line(on, bend, end, 1, edge)
	for i: int in steps:
		pixel_line(on, points[i], points[i + 1], maxi(1, wide - 2), core)


## A line of whole pixels, [param wide] across.
static func pixel_line(on: Node2D, from: Vector2, to: Vector2, wide: int, color: Color) -> void:
	var a := from.round()
	var b := to.round()
	var n := maxi(1, roundi(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	# Steps in one row are one rect.
	var start := a
	for i: int in range(1, n + 2):
		var at := a.lerp(b, minf(1.0, float(i) / n)).round()
		if i == n + 1 or at.y != start.y:
			var last := a.lerp(b, float(i - 1) / n).round()
			var left := minf(start.x, last.x)
			on.draw_rect(Rect2(left - wide / 2, start.y, absf(last.x - start.x) + wide, 1.0), color)
			start = at
