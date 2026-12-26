class_name Cinematic
extends Node2D
## Stages big moments (assets/ui/moments.json): black letterbox bars slide in at the top and
## bottom, and large pixel letters fade in, hold and fade out. Drawn over the game and
## under the buttons. TUNE Juice turns each part on or off.

const FADE_IN := 0.4
const FADE_OUT := 0.6
## Bar height, as a fraction of the screen's height.
const BAR := 0.11
## Letters as wide as this share of the screen at most.
const TEXT_WIDTH := 0.8
## The longest zone name of the world may be a little wider.
const ZONE_WIDTH := 0.94
## Font pixels between the big letters.
const GAP := 2
## A boss intro's health bar fills up over this many seconds once the title is in.
const BAR_FILL_TIME := 1.1

var text: String = ""
## Smaller letters under the text (a dungeon's floor).
var subtitle: String = ""
var letterbox: bool = false
var hold: float = 0.0
## Seconds the letters take to wipe in and away: names of places take [member place_wipe].
var fade_in: float = FADE_IN
var fade_out: float = FADE_OUT
## TUNE "Area names".
var place_wipe: float = 1.4
## Seconds since the moment started (negative = nothing showing).
var age: float = -1.0
## A boss intro (its health bar fills up under the title, then moves to the HUD).
var boss: bool = false
## Screen y just below the big letters, for the boss bar (set while drawing).
var title_bottom: float = 0.0
## Set by the view each frame: screen size, the game's pixel size (letters stay on its grid)
## and the TUNE toggles.
var screen := Vector2.ZERO
var unit: int = 1
var show_bars: bool = true
var show_text: bool = true
## The names of all zones of the larger world: their titles are all as large as fits the
## longest of them, so none looks more important than another.
var zone_names: Array[String] = []
## The opening's own: how far in the black bars are and how black the picture is, 0-1.
var bars: float = 0.0
var darkness: float = 0.0
var _zone: bool = false
var _moments: Dictionary = {}
var _font: PixelAssets.PixelFont
var _outline: Color


func _init(moments_json: String, font: PixelAssets.PixelFont, outline: Color) -> void:
	_moments = PixelAssets.parse_json(moments_json)
	_font = font
	_outline = outline


## Starts the moment for [param cue_id] ("area:outdoors", "boss:<id>", "level:3"); [param boss_name]
## fills {name}, and is the title of an area that has a name of its own. Unknown cues are ignored. Returns true if one started.
func start(cue_id: String, boss_name: String = "") -> bool:
	var key := cue_id.get_slice(":", 0)
	if key not in ["boss", "zone", "level", "waypoint"]:
		key = cue_id.get_slice("/", 0)
	if not _moments.has(key):
		return false
	var m: Dictionary = _moments[key]
	text = str(m.get("text", "")).replace("{name}", boss_name.get_slice("/", 0))
	var named := key.begins_with("area:") and boss_name != ""
	if named:
		text = boss_name
	subtitle = floor_name(cue_id)
	letterbox = bool(m.get("letterbox", false))
	boss = key == "boss"
	_zone = key == "zone" or named
	var quick := boss or key == "level" or key == "waypoint"
	fade_in = FADE_IN if quick else place_wipe
	fade_out = FADE_OUT if quick else place_wipe
	hold = float(m.get("hold", 1.5))
	age = 0.0
	return true


## The words a moment shows ("" if there is none for [param cue_id]).
func title(cue_id: String) -> String:
	var m: Dictionary = _moments.get(cue_id.get_slice("/", 0), {})
	return str(m.get("text", ""))


## The floor a cue names, "Ground floor" or "B1" ("" for places without floors). A number
## after a slash is how many floors down it is: "area:dungeon/2".
func floor_name(cue_id: String) -> String:
	var m: Dictionary = _moments.get(cue_id.get_slice("/", 0), _moments.get(cue_id.get_slice(":", 0), {}))
	if not cue_id.contains("/"):
		return str(m.get("subtitle", ""))
	return str(m.get("subtitleBelow", "")).replace("{n}", cue_id.get_slice("/", 1))


func advance(dt: float) -> void:
	if age < 0.0:
		queue_redraw()
		return
	age += dt
	if age >= duration():
		age = -1.0
	queue_redraw()


## Ends the moment showing, at once.
func stop() -> void:
	age = -1.0
	queue_redraw()


