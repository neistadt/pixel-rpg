class_name PetLook
extends RefCounted
## Draws what [Rescue] is about: the gate of the den, the chest, and the pet with its moods. The pet looks
## like one of the wild animals in colors of its own ([method MissionBook.pet]).

const T := GridPhysics.TILE
const C_LINE := Color("1a1c2c")
const C_HEART := Color("e0405a")
const C_SHINE := Color("ffd0d8")
const C_STAR := Color("ffe27a")
const C_WARN := Color("ffcd75")
const C_STEAM := Color("f4fcff")
const C_ICE := Color("6eb8e8")
const STEAMS := 1.2
const C_EYES := Color("ffe9a8")
## A little heart, 7 px wide.
const HEART: Array[String] = [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]

var _for: String = ""
var _frames: Dictionary = {}
var _counts: Dictionary = {}
## Rows of the pet under shallow water or mud where it stands (set by the view, which knows the waves).
var wet: float = 0.0
var in_mud: bool = false
var _gate: ImageTexture = null
## The ice on it, from thin to thick.
var _ice: Array[ImageTexture] = []
var _chests: Array[ImageTexture] = []


static func _texture(path: String) -> ImageTexture:
	return PixelAssets.make_texture(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/home/%s.json" % path)))


func _load(w: GameWorld) -> void:
	if _gate == null:
		_gate = _texture("den_gate")
		var thick := PixelAssets.parse_frames(PixelAssets.read_text("res://assets/sprites/home/den_ice.json"))
		for name: String in ["thin", "mid", "full"]:
			_ice.append(PixelAssets.make_texture((thick[name] as Array)[0] as PixelAssets.IndexedSprite))
		_chests = [_texture("treasure"), _texture("treasure_open")]
	var id := str(w.mission.story["pet"])
	if id == _for or w.mission.book == null:
		return
	_for = id
	_frames.clear()
	_counts.clear()
	var pet := w.mission.book.pet(id)
	var text := PixelAssets.read_text("res://assets/" + str(pet.get("sprite", "")))
	var colors := PixelAssets.parse_palette(pet.get("palette", {}))
	_frames[""] = PixelAssets.make_texture(PixelAssets.parse_sprite(text), colors)
	var all := PixelAssets.parse_frames(text)
	for name: String in all:
		var sprites: Array = all[name]
		_counts[name] = sprites.size()
		for i: int in sprites.size():
			_frames["%s:%d" % [name, i]] = PixelAssets.make_texture(sprites[i] as PixelAssets.IndexedSprite, colors)


## In the open, or in the den with the hero.
func shows(w: GameWorld) -> bool:
	var r := w.mission.rescue
	if not r.is_here() or w.map.home == null:
		return false
	return not w.map.home.den.holds(Rescue._tile(w, Vector2(r.x, r.y))) or w._in_fort == w.map.home.den


## How far up each of its things stands (world px, y up).
func feet(w: GameWorld) -> Array[float]:
	var home := w.map.home
	var out: Array[float] = []
	if home == null or w.mission.story.is_empty():
		return out
	out.append(float(home.den.corner.y - w.map.origin.y) * T + 1.0)
	if w.mission.rescue.has_chest(w):
		out.append(w.mission.rescue.chest_at(w).y)
	if shows(w):
		out.append(w.mission.rescue.y)
	return out


## Whatever of it stands between [param low] and [param high] (world px, y up).
func draw(on: Node2D, w: GameWorld, low: float, high: float) -> void:
	var home := w.map.home
	if home == null or w.mission.story.is_empty():
		return
	_load(w)
	var r := w.mission.rescue
	var door := Vector2(home.den.corner + Vector2i(home.den.plan.gate, 0) - w.map.origin) * T
	if door.y + 1.0 >= low and door.y + 1.0 < high and w._in_fort != home.den and r.is_locked():
		# Something looks out of the dark.
		var eyes := Vector2(door.x + 14.0 + roundf(sin(w.time * 0.4) * 5.0), -door.y - 13.0)
		if fmod(w.time, 4.3) > 0.25:
			for k: int in 2:
				on.draw_rect(Rect2(eyes + Vector2(k * 5.0, 0.0), Vector2(2.0, 2.0)), C_EYES)
		# It throws itself against the bars as it calls.
		var iced := r.ice.is_there(w)
		var shove := roundf(sin(r.called * 45.0)) if r.called < Rescue.RATTLES and not iced else 0.0
		on.draw_texture(_gate, Vector2(door.x + shove, -door.y - _gate.get_height()))
		if iced:
			var jolt := 1.0 if r.ice.since_hit < 0.08 else 0.0
			on.draw_texture(_ice[clampi(ceili(r.ice.left - 0.001) - 1, 0, 2)], Vector2(door.x + jolt, -door.y - _gate.get_height()))
			draw_glints(on, w.time, door, 32.0)
	if door.y + 1.0 >= low and door.y + 1.0 < high and w._in_fort != home.den:
		draw_steam(on, r.ice, door, 32.0)
	if r.has_chest(w):
		var spot := r.chest_at(w)
		var at := Vector2(spot.x, spot.y)
		if at.y >= low and at.y < high:
			var tex := _chests[0 if r.step == Rescue.Step.BEATEN else 1]
			if spot.z > 0.0:
				var wide := tex.get_width() * (0.8 - spot.z * 0.01)
				on.draw_rect(Rect2(roundf(at.x - wide / 2.0), roundf(-at.y + 5.0), wide, 3.0), Color(C_LINE, 0.35))
			on.draw_texture(tex, Vector2(at.x - tex.get_width() / 2.0, -at.y + 8.0 - tex.get_height() - spot.z).round())
	if shows(w) and r.y >= low and r.y < high:
		_draw_pet(on, w, r)


## Light wanders over the ice at [param door] (its lower left corner), [param wide] px of it.
static func draw_glints(on: Node2D, time: float, door: Vector2, wide: float) -> void:
	for i: int in ceili(wide / 12.0):
		var beat := fmod(time * 0.7 + i * 0.37, 1.0)
		if beat > 0.25:
			continue
		var turn := floori(time * 0.7 + i * 0.37)
		var at := Vector2(door.x + 3.0 + (turn * 11 + i * 9) % int(wide - 6.0), -door.y - 5.0 - (turn * 7 + i * 13) % 26)
		var size := 2.0 if beat > 0.08 and beat < 0.18 else 1.0
		on.draw_rect(Rect2(at - Vector2(size, 0.0), Vector2(size * 2.0 + 1.0, 1.0)), Color.WHITE)
		on.draw_rect(Rect2(at - Vector2(0.0, size), Vector2(1.0, size * 2.0 + 1.0)), Color.WHITE)


## Steam where fire just met the ice, more of it once all of it is gone, and shards that fall.
static func draw_steam(on: Node2D, ice: DenIce, door: Vector2, across: float) -> void:
	var gone := ice.since_gone < STEAMS
	var age := ice.since_gone if gone else ice.since_fire
	if age >= STEAMS:
		return
	for i: int in 16 if gone else 8:
		var k := clampf((age - i % 4 * 0.06) / (STEAMS - 0.2), 0.0, 1.0)
		if k <= 0.0 or k >= 1.0:
			continue
		var wide := roundf(2.0 + 4.0 * k)
		var at := Vector2(door.x + 2.0 + i * 13 % int(across - 4.0) + sin(age * 4.0 + i) * 2.0, -door.y - 4.0 - i * 7 % 22 - k * 20.0).round()
		on.draw_rect(Rect2(at, Vector2(wide, wide)), Color(C_STEAM, 0.75 * (1.0 - k)))
	if not gone:
		return
	for i: int in 10:
		var t := age * 1.6
		var at := Vector2(door.x + 2.0 + i * (across - 2.0) / 10.0 + (i % 5 - 2) * 9.0 * t, minf(-door.y + 2.0 + i % 3, -door.y - 8.0 - i * 5 % 20 - 20.0 * t + 90.0 * t * t)).round()
		on.draw_rect(Rect2(at, Vector2(2.0, 2.0)), Color(C_ICE, clampf(2.4 - 2.0 * age, 0.0, 1.0)))


func _picture(w: GameWorld, r: Rescue) -> String:
	var speed := Vector2(r.vx, r.vy).length()
	match r.mood:
		Rescue.Mood.WARNING:
			return AnimalLook._pick("windup" if _counts.has("windup") else "warn", _counts, int(w.time * 8.0))
		Rescue.Mood.CHARGING:
			return AnimalLook._stride("run" if _counts.has("run") else "walk", _counts, r.stride / AnimalLook.RUN)
		Rescue.Mood.DAZED:
			return ""
		Rescue.Mood.SNIFFING:
			return AnimalLook._pick("graze" if _counts.has("graze") else "windup", _counts, 0)
	if speed < 3.0:
		return ""
	if speed > AnimalLook.RUNS and _counts.has("run"):
		return AnimalLook._stride("run", _counts, r.stride / AnimalLook.RUN)
	return AnimalLook._stride("walk", _counts, r.stride / AnimalLook.WALK)


func _draw_pet(on: Node2D, w: GameWorld, r: Rescue) -> void:
	if r.is_under_bridge(w):
		return
	var tex: ImageTexture = _frames.get(_picture(w, r), _frames.get(""))
	if tex == null:
		return
	var size := tex.get_size()
	var at := _corner(r, size)
	if r.mood == Rescue.Mood.HAPPY:
		at.y -= roundf(absf(sin(w.time * 9.0)) * 3.0)
	elif r.mood == Rescue.Mood.HIDING:
		at.x += 1.0 if int(w.time * 14.0) % 2 == 0 else 0.0
	elif r.mood == Rescue.Mood.SNIFFING:
		at.x += roundf(sin(w.time * 16.0)) * (-1.0 if r.faces_left else 1.0)
	if r.swims(w):
		# Its back and head, bobbing; the rest shimmers through.
		var dry := waterline(size.y, w.time)
		var line := roundf(-r.y)
		var flip := -1.0 if r.faces_left else 1.0
		if not w.map.is_mire(floori(r.x / T), floori(r.y / T)):
			on.draw_texture_rect_region(tex, Rect2(at.x, line, size.x * flip, 4.0), Rect2(0.0, dry, size.x, 4.0), Color(0.45, 0.7, 1.0, 0.3))
		on.draw_texture_rect_region(tex, Rect2(at.x, line - dry, size.x * flip, dry), Rect2(0.0, 0.0, size.x, dry))
		return
	if wet > 0.0:
		# Its legs shimmer through.
		var wide := -size.x if r.faces_left else size.x
		var dry := size.y - wet
		on.draw_texture_rect_region(tex, Rect2(at.x, at.y, wide, dry), Rect2(0.0, 0.0, size.x, dry))
		if not in_mud:
			on.draw_texture_rect_region(tex, Rect2(at.x, at.y + dry, wide, wet), Rect2(0.0, dry, size.x, wet), Color(0.45, 0.7, 1.0, 0.4))
		return
	on.draw_texture_rect(tex, Rect2(at.x, at.y, -size.x if r.faces_left else size.x, size.y), false)


## Rows of its picture above the water, [param tall] px high.
static func waterline(tall: float, time: float) -> float:
	return roundf(tall * 0.62 + sin(time * 3.4) * 0.8)


## How wide and tall it is drawn right now (px).
func size(w: GameWorld) -> Vector2:
	_load(w)
	var tex: ImageTexture = _frames.get(_picture(w, w.mission.rescue), _frames.get(""))
	return tex.get_size() if tex != null else Vector2.ZERO


static func _corner(r: Rescue, size: Vector2) -> Vector2:
	return Vector2(roundf(r.x - size.x / 2.0), roundf(-r.y + Rescue.RADIUS + 1.0 - size.y))


## Its warning, stars or hearts, over everything around.
func draw_mood(on: Node2D, w: GameWorld) -> void:
	if w.mission.story.is_empty() or not shows(w):
		return
	_load(w)
	var r := w.mission.rescue
	var tex: ImageTexture = _frames.get(_picture(w, r), _frames.get(""))
	if tex == null:
		return
	var top := Vector2(roundf(r.x), _corner(r, tex.get_size()).y - 3.0)
	match r.mood:
		Rescue.Mood.WARNING:
			on.draw_rect(Rect2(top + Vector2(-2.0, -10.0), Vector2(4.0, 11.0)), C_LINE)
			on.draw_rect(Rect2(top + Vector2(-1.0, -9.0), Vector2(2.0, 5.0)), C_WARN)
			on.draw_rect(Rect2(top + Vector2(-1.0, -2.0), Vector2(2.0, 2.0)), C_WARN)
		Rescue.Mood.DAZED:
			for k: int in 3:
				var a := w.time * 5.0 + k * TAU / 3.0
				var star := (top + Vector2(cos(a) * 9.0, sin(a) * 3.0 + 3.0)).round()
				on.draw_rect(Rect2(star - Vector2(2.0, 1.0), Vector2(5.0, 3.0)), C_LINE)
				on.draw_rect(Rect2(star - Vector2(1.0, 2.0), Vector2(3.0, 5.0)), C_LINE)
				on.draw_rect(Rect2(star - Vector2(1.0, 0.0), Vector2(3.0, 1.0)), C_STAR)
				on.draw_rect(Rect2(star - Vector2(0.0, 1.0), Vector2(1.0, 3.0)), C_STAR)
		Rescue.Mood.HAPPY:
			for k: int in 3:
				var age := fmod(r.mood_time / 1.6 + k / 3.0, 1.0)
				if r.mood_time < Rescue.JOY and r.mood_time > k * 0.45:
					_heart(on, top + Vector2((k - 1) * 9.0 + sin(age * 6.0 + k) * 2.0, 2.0 - age * 20.0).round(), 1.0 - maxf(0.0, age - 0.7) / 0.3)


static func _heart(on: Node2D, at: Vector2, alpha: float) -> void:
	for grown: int in [1, 0]:
		for y: int in HEART.size():
			for x: int in HEART[y].length():
				if HEART[y][x] == "#":
					on.draw_rect(Rect2(at + Vector2(x - 3 - grown, y - 3 - grown), Vector2.ONE * (1.0 + grown * 2.0)), Color(C_LINE if grown == 1 else C_HEART, alpha))
	on.draw_rect(Rect2(at + Vector2(-2.0, -2.0), Vector2(1.0, 1.0)), Color(C_SHINE, alpha))
