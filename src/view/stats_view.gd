class_name StatsView
extends Node2D
## The screen to spend the hero's points on (see [HeroStats]); the game pauses under it. Points
## placed since it was opened can be taken back with -, until it is closed.

var c_back := Color(0.1, 0.11, 0.17, 0.95)
var c_box := Color.html("#333c57")
var c_muted := Color.html("#94b0c2")
var c_dim := Color.html("#566c86")
var c_gold := Color.html("#ffcd75")
var c_white := Color.html("#f4f4f4")
var c_outline := Color.html("#1a1c2c")

const ROW_H := 25.0
const BUTTON := 20.0
## Between the two columns of a wide screen.
const GAP := 20.0

var open: bool = false
## Plays a sound when a point is placed or taken back: func(id: String).
var play: Callable = Callable()

var _world: GameWorld
var _font: PixelAssets.PixelFont
var _screen: Vector2 = Vector2.ONE
var _safe: Rect2 = Rect2()
var _unit: float = 1.0
## Points per stat when the screen was opened: those stay.
var _kept: Dictionary = {}
## Button id ("+health", "-health", "done") -> tap area, filled while drawing.
var _rects: Dictionary = {}
var _taps := TouchControls.TapFilter.new(16.0)


func _init(font: PixelAssets.PixelFont) -> void:
	_font = font
	visible = false


func show_for(world: GameWorld) -> void:
	_world = world
	_kept = world.stats.placed.duplicate()
	open = true
	visible = true
	queue_redraw()


func close() -> void:
	open = false
	visible = false


func refresh(screen: Vector2, safe: Rect2, unit: float) -> void:
	_screen = screen
	_safe = safe
	_unit = unit
	if open:
		queue_redraw()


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
	for id: String in _rects:
		if (_rects[id] as Rect2).has_point(touch.position):
			_choose(id)
			return


func _choose(id: String) -> void:
	if id == "done":
		close()
		return
	var stat := id.substr(1)
	var changed := _world.stats.place(_world, stat) if id.begins_with("+") else (_can_take(stat) and _world.stats.take_back(_world, stat))
	if changed and play.is_valid():
		play.call("charge" if id.begins_with("+") else "empty")


func _can_take(stat: String) -> bool:
	return _world.stats.points(stat) > int(_kept.get(stat, 0))


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var defs := _world.stats.defs
	var wide := _screen.x > _screen.y
	var columns := 2 if wide else 1
	var rows := ceili(float(defs.size()) / columns)
	var u := _unit
	var column_w := minf(166.0 * u, _safe.size.x / columns - 4.0 * u)
	var total_w := column_w * columns + GAP * u * (columns - 1)
	var total_h := (46.0 + rows * ROW_H + 24.0) * u
	var left := roundf(_safe.get_center().x - total_w / 2.0)
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total_h) / 2.0))
	_centered("Level %d" % _world.leveling.level, y, u * 2.0, c_gold)
	var free := _world.stats.left(_world.leveling.level, _world.tuning())
	var line := "%d %s to spend" % [free, "point" if free == 1 else "points"]
	if free == 0:
		line = "No points left"
	_centered(line, y + 21.0 * u, u, c_white if free > 0 else c_muted)
	y += 36.0 * u
	for i: int in defs.size():
		var at := Vector2(left + (i / rows) * (column_w + GAP * u), y + (i % rows) * ROW_H * u)
		_draw_stat(defs[i], at, column_w, free > 0)
	y += (rows * ROW_H + 6.0) * u
	var w := 60.0 * u
	var done := Rect2(roundf(_safe.get_center().x - w / 2.0), y, w, BUTTON * u)
	_button("done", "DONE", done, true, c_gold)


func _draw_stat(d: StatDef, at: Vector2, w: float, any_left: bool) -> void:
	var u := _unit
	var stats := _world.stats
	var fresh := _can_take(d.id)
	_text(d.display_name, at + Vector2(0.0, 2.0) * u, u, c_white)
	_text(d.does, at + Vector2(0.0, 14.0) * u, maxf(1.0, floorf(u * 0.6)), c_muted)
	var plus := Rect2(at.x + w - BUTTON * u, at.y, BUTTON * u, BUTTON * u)
	var minus := Rect2(plus.position.x - (BUTTON + 4.0) * u, at.y, BUTTON * u, BUTTON * u)
	var value := stats.text(d.id, _world.tuning())
	_text(value, Vector2(minus.position.x - (PixelText.width(_font, value) + 6.0) * u, at.y + 2.0 * u), u, c_gold if fresh else c_white)
	_button("-" + d.id, "-", minus, fresh, c_box)
	_button("+" + d.id, "+", plus, any_left and stats.points(d.id) < d.most, c_gold)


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


func _centered(line: String, y: float, scale: float, color: Color) -> void:
	_text(line, Vector2(roundf(_safe.get_center().x - PixelText.width(_font, line) * scale / 2.0), y), scale, color)


func _text(line: String, at: Vector2, scale: float, color: Color) -> void:
	PixelText.draw(self, _font, line, at + Vector2.ONE * scale, scale, c_outline)
	PixelText.draw(self, _font, line, at, scale, color)
