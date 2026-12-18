class_name LightOverlay
extends Node2D
## Full-screen lighting drawn over the world (and under the HUD). The "shade" pass
## multiplies the world by ambient light plus every light's falloff, so unlit places darken;
## the "glow" pass adds the light above full brightness on top, for hot cores. Light is
## computed per art pixel, optionally in stepped bands with ordered-dither edges.

const MAX_LIGHTS := 32

const SHADER := """
shader_type canvas_item;
render_mode unshaded, %s;

uniform vec3 ambient = vec3(1.0);
uniform int light_count = 0;
uniform vec4 lights[32];
uniform vec4 colors[32];
uniform vec2 origin = vec2(0.0);
uniform float pixel = 1.0;
uniform float bands = 0.0;
uniform bool glow = false;

varying vec2 pos;

void vertex() {
	pos = VERTEX;
}

float bayer(vec2 cell) {
	int x = int(mod(cell.x, 4.0));
	int y = int(mod(cell.y, 4.0));
	int i = x + y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor((pos - origin) / pixel);
	vec2 p = origin + (cell + 0.5) * pixel;
	vec3 lit = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		float f = clamp(1.0 - length(p - lights[i].xy) / lights[i].z, 0.0, 1.0);
		lit += colors[i].rgb * (f * f * (3.0 - 2.0 * f));
	}
	// Only the added light is stepped, so unlit floor stays a flat, even shade.
	if (bands > 0.0) {
		lit = floor(lit * bands + bayer(cell)) / bands;
	}
	vec3 sum = ambient + lit;
	if (glow) {
		COLOR = vec4(max(sum - vec3(1.0), vec3(0.0)) * 0.5, 1.0);
	} else {
		COLOR = vec4(min(sum, vec3(1.0)), 1.0);
	}
}
"""

## One light this frame, in screen pixels.
class Light:
	extends RefCounted
	var at: Vector2
	var radius: float
	var color: Color

	func _init(position: Vector2, reach: float, light_color: Color) -> void:
		at = position
		radius = reach
		color = light_color


var _material: ShaderMaterial
var _size: Vector2 = Vector2.ONE


func _init(glow: bool) -> void:
	var shader := Shader.new()
	shader.code = SHADER % ("blend_add" if glow else "blend_mul")
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("glow", glow)
	material = _material


## Sets this frame's lights. [param lights] beyond [constant MAX_LIGHTS] are dropped, so
## pass the nearest first.
func set_lights(size: Vector2, origin: Vector2, pixel: float, ambient: Color, bands: float, lights: Array[Light]) -> void:
	_size = size
	var positions := PackedVector4Array()
	var colors := PackedVector4Array()
	positions.resize(MAX_LIGHTS)
	colors.resize(MAX_LIGHTS)
	var count := mini(lights.size(), MAX_LIGHTS)
	for i: int in count:
		var l := lights[i]
		positions[i] = Vector4(l.at.x, l.at.y, maxf(1.0, l.radius), 0.0)
		colors[i] = Vector4(l.color.r, l.color.g, l.color.b, 0.0)
	_material.set_shader_parameter("ambient", Vector3(ambient.r, ambient.g, ambient.b))
	_material.set_shader_parameter("light_count", count)
	_material.set_shader_parameter("lights", positions)
	_material.set_shader_parameter("colors", colors)
	_material.set_shader_parameter("origin", origin)
	_material.set_shader_parameter("pixel", pixel)
	_material.set_shader_parameter("bands", bands)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _size), Color.WHITE)
