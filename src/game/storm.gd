class_name Storm
extends RefCounted
## The storm at sea a new game opens with, before the hero wakes on the beach ([Opening]): when
## lightning flashes, magic strikes and the last wave comes. The times are data
## (assets/ui/storm.json); [StormView] shows it.

## Flashes closer together than this would flicker, which is dangerous to some players.
const FLASH_GAP := 0.5
## A flash of lightning, and the glow of a strike, die away in about this many seconds.
const FLASH := 0.45
const STRIKE := 0.8

## Seconds since it started.
var age: float = 0.0
var fade_in: float = 0.0
var lightning: PackedFloat32Array = PackedFloat32Array()
var strikes: PackedFloat32Array = PackedFloat32Array()
var magic_from: Vector2 = Vector2.ZERO
var swell_from: Vector2 = Vector2.ONE
var swallow_at: float = 0.0
var cut: float = 0.0
var black: float = 0.0
## Time and closeness of each shot, time and name of each sound.
var _shots: Array[Vector2] = []
var _sound_times: PackedFloat32Array = PackedFloat32Array()
var _sounds: PackedStringArray = PackedStringArray()
var _next_sound: int = 0


## Null (and PixelAssets.last_error) if the data is invalid.
static func parse(text: String) -> Storm:
	var d: Dictionary = PixelAssets.parse_json(text)
	var s := Storm.new()
	s.fade_in = float(d.get("fadeIn", 0.0))
	s.lightning = PackedFloat32Array(d.get("lightning", []) as Array)
	s.strikes = PackedFloat32Array(d.get("strikes", []) as Array)
	s.magic_from = _pair(d.get("magic", [0.0, 0.0]))
	s.swell_from = _pair(d.get("swell", [1.0, 1.0]))
	s.cut = float(d.get("cut", 0.0))
	s.swallow_at = float(d.get("swallow", s.cut))
	s.black = float(d.get("black", 0.0))
	for shot: Array in d.get("shots", []):
		s._shots.append(_pair(shot))
	for entry: Array in d.get("sounds", []):
		s._sound_times.append(float(entry[0]))
		s._sounds.append(str(entry[1]))
	if s.cut <= 0.0 or s._shots.is_empty() or s.swallow_at > s.cut:
		PixelAssets.last_error = "The storm needs shots, a cut, and a swallow before it"
		return null
	var flashes := s.lightning.duplicate()
	flashes.append_array(s.strikes)
	flashes.sort()
	for i: int in range(1, flashes.size()):
		if flashes[i] - flashes[i - 1] < FLASH_GAP - 0.001:
			PixelAssets.last_error = "The storm's flashes at %.2f and %.2f are too close together" % [flashes[i - 1], flashes[i]]
			return null
	return s


static func _pair(from: Array) -> Vector2:
	return Vector2(float(from[0]), float(from[1]))


func advance(dt: float) -> void:
	age += dt


## Goes straight to the black before the beach.
func skip() -> void:
	age = maxf(age, cut)
	_next_sound = _sounds.size()


## The sea shows; after it only black is left.
func playing() -> bool:
	return age < cut


func done() -> bool:
	return age >= cut + black


## How black the picture is, 0-1: fades in, cuts out.
func darkness() -> float:
	return 1.0 - smoothstep(0.0, fade_in, age) if playing() else 1.0


## The sounds whose time has come since the last call.
func take_sounds() -> PackedStringArray:
	var due := PackedStringArray()
	while _next_sound < _sounds.size() and age >= _sound_times[_next_sound]:
		due.append(_sounds[_next_sound])
		_next_sound += 1
	return due


## Which shot is on, and how many times closer than usual it is.
func shot() -> int:
	var now := 0
	for i: int in _shots.size():
		if age >= _shots[i].x:
			now = i
	return now


func closeness() -> float:
	return _shots[shot()].y


## How brightly lightning lights everything up, 0-1.
func flash() -> float:
	var since := age - _last(lightning)
	return pow(clampf(1.0 - since / FLASH, 0.0, 1.0), 1.5)


## How strongly the last magic that struck still glows, 0-1.
func strike() -> float:
	return clampf(1.0 - (age - _last(strikes)) / STRIKE, 0.0, 1.0)


## How many of [param times] (lightning or strikes) have come: tells one bolt from the next.
func count(times: PackedFloat32Array) -> int:
	var n := 0
	for t: float in times:
		n += int(age >= t)
	return n


## How much magic is in the air, 0-1.
func magic() -> float:
	return smoothstep(magic_from.x, magic_from.y, age)


## How rough the sea is (1 = as drawn).
func swell() -> float:
	return lerpf(swell_from.x, swell_from.y, clampf(age / cut, 0.0, 1.0))


## How far the last wave has risen over the boat, 0-1.
func swallow() -> float:
	return clampf((age - swallow_at) / (cut - swallow_at), 0.0, 1.0) if cut > swallow_at else 0.0


func _last(times: PackedFloat32Array) -> float:
	var last := -INF
	for t: float in times:
		if age >= t:
			last = maxf(last, t)
	return last
