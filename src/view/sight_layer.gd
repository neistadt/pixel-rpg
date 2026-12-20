class_name SightLayer
extends Node2D
## Darkens what the hero can't see (see [Sight]): drawn over the world, under the HUD.
## What is in sight is traced per screen pixel on the GPU: a ray from the hero's exact
## position to the pixel, stepped cell by cell through a small texture of the cells that
## block sight. So shadows are smooth lines from the hero, not whole tiles (David, Dec 20),
## with an optional soft penumbra. Places seen before (one value per cell from [Sight],
## fading in) show dim, blended smoothly between cells.

const SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D block : filter_nearest;
uniform sampler2D memory : filter_linear;
uniform vec2 cells = vec2(1.0);
uniform vec2 eye = vec2(0.0);
uniform float reach = 14.0;
uniform bool soft = true;
// Out of sight takes the dungeon's void color, so unseen rock and the void match.
uniform vec3 dark = vec3(0.0);

bool blocked(ivec2 c) {
	return texelFetch(block, ivec2(c.x, int(cells.y) - 1 - c.y), 0).r > 0.5;
}

// 1 if nothing blocks the way from e to p (tile units, y up). The cells the ray starts and
// ends in never block, so walls themselves are seen.
float clear_path(vec2 e, vec2 p) {
	ivec2 c = ivec2(floor(e));
	ivec2 end = ivec2(floor(p));
	vec2 d = p - e;
	ivec2 dir = ivec2(d.x > 0.0 ? 1 : -1, d.y > 0.0 ? 1 : -1);
	vec2 inv = vec2(abs(d.x) > 1e-5 ? 1.0 / abs(d.x) : 1e9, abs(d.y) > 1e-5 ? 1.0 / abs(d.y) : 1e9);
	vec2 next = vec2(
		(d.x > 0.0 ? float(c.x) + 1.0 - e.x : e.x - float(c.x)) * inv.x,
		(d.y > 0.0 ? float(c.y) + 1.0 - e.y : e.y - float(c.y)) * inv.y);
	for (int i = 0; i < 96; i++) {
		if (c == end) {
			return 1.0;
		}
		if (abs(next.x - next.y) < 1e-4) {
			// Exactly through a corner: squeezes past unless both side cells block.
			ivec2 sx = ivec2(c.x + dir.x, c.y);
			ivec2 sy = ivec2(c.x, c.y + dir.y);
			if (sx != end && sy != end && blocked(sx) && blocked(sy)) {
				return 0.0;
			}
			c += dir;
			next += inv;
		} else if (next.x < next.y) {
			c.x += dir.x;
			next.x += inv.x;
		} else {
			c.y += dir.y;
			next.y += inv.y;
		}
		if (c == end) {
			return 1.0;
		}
		if (blocked(c)) {
			return 0.0;
		}
	}
	return 1.0;
}

