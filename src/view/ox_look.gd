class_name OxLook
extends RefCounted
## Draws the carter's ox ([StrayOx]): shaking among the slimes, walking after the hero, and grazing beside the cart.

const T := GridPhysics.TILE

var _frames: Dictionary = {}
var _counts: Dictionary = {}


func _load() -> void:
	if not _frames.is_empty():
		return
	var text := PixelAssets.read_text("res://assets/sprites/animals/ox.json")
	_frames[""] = PixelAssets.make_texture(PixelAssets.parse_sprite(text))
	var all := PixelAssets.parse_frames(text)
	for name: String in all:
		var sprites: Array = all[name]
		_counts[name] = sprites.size()
		for i: int in sprites.size():
			_frames["%s:%d" % [name, i]] = PixelAssets.make_texture(sprites[i] as PixelAssets.IndexedSprite)


func _picture(w: GameWorld) -> String:
	var ox := w.mission.ox
	var calls := w.mission.bark_left > 0.0 and w.mission.barker == "ox"
	match ox.mood:
		StrayOx.Mood.SCARED:
			return "call:0" if calls and w.mission.bark_left > Mission.BARK_FOR - 1.0 else "scared:0"
		StrayOx.Mood.HAPPY:
			return "call:0" if ox.mood_time < 1.0 else ""
		StrayOx.Mood.STANDING:
			return "graze:0" if fmod(w.time, 7.0) > 2.5 else ""
	var fast := ox.speed.length()
	if fast < 3.0:
		return ""
	var runs := fast > AnimalLook.RUNS * 1.6
	return AnimalLook._stride("run" if runs else "walk", _counts, ox.stride / (AnimalLook.RUN if runs else AnimalLook.WALK * 1.6))


func size() -> Vector2:
	_load()
	return (_frames[""] as ImageTexture).get_size()


func _corner(at: Vector2) -> Vector2:
	return Vector2(roundf(at.x - size().x / 2.0), roundf(-at.y + StrayOx.RADIUS - size().y))


## [param wet]: rows of it under shallow water or mud.
func draw(on: Node2D, w: GameWorld, wet: float) -> void:
	var ox := w.mission.ox
	var at := ox.on_map(w)
	_load()
	var tex: ImageTexture = _frames[_picture(w)]
	var from := _corner(at)
	var s := tex.get_size()
	var dry := s.y - wet
	if ox.swims(w):
		dry = PetLook.waterline(s.y, w.time)
		from.y = roundf(-at.y) - dry
	elif ox.mood == StrayOx.Mood.SCARED:
		from.x += 1.0 if int(w.time * 14.0) % 2 == 0 else 0.0
	on.draw_texture_rect_region(tex, Rect2(from, Vector2(-s.x if ox.faces_left else s.x, dry)), Rect2(0.0, 0.0, s.x, dry))


## Hearts over it once it is safe.
func draw_mood(on: Node2D, w: GameWorld) -> void:
	var ox := w.mission.ox
	if not ox.is_here(w) or ox.mood != StrayOx.Mood.HAPPY or ox.mood_time > StrayOx.JOY:
		return
	var top := _corner(ox.on_map(w)) + Vector2(size().x / 2.0 + (-10.0 if ox.faces_left else 10.0), 2.0)
	for k: int in 3:
		var age := fmod(ox.mood_time / 1.6 + k / 3.0, 1.0)
		if ox.mood_time > k * 0.3:
			PetLook._heart(on, top + Vector2((k - 1) * 9.0 + sin(age * 6.0 + k) * 2.0, -age * 20.0).round(), 1.0 - maxf(0.0, age - 0.7) / 0.3)
