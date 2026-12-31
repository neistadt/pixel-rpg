class_name PixelScreen
extends Node2D
## What the screens before the game share ([TitleView], [HeroView], [HeroesView]): the beach they are drawn over
## ([TitleSceneView], which lives on from one to the next), the pixel font and colors, the walking hero, rows of buttons,
## and taps on them.

var c_background := Color.html("#29366f")
var c_gold := Color.html("#ffcd75")
var c_shadow := Color.html("#b13e53")
var c_white := Color.html("#f4f4f4")
var c_outline := Color.html("#1a1c2c")
var c_muted := Color.html("#566c86")

var c_panel := Color(0.055, 0.04, 0.15, 0.70)
var c_panel_edge := Color.html("#5a46b8")

## Seconds a screen takes to appear over the scene.
const APPEAR := 0.2

## The scene behind, set before this is added; null: a plain color (tests, and screens that want none).
var backdrop: TitleSceneView = null
var _appeared: float = 0.0
var _font: PixelAssets.PixelFont
var _settings: Stores.Settings
var _creation: PaperDoll.Creation
var _hero: HeroSprites
## Hero frame size in art pixels (from assets/characters/parts.json).
var _hero_size: Vector2 = Vector2(24.0, 24.0)
## Button id -> tap area, filled while drawing.
var _choice_rects: Dictionary = {}
## Only real taps count, so the system's edge swipes (home, app switcher, back) don't start
## the game or press buttons when they lift.
var _taps := TouchControls.TapFilter.new(16.0)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = PixelAssets.parse_font(PixelAssets.read_text("res://assets/ui/font5x7.json"))
	_settings = Stores.Settings.new()
	_creation = HeroSprites.creation()
	if _creation != null:
		if not _creation.sexes.has(_settings.sex):
			_settings.sex = str(_creation.sexes.keys()[0])
		if not _creation.races.has(_settings.race):
			_settings.race = str(_creation.races.keys()[0])


func _process(delta: float) -> void:
	_appeared += delta
	if backdrop != null:
		backdrop.name_wanted = _wants_name()
		self_modulate.a = _visible_part() * (1.0 - backdrop.scene.darkness())
	queue_redraw()


## How much of this screen shows, 0-1.
func _visible_part() -> float:
	return clampf(_appeared / APPEAR, 0.0, 1.0)


## Upright there is room for the game's name over a screen.
func _wants_name() -> bool:
	var size := get_viewport_rect().size
	return size.y > size.x


## Where this screen may draw: all of it but the game's name.
func _area() -> Rect2:
	var size := get_viewport_rect().size
	if backdrop == null or not _wants_name():
		return Rect2(Vector2.ZERO, size)
	var top := size.y * TitleSceneView.name_end(true)
	return Rect2(0.0, top, size.x, size.y - top)


## Only without the scene there is something to fill.
func _draw_background() -> void:
	if backdrop == null:
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), c_background)


## What stands over the scene stands on this: dark glass with a thin edge and clipped corners.
func _draw_panel(rect: Rect2, unit: float) -> void:
	if backdrop == null:
		return
	var at := Rect2(rect.position.floor(), rect.size.ceil())
	draw_rect(Rect2(at.position + Vector2(unit, unit), at.size - Vector2(unit, unit) * 2.0), c_panel)
	draw_rect(Rect2(at.position.x + unit, at.position.y, at.size.x - 2.0 * unit, unit), c_panel_edge)
	draw_rect(Rect2(at.position.x + unit, at.end.y - unit, at.size.x - 2.0 * unit, unit), c_panel_edge)
	draw_rect(Rect2(at.position.x, at.position.y + unit, unit, at.size.y - 2.0 * unit), c_panel_edge)
	draw_rect(Rect2(at.end.x - unit, at.position.y + unit, unit, at.size.y - 2.0 * unit), c_panel_edge)


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch) or (backdrop != null and backdrop.scene.leaving()):
		return
	var touch := event as InputEventScreenTouch
	# Android gesture strips are about 24-32 dp; 36 dp keeps swipes from the edge out.
	var dp := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	if touch.pressed:
		var area := TouchControls.TapFilter.main_area(get_viewport_rect().size, 36.0 * dp)
		_taps.press(touch.index, touch.position, area)
		return
	_taps.slop = 16.0 * dp
	if not _taps.release(touch.index, touch.position, touch.canceled):
		return
	for key: String in _choice_rects.keys():
		var rect: Rect2 = _choice_rects[key]
		if rect.has_point(touch.position):
			_choose(key)
			return
	_tapped(touch.position)


## A button was tapped.
func _choose(_key: String) -> void:
	pass


## A tap beside every button.
func _tapped(_at: Vector2) -> void:
	pass


func _roll_hero(sex: String, race: String, look_seed: int) -> void:
	_hero = HeroSprites.new(HeroSprites.roll(sex, race, look_seed))
	if _hero.width > 0:
		_hero_size = Vector2(_hero.width, _hero.height)


## The rolled hero walking in place, turning through its directions.
func _draw_hero_preview(top: float, unit: float, center_x: float = get_viewport_rect().size.x / 2.0) -> void:
	if _hero == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var turns: Array[String] = ["down", "side", "up", "side"]
	var turn := int(t / 1.5) % turns.size()
	var tex := _hero.texture(turns[turn], PaperDoll.walk_frame(true, t))
	if tex == null:
		return
	var w := _hero_size.x * unit
	var rect := Rect2(floorf(center_x - w / 2.0), top, w, _hero_size.y * unit)
	if turn == 3:
		# Mirror around the hero's own center line, so facing left stays centered.
		var mid := rect.position.x + w / 2.0
		draw_set_transform(Vector2(2.0 * mid, 0.0), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect(tex, rect, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_texture_rect(tex, rect, false)


## A row of buttons around [param center_x] ([param labels]: id -> text); the picked one is gold. Returns the
## next row's top.
func _draw_button_row(top: float, unit: float, labels: Dictionary, picked: String, center_x: float = get_viewport_rect().size.x / 2.0) -> float:
	var gap := 4.0 * unit
	var h := (float(_font.height) + 6.0) * unit
	var x := floorf(center_x - _row_units(labels) * unit / 2.0)
	for id: String in labels.keys():
		var label := str(labels[id])
		var rect := Rect2(x, top, (PixelText.width(_font, label) + 8.0) * unit, h)
		_draw_box(rect, label, unit, id == picked)
		_choice_rects[id] = rect
		x += rect.size.x + gap
	return top + h + 2.0 * unit


## How wide [method _draw_button_row] draws [param labels], in font pixels.
func _row_units(labels: Dictionary) -> float:
	var units := -4.0
	for id: String in labels.keys():
		units += PixelText.width(_font, str(labels[id])) + 12.0
	return units


func _draw_box(rect: Rect2, label: String, unit: float, picked: bool) -> void:
	draw_rect(rect, c_gold if picked else c_muted)
	draw_rect(rect.grow(-unit), c_gold if picked else c_background)
	var tx := floorf(rect.position.x + (rect.size.x - PixelText.width(_font, label) * unit) / 2.0)
	PixelText.draw(self, _font, label, Vector2(tx, rect.position.y + 3.0 * unit), unit, c_outline if picked else c_white)
