class_name TitleScene
extends RefCounted
## The times of the scene behind the title: when waves wash up the beach, when lightning lights up the
## storm far out at sea, and how it fades in and out. The numbers are data (assets/ui/title_scene.json);
## [TitleSceneView] shows it.

## Flashes closer together than this would flicker, which is dangerous to some players.
const FLASH_GAP := 0.5
## A flash dies away in this many seconds. Long enough to make out the boat in front of it.
const FLASH := 1.3
## Share of a wave's time it washes in, and the share by which it has drawn back (as [ShoreWaves]).
const RUSH := 0.3
const DRAWN := 0.92

## Seconds since it started.
var age: float = 0.0
var loop: float = 0.0
var wave_every: float = 1.0
var fade_in: float = 0.0
var fade_out: float = 0.0
## When the name starts to appear, and how long that takes.
var title: Vector2 = Vector2.ZERO
## The same for the menu.
var menu: Vector2 = Vector2.ZERO
var thunder_after: float = 0.0
## Time in the loop and place (-1 to 1) of every flash.
var lightning: Array[Vector2] = []
## When it started to fade out (-1 = it hasn't).
var _left_at: float = -1.0


## Null (and PixelAssets.last_error) if the data is invalid.
static func parse(text: String) -> TitleScene:
	var d: Dictionary = PixelAssets.parse_json(text)
	var s := TitleScene.new()
	s.loop = float(d.get("loop", 0.0))
	s.wave_every = float(d.get("waveEvery", 0.0))
	s.fade_in = float(d.get("fadeIn", 0.0))
	s.fade_out = float(d.get("fadeOut", 0.0))
	s.thunder_after = float(d.get("thunderAfter", 0.0))
	var name_times: Array = d.get("title", [0.0, 0.0])
	s.title = Vector2(float(name_times[0]), float(name_times[1]))
	var menu_times: Array = d.get("menu", [0.0, 0.0])
	s.menu = Vector2(float(menu_times[0]), float(menu_times[1]))
	for flash_at: Array in d.get("lightning", []):
		s.lightning.append(Vector2(float(flash_at[0]), float(flash_at[1])))
	if s.loop <= 0.0 or s.wave_every <= 0.0 or absf(fposmod(s.loop / s.wave_every + 0.5, 1.0) - 0.5) > 0.001:
		PixelAssets.last_error = "The title scene's loop must be a whole number of waves"
		return null
	if s.lightning.is_empty():
		PixelAssets.last_error = "The title scene has no lightning"
		return null
	for i: int in s.lightning.size():
		var next := s.lightning[i + 1].x if i + 1 < s.lightning.size() else s.lightning[0].x + s.loop
		if next - s.lightning[i].x < FLASH_GAP:
			PixelAssets.last_error = "The title scene's flash at %.2f is too close to the next" % s.lightning[i].x
			return null
	return s


## Moves on by [param dt] seconds. Returns the sounds to start now.
func advance(dt: float) -> PackedStringArray:
	var before := age
	age += dt
	var due := PackedStringArray()
	if floorf(age / wave_every) > floorf(before / wave_every) or before == 0.0:
		due.append("surfIn")
	var out := (RUSH + 0.04) * wave_every
	if floorf((age - out) / wave_every) > floorf((before - out) / wave_every):
		due.append("surfOut")
	for flash_at: Vector2 in lightning:
		var at := flash_at.x + thunder_after
		if age >= at and floorf((age - at) / loop) > floorf((before - at) / loop):
			due.append("thunderFar")
	return due


## Goes on to where the beach and the name are there and the menu comes.
func hurry() -> void:
	age = maxf(age, maxf(menu.x, maxf(fade_in, title.x + title.y)))


## A game starts: from now on it fades to black.
func leave() -> void:
	if _left_at < 0.0:
		_left_at = age


func leaving() -> bool:
	return _left_at >= 0.0


func gone() -> bool:
	return leaving() and age - _left_at >= fade_out


## How black the picture is, 0-1. The sound gets as quiet.
func darkness() -> float:
	var dark := 1.0 - smoothstep(0.0, maxf(fade_in, 0.001), age)
	if leaving():
		dark = maxf(dark, smoothstep(0.0, maxf(fade_out, 0.001), age - _left_at))
	return dark


## How far the name has appeared, 0-1.
func title_shown() -> float:
	return smoothstep(0.0, maxf(title.y, 0.001), age - title.x)


## How far the menu has appeared, 0-1.
func menu_shown() -> float:
	return smoothstep(0.0, maxf(menu.y, 0.001), age - menu.x)


## Which wave this is; the fraction is how far along it is.
func waves() -> float:
	return age / wave_every


## How far up the beach the water reaches, 0 (drawn back) to 1.
func reach() -> float:
	var f := fposmod(waves(), 1.0)
	if f < RUSH:
		return 1.0 - pow(1.0 - f / RUSH, 2.2)
	return 1.0 - smoothstep(RUSH, DRAWN, f)


## How brightly lightning lights everything up, 0-1.
func flash() -> float:
	return pow(clampf(1.0 - (age - _last().x) / FLASH, 0.0, 1.0), 1.6)


## Where the last flash was, -1 to 1 over the storm's width.
func flash_place() -> float:
	return _last().y


## Tells one flash from the next.
func flash_number() -> int:
	return roundi(_last().x * 10.0)


## When the last flash came (seconds since the start, -INF before the first) and its place.
func _last() -> Vector2:
	var last := Vector2(-INF, 0.0)
	for flash_at: Vector2 in lightning:
		if age >= flash_at.x:
			var at := flash_at.x + floorf((age - flash_at.x) / loop) * loop
			if at > last.x:
				last = Vector2(at, flash_at.y)
	return last
