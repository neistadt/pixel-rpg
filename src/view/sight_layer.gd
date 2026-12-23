class_name SightLayer
extends Node2D
## Darkens what the hero can't see (see [Sight]): drawn over the world, under the HUD.
## What is in sight is traced per screen pixel on the GPU: a ray from the hero's exact
## position to the pixel, stepped cell by cell through a small texture of the cells that
## block sight. So shadows are smooth lines from the hero, not whole tiles (David, Dec 20),
## with an optional soft penumbra. Places seen before show dim: what is in sight is added
## a little each frame into a memory image (4 pixels per tile), so newly seen ground fades
## in smoothly along the shadow lines instead of tile by tile.

const COMMON := """
uniform sampler2D block : filter_nearest;
uniform vec2 cells = vec2(1.0);
uniform vec2 eye = vec2(0.0);
uniform float reach = 14.0;
uniform bool soft = true;
// Nothing in range blocks sight (open country): skip tracing rays.
uniform bool open = false;
// How far the open land shows past the mouth of a dungeon or a window (tiles), or around the
// hero when just out of it. It fades out over that way, so it never reads as a beam.
uniform float land_reach = 1000.0;
// Mouths of the dungeon the hero is in (middle, and the way in): the land around each shows as
// a soft half circle, however much of it a straight line reaches.
uniform int mouth_count = 0;
uniform vec4 mouths[8];
// Seen from outside, the mountain over the dungeon (block texel 200) is simply in view.
uniform bool roofs = false;

// Block texels: 0 open, 240 blocks (outdoors); 40 open, 255 blocks (dungeon); 200 the
// mountain over the dungeon, seen from outside.
float cell_k(ivec2 c) {
	return texelFetch(block, ivec2(c.x, int(cells.y) - 1 - c.y), 0).r;
}

bool blocked(ivec2 c) {
	return cell_k(c) > 0.5;
}

bool in_dungeon(ivec2 c) {
	float k = cell_k(c);
	return (k > 0.1 && k < 0.25) || (k > 0.6 && k < 0.9) || k > 0.97;
}

// How much of the open land shows this many tiles into it.
float land_fade(float far) {
	float near = 1.0 - smoothstep(0.0, land_reach, far);
	return near * mix(0.7, 1.0, near);
}

// 1 if nothing blocks the way from e to p (tile units, y up), less where it goes on over open
// land. The cells the ray starts and ends in never block, so walls themselves are seen.
float clear_path(vec2 e, vec2 p) {
	ivec2 c = ivec2(floor(e));
	ivec2 end = ivec2(floor(p));
	vec2 d = p - e;
	ivec2 dir = ivec2(d.x > 0.0 ? 1 : -1, d.y > 0.0 ? 1 : -1);
	vec2 inv = vec2(abs(d.x) > 1e-5 ? 1.0 / abs(d.x) : 1e9, abs(d.y) > 1e-5 ? 1.0 / abs(d.y) : 1e9);
	vec2 next = vec2(
		(d.x > 0.0 ? float(c.x) + 1.0 - e.x : e.x - float(c.x)) * inv.x,
		(d.y > 0.0 ? float(c.y) + 1.0 - e.y : e.y - float(c.y)) * inv.y);
	// Where along the way (0 to 1) it comes out into the open land.
	float out_at = land_reach < 999.0 ? (in_dungeon(c) ? 2.0 : 0.0) : 2.0;
	float far = length(d);
	for (int i = 0; i < 96; i++) {
		if (c == end) {
			return out_at < 1.0 ? land_fade((1.0 - out_at) * far) : 1.0;
		}
		float at = min(next.x, next.y);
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
		if (c != end && blocked(c)) {
			return 0.0;
		}
		if (land_reach < 999.0 && out_at > 1.0 && !in_dungeon(c)) {
			out_at = at;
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
		seen = land_reach < 999.0 ? land_fade(dist) : 1.0;
	} else if (soft) {
		// Three eyes across a small disk: shadow edges get a soft penumbra.
		vec2 side = dist > 0.001 ? vec2(-to.y, to.x) / dist * 0.3 : vec2(0.0);
		seen = (clear_path(eye, p) * 2.0 + clear_path(eye + side, p) + clear_path(eye - side, p)) / 4.0;
	} else {
		seen = clear_path(eye, p);
	}
	return seen * (1.0 - smoothstep(reach - 2.0, reach, dist));
}

float visibility(vec2 p) {
	ivec2 c = ivec2(floor(p));
	float seen = 0.0;
	if (roofs) {
		float k = cell_k(c);
		if (k > 0.6 && k < 0.9) {
			return land_reach < 999.0 ? land_fade(length(p - eye)) : 1.0;
		}
	}
	if (blocked(c)) {
		// A wall is lit as far as its open face toward the eye is: each pixel takes the light
		// of the open ground just in front of the face, level with it. (Not a point inside the
		// wall: a ray almost parallel to the wall would clip the wall tile below and leave a
		// dark line along each tile edge.) The light slides smoothly along the wall (no
		// whole tiles popping in) and never breaks into slivers at a glancing angle.
		vec2 tc = vec2(c);
		bool faced = false;
		if (eye.x < tc.x && !blocked(c + ivec2(-1, 0))) {
			seen = max(seen, sight_at(vec2(tc.x - 0.001, p.y)));
			faced = true;
		} else if (eye.x > tc.x + 1.0 && !blocked(c + ivec2(1, 0))) {
			seen = max(seen, sight_at(vec2(tc.x + 1.001, p.y)));
			faced = true;
		}
		if (eye.y < tc.y && !blocked(c + ivec2(0, -1))) {
			seen = max(seen, sight_at(vec2(p.x, tc.y - 0.001)));
			faced = true;
		} else if (eye.y > tc.y + 1.0 && !blocked(c + ivec2(0, 1))) {
			seen = max(seen, sight_at(vec2(p.x, tc.y + 1.001)));
			faced = true;
		}
		if (!faced) {
			// Only a corner shows: light it by its nearest point.
			seen = sight_at(clamp(eye, tc + 0.001, tc + 0.999));
		}
	} else {
		if (mouth_count > 0 && !in_dungeon(c)) {
			for (int i = 0; i < mouth_count; i++) {
				vec2 from = p - mouths[i].xy;
				float far = length(from);
				if (far < land_reach && dot(from, mouths[i].zw) < 0.5) {
					// As much as the hero sees of the mouth itself.
					seen = max(seen, sight_at(mouths[i].xy + mouths[i].zw * 0.6) * land_fade(far));
				}
			}
			return seen;
		}
		seen = sight_at(p);
	}
	return seen;
}
"""

const SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D memory : filter_linear;
// How much of that counts for the open land around (0 inside a hall under it).
uniform float land_level = 1.0;
// The rows of the map on the hero's level: the dungeon's other floors never show.
uniform vec2 rows = vec2(0.0, 1.0);
%s

void fragment() {
	vec2 p = vec2(UV.x * cells.x, (1.0 - UV.y) * cells.y);
	if (p.x < 0.0 || p.y < rows.x || p.x >= cells.x || p.y >= rows.y) {
		// Past the map's edge: never seen from inside; from outside, the land goes on.
		COLOR = vec4(roofs ? 1.0 : 0.0, 0.0, 0.0, 1.0);
	} else {
		// Remembered from where you stand: inside the dungeon only what was seen inside it
		// (red), from outside only the mountain over it (green); the outdoors either way.
		vec4 m = texture(memory, UV);
		float seen = in_dungeon(ivec2(floor(p))) ? (roofs ? m.g : m.r) : max(m.r, m.g) * land_level;
		// What is in sight (red) and what was (green), put together in BLUR_SHADER.
		COLOR = vec4(visibility(p), seen, 0.0, 1.0);
	}
}
"""

## Draws the traced picture blurred: a little near the hero, more the farther away, so what is
## in sight fades out like attention does and has no edge a light would have.
const BLUR_SHADER := """
shader_type canvas_item;
render_mode unshaded;

