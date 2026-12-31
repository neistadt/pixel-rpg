class_name TitleSceneView
extends Node2D
## Draws the scene behind the title ([TitleScene]): a beach at night, waves washing up the sand, and far
## out at sea the indigo storm. When its lightning flashes, the outline of a small boat with somebody in it
## shows against the light: too far off to tell who, so it can be any hero. Painted into a small
## picture, one pixel per art pixel, like [StormView].

const BOAT := "res://assets/sprites/storm/far_rowboat.json"
const NAME := "res://assets/ui/faethorne.json"
const TIMES := "res://assets/ui/title_scene.json"
## The sounds of [method TitleScene.advance], and the files they are in.
const SOUNDS := {"surfIn": "sfx", "surfOut": "sfx", "thunderFar": "storm"}
## Degrees between two of the boat's pictures, from bow down to bow up; its waterline in them.
const PITCH_STEP := 6.0
const BOAT_FOOT := Vector2(13.0, 16.0)
## Lightning strikes at least this far from the boat (art pixels), so its outline stays clear.
const BOLT_CLEAR := 24.0
## About this many art pixels on the screen's short side.
const SHORT_SIDE := 180.0
## The picture is painted anew this often a second: enough for pixel art, and easy on the battery.
const PAINTS := 30.0

const SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform vec2 size = vec2(180.0, 400.0);
uniform float time = 0.0;
// Rows of the horizon and of the waterline at rest, and the storm's middle, half width and height.
uniform float horizon = 200.0;
uniform float shore = 270.0;
uniform vec3 storm = vec3(90.0, 70.0, 120.0);
// Which wave it is with how far along, how far up it reaches (0-1), and the most it can (pixels).
uniform float waves = 0.0;
uniform float reach = 0.0;
uniform float run = 26.0;
uniform float flash = 0.0;
uniform float flash_x = 0.0;

const vec3 NIGHT = vec3(0.025, 0.022, 0.075);
const vec3 INDIGO = vec3(0.17, 0.11, 0.46);
const vec3 VIOLET = vec3(0.40, 0.27, 0.86);
const vec3 PALE = vec3(0.80, 0.75, 1.0);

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

// Soft round heads of cloud, 0 to 1.
float puffs(vec2 p) {
	vec2 i = floor(p);
	float sum = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 at = c + 0.5 + 0.4 * vec2(sin(time * 0.13 + hash(c) * TAU), cos(time * 0.10 + hash(c + 9.0) * TAU));
			vec2 v = p - at;
			sum += exp(-9.0 * max(0.0, dot(v, v) - 0.10 * hash(c + 4.0)));
		}
	}
	return clamp(1.0 + log(sum) / 5.0, 0.0, 1.0);
}

vec3 ramp(float v) {
	vec3 c = mix(NIGHT, INDIGO, clamp(v * 2.4, 0.0, 1.0));
	c = mix(c, VIOLET, clamp(v * 2.4 - 1.0, 0.0, 1.0));
	return mix(c, PALE, clamp(v * 2.4 - 1.75, 0.0, 1.0));
}

// Where the lightning is: low in the storm.
vec2 heart() {
	return vec2(storm.x + flash_x * storm.y, horizon - storm.z * 0.3);
}

// How deep inside bank i of the storm this is (0 at its edge): 0 is the nearest and lowest one.
float bank(vec2 p, float i) {
	float u = (p.x - storm.x) / storm.y;
	float x = p.x + time * (0.7 - 0.13 * i) + i * 71.0;
	float tall = 0.30 + 0.20 * i;
	// Highest over the middle, sinking to the sea far out to the sides.
	float middle = exp(-u * u * (0.30 + 0.10 * i));
	tall *= (0.16 + 0.84 * middle) * (0.72 + 0.56 * noise(vec2(x * 0.021, i * 7.0)));
	float heads = puffs(vec2(x, p.y + i * 23.0) / (storm.z * 0.21)) * 0.62 + puffs(vec2(x + 31.0, p.y * 1.1) / (storm.z * 0.095)) * 0.28;
	heads += noise(vec2(x, p.y) * 0.22) * 0.10;
	return tall - (horizon - p.y) / storm.z + (heads - 0.55) * (0.22 + 0.22 * middle);
}