func duration() -> float:
	return fade_in + hold + fade_out


func showing() -> bool:
	return age >= 0.0


## How full a boss intro's health bar is, 0-1: empty until the title is in, then filling.
func bar_fill() -> float:
	if not boss or not showing():
		return 1.0
	if age < fade_in:
		return 0.0
	return ease(minf(1.0, (age - fade_in) / BAR_FILL_TIME), 0.6)


## How far a boss intro's health bar has moved from under the title to its place in the HUD,
## 0-1 (it moves while the title wipes away).
func bar_move() -> float:
	if not showing() or age < fade_in + hold:
		return 0.0 if showing() else 1.0
	return smoothstep(0.0, 1.0, (age - fade_in - hold) / fade_out)


## How far in the bars and letters are, 0-1: eased in, held, eased out. A place's name pans
## across at a steady pace.
func amount() -> float:
	if age < 0.0:
		return 0.0
	if age < fade_in:
		return smoothstep(0.0, 1.0, age / fade_in) if boss else age / fade_in
	if age < fade_in + hold:
		return 1.0
	var left := clampf(1.0 - (age - fade_in - hold) / fade_out, 0.0, 1.0)
	return smoothstep(0.0, 1.0, left) if boss else left


## True while the letterbox is up (the view dips the effects under it).
func letterboxed() -> bool:
	return showing() and letterbox and show_bars


func _draw() -> void:
	var size := screen
	var k := amount()
	if darkness > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Color.BLACK, darkness))
	var bar := maxf(bars, k if letterbox else 0.0)
	if bar > 0.0 and show_bars:
		var h := roundf(size.y * BAR * bar)
		draw_rect(Rect2(0.0, 0.0, size.x, h), Color.BLACK)
		draw_rect(Rect2(0.0, size.y - h, size.x, h), Color.BLACK)
	if k <= 0.0 or not show_text or text.is_empty():
		return
	# Bold: each letter drawn twice, half a font pixel apart (strokes thicken, the holes in
	# letters stay open), spaced wider, inside a thick dark outline with a drop shadow.
	var w := PixelText.width(_font, text, GAP) + 1
	var scale := title_scale()
	var at := Vector2(roundf((size.x - w * scale) / 2.0), roundf(size.y * 0.3 - _font.height * scale / 2.0))
	title_bottom = at.y + (_font.height + 2) * scale
	_draw_letters(text, at, scale, w, k)
	if subtitle.is_empty():
		return
	var small := maxf(2.0, floorf(scale / 4.0) * 2.0)
	var sub_w := PixelText.width(_font, subtitle, GAP) + 1
	_draw_letters(subtitle, Vector2(roundf((size.x - sub_w * small) / 2.0), title_bottom + small * 2.0), small, sub_w, k)


## Screen pixels per font pixel of the title.
func title_scale() -> float:
	var w := PixelText.width(_font, text, GAP) + 1
	for other: String in zone_names if _zone else []:
		w = maxi(w, PixelText.width(_font, other, GAP) + 1)
	var scale := maxi(2, mini(unit * 2, floori(screen.x * (ZONE_WIDTH if _zone else TEXT_WIDTH) / (w + 2))))
	return floorf(scale / 2.0) * 2.0


## One line of bold letters with its outline, [param w] font pixels wide, [param k] of the
## way in or out.
func _draw_letters(line: String, at: Vector2, scale: float, w: int, k: float) -> void:
	# Wiped in from the left, and wiped away to the right as the bars slide out.
	var left := at.x - scale
	var span := (w + 2) * scale
	var from_x := left
	var to_x := left + span
	if age < fade_in:
		to_x = left + span * k
	elif age >= fade_in + hold:
		from_x = left + span * (1.0 - k)
	for oy: float in [-1.0, 0.0, 1.0, 2.0]:
		for ox: float in [-1.0, 0.0, 1.0, 1.5]:
			var shade := _outline if oy < 2.0 else Color(_outline, 0.6)
			PixelText.draw(self, _font, line, at + Vector2(ox, oy) * scale, scale, shade, from_x, to_x, GAP)
	for ox: float in [0.0, 0.5]:
		PixelText.draw(self, _font, line, at + Vector2(ox, 0.0) * scale, scale, Color(1.0, 0.95, 0.8), from_x, to_x, GAP)
