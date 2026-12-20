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

var text: String = ""
var letterbox: bool = false
var hold: float = 0.0
## Seconds since the moment started (negative = nothing showing).
var age: float = -1.0
## Set by the view each frame: screen size, the game's pixel size (letters stay on its grid)
## and the TUNE toggles.
var screen := Vector2.ZERO
var unit: int = 1
var show_bars: bool = true
var show_text: bool = true
var _moments: Dictionary = {}
var _font: PixelAssets.PixelFont
var _outline: Color


func _init(moments_json: String, font: PixelAssets.PixelFont, outline: Color) -> void:
	_moments = PixelAssets.parse_json(moments_json)
	_font = font
	_outline = outline


## Starts the moment for [param cue_id] ("area:outdoors", "boss:<id>"); [param boss_name]
## fills {name}. Unknown cues are ignored. Returns true if one started.
func start(cue_id: String, boss_name: String = "") -> bool:
	var key := "boss" if cue_id.begins_with("boss:") else cue_id
	if not _moments.has(key):
		return false
	var m: Dictionary = _moments[key]
	text = str(m.get("text", "")).replace("{name}", boss_name)
	letterbox = bool(m.get("letterbox", false))
	hold = float(m.get("hold", 1.5))
	age = 0.0
	return true


func advance(dt: float) -> void:
	if age < 0.0:
		return
	age += dt
	if age >= duration():
		age = -1.0
	queue_redraw()


func duration() -> float:
	return FADE_IN + hold + FADE_OUT


func showing() -> bool:
	return age >= 0.0


## How far in the bars and letters are, 0-1: eased in, held, eased out.
func amount() -> float:
	if age < 0.0:
		return 0.0
	if age < FADE_IN:
		return smoothstep(0.0, 1.0, age / FADE_IN)
	if age < FADE_IN + hold:
		return 1.0
	return smoothstep(0.0, 1.0, 1.0 - (age - FADE_IN - hold) / FADE_OUT)


## True while the letterbox is up (the view dips the effects under it).
func letterboxed() -> bool:
	return showing() and letterbox and show_bars


func _draw() -> void:
	var size := screen
	var k := amount()
	if k <= 0.0:
		return
	if letterbox and show_bars:
		var h := roundf(size.y * BAR * k)
		draw_rect(Rect2(0.0, 0.0, size.x, h), Color.BLACK)
		draw_rect(Rect2(0.0, size.y - h, size.x, h), Color.BLACK)
	if not show_text or text.is_empty():
		return
	var w := PixelText.width(_font, text)
	var scale := float(maxi(1, mini(unit * 2, floori(size.x * TEXT_WIDTH / w))))
	var at := Vector2(roundf((size.x - w * scale) / 2.0), roundf(size.y * 0.3 - _font.height * scale / 2.0))
	var shadow := Color(_outline, k)
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		PixelText.draw(self, _font, text, at + o * scale * 0.5, scale, shadow)
	PixelText.draw(self, _font, text, at, scale, Color(1.0, 0.93, 0.75, k))