// How much of the evening's light is left in the sky here: none around the storm.
float dusk(vec2 p) {
	vec2 to = vec2((p.x - storm.x) / (storm.y * 2.6), (horizon - p.y) / (storm.z * 3.0));
	return smoothstep(0.35, 1.15, length(to) + 0.16 * (fbm(vec2(p.x * 0.012 - time * 0.01, p.y * 0.03)) - 0.5));
}

vec3 sky(vec2 p) {
	float up = horizon - p.y;
	vec2 to = (p - heart()) / vec2(storm.y, storm.z);
	float lit = flash * exp(-dot(to, to) * 2.2);
	// Open night above, with stars, a little lighter toward the sea.
	float level = 0.07 + 0.15 * exp(-up / (storm.z * 0.8)) + flash * 0.10 + lit * 0.5;
	float star = hash(p + 3.0);
	bool in_cloud = false;
	bool shines = star > 0.9965 && hash(p + 71.0) * 0.8 + 0.35 > 0.5 + 0.3 * sin(time * (0.6 + 2.0 * fract(star * 7919.0)) + star * 9000.0);
	// Torn cloud drawn out over the sky from the storm.
	float veil = fbm(vec2(p.x * 0.010 - time * 0.015, p.y * 0.045 + p.x * 0.004)) - 0.46;
	level += max(veil, 0.0) * 0.55 * (1.0 + 1.6 * flash);
	// The storm hangs over the sea: under its ragged foot there is rain, and light behind that.
	float foot = 0.17 + 0.05 * noise(vec2(p.x * 0.07 + time * 0.05, 2.0)) + 0.03 * noise(vec2(p.x * 0.3, 5.0));
	bool under = up < foot * storm.z;
	for (int n = 0; n < 4; n++) {
		if (under) {
			break;
		}
		float i = float(n);
		float d = bank(p, i);
		if (d <= 0.0) {
			continue;
		}
		// Light from up and left finds the heads; the nearer the bank, the darker.
		float form = clamp((d - bank(p + vec2(-2.0, -3.0), i)) * 5.0, -0.6, 1.0);
		float rim = smoothstep(0.09, 0.0, d);
		float belly = smoothstep(foot + 0.16, foot, up / storm.z);
		level = 0.075 + 0.042 * i + 0.115 * form + 0.085 * rim;
		// Magic smolders inside it, always.
		float ember = smoothstep(0.52, 0.85, noise(vec2(p.x * 0.025 + time * 0.10 + i * 9.0, p.y * 0.035 - time * 0.16)));
		level += ember * (0.09 + 0.07 * i) * smoothstep(0.0, 0.25, d) * exp(-to.x * to.x);
		// Lightning shines between the banks: the far ones are lit up, the near ones stand dark before it.
		level += lit * (0.22 + 0.36 * i) * (0.55 + 0.6 * form + 0.35 * rim) + flash * (0.02 + 0.05 * rim + 0.03 * form);
		level *= 1.0 - 0.45 * belly * (1.0 - lit);
		shines = false;
		in_cloud = true;
		break;
	}
	// Rain and haze low over the sea.
	float streak = noise(vec2(p.x * 0.4 + up * 0.14, up * 0.035 + time * 1.5));
	float low = exp(-up / (storm.z * 0.15));
	level += low * (0.05 + lit * 0.85 + flash * 0.18);
	if (under) {
		float shaft = exp(-to.x * to.x * 0.9) * smoothstep(0.25, 0.75, streak * 0.6 + 0.4 * noise(vec2(p.x * 0.09 + up * 0.03, time * 0.1)));
		level = mix(level + 0.10, 0.07 + lit * 0.35, shaft * 0.8);
	}
	level = floor(clamp(level, 0.0, 1.0) * 16.0 + bayer(p)) / 16.0;
	vec3 c = ramp(level);
	// Over the beach it is still a dull evening; the dark hangs over the storm.
	float open = in_cloud ? 0.0 : dusk(p) * (under ? 0.6 : 1.0);
	float grey = floor(clamp(0.30 + 0.9 * veil + 0.25 * open + flash * 0.12, 0.0, 1.0) * 9.0 + bayer(p)) / 9.0;
	c = mix(c, mix(vec3(0.17, 0.23, 0.38), vec3(0.62, 0.68, 0.76), grey), floor(open * 12.0 + bayer(p + 1.0)) / 12.0);
	return shines && open < 0.35 && veil < 0.05 ? mix(c, vec3(0.75, 0.75, 1.0), 0.35 + 0.5 * hash(p + 13.0)) : c;
}