// In the picture's pixels: the hero, a tile, and the blur far away.
uniform vec2 eye = vec2(0.0);
uniform float tile = 16.0;
uniform float blur = 0.0;
// How bright remembered places show (0 = forget them).
uniform float memory_level = 0.35;
// Out of sight takes the dungeon's void color, so unseen rock and the void match.
uniform vec3 dark = vec3(0.0);

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	float r = blur * mix(0.35, 1.0, smoothstep(1.0, 8.0, distance(UV * size, eye) / tile));
	vec2 sum = texture(TEXTURE, UV).rg;
	float total = 1.0;
	// Two dozen spots on a sunflower's spiral.
	for (int i = 1; i <= (blur > 0.0 ? 24 : 0); i++) {
		float far = sqrt(float(i) / 24.0);
		float turn = float(i) * 2.39996;
		float w = 1.0 - 0.7 * far * far;
		sum += texture(TEXTURE, UV + vec2(cos(turn), sin(turn)) * far * r * TEXTURE_PIXEL_SIZE).rg * w;
		total += w;
	}
	// Darkens inward from the edge rather than showing what is behind it.
	vec2 mean = sum / total;
	float seen = blur > 0.0 ? max(0.0, mean.r * 1.3 - 0.3) : mean.r;
	COLOR = vec4(dark, 1.0 - max(seen, mean.g * memory_level));
}
"""

## Adds what is in sight now to the memory image a little each frame (additive, saturating
## at 1), so newly seen places fade in smoothly, at a few pixels per tile, not tile by tile.
const MEMORY_SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_add;

uniform float rate = 0.1;
// Seen from outside (green) or from inside (red), so going in and out never shows what
// one side hid.
uniform bool from_outside = false;
%s

void fragment() {
	vec2 p = vec2(UV.x * cells.x, (1.0 - UV.y) * cells.y);
	float v = visibility(p) * rate;
	COLOR = from_outside ? vec4(0.0, v, 0.0, 1.0) : vec4(v, 0.0, 0.0, 1.0);
}
"""

## Remembered places, sampled MEMORY_RES pixels per tile.
const MEMORY_RES := 4
const MAX_MOUTHS := 8
## A [member land_reach] that leaves the land as it is.
const NO_LIMIT := 1000.0
## Seconds for remembered land to go dark when stepping into a hall under it.
const LAND_FADE := 0.4

var _material: ShaderMaterial
var _mem_material: ShaderMaterial
## The cells that block sight, as last built (rebuilt when the map, eye level, cliff rule
## or boss door changes).
var _block_image: Image = null
var _block_texture: ImageTexture = null
var _block_key: String = ""
var _block_bytes: PackedByteArray = PackedByteArray()
var _map: DungeonMap = null
var _origin: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _shown: bool = false
var _eye: Vector2 = Vector2.ZERO
var _reach: float = 0.0
## How strongly remembered land shows (0 inside a hall under it, see [DungeonSite]).
var _land_level: float = 1.0


## The shadows are traced into this small offscreen image, one pixel per art pixel on
## screen, then drawn scaled up with smoothing: phones trace ~36 times fewer pixels than
## at full screen resolution, and the edges come out soft.
class Mask:
	extends Node2D
	var layer: SightLayer

	func _draw() -> void:
		layer._draw_mask(self)


## Adds what is in sight to the remembered-places image, which is never cleared while the
## map stays the same, so it builds up smoothly (only the area around the hero is drawn).
class Memory:
	extends Node2D
	var layer: SightLayer

	func _draw() -> void:
		layer._draw_memory(self)


## Carries the remembered places along when the map moves (see [method move_window]): a copy
## of the image as it was, and the places seen on an earlier visit, drawn for one frame.
class Carried:
	extends Node2D
	var layer: SightLayer

	func _draw() -> void:
		layer._draw_carried(self)


