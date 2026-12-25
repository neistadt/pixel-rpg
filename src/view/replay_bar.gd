class_name ReplayBar
extends Control
## The buttons under a recorded run that is watched again ([member GameView.replay]) and the line
## that says who plays and where in the run it is.

signal back_pressed
## Another game, for a bot that plays live.
signal again_pressed

const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const SPEEDS: Array[int] = [1, 2, 4]

var player: RunPlayer
var paused: bool = false
## How many times faster than it was played.
var speed: int = 1
var _world: GameWorld
var _font: PixelAssets.PixelFont
var _pause: Button
var _speed: Button
var _buttons: Array[Button] = []
var _unit: float = 2.0
var _safe: Rect2 = Rect2()


func _init(of: RunPlayer, w: GameWorld, font: PixelAssets.PixelFont, ui_scale: float) -> void:
	player = of
	_world = w
	_font = font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_add("BACK", ui_scale, func() -> void: back_pressed.emit())
	_pause = _add("PAUSE", ui_scale, toggle_pause)
	_speed = _add("SPEED x1", ui_scale, next_speed)
	if not player.is_live():
		_add("NEXT EVENT", ui_scale, func() -> void: player.jump_to_next_mark(_world))


func _add(label: String, ui_scale: float, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.modulate = Color(1, 1, 1, 0.75)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(14 * ui_scale))
	b.custom_minimum_size = Vector2(60, 40) * ui_scale
	b.pressed.connect(pressed)
	add_child(b)
	_buttons.append(b)
	return b


## At the end PLAY starts over.
func toggle_pause() -> void:
	if player.done() and player.is_live():
		again_pressed.emit()
	elif player.done():
		player.jump(_world, 0)
		paused = false
	else:
		paused = not paused


func next_speed() -> void:
	speed = SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()]


## Where everything goes: along the bottom of [param safe].
func refresh(safe: Rect2, unit: float) -> void:
	_safe = safe
	_unit = unit
	_pause.text = "AGAIN" if player.done() else "PLAY" if paused else "PAUSE"
	_speed.text = "SPEED x%d" % speed
	var gap := 8.0
	var w := -gap
	for b: Button in _buttons:
		w += b.size.x + gap
	var x := safe.get_center().x - w / 2.0
	for b: Button in _buttons:
		b.position = Vector2(x, safe.end.y - b.size.y)
		x += b.size.x + gap
	queue_redraw()


## Is there a button at [param at]?
func covers(at: Vector2) -> bool:
	return _buttons.any(func(b: Button) -> bool: return b.get_global_rect().has_point(at))


static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


## "build 1286, Dec 24, 8:05 PM": what [param info]'s run was played on and when, in local time.
static func made(info: Dictionary) -> String:
	var parts: Array[String] = []
	if int(info.get("build", 0)) > 0:
		parts.append("build %d" % int(info["build"]))
	var played := int(info.get("played", 0))
	if played > 0:
		var bias := int(Time.get_time_zone_from_system().get("bias", 0))
		parts.append(date(Time.get_datetime_dict_from_unix_time(played + bias * 60)))
	return ", ".join(parts)


## "Dec 24, 8:05 PM"
static func date(d: Dictionary) -> String:
	var hour := int(d["hour"])
	return "%s %d, %d:%02d %s" % [MONTHS[int(d["month"]) - 1], int(d["day"]), 12 if hour % 12 == 0 else hour % 12, int(d["minute"]), "AM" if hour < 12 else "PM"]


static func style_name(id: String) -> String:
	return "sword and bow" if id == "mix" else id


## "AVERAGE BOT, SWORD   1:05 / 20:00"
func line() -> String:
	var info := player.run.info
	if player.run.is_report():
		return "BUG REPORT   " + player.progress()
	var who := "%s bot" % info.get("skill", "")
	if info.has("style"):
		who += ", " + style_name(str(info["style"]))
	return "%s   %s" % [who.to_upper(), player.progress()]


func _draw() -> void:
	var top := _draw_line(line(), _unit, _buttons[0].position.y)
	var when := made(player.run.info)
	if when != "":
		_draw_line(when, maxf(1.0, floorf(_unit * 0.75)), top)


## Draws [param text] just above [param bottom], and returns its top.
func _draw_line(text: String, unit: float, bottom: float) -> float:
	var size_px := Vector2(PixelText.width(_font, text), _font.height)
	var u := clampf(floorf(_safe.size.x * 0.95 / size_px.x), 1.0, unit)
	var at := Vector2(_safe.get_center().x - size_px.x * u / 2.0, bottom - (size_px.y + 4.0) * u).round()
	draw_rect(Rect2(at, size_px * u).grow(2.0 * u), Color(Color.html("#1a1c2c"), 0.8))
	PixelText.draw(self, _font, text, at, u, Color.html("#ffcd75"))
	return at.y - 2.0 * u
