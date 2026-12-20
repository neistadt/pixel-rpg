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
// Nothing in range blocks sight (open country): skip tracing rays.
uniform bool open = false;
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

// How much of point p is in sight: 1 in the clear, 0 in shadow (soft edges, range fade).
float sight_at(vec2 p) {
	vec2 to = p - eye;
	float dist = length(to);
	if (dist >= reach) {
		return 0.0;
	}
	float seen;
	if (open) {
		seen = 1.0;
	} else if (soft) {
		// Three eyes across a small disk: shadow edges get a soft penumbra.
		vec2 side = dist > 0.001 ? vec2(-to.y, to.x) / dist * 0.3 : vec2(0.0);
		seen = (clear_path(eye, p) * 2.0 + clear_path(eye + side, p) + clear_path(eye - side, p)) / 4.0;
	} else {
		seen = clear_path(eye, p);
	}
	return seen * (1.0 - smoothstep(reach - 2.0, reach, dist));
}

void fragment() {
	vec2 p = vec2(UV.x * cells.x, (1.0 - UV.y) * cells.y);
	ivec2 c = ivec2(floor(p));
	float seen = 0.0;
	if (blocked(c)) {
		// A wall is lit as far as its open face toward the eye is: each pixel takes the light
		// of the face point level with it. The light slides smoothly along the wall (no
		// whole tiles popping in) and never breaks into slivers at a glancing angle.
		vec2 tc = vec2(c);
		bool faced = false;
		if (eye.x < tc.x && !blocked(c + ivec2(-1, 0))) {
			seen = max(seen, sight_at(vec2(tc.x + 0.001, p.y)));
			faced = true;
		} else if (eye.x > tc.x + 1.0 && !blocked(c + ivec2(1, 0))) {
			seen = max(seen, sight_at(vec2(tc.x + 0.999, p.y)));
			faced = true;
		}
		if (eye.y < tc.y && !blocked(c + ivec2(0, -1))) {
			seen = max(seen, sight_at(vec2(p.x, tc.y + 0.001)));
			faced = true;
		} else if (eye.y > tc.y + 1.0 && !blocked(c + ivec2(0, 1))) {
			seen = max(seen, sight_at(vec2(p.x, tc.y + 0.999)));
			faced = true;
		}
		if (!faced) {
			// Only a corner shows: light it by its nearest point.
			seen = sight_at(clamp(eye, tc + 0.001, tc + 0.999));
		}
	} else {
		seen = sight_at(p);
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
var _origin: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _shown: bool = false
var _memory: float = -1.0


## The shadows are traced into this small offscreen image, one pixel per art pixel on
## screen, then drawn scaled up with smoothing: phones trace ~36 times fewer pixels than
## at full screen resolution, and the edges come out soft.
class Mask:
	extends Node2D
	var layer: SightLayer

	func _draw() -> void:
		layer._draw_mask(self)


var _vp: SubViewport
var _mask: Mask
var _screen: Vector2 = Vector2.ONE


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(4, 4)
	add_child(_vp)
	_mask = Mask.new()
	_mask.layer = self
	_mask.material = _material
	_mask.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_vp.add_child(_mask)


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
		_mask.queue_redraw()
		return
	var w := map.width
	var h := map.height
	if map != _map:
		_map = map
		_image = Image.create_empty(w, h, false, Image.FORMAT_L8)
		_value = PackedFloat32Array()
		_value.resize(w * h)
		_active.clear()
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
		var bytes := PackedByteArray()
		bytes.resize(w * h)
		for ty: int in h:
			var row := (h - 1 - ty) * w
			for tx: int in w:
				if sight.blocks_at(tx, ty):
					bytes[row + tx] = 255
		_block_image.set_data(w, h, false, Image.FORMAT_L8, bytes)
		_block_texture.update(_block_image)
	_material.set_shader_parameter("eye", eye)
	_material.set_shader_parameter("reach", float(sight.radius) + 0.5)
	_material.set_shader_parameter("soft", soft)
	_material.set_shader_parameter("dark", Vector3(dark.r, dark.g, dark.b))
	if memory != _memory:
		_memory = memory
		wake_all()
	_material.set_shader_parameter("open", sight.open)
	# Only cells seen for the first time change their remembered brightness.
	for i: int in sight.take_newly_seen():
		_active[i] = true
	var step := 1.0 if fade <= 0.0 else dt / fade
	if _active.is_empty():
		queue_redraw()
		return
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


func place(origin: Vector2, pixel_scale: float, screen: Vector2) -> void:
	_origin = origin
	_scale = pixel_scale
	_screen = screen
	var size := Vector2i(ceili(screen.x / pixel_scale) + 2, ceili(screen.y / pixel_scale) + 2)
	if _vp.size != size:
		_vp.size = size
	# Art pixels: the world's origin divided by the scale lands the map where it is on screen.
	_mask.position = origin / pixel_scale
	_mask.queue_redraw()
	queue_redraw()


func _draw_mask(canvas: CanvasItem) -> void:
	if not _shown or _texture == null:
		return
	var t := float(GridPhysics.TILE)
	canvas.draw_texture_rect(_texture, Rect2(0.0, -_map.height * t, _map.width * t, _map.height * t), false)


func _draw() -> void:
	if not _shown or _texture == null:
		return
	draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, Vector2(_vp.size) * _scale), false)
