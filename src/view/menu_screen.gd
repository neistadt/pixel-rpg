class_name MenuScreen
extends Node2D
## What the pixel-font screens over the game share ([HeroBook], [SpellsView], [TipView]): colors,
## text, buttons and taps on them. The game pauses under them.

var c_back := Color(0.1, 0.11, 0.17, 0.95)
var c_box := Color.html("#333c57")
var c_muted := Color.html("#94b0c2")
var c_dim := Color.html("#566c86")
var c_gold := Color.html("#ffcd75")
var c_white := Color.html("#f4f4f4")
var c_outline := Color.html("#1a1c2c")

const BUTTON := 20.0

var open: bool = false
## Plays a sound: func(id: String).
var play: Callable = Callable()

var _font: PixelAssets.PixelFont
var _screen: Vector2 = Vector2.ONE
var _safe: Rect2 = Rect2()
## Screen pixels per art pixel: the game's own, or fewer if the screen wouldn't fit ([method needs]).
var _unit: float = 1.0
var _game_unit: float = 1.0
## Button id -> tap area, filled while drawing.
var _rects: Dictionary = {}
var _taps := TouchControls.TapFilter.new(16.0)


func _init(font: PixelAssets.PixelFont) -> void:
	_font = font
	visible = false


func _open() -> void:
	open = true
	visible = true
	_rects.clear()
	_fit()
	queue_redraw()


func close() -> void:
	open = false
	visible = false


func refresh(screen: Vector2, safe: Rect2, unit: float) -> void:
	_screen = screen
	_safe = safe
	_game_unit = unit
	_fit()
	if open:
		queue_redraw()


## The room everything on it takes, in art pixels (ZERO = it adapts by itself). The game's unit goes by the short side only, so
## tablets have less room along the long one than phones.
func needs() -> Vector2:
	return Vector2.ZERO


func _fit() -> void:
	_unit = fitting(_game_unit, _safe.size, needs() if open else Vector2.ZERO)


## The largest whole unit up to [param unit] with which [param needed] art pixels fit in [param room].
static func fitting(unit: float, room: Vector2, needed: Vector2) -> float:
	if needed.x <= 0.0 or needed.y <= 0.0:
		return unit
	return clampf(floorf(minf(room.x / needed.x, room.y / needed.y)), 1.0, unit)


func handle(event: InputEvent) -> void:
	if not event is InputEventScreenTouch:
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		_taps.press(touch.index, touch.position, Rect2(Vector2.ZERO, _screen))
		return
	_taps.slop = 8.0 * _unit
	if not _taps.release(touch.index, touch.position, touch.canceled):
		return
	var id := _button_at(touch.position)
	if id != "":
		_choose(id)


## The button under a finger, or "".
func _button_at(pos: Vector2) -> String:
	for id: String in _rects:
		if (_rects[id] as Rect2).has_point(pos):
			return id
	return ""


## Where a button is, as of the last frame.
func area_of(id: String) -> Rect2:
	return _rects.get(id, Rect2())


## A button was tapped.
func _choose(_id: String) -> void:
	pass


func _button(id: String, label: String, r: Rect2, enabled: bool, fill: Color) -> void:
	var u := _unit
	draw_rect(r, c_outline)
	draw_rect(r.grow(-u), fill if enabled else Color(c_box, 0.35))
	var ink := c_dim
	if enabled:
		ink = c_outline if fill == c_gold else c_white
		# A little bigger than drawn, for thumbs.
		_rects[id] = r.grow(2.0 * u)
	var size := Vector2(PixelText.width(_font, label), _font.height) * u
	PixelText.draw(self, _font, label, (r.get_center() - size / 2.0).floor(), u, ink)


## [param x]: the middle (INF = of the screen).
func _centered(line: String, y: float, scale: float, color: Color, x: float = INF) -> void:
	var middle := _safe.get_center().x if x == INF else x
	_text(line, Vector2(roundf(middle - PixelText.width(_font, line) * scale / 2.0), y), scale, color)


func _text(line: String, at: Vector2, scale: float, color: Color) -> void:
	PixelText.draw(self, _font, line, at + Vector2.ONE * scale, scale, c_outline)
	PixelText.draw(self, _font, line, at, scale, color)
