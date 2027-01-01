class_name WhatsNewView
extends PixelScreen
## What changed in the game ([WhatsNew]), to scroll through: first everything since the player last looked here, then what
## came before. Opening it counts as having read it all. Comes from WHAT'S NEW on the title.

signal back_requested

## Which build is on Google Play: written by play.yml when it sends one.
const ON_PLAY := "https://github.com/neistadt/pixel-rpg/releases/download/latest-build/on-play.json"

const HEADING := "WHAT'S NEW"
## In font pixels: the widest the text gets, around it, a line, and between two changes and two days.
const WIDE := 230.0
const PAD := 8.0
const LINE := 10.0
const BETWEEN := 3.0
const DAYS_APART := 7.0
## How fast a flick runs out (share of its speed left after a second).
const GLIDE := 0.03

## The changes up to this build were read before.
var seen: int = 0
var news: WhatsNew = null
## Dev screenshots: the build on Google Play (-1 = ask).
static var on_play_override: int = -1

var c_read := Color.html("#b8c4d6")
## In the red test app only (David, Jan 1): how far Google Play is behind, and its lines.
var _behind: String = ""
var _behind_lines: PackedStringArray = PackedStringArray()
var _window: Control
var _text: Node2D
## The screen it was laid out for.
var _laid_out: Vector2 = Vector2.ZERO
var _panel: Rect2 = Rect2()
var _unit: float = 1.0
var _high: float = 0.0
var _at: float = 0.0
## Pixels a second.
var _speed: float = 0.0
var _finger: int = -1


## Some lines drawn together, once: only what moves into the window costs anything.
class Block:
	extends Node2D
	var font: PixelAssets.PixelFont
	var unit: float = 1.0
	## [text, x, y, color] in font pixels.
	var lines: Array[Array] = []

	func _draw() -> void:
		for line: Array in lines:
			PixelText.draw(self, font, str(line[0]), Vector2(float(line[1]), float(line[2])) * unit, unit, line[3])


func _ready() -> void:
	super()
	if news == null:
		news = WhatsNew.load_own()
	_settings.whats_new_seen = maxi(seen, news.newest())
	_settings.save()
	_window = Control.new()
	_window.clip_contents = true
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window)
	if on_play_override >= 0:
		_behind = news.behind(on_play_override)
	elif TitleView.is_test:
		_ask_about_play()
	_lay_out()


func _ask_about_play() -> void:
	_behind = "Google Play: checking..."
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		var is_there := result == HTTPRequest.RESULT_SUCCESS and code == 200
		_behind = news.behind(int(PixelAssets.parse_json(body.get_string_from_utf8()).get("build", 0)) if is_there else 0)
		_lay_out()
	)
	if http.request(ON_PLAY, PackedStringArray(["User-Agent: pixel-rpg-updater"])) != OK:
		_behind = news.behind(0)


func _process(delta: float) -> void:
	super(delta)
	if get_viewport_rect().size != _laid_out:
		_lay_out()
	# Its own opacity doesn't reach what hangs under it.
	_window.modulate.a = self_modulate.a
	if _finger < 0 and _speed != 0.0:
		_scroll_to(_at + _speed * delta)
		_speed *= pow(GLIDE, delta)
		if absf(_speed) < 4.0 * _unit:
			_speed = 0.0


func _lay_out() -> void:
	var size := get_viewport_rect().size
	_laid_out = size
	var system := DisplayServer.get_display_safe_area() if OS.has_feature("mobile") else Rect2i(Vector2i.ZERO, Vector2i(size))
	var safe := Rect2(ControlsLayout.safe_rect(int(size.x), int(size.y), system, _settings.edge_margin))
	var u := maxf(1.0, floorf(minf(size.x, size.y) / 180.0))
	_unit = u
	var wide := minf(safe.size.x - PAD * 2.0 * u, WIDE * u)
	if _text != null:
		_text.queue_free()
	_text = Node2D.new()
	_window.add_child(_text)
	_high = _write(int(wide / u / (_font.width + 1))) * u
	# Heading, text and the button, no higher than the text needs.
	_behind_lines = PixelText.wrap(_behind, int(wide / u / (_font.width + 1))) if _behind != "" else PackedStringArray()
	var head := (_font.height * 2.0 + PAD + (_behind_lines.size() * LINE + BETWEEN if _behind != "" else 0.0)) * u
	var foot := (PAD + _font.height + 6.0) * u
	var high := minf(_high, safe.size.y - PAD * 2.0 * u - head - foot)
	var top := floorf(safe.get_center().y - (head + high + foot) / 2.0)
	var left := floorf(safe.get_center().x - wide / 2.0)
	_panel = Rect2(left, top, wide, head + high + foot).grow(PAD * u)
	_window.position = Vector2(left, top + head)
	_window.size = Vector2(wide, high)
	_scroll_to(_at)