vec3 sea(vec2 p) {
	float k = (p.y - horizon) / (shore - horizon);
	float x = p.x - storm.x;
	// Seen flat over the water: waves are small and crowded far off.
	float deep = 1.0 / (k + 0.10);
	vec2 q = vec2(x * 0.030 * deep, 5.0 * deep + time * 0.55);
	float wave = noise(q) * 0.6 + noise(q * vec2(2.3, 1.7) + 5.0 + time * 0.2) * 0.4;
	float level = 0.09 + 0.15 * wave + 0.05 * k;
	// The storm's light on the water: a broken path toward us.
	float path = exp(-pow(x / (storm.y * (0.5 + 0.35 * k)), 2.0));
	level += path * smoothstep(0.52, 0.8, wave) * 0.16;
	float bright = exp(-pow((p.x - heart().x) / (storm.y * (0.4 + 0.5 * k)), 2.0));
	level += flash * (0.08 + bright * (0.10 + 0.95 * smoothstep(0.46, 0.75, wave)) * (1.0 - 0.45 * k));
	level += flash * bright * 0.35 * exp(-k * 14.0);
	// Rollers come in and stand up before they break.
	float foam = 0.0;
	for (int i = 0; i < 3; i++) {
		// How far out this one is; it arrives as the water starts to rush in.
		float away = (float(i) + 1.0 - fract(waves)) * (shore - horizon) * 0.27;
		float number = floor(waves) + float(i);
		float bent = (noise(vec2(p.x * 0.028, number * 3.0)) - 0.5) * 7.0;
		float d = (shore - run * 0.3) - away + bent - p.y;
		float tall = clamp(1.0 - away / ((shore - horizon) * 0.8), 0.0, 1.0);
		float h = 1.5 + 5.0 * tall;
		// The face is dark, its lip light.
		if (d < h && d > -h * 0.6 && tall > 0.02) {
			wave *= mix(1.0, 0.45, tall * smoothstep(-h * 0.6, h * 0.3, d));
			level *= mix(1.0, 0.62, tall * smoothstep(-h * 0.6, h * 0.3, d));
			float torn = noise(vec2(p.x * 0.11 + number * 7.0, number));
			if (d > h - 1.0 - 2.4 * tall * torn && torn > 0.72 - 0.62 * tall) {
				foam = max(foam, 0.35 + 0.65 * tall);
			}
		}
	}
	level = floor(clamp(level, 0.0, 1.0) * 13.0 + bayer(p)) / 13.0;
	vec3 c = ramp(level);
	// Close to us it is plain sea water, green over the sand.
	float day = smoothstep(0.10, 0.75, k + 0.10 * (wave - 0.5));
	float body = floor(clamp(0.10 + 0.75 * wave + flash * 0.12, 0.0, 1.0) * 7.0 + bayer(p)) / 7.0;
	vec3 blue = mix(vec3(0.09, 0.22, 0.36), vec3(0.22, 0.44, 0.58), body);
	vec3 green = mix(vec3(0.18, 0.40, 0.48), vec3(0.42, 0.66, 0.68), body);
	c = mix(c, mix(blue, green, smoothstep(0.65, 1.15, k)), floor(day * 10.0 + bayer(p + 2.0)) / 10.0);
	// White water left between the rollers close to the shore.
	float loose = noise(vec2(p.x * 0.07 + time * 0.12, p.y * 0.55 - time * 0.5));
	if (abs(loose - 0.5) < 0.05 * smoothstep(0.45, 1.0, k) && noise(p * 0.06 + 40.0) > 0.45) {
		foam = max(foam, 0.30);
	}
	return mix(c, mix(vec3(0.55, 0.55, 0.84), vec3(0.88, 0.93, 0.93), day) + flash * 0.1, foam * 0.85);
}

