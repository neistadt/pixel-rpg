class_name SightLayer
extends Node2D
## Darkens what the hero can't see (see [Sight]): drawn over the world, under the HUD.
## Keeps one brightness per cell (1 in sight, dim for places seen before, 0 never seen) in
## a small texture, fades cells toward their target as sight changes, and draws it either
## blended smoothly between cells in dithered pixel bands or as hard whole tiles.

const SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D light : filter_linear;
uniform bool soft = true;
uniform vec2 art_size = vec2(16.0);
uniform vec2 cells = vec2(1.0);
// Out of sight takes the dungeon's void color, so unseen rock and the void match.
uniform vec3 dark = vec3(0.0);
uniform float bands = 12.0;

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
	float b;
	if (soft) {
		b = texture(light, at).r;
		b = clamp(floor(b * bands + bayer(pixel)) / bands, 0.0, 1.0);
	} else {
		// One sampler for both modes (GL keeps one filter per texture): snap to cell centers.
		b = texture(light, (floor(UV * cells) + 0.5) / cells).r;
	}
	COLOR = vec4(dark, 1.0 - b);
}
"""

var _material: ShaderMaterial
var _image: Image = null
var _texture: ImageTexture = null
## Current brightness per cell, and the cells still fading toward their target.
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
## [param fade]: seconds for a full fade; [param memory]: brightness of places seen before
## (0 = forget them).
func refresh(map: DungeonMap, sight: Sight, dt: float, fade: float, memory: float, soft: bool, dark: Color) -> void:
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
		_material.set_shader_parameter("light", _texture)
		_material.set_shader_parameter("cells", Vector2(w, h))
		_material.set_shader_parameter("art_size", Vector2(w * GridPhysics.TILE, h * GridPhysics.TILE))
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
		var target := 1.0 if sight.visible[i] == 1 else (memory if sight.seen[i] == 1 else 0.0)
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