class Copy:
	extends Node2D
	var texture: Texture2D

	func _draw() -> void:
		draw_texture(texture, Vector2.ZERO)


## Places seen before, one texel per cell (1 = seen): added to both ways of remembering.
const SEEN_SHADER := """
shader_type canvas_item;
render_mode unshaded;

void fragment() {
	COLOR = vec4(vec3(texture(TEXTURE, UV).r * 255.0), 1.0);
}
"""

var _copy_vp: SubViewport
var _carried: Carried
var _seen_part: SeenPart
## How far the map moved (cells) since the last frame, and what was seen before on the part
## that is new.
var _moved: Vector2i = Vector2i.ZERO
var _seen_texture: ImageTexture = null
var _carrying: bool = false


class SeenPart:
	extends Node2D
	var layer: SightLayer

	func _draw() -> void:
		layer._draw_seen(self)


var _vp: SubViewport
var _mask: Mask
var _mem_vp: SubViewport
var _mem: Memory
## The traced image blurred, as small as that one.
var _blur_vp: SubViewport
var _blur_material: ShaderMaterial
## How far it blurs (tiles, 0 = not).
var blur: float = 0.0
## Art pixels per traced pixel.
var _coarse: int = 1
## See the shader's land_reach.
var land_reach: float = NO_LIMIT
## Mouths of the dungeon the hero is in: the middle, and the way in (tiles).
var mouths: PackedVector4Array = PackedVector4Array()
var _screen: Vector2 = Vector2.ONE
## Where the traced image is drawn: up to one art pixel up and left of the screen corner.
var _offset: Vector2 = Vector2.ZERO


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shader := Shader.new()
	shader.code = SHADER % COMMON
	_material = ShaderMaterial.new()
	_material.shader = shader
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(4, 4)
	# The blurred image holds the traced one, so that is drawn first.
	_blur_vp = SubViewport.new()
	_blur_vp.transparent_bg = true
	_blur_vp.disable_3d = true
	_blur_vp.size = _vp.size
	add_child(_blur_vp)
	_blur_vp.add_child(_vp)
	var blur_shader := Shader.new()
	blur_shader.code = BLUR_SHADER
	_blur_material = ShaderMaterial.new()
	_blur_material.shader = blur_shader
	var blurred := Copy.new()
	blurred.texture = _vp.get_texture()
	blurred.material = _blur_material
	blurred.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_blur_vp.add_child(blurred)
	_mask = Mask.new()
	_mask.layer = self
	_mask.material = _material
	_mask.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_vp.add_child(_mask)
	var mem_shader := Shader.new()
	mem_shader.code = MEMORY_SHADER % COMMON
	_mem_material = ShaderMaterial.new()
	_mem_material.shader = mem_shader
	_mem_vp = SubViewport.new()
	_mem_vp.transparent_bg = true
	_mem_vp.disable_3d = true
	_mem_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_mem_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_mem_vp.size = Vector2i(4, 4)
	add_child(_mem_vp)
	# Inside the memory viewport, so it is drawn before it: it holds the image of the frame
	# before while the new one is made from it.
	_copy_vp = SubViewport.new()
	_copy_vp.transparent_bg = true
	_copy_vp.disable_3d = true
	_copy_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_copy_vp.size = Vector2i(4, 4)
	_mem_vp.add_child(_copy_vp)
	var copy := Copy.new()
	copy.texture = _mem_vp.get_texture()
	copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_copy_vp.add_child(copy)
	var seen_shader := Shader.new()
	seen_shader.code = SEEN_SHADER
	_seen_part = SeenPart.new()
	_seen_part.layer = self
	_seen_part.material = ShaderMaterial.new()
	(_seen_part.material as ShaderMaterial).shader = seen_shader
	_seen_part.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_mem_vp.add_child(_seen_part)
	_carried = Carried.new()
	_carried.layer = self
	_carried.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mem_vp.add_child(_carried)
	_mem = Memory.new()
	_mem.layer = self
	_mem.material = _mem_material
	_mem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mem_vp.add_child(_mem)
	_material.set_shader_parameter("memory", _mem_vp.get_texture())


