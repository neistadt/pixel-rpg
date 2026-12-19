class_name GroundLayer
extends Node2D
## Draws the baked outdoor ground (see [GroundBaker]) behind the game view, lit by a small
## shade map: one brightness per cell, blended smoothly between cells and cut into
## pixel-art bands with ordered dithering, so hills read as soft light and shadow.

const SHADER := """
shader_type canvas_item;

uniform sampler2D shade : filter_linear;
uniform vec2 art_size = vec2(16.0);
uniform float bands = 20.0;

float bayer(vec2 cell) {
	int x = int(mod(cell.x, 4.0));
	int y = int(mod(cell.y, 4.0));
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void fragment() {
	vec2 pixel = floor(UV * art_size);
	vec2 at = (pixel + 0.5) / art_size;
	float b = 0.5 + texture(shade, at).r * 1.0;
	b = floor(b * bands + bayer(pixel)) / bands;
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(c.rgb * b, c.a);
}
"""

## Brightness is stored as 0.5 + value: 1.0 in the map means full brightness.
var _material: ShaderMaterial
var _texture: Texture2D = null
var _rect: Rect2 = Rect2()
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


func _init() -> void:
	show_behind_parent = true
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	material = _material


## [param shade] holds one brightness per cell (see [method GroundBaker.shade_map]).
func set_ground(texture: Texture2D, shade: Texture2D, world_rect: Rect2, backdrop: Color) -> void:
	_texture = texture
	_backdrop.color = backdrop
	_rect = world_rect
	_material.set_shader_parameter("shade", shade)
	_material.set_shader_parameter("art_size", texture.get_size())


func clear() -> void:
	_texture = null
	_backdrop.visible = false
	queue_redraw()


func place(origin: Vector2, pixel_scale: float, screen: Vector2) -> void:
	_origin = origin
	_scale = pixel_scale
	_backdrop.visible = true
	_backdrop.size = screen
	_backdrop.queue_redraw()
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	draw_set_transform(_origin, 0.0, Vector2(_scale, _scale))
	draw_texture_rect(_texture, _rect, false)