vec3 sand(vec2 p, float wet) {
	float below = (p.y - shore) / max(size.y - shore, 1.0);
	float grain = hash(p + 17.0);
	float dune = fbm(vec2(p.x * 0.02, p.y * 0.07));
	float ripple = noise(vec2(p.x * 0.05 + p.y * 0.05, p.y * 0.42));
	float level = 0.52 + (dune - 0.5) * 0.7 + (ripple - 0.5) * 0.30 - below * 0.42;
	level += flash * 0.12 * (1.0 - below);
	level = floor(clamp(level, 0.0, 1.0) * 6.0 + bayer(p)) / 6.0;
	vec3 c = mix(vec3(0.42, 0.33, 0.27), vec3(0.84, 0.73, 0.54), level);
	c *= grain > 0.985 ? 1.12 : grain < 0.02 ? 0.82 : 1.0;
	// Wet sand is dark and holds the sky.
	float shine = floor((0.35 + 0.5 * dune + flash * 0.35) * 6.0 + bayer(p)) / 6.0;
	return mix(c, c * vec3(0.52, 0.52, 0.58) + vec3(0.09, 0.12, 0.16) * shine, wet);
}

// How far down the picture the water came at its highest, wave by wave.
float farthest(float x, float number) {
	return run * (0.55 + 0.45 * noise(vec2(x * 0.022 + number * 5.3, number * 2.7))) + 2.0 * noise(vec2(x * 0.16, number));
}