## The map is now [param map], a window on the same land [param by] cells further on (see
## [LandWindow]): what is remembered moves along, and places in the new part that were seen on
## an earlier visit come back. Call before [method refresh], in the frame it happens.
func move_window(map: DungeonMap, by: Vector2i) -> void:
	if _map == null or _map.width != map.width or _map.height != map.height:
		# Not shown until now: all of it is what was seen before.
		_map = null
		by = Vector2i(map.width, map.height)
	else:
		_map = map
	_block_key = ""
	_moved = by
	var rows := PackedByteArray()
	for ty: int in range(map.height - 1, -1, -1):
		rows.append_array(map.seen.slice(ty * map.width, (ty + 1) * map.width))
	_seen_texture = ImageTexture.create_from_image(Image.create_from_data(map.width, map.height, false, Image.FORMAT_L8, rows))
	_copy_vp.size = _mem_vp.size
	_copy_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mem_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE


func _draw_carried(canvas: CanvasItem) -> void:
	if _seen_texture != null:
		canvas.draw_texture(_copy_vp.get_texture(), Vector2(-_moved.x, _moved.y) * MEMORY_RES)


## Only outside of what the image carried along covers.
func _draw_seen(canvas: CanvasItem) -> void:
	if _seen_texture == null:
		return
	var size := Vector2i(_seen_texture.get_size())
	var kept := Rect2i(Vector2i(-_moved.x, _moved.y), size).intersection(Rect2i(Vector2i.ZERO, size))
	var parts: Array[Rect2i] = [Rect2i(Vector2i.ZERO, size)]
	if kept.has_area():
		parts = [Rect2i(0, 0, size.x, kept.position.y), Rect2i(0, kept.end.y, size.x, size.y - kept.end.y),
			Rect2i(0, kept.position.y, kept.position.x, kept.size.y), Rect2i(kept.end.x, kept.position.y, size.x - kept.end.x, kept.size.y)]
	for part: Rect2i in parts:
		if part.has_area():
			canvas.draw_texture_rect_region(_seen_texture, Rect2(part.position * MEMORY_RES, part.size * MEMORY_RES), Rect2(part))