## Writes it all, [param chars] to a line; how high it got, in font pixels.
func _write(chars: int) -> float:
	var y := 0.0
	var any_unread := news.unread(seen) > 0
	var told_read := false
	for day: WhatsNew.Day in news.days(seen, int(Time.get_time_zone_from_system().get("bias", 0))):
		if any_unread and not day.unread and not told_read:
			told_read = true
			_block(y, [["YOU KNOW THESE ALREADY", 0.0, 0.0, c_gold]] as Array[Array])
			y += LINE + DAYS_APART
		_block(y, [[day.label, 0.0, 0.0, c_gold if day.unread else c_muted.lightened(0.3)]] as Array[Array])
		y += LINE + BETWEEN
		for change: String in day.changes:
			var lines: Array[Array] = [["-", 0.0, 0.0, c_gold if day.unread else c_read]]
			var down := 0.0
			for part: String in PixelText.wrap(change, chars - 2):
				lines.append([part, 2.0 * (_font.width + 1), down, c_white if day.unread else c_read])
				down += LINE
			_block(y, lines)
			y += down + BETWEEN
		y += DAYS_APART
	return y - DAYS_APART


func _block(y: float, lines: Array[Array]) -> void:
	var block := Block.new()
	block.font = _font
	block.unit = _unit
	block.lines = lines
	block.position.y = y * _unit
	_text.add_child(block)


func _scroll_to(at: float) -> void:
	var most := maxf(0.0, _high - _window.size.y)
	_at = clampf(at, 0.0, most)
	if _at != at:
		_speed = 0.0
	_text.position.y = -roundf(_at)


func _input(event: InputEvent) -> void:
	super(event)
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and _finger < 0:
			_finger = touch.index
			_speed = 0.0
		elif not touch.pressed and touch.index == _finger:
			_finger = -1
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _finger:
		_scroll_to(_at - drag.relative.y)
		_speed = -drag.velocity.y


func _choose(key: String) -> void:
	if key == "back":
		back_requested.emit()


func _draw() -> void:
	_draw_background()
	var u := _unit
	_draw_panel(_panel, u)
	var inside := _panel.grow(-PAD * u)
	var at := Vector2(floorf(inside.get_center().x - PixelText.width(_font, HEADING) * u), inside.position.y)
	PixelText.draw(self, _font, HEADING, at + Vector2.ONE * 2.0 * u, 2.0 * u, c_shadow)
	PixelText.draw(self, _font, HEADING, at, 2.0 * u, c_gold)
	var below := inside.position.y + (_font.height * 2.0 + PAD) * u
	for line: String in _behind_lines:
		PixelText.draw(self, _font, line, Vector2(floorf(inside.get_center().x - PixelText.width(_font, line) * u / 2.0), below), u, c_white)
		below += LINE * u
	if _high > _window.size.y:
		# How far down it is, in the edge beside the text.
		var bar := Rect2(inside.end.x + 3.0 * u, _window.position.y, 2.0 * u, _window.size.y)
		draw_rect(bar, Color(c_muted, 0.4))
		var long := bar.size.y * _window.size.y / _high
		draw_rect(Rect2(bar.position.x, bar.position.y + (bar.size.y - long) * _at / (_high - _window.size.y), bar.size.x, long), c_gold)
	_choice_rects.clear()
	_draw_button_row(inside.end.y - (_font.height + 6.0) * u, u, {"back": "BACK"}, "", inside.get_center().x)