void fragment() {
	vec2 p = vec2(UV.x * cells.x, (1.0 - UV.y) * cells.y);
	// A wall is seen whole once its side facing the eye is: aim at its nearest point, so
	// walls seen at a glancing angle don't break into sawtooth slivers.
	vec2 tc = floor(p);
	if (blocked(ivec2(tc))) {
		p = clamp(eye, tc + 0.02, tc + 0.98);
	}
	vec2 to = p - eye;
	float dist = length(to);
	float seen = 0.0;
	if (dist < reach) {
		if (soft) {
			// Three eyes across a small disk: shadow edges get a soft penumbra.
			vec2 side = dist > 0.001 ? vec2(-to.y, to.x) / dist * 0.3 : vec2(0.0);
			seen = (clear_path(eye, p) * 2.0 + clear_path(eye + side, p) + clear_path(eye - side, p)) / 4.0;
		} else {
			seen = clear_path(eye, p);
		}
		seen *= 1.0 - smoothstep(reach - 2.0, reach, dist);
	}
	float b = max(seen, texture(memory, UV).r);
	COLOR = vec4(dark, 1.0 - b);
}
"""

var _material: ShaderMaterial
var _image: Image = null
var _texture: ImageTexture = null
## The cells that block sight, as last built (rebuilt when the map, eye level, cliff rule
## or boss door changes).
var _block_image: Image = null
var _block_texture: ImageTexture = null
var _block_key: String = ""
## Remembered brightness per cell, and the cells still fading toward their target.
var _value: PackedFloat32Array = PackedFloat32Array()
var _active: Dictionary = {}
var _map: DungeonMap = null
var _from: Vector2i = Vector2i(-1, -1)
var _radius: int = -1
var _origin: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _shown: bool = false
var _memory: float = -1.0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	material = _material


## Brings the layer up to date with [param sight] after [param dt] seconds.
## [param eye]: the hero's exact position in tiles (y up). [param fade]: seconds for a
## remembered place to fade in; [param memory]: brightness of places seen before (0 = forget
## them).
func refresh(map: DungeonMap, sight: Sight, eye: Vector2, dt: float, fade: float, memory: float, soft: bool, dark: Color) -> void:
	# No field of view: nothing to darken.
	_shown = sight.radius >= 0
	if not _shown:
		_map = null
		queue_redraw()
		return
	var w := map.width
	var h := map.height
	if map != _map:
		_map = map
		_image = Image.create_empty(w, h, false, Image.FORMAT_L8)
		_value = PackedFloat32Array()
		_value.resize(w * h)
		_active.clear()
		_from = Vector2i(-1, -1)
		_texture = ImageTexture.create_from_image(_image)
		_material.set_shader_parameter("memory", _texture)
		_material.set_shader_parameter("cells", Vector2(w, h))
		_block_image = Image.create_empty(w, h, false, Image.FORMAT_L8)
		_block_texture = ImageTexture.create_from_image(_block_image)
		_material.set_shader_parameter("block", _block_texture)
		_block_key = ""
	var block_key := "%d,%d,%s" % [sight.eye, sight.cliff_levels, map.door_locked]
	if block_key != _block_key:
		_block_key = block_key
		for ty: int in h:
			for tx: int in w:
				var b := Sight.blocks(map, tx, ty, sight.eye, sight.cliff_levels)
				_block_image.set_pixel(tx, h - 1 - ty, Color.WHITE if b else Color.BLACK)
		_block_texture.update(_block_image)
	_material.set_shader_parameter("eye", eye)
	_material.set_shader_parameter("reach", float(sight.radius) + 0.5)
	_material.set_shader_parameter("soft", soft)
	_material.set_shader_parameter("dark", Vector3(dark.r, dark.g, dark.b))
	if memory != _memory:
		_memory = memory
		wake_all()
	if sight.from != _from or sight.radius != _radius:
		# Every cell whose target may have changed: around where you looked from before and now.
		_wake_square(_from, _radius)
		_wake_square(sight.from, sight.radius)
		_from = sight.from
		_radius = sight.radius
	var step := 1.0 if fade <= 0.0 else dt / fade
	var done: Array[int] = []
	for key: int in _active.keys():
		var i: int = key
		var target := memory if sight.seen[i] == 1 else 0.0
		var v := move_toward(_value[i], target, step)
		_value[i] = v
		_image.set_pixel(i % w, h - 1 - i / w, Color(v, v, v))
		if v == target:
			done.append(i)
	for i: int in done:
		_active.erase(i)
	_texture.update(_image)
	queue_redraw()


## A changed memory setting re-targets every cell seen so far.
func wake_all() -> void:
	if _map != null:
		for i: int in _map.width * _map.height:
			_active[i] = true


func place(origin: Vector2, pixel_scale: float) -> void:
	_origin = origin
	_scale = pixel_scale


func _wake_square(center: Vector2i, r: int) -> void:
	if r < 0 or center.x < 0:
		return
	var w := _map.width
	for ty: int in range(maxi(0, center.y - r - 1), mini(_map.height, center.y + r + 2)):
		for tx: int in range(maxi(0, center.x - r - 1), mini(w, center.x + r + 2)):
			_active[ty * w + tx] = true


func _draw() -> void:
	if not _shown or _texture == null:
		return
	var t := float(GridPhysics.TILE)
	draw_set_transform(_origin, 0.0, Vector2(_scale, _scale))
	draw_texture_rect(_texture, Rect2(0.0, -_map.height * t, _map.width * t, _map.height * t), false)