## Brings the layer up to date with [param sight] after [param dt] seconds.
## [param eye]: the hero's exact position in tiles (y up). [param fade]: seconds for a
## newly seen place to fade in; [param memory]: brightness of places seen before (0 = forget
## them).
## [param outside]: the hero is outdoors, so the mountain covers the dungeon (see
## [member DungeonMap.roof]).
func refresh(map: DungeonMap, sight: Sight, eye: Vector2, dt: float, fade: float, memory: float, soft: bool, dark: Color, outside: bool = false) -> void:
	if _carrying:
		# Drawn in the last frame: once is enough.
		_carrying = false
		_seen_texture = null
	elif _seen_texture != null:
		_carrying = true
	_carried.queue_redraw()
	_seen_part.queue_redraw()
	# No field of view: nothing to darken.
	_shown = sight.radius >= 0
	if not _shown:
		_map = null
		queue_redraw()
		_mask.queue_redraw()
		_mem.queue_redraw()
		return
	var w := map.width
	var h := map.height
	# The outdoors joining the dungeon (same size, see [method GameWorld.join]) keeps what
	# was seen; any other new map starts over.
	var joining := _map != null and map != _map and map.has_zones() and not _map.has_zones() and map.width == w and _map.width == w and map.height == h and _map.height == h
	if joining:
		_map = map
		_block_key = ""
	elif map != _map:
		_map = map
		_block_image = Image.create_empty(w, h, false, Image.FORMAT_L8)
		_block_texture = ImageTexture.create_from_image(_block_image)
		_block_key = ""
		for mat: ShaderMaterial in [_material, _mem_material]:
			mat.set_shader_parameter("cells", Vector2(w, h))
			mat.set_shader_parameter("block", _block_texture)
		# A fresh, empty memory for the new map.
		_mem_vp.size = Vector2i(w, h) * MEMORY_RES
		_mem_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var roofs := outside and map.has_zones()
	var zoned := map.has_zones()
	# Only the hero's level is worked out (a deep dungeon is a big map): the others are when
	# the hero gets there.
	var part := map.rows_of(map.depth_at(floori(eye.y)))
	var block_key := "%d,%d,%s,%s,%d" % [sight.eye, sight.cliff_levels, map.door_locked, roofs, part.x]
	if block_key != _block_key:
		if _block_key == "" or _block_bytes.size() != w * h:
			_block_bytes = PackedByteArray()
			_block_bytes.resize(w * h)
		_block_key = block_key
		var bytes := _block_bytes
		# Written into below: let go of the shared copy first.
		_block_bytes = PackedByteArray()
		if map.outdoor and (not zoned or map.windowed):
			# The rule of [method Sight.blocks_at], worked out ahead: this happens mid-play.
			var least := sight.eye + sight.cliff_levels
			if least < map.sight_blocks.size():
				bytes = map.sight_blocks[least]
			else:
				# Not cleared in place: it may be one of the maps worked out ahead.
				bytes = PackedByteArray()
				bytes.resize(w * h)
			part = Vector2i.ZERO
			if zoned:
				# Its own copy, for the halls of the dungeons in it.
				bytes = bytes.duplicate()
				for hall: Rect2i in map.halls:
					for ty: int in range(hall.position.y, hall.end.y):
						for tx: int in range(hall.position.x, hall.end.x):
							bytes[(h - 1 - ty) * w + tx] = _block_of(map, sight, tx, ty, roofs)
		for ty: int in range(part.x, part.y):
			var row := (h - 1 - ty) * w
			for tx: int in w:
				bytes[row + tx] = _block_of(map, sight, tx, ty, roofs)
		_block_bytes = bytes
		_block_image.set_data(w, h, false, Image.FORMAT_L8, bytes)
		_block_texture.update(_block_image)
	_eye = eye
	_reach = float(sight.radius) + 0.5
	for mat: ShaderMaterial in [_material, _mem_material]:
		mat.set_shader_parameter("eye", eye)
		mat.set_shader_parameter("reach", _reach)
		mat.set_shader_parameter("soft", soft)
		mat.set_shader_parameter("open", sight.open)
	# Only the picture: what is remembered is all that was really seen.
	_material.set_shader_parameter("land_reach", land_reach)
	_blur_material.set_shader_parameter("dark", Vector3(dark.r, dark.g, dark.b))
	var given := mouths.slice(0, MAX_MOUTHS)
	_material.set_shader_parameter("mouth_count", 0 if outside or land_reach >= NO_LIMIT else given.size())
	given.resize(MAX_MOUTHS)
	_material.set_shader_parameter("mouths", given)
	# Only the picture shows the mountain; what is remembered stays what was really seen.
	_material.set_shader_parameter("roofs", roofs)
	_blur_material.set_shader_parameter("memory_level", memory)
	_land_level = move_toward(_land_level, 0.0 if map.windowed and zoned and not outside else 1.0, dt / LAND_FADE)
	_material.set_shader_parameter("land_level", _land_level)
	_material.set_shader_parameter("rows", Vector2(map.rows_of(map.depth_at(floori(eye.y)))))
	_mem_material.set_shader_parameter("from_outside", roofs)
	_mem_material.set_shader_parameter("rate", 1.0 if fade <= 0.0 else minf(1.0, dt / fade))
	_mem.queue_redraw()
	queue_redraw()


