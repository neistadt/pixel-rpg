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
	//WAVES
	// Bridges are a little see-through, so that no wave is drawn over them ([constant GroundBaker.DRY]).
	COLOR = vec4(c.rgb * b, 1.0);
}
"""

## Added for chunks with an ocean beach: waves (see [ShoreWaves], which has the same sums).
## Where the water has drawn back the sandy bottom shows, wet; where it washes in, a film of
## water runs over the land, with foam along its edge.
const WAVES_HEAD := """
uniform sampler2D shore : filter_linear;
uniform sampler2D sand : filter_nearest, repeat_enable;
// The map's top-left corner in tiles of the world (y up).
uniform highp vec2 world_at = vec2(0.0);
// Waves so far.
uniform highp float waves = 0.0;
uniform sampler2D water : filter_nearest, repeat_enable;
const float OUT = %f;
const float IN = %f;
const float RUSH = %f;
const float DRAWN = %f;
const float FAR = %f;

float reach(float wave) {
	return IN * (0.8 + 0.2 * sin(wave * 2.4));
}

vec3 wash(vec3 ground, vec2 pixel, vec2 at) {
	vec2 field = texture(shore, at).rg;
	if (field.g <= 0.02) {
		return ground;
	}
	highp vec2 tile = world_at + vec2(pixel.x, -pixel.y) / 16.0;
	float strength = smoothstep(0.1, 0.9, field.g);
	// Tiles from the shoreline (sea negative), a little ragged.
	float far = (field.r * 2.0 - 1.0) * FAR + 0.10 * sin(tile.x * 2.3 + tile.y * 1.1) + 0.07 * sin(tile.x * 1.3 - tile.y * 3.1);
	highp float t = waves - (0.07 * sin(tile.x * 0.21 + tile.y * 0.13) + 0.05 * sin(tile.x * 0.09 - tile.y * 0.17));
	float n = floor(t);
	float c = t - n;
	float k = 1.0 - min(1.0, c / RUSH);
	float edge = c < RUSH ? mix(reach(n), -OUT, k * k) : mix(reach(n), -OUT, smoothstep(RUSH, DRAWN, c));
	edge *= strength;
	float deep = edge - far;
	float dots = bayer(pixel);
	// Around the shoreline the painted ground still has the tiles' edges: sand instead of the
	// sea's bottom and those edges (not of grass), and plain shallow water above it.
	bool sea = ground.b > ground.r;
	bool sandy = sea || (far < 1.3 && ground.r > ground.g);
	vec3 dry = sandy ? texture(sand, pixel / 16.0).rgb : ground;
	if (deep < 0.0) {
		// Wet where the last wave has been, drying as time goes by.
		float since = c < RUSH ? c + 1.0 - RUSH : c - RUSH;
		float been = reach(c < RUSH ? n - 1.0 : n) * strength;
		float wet = far < 0.0 ? 1.0 : (far < been ? 1.0 - since * 0.8 : 0.0);
		wet = floor(wet * 4.0 + dots) / 4.0;
		return mix(dry, dry * vec3(0.72, 0.74, 0.80), clamp(wet, 0.0, 1.0));
	}
	vec3 bottom = dry * vec3(0.72, 0.74, 0.80);
	float cover = clamp(0.45 + deep * 0.3, 0.0, 1.0);
	cover = floor(cover * 6.0 + dots) / 6.0;
	vec3 color = mix(bottom, sea && far < -1.4 ? ground : texture(water, pixel / 16.0).rgb, clamp(cover, 0.0, 1.0));
	// Foam along the edge, thick while washing in, thin lace while drawing back; a second,
	// broken line follows it.
	float rush = c < RUSH + 0.1 ? 1.0 : 0.0;
	float lace = 0.5 + 0.5 * sin(tile.x * 5.1 + tile.y * 3.7) * sin(tile.x * 2.9 - tile.y * 6.3);
	float px = deep * 16.0;
	if (px < 1.5 + rush * 1.5 * lace) {
		return mix(color, vec3(0.96, 0.98, 1.0), 0.9 * strength);
	}
	if (px > 3.0 && px < 5.0 + rush * 3.0 && lace + dots * 0.3 > (rush > 0.5 ? 0.62 : 0.85)) {
		return mix(color, vec3(0.90, 0.96, 1.0), 0.65 * strength);
	}
	// The next wave rolling in from the sea: a dark back, a pale front that breaks up into foam.
	float crest = mix(-4.5, -OUT, clamp((c - 0.45) / 0.55, 0.0, 1.0));
	float roll = (far - crest) * 16.0;
	float grown = smoothstep(0.45, 0.85, c) * strength;
	if (sea && grown > 0.0 && roll > -7.0 && roll < 3.0) {
		if (roll < 0.0) {
			return color * (1.0 - 0.16 * grown * step(dots, 1.0 + roll / 7.0));
		}
		float foam = grown * (lace > 0.45 ? 0.85 : 0.0);
		return mix(color * (1.0 + 0.18 * grown), vec3(0.92, 0.97, 1.0), roll < 2.0 ? foam : foam * 0.4);
	}
	return color;
}
""" % [ShoreWaves.OUT, ShoreWaves.IN, ShoreWaves.RUSH, ShoreWaves.DRAWN, ShoreWaves.FAR]

## Brightness is stored as 0.5 + value: 1.0 in the map means full brightness.
var _shader: Shader
## The same with waves, and what they need (see [method set_shore]).
var _wave_shader: Shader
var _shore: PackedByteArray = PackedByteArray()
var _shore_texture: Texture2D = null
var _sand: Texture2D = null
var _water: Texture2D = null
var _world_at: Vector2 = Vector2.ZERO
var _waves: float = 0.0
var _wave_chunks: Array[ShaderMaterial] = []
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
	_wave_shader = Shader.new()
	_wave_shader.code = SHADER.replace("void fragment()", WAVES_HEAD + "\nvoid fragment()").replace("//WAVES", "if (c.a > 0.98) { c.rgb = wash(c.rgb, pixel, at); }")


## [param shade] holds one brightness per cell of a map of [param map_size] cells (see
## [method GroundBaker.shade_map]).
func set_shade(shade: Texture2D, map_size: Vector2i, backdrop: Color) -> void:
	_shade = shade
	_map_size = map_size
	_backdrop.color = backdrop
	for c: Chunk in _chunks.values():
		(c.material as ShaderMaterial).set_shader_parameter("shade", shade)


## Waves along the beaches of a map: its [member DungeonMap.shore] (empty, or not [param on]: none), the sand and
## the shallow water over it. Chunks shown from now on have them.
func set_shore(map: DungeonMap, sand: Texture2D, water: Texture2D, on: bool) -> void:
	_shore = map.shore if on else PackedByteArray()
	_sand = sand
	_water = water
	_shore_texture = null
	_world_at = Vector2(map.origin + Vector2i(0, map.height))
	set_chunks({})
	if _shore.is_empty():
		return
	# The map's rows go up, a texture's down.
	var bytes := PackedByteArray()
	var row := map.width * 2
	for y: int in range(map.height - 1, -1, -1):
		bytes.append_array(_shore.slice(y * row, y * row + row))
	_shore_texture = ImageTexture.create_from_image(Image.create_from_data(map.width, map.height, false, Image.FORMAT_RG8, bytes))


## Moves the waves on: [param waves] have come in so far.
func set_waves(waves: float) -> void:
	_waves = waves
	for mat: ShaderMaterial in _wave_chunks:
		mat.set_shader_parameter("waves", waves)


func _has_waves(cells: Rect2i) -> bool:
	if _shore_texture == null:
		return false
	for y: int in range(cells.position.y, cells.end.y):
		for x: int in range(cells.position.x, cells.end.x):
			if _shore[(y * _map_size.x + x) * 2 + 1] > 0:
				return true
	return false


## Shows exactly the chunks in [param textures] (chunk -> texture, see [GroundChunks]).
func set_chunks(textures: Dictionary) -> void:
	for key: Vector2i in _chunks.keys():
		var c: Chunk = _chunks[key]
		if not textures.has(key) or textures[key] != c.texture:
			_wave_chunks.erase(c.material as ShaderMaterial)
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
		# A cell more all around: the field is blended between cells.
		if _has_waves(Rect2i(Vector2i(at), Vector2i(cells)).grow(1).intersection(Rect2i(Vector2i.ZERO, _map_size))):
			mat.shader = _wave_shader
			mat.set_shader_parameter("shore", _shore_texture)
			mat.set_shader_parameter("sand", _sand)
			mat.set_shader_parameter("water", _water)
			mat.set_shader_parameter("world_at", _world_at)
			mat.set_shader_parameter("waves", _waves)
			_wave_chunks.append(mat)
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
