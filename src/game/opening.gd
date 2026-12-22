class_name Opening
extends RefCounted
## The start of the larger world, played like a film: black bars, the view close on the hero
## lying on the beach, who gets up while the zone's name comes and goes; then the view moves
## back. When what happens is data (assets/ui/opening.json); [GameView] shows it.

## The bars slide out in this many seconds once the hero stands.
const BARS_OUT := 0.8

## Seconds since it started.
var age: float = 0.0
var dark: Vector2 = Vector2.ZERO
var zoom: float = 1.0
var zoom_out: float = 1.0
var first_wave: float = 0.0
var title: float = 0.0
var title_hold: float = 0.0
var stand: float = 0.0
## Times and the pose from then on.
var _times: PackedFloat32Array = PackedFloat32Array()
var _poses: PackedStringArray = PackedStringArray()
var _title_due: bool = true


## Null (and PixelAssets.last_error) if the data is invalid.
static func parse(text: String) -> Opening:
	var d: Dictionary = PixelAssets.parse_json(text)
	var o := Opening.new()
	var fade: Array = d.get("dark", [0.0, 0.0])
	o.dark = Vector2(float(fade[0]), float(fade[1]))
	o.zoom = float(d.get("zoom", 1.0))
	o.zoom_out = float(d.get("zoomOut", 1.0))
	o.first_wave = float(d.get("firstWave", 0.0))
	o.title = float(d.get("title", 0.0))
	o.title_hold = float(d.get("titleHold", 1.6))
	o.stand = float(d.get("stand", 0.0))
	for entry: Array in d.get("poses", []):
		o._times.append(float(entry[0]))
		o._poses.append(str(entry[1]))
	if o.stand <= 0.0 or o._times.is_empty() or o.zoom < 1.0 or o.zoom_out <= 0.0:
		PixelAssets.last_error = "The opening needs stand, poses, a zoom of 1 or more and a zoomOut"
		return null
	return o


func advance(dt: float) -> void:
	age += dt


## Goes straight to the hero standing up.
func skip() -> void:
	age = maxf(age, stand)
	_title_due = false


## True once, when it is time for the zone's name.
func take_title() -> bool:
	if not _title_due or age < title:
		return false
	_title_due = false
	return true


## The hero isn't up yet, and does nothing you say.
func playing() -> bool:
	return age < stand


func done() -> bool:
	return age >= stand + maxf(zoom_out, BARS_OUT)


## The hero's pose ("" = as usual).
func pose() -> String:
	var now := ""
	for i: int in _times.size():
		if age >= _times[i]:
			now = _poses[i]
	return now if playing() else ""


## How far in the black bars are, 0-1.
func bars() -> float:
	return 1.0 - smoothstep(0.0, BARS_OUT, age - stand)


## How black the picture is, 0-1.
func darkness() -> float:
	return 1.0 - smoothstep(dark.x, dark.y, age) if playing() else 0.0


## How many times closer than usual the view is.
func closeness() -> float:
	return lerpf(zoom, 1.0, smoothstep(0.0, zoom_out, age - stand))