void fragment() {
	vec2 p = floor(UV * size);
	vec3 c;
	if (p.y < horizon) {
		c = sky(p);
	} else {
		float number = floor(waves);
		float part = fract(waves);
		float low = shore - run * 0.3;
		float most = farthest(p.x, number) + run * 0.3;
		float before = shore + farthest(p.x, number - 1.0);
		float edge = low + most * reach + noise(vec2(p.x * 0.2, time * 0.7)) * 1.5;
		if (p.y < low - 3.0) {
			c = sea(p);
		} else {
			// Wet up to where the last waves came, drying from there down.
			float mark = shore + most - run * 0.3;
			float this_wet = reach > 0.0 && part > 0.05 ? smoothstep(mark + 1.0, mark - 4.0 - 9.0 * part, p.y + bayer(p) * 3.0) : 0.0;
			this_wet *= part < 0.3 ? step(p.y, edge) : 1.0;
			float last_wet = smoothstep(before + 1.0, before - 13.0 - 9.0 * part, p.y + bayer(p) * 3.0) * (1.0 - 0.3 * part);
			c = sand(p, max(this_wet, last_wet));
			// A line of foam stays behind for a while.
			float bits = noise(vec2(p.x * 0.35, number + 5.0));
			if (part > 0.34 && abs(p.y - floor(mark)) < 1.0 && bits > 0.35 + 0.65 * part) {
				c = mix(c, vec3(0.92, 0.91, 0.86), 0.7);
			}
			float under = floor(edge) - p.y;
			if (under >= 0.0) {
				// A thin sheet of water, thicker toward the sea.
				float thick = clamp(under / (run * 0.8), 0.0, 1.0);
				vec3 water = sea(p);
				c = mix(c * vec3(0.66, 0.84, 0.86), water, max(0.30 + 0.70 * thick, smoothstep(low + run * 0.5, low - 3.0, p.y)));
				float lace = noise(vec2(p.x * 0.11 + number * 3.0, under * 0.24 + part * 3.0));
				float lace2 = noise(vec2(p.x * 0.40, under * 0.5 - part * 4.0));
				float rush = part < 0.34 ? 1.0 : 1.0 - 0.75 * smoothstep(0.34, 0.9, part);
				bool front = under < 1.0 + 2.2 * rush * lace2;
				bool net = abs(lace - 0.5) < 0.055 * rush * (1.0 - 0.75 * thick) && under < run * 1.2;
				vec3 white = vec3(0.93, 0.96, 0.95) + flash * 0.1;
				c = mix(c, white, front ? 0.55 + 0.4 * rush : net ? 0.5 * rush : 0.0);
			}
		}
	}
	// Darker toward the edges and the bottom, like seen through a lens.
	vec2 m = (UV - 0.5) * vec2(1.0, 0.9);
	c *= 1.0 - smoothstep(0.35, 0.80, length(m)) * 0.45;
	COLOR = vec4(c, 1.0);
}
"""

## Seconds the name takes to go or come back.
const NAME_FADE := 0.3

var scene: TitleScene
## Whether the name is there; a screen that needs its room hides it.
var name_wanted: bool = true
var _name_alpha: float = 1.0
var _vp: SubViewport
var sound: SoundFx
var _picture: ColorRect
var _near: Near
var _boat: Array[Texture2D] = []
var _name: Texture2D
var _size: Vector2 = Vector2(180.0, 400.0)
var _scale: float = 1.0
var _painted_at: float = -INF
var _horizon: float = 200.0
var _shore: float = 270.0
## The storm's middle, half its width, and its height.
var _storm: Vector3 = Vector3(90.0, 70.0, 120.0)


## The bolts and the boat in front of the sea, and the grass on the dunes close by.
class Near:
	extends Node2D
	var view: TitleSceneView

	func _draw() -> void:
		view._draw_near(self)


func _init(plays: TitleScene) -> void:
	scene = plays
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frames := PixelAssets.parse_frames(PixelAssets.read_text(BOAT))
	for sprite: PixelAssets.IndexedSprite in frames.get("pitch", []):
		_boat.append(PixelAssets.make_texture(sprite))
	var title := PixelAssets.parse_sprite(PixelAssets.read_text(NAME))
	if title == null or _boat.is_empty():
		push_error("The title scene's pictures are broken: " + PixelAssets.last_error)
	else:
		_name = PixelAssets.make_texture(title)
	sound = SoundFx.new("{}")
	add_child(sound)
	var defs: Dictionary = {}
	for id: String in SOUNDS:
		var file: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://assets/audio/%s.json" % SOUNDS[id]))
		defs[id] = file[id]
	sound.add_in_background(defs)
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var shader := Shader.new()
	shader.code = SHADER
	var look := ShaderMaterial.new()
	look.shader = shader
	_picture = ColorRect.new()
	_picture.material = look
	_vp.add_child(_picture)
	_near = Near.new()
	_near.view = self
	_vp.add_child(_near)


func _process(delta: float) -> void:
	advance(delta)
	refresh(get_viewport_rect().size)


## Moves on by [param dt] seconds, with its sounds.
func advance(dt: float) -> void:
	for id: String in scene.advance(dt):
		sound.play_all([id])
	sound.fade(1.0 - scene.darkness())
	_name_alpha = move_toward(_name_alpha, 1.0 if name_wanted else 0.0, dt / NAME_FADE)


## Shows the scene as it is now on a screen of [param screen] pixels.
func refresh(screen: Vector2) -> void:
	queue_redraw()
	if absf(scene.age - _painted_at) < 0.9 / PAINTS and _vp.size == Vector2i((screen / _scale).ceil()):
		return
	_painted_at = scene.age
	_scale = maxf(1.0, roundf(minf(screen.x, screen.y) / SHORT_SIDE))
	_size = (screen / _scale).ceil()
	_vp.size = Vector2i(_size)
	_picture.size = _size
	var tall := _size.y > _size.x
	_horizon = roundf(_size.y * (0.47 if tall else 0.56))
	_shore = roundf(_size.y * (0.68 if tall else 0.81))
	_storm = Vector3(_size.x * (0.52 if tall else 0.5), 52.0 if tall else 84.0, _size.y * (0.16 if tall else 0.24))
	var look := _picture.material as ShaderMaterial
	look.set_shader_parameter("size", _size)
	look.set_shader_parameter("time", scene.age)
	look.set_shader_parameter("horizon", _horizon)
	look.set_shader_parameter("shore", _shore)
	look.set_shader_parameter("storm", _storm)
	look.set_shader_parameter("waves", scene.waves())
	look.set_shader_parameter("reach", scene.reach())
	look.set_shader_parameter("run", 30.0 if tall else 15.0)
	look.set_shader_parameter("flash", scene.flash())
	look.set_shader_parameter("flash_x", (_bolt_x() - _storm.x) / _storm.y)
	_near.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, _size * _scale), false)
	var dark := scene.darkness()
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _size * _scale), Color(0.0, 0.0, 0.0, dark))


## Where the name ends (share of the height).
static func name_end(tall: bool) -> float:
	return 0.205 if tall else 0.29


func _name_top() -> float:
	return roundf(_size.y * (0.10 if _size.y > _size.x else 0.07))


func _draw_near(on: Node2D) -> void:
	_draw_lightning(on)
	_draw_boat(on)
	_draw_grass(on)
	var shown := scene.title_shown() * _name_alpha
	if _name != null and shown > 0.0:
		# The storm's light falls on the name too.
		var tint := Color(0.80, 0.78, 0.92).lerp(Color(1.12, 1.1, 1.15), scene.flash())
		tint.a = shown
		on.draw_texture(_name, Vector2(roundf((_size.x - _name.get_width()) / 2.0), _name_top()), tint)


func _boat_x() -> float:
	return _storm.x - 9.0 + sin(scene.age * 0.11) * 5.0


## Where the last lightning struck: beside the boat, never right behind it.
func _bolt_x() -> float:
	var x := _storm.x + scene.flash_place() * _storm.y * 0.6
	var off := x - _boat_x()
	return x if absf(off) >= BOLT_CLEAR else _boat_x() + BOLT_CLEAR * (1.0 if off >= 0.0 else -1.0)


## A bolt between the cloud and the sea, gone long before its light is.
func _draw_lightning(on: Node2D) -> void:
	var flash := scene.flash()
	if flash < 0.30:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = scene.flash_number() * 77 + 5
	var foot := Vector2(_bolt_x(), _horizon - 1.0)
	var at := foot + Vector2(rng.randf_range(-9.0, 9.0), -_storm.z * rng.randf_range(0.5, 0.75))
	var core := Color(1.0, 0.98, 1.0, clampf(flash * 1.5 - 0.3, 0.0, 1.0))
	var halo := Color(0.62, 0.5, 1.0, core.a * 0.45)
	var steps := maxi(4, roundi((foot.y - at.y) / 3.5))
	var from := at
	for i: int in range(1, steps + 1):
		var to := at.lerp(foot, float(i) / steps)
		if i < steps:
			to.x += rng.randf_range(-2.5, 2.5)
		StormView.pixel_line(on, from, to, 2, halo)
		StormView.pixel_line(on, from, to, 1, core)
		if i > 1 and rng.randf() < 0.35:
			StormView.pixel_line(on, to, to + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(2.0, 7.0)), 1, halo)
		from = to


## Only an outline, and hardly that without lightning behind it.
func _draw_boat(on: Node2D) -> void:
	if _boat.is_empty():
		return
	var t := scene.age
	var swell := sin(t * 0.95) * 0.65 + sin(t * 1.63 + 1.0) * 0.35
	var lean := cos(t * 0.95) * 0.7 + sin(t * 2.1) * 0.3
	var tex := _boat[clampi(roundi(lean * 2.4) + _boat.size() / 2, 0, _boat.size() - 1)]
	var at := Vector2(_boat_x(), _horizon + 3.0 - swell * 2.0).round()
	var seen := lerpf(0.4, 1.0, minf(1.0, scene.flash() * 3.0))
	var dark := Color(1.0, 1.0, 1.0, seen)
	on.draw_texture(tex, at - BOAT_FOOT, dark)
	# Swells in front of the hull, and its shadow on the water.
	for i: int in 5:
		var w := 17.0 - i * 2.5 + 2.0 * sin(t * 2.0 + i * 1.9)
		var x := at.x - w / 2.0 + 2.0 * sin(t * 1.4 + i * 2.3)
		on.draw_rect(Rect2(roundf(x), at.y + 1.0 + i, roundf(w), 1.0), Color(0.02, 0.016, 0.06, seen * (0.75 - i * 0.10)))


## Blades of grass close by, leaning in the wind off the sea.
func _draw_grass(on: Node2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var t := scene.age
	var tall := _size.y > _size.x
	for side: int in 2:
		for i: int in 34:
			var deep := rng.randf()
			var reach := (_size.x * (0.30 if tall else 0.20)) * deep * deep
			var foot := Vector2(reach if side == 0 else _size.x - reach, _size.y + 2.0)
			var high := (1.0 - deep * 0.65) * rng.randf_range(26.0, 58.0) * (1.0 if tall else 0.75)
			var wind := sin(t * 1.1 + foot.x * 0.03) * 3.0 + sin(t * 2.7 + i) * 1.2
			var bend := rng.randf_range(-7.0, 9.0) + (6.0 if side == 0 else -6.0) + wind
			var color := Color("#2c4a33") if rng.randf() < 0.6 else Color("#4d7040")
			var last := foot
			for k: int in range(1, 6):
				var s := k / 5.0
				var to := foot + Vector2(bend * s * s, -high * s)
				StormView.pixel_line(on, last, to, 2 if k < 4 else 1, color)
				last = to
