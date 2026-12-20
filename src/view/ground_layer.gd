class_name GroundLayer
extends Node2D
## Draws the baked outdoor ground (see [GroundBaker], a chunk per child, [GroundChunks])
## behind the game view, lit by a small shade map: one brightness per cell, blended
## smoothly between cells and cut into pixel-art bands with ordered dithering, so hills
## read as soft light and shadow. Dither and shade use map-wide pixel positions, so chunks
## join seamlessly.

const SHADER := """
shader_type canvas_item;

uniform sampler2D shade : filter_linear;
uniform vec2 art_size = vec2(16.0);
// This chunk's top-left and the whole map's size, in art pixels (y down).
uniform vec2 origin_px = vec2(0.0);
uniform vec2 map_px = vec2(16.0);
uniform float bands = 20.0;

float bayer(vec2 cell) {
	int x = int(mod(cell.x, 4.0));
	int y = int(mod(cell.y, 4.0));
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void fragment() {
	vec2 pixel = origin_px + floor(UV * art_size);
	vec2 at = (pixel + 0.5) / map_px;
	float b = 0.5 + texture(shade, at).r * 1.0;
	b = floor(b * bands + bayer(pixel)) / bands;
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(c.rgb * b, c.a);
}
"""

## Brightness is stored as 0.5 + value: 1.0 in the map means full brightness.
var _shader: Shader
var _shade: Texture2D = null
var _map_size: Vector2i = Vector2i.ONE
var _chunks: Dictionary = {}
var _origin: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _backdrop: Backdrop


## Fills the screen past the map's edge (drawn behind the ground, without its shading).
class Backdrop:
	extends Node2D
	var color: Color = Color.BLACK
	var size: Vector2 = Vector2.ONE

	func _init() -> void:
		show_behind_parent = true

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), color)


## One chunk's ground texture, drawn at its place in the world (local coords: x right,
## y = -world y, in art pixels; the parent sets the camera transform).
class Chunk:
	extends Node2D
	var texture: Texture2D
	var rect: Rect2

	func _draw() -> void:
		draw_texture_rect(texture, rect, false)


func _init() -> void:
	show_behind_parent = true
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shader = Shader.new()
	_shader.code = SHADER


## [param shade] holds one brightness per cell of a map of [param map_size] cells (see
## [method GroundBaker.shade_map]).
func set_shade(shade: Texture2D, map_size: Vector2i, backdrop: Color) -> void:
	_shade = shade
	_map_size = map_size
	_backdrop.color = backdrop
	for c: Chunk in _chunks.values():
		(c.material as ShaderMaterial).set_shader_parameter("shade", shade)


## Shows exactly the chunks in [param textures] (chunk -> texture, see [GroundChunks]).
func set_chunks(textures: Dictionary) -> void:
	for key: Vector2i in _chunks.keys():
		var c: Chunk = _chunks[key]
		if not textures.has(key) or textures[key] != c.texture:
			c.queue_free()
			_chunks.erase(key)
	var t := float(GridPhysics.TILE)
	for key: Vector2i in textures.keys():
		if _chunks.has(key):
			continue
		var tex: Texture2D = textures[key]
		var c := Chunk.new()
		c.texture = tex
		c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var cells := Vector2(tex.get_size()) / t
		var at := Vector2(key * GroundChunks.SIZE)
		c.rect = Rect2(at.x * t, -(at.y + cells.y) * t, cells.x * t, cells.y * t)
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter("shade", _shade)
		mat.set_shader_parameter("art_size", tex.get_size())
		mat.set_shader_parameter("origin_px", Vector2(at.x * t, (_map_size.y - at.y - cells.y) * t))
		mat.set_shader_parameter("map_px", Vector2(_map_size) * t)
		c.material = mat
		c.position = _origin
		c.scale = Vector2(_scale, _scale)
		add_child(c)
		_chunks[key] = c


func clear() -> void:
	set_chunks({})
	_backdrop.visible = false


func place(origin: Vector2, pixel_scale: float, screen: Vector2) -> void:
	_origin = origin
	_scale = pixel_scale
	_backdrop.visible = true
	_backdrop.size = screen
	_backdrop.queue_redraw()
	for c: Chunk in _chunks.values():
		c.position = origin
		c.scale = Vector2(pixel_scale, pixel_scale)
