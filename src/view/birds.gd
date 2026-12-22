class_name Birds
extends RefCounted
## Birds singing outside now and then: one at a time sings its call a few times, some closer
## than others, then it is quiet for a while. Which calls there are, how often each is heard
## and the pauses are data (assets/audio/birds.json).

## Below this share nothing is sung: the surf is close, and it is the sound of the place.
const HEARD := 0.35

## How loud the call to play now is, 0-1.
var volume: float = 0.0
var _calls: Array = []
var _quiet: Vector2 = Vector2.ONE
var _farthest: float = 1.0
var _bird: Dictionary = {}
var _near: float = 1.0
var _left: int = 0
var _wait: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init(data: Dictionary, seed_value: int = 0) -> void:
	_calls = data.get("calls", [])
	_quiet = _pair(data, "quiet", Vector2(2.0, 5.0))
	_farthest = float(data.get("farthest", 0.35))
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_wait = _rng.randf_range(0.5, _quiet.y)


## Moves on by [param dt] seconds. Returns the sound to play now ("" = none). [param share]:
## how much of the birds is heard here (0-1).
func update(dt: float, outside: bool, share: float) -> String:
	_wait -= dt
	if _wait > 0.0 or _calls.is_empty():
		return ""
	if not outside or share < HEARD:
		# Looks again soon; whoever was singing is no longer near.
		_left = 0
		_wait = 1.0
		return ""
	if _left <= 0:
		_bird = _pick()
		_near = _rng.randf_range(_farthest, 1.0)
		var songs := _pair(_bird, "times", Vector2.ONE)
		_left = _rng.randi_range(int(songs.x), int(songs.y))
	_left -= 1
	var pause := _pair(_bird, "pause", Vector2.ONE) if _left > 0 else _quiet
	_wait = _rng.randf_range(pause.x, pause.y)
	volume = _near * share
	return str(_bird.get("sound", ""))


func _pick() -> Dictionary:
	var total := 0.0
	for c: Dictionary in _calls:
		total += float(c.get("weight", 1.0))
	var roll := _rng.randf() * total
	for c: Dictionary in _calls:
		roll -= float(c.get("weight", 1.0))
		if roll < 0.0:
			return c
	return _calls[-1]


static func _pair(d: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var a: Array = d.get(key, [fallback.x, fallback.y])
	return Vector2(float(a[0]), float(a[1]))