## What the shader needs to know of a cell: does it block sight, is it in a dungeon, and is
## it covered by a mountain (with [param roofs], seen from outside)?
static func _block_of(map: DungeonMap, sight: Sight, tx: int, ty: int, roofs: bool) -> int:
	var inside := map.has_zones() and map.zone[ty * map.width + tx] != DungeonMap.ZONE_OUTDOORS
	if roofs and map.roof[ty * map.width + tx] == 1:
		return 200
	# The hero may be a step ahead of what they see (see [member Sight.background]).
	if sight.blocks_at(tx, ty, roofs):
		return 255 if inside else 240
	return 40 if inside else 0


## [param least_scale]: the smallest [param pixel_scale] to make room for, so a moving camera
## doesn't get a new picture made every frame.
func place(origin: Vector2, pixel_scale: float, screen: Vector2, least_scale: float) -> void:
	_origin = origin
	_scale = pixel_scale
	_screen = screen
	var room := minf(pixel_scale, least_scale)
	# Blurred, one traced pixel for every two by two shows no difference and costs a quarter.
	_coarse = 2 if blur > 0.0 else 1
	room *= _coarse
	var size := Vector2i(ceili(screen.x / room) + 2, ceili(screen.y / room) + 2)
	if _vp.size != size:
		_vp.size = size
		_blur_vp.size = size
	# Art pixels: the world's origin divided by the scale lands the map where it is on screen.
	# Snapped to whole pixels, so each traced pixel is exactly one art pixel of the world and
	# the leftover fraction moves the whole image instead. Otherwise, as the camera glides,
	# the traced pixels straddle tile edges differently each frame and the light flickers in
	# thin lines between tiles (David, Dec 20).
	var at := origin / (pixel_scale * _coarse)
	var whole := at.floor() + Vector2.ONE
	_mask.position = whole
	_mask.scale = Vector2.ONE / _coarse
	_offset = (at - whole) * pixel_scale * _coarse
	_blur_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _shown else SubViewport.UPDATE_DISABLED
	_blur_material.set_shader_parameter("eye", whole + Vector2(_eye.x, -_eye.y) * GridPhysics.TILE / _coarse)
	_blur_material.set_shader_parameter("tile", float(GridPhysics.TILE) / _coarse)
	_blur_material.set_shader_parameter("blur", blur * GridPhysics.TILE / _coarse)
	_mask.queue_redraw()
	queue_redraw()


func _draw_mask(canvas: CanvasItem) -> void:
	if not _shown or _block_texture == null:
		return
	var t := float(GridPhysics.TILE)
	# Past the edges too (the shader darkens there from inside), so no light shows beyond.
	var pad := 64.0
	var w := float(_map.width)
	var h := float(_map.height)
	canvas.draw_texture_rect_region(_block_texture, Rect2(-pad * t, -(h + pad) * t, (w + 2.0 * pad) * t, (h + 2.0 * pad) * t), Rect2(-pad, -pad, w + 2.0 * pad, h + 2.0 * pad), Color.WHITE, false, false)


func _draw_memory(canvas: CanvasItem) -> void:
	if not _shown or _block_texture == null:
		return
	# Only the cells in reach can change: draw just that part of the map.
	var w := _map.width
	var h := _map.height
	var r := ceili(_reach) + 1
	var x0 := clampi(floori(_eye.x) - r, 0, w)
	var x1 := clampi(floori(_eye.x) + r + 1, 0, w)
	var y0 := clampi(floori(_eye.y) - r, 0, h)
	var y1 := clampi(floori(_eye.y) + r + 1, 0, h)
	if x1 <= x0 or y1 <= y0:
		return
	var m := float(MEMORY_RES)
	var src := Rect2(x0, h - y1, x1 - x0, y1 - y0)
	canvas.draw_texture_rect_region(_block_texture, Rect2(src.position * m, src.size * m), src)


func _draw() -> void:
	if not _shown or _block_texture == null:
		return
	draw_texture_rect(_blur_vp.get_texture(), Rect2(_offset, Vector2(_vp.size) * _scale * _coarse), false)
