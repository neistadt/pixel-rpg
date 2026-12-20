class_name TouchControls
extends RefCounted
## Finger-friendly controls for scrolling lists (the TUNE panel). A touch only changes
## something once its intent is clear: a tap toggles, a sideways drag moves a slider, and an
## up/down drag is left to the scroll container. Godot's own CheckButton and HSlider react
## to the first touch, so scrolling over them flipped toggles and moved sliders.


## Classifies one touch by how far and which way it moved from where it started.
class DragIntent:
	extends RefCounted
	enum { NONE, UNDECIDED, HORIZONTAL, VERTICAL }

	## Movement (in pixels) before a touch stops being a tap and picks a direction.
	var threshold: float
	var state: int = NONE
	var origin: Vector2 = Vector2.ZERO

	func _init(threshold_px: float) -> void:
		threshold = threshold_px

	func press(pos: Vector2) -> void:
		state = UNDECIDED
		origin = pos

	## Returns the state after the move. The first clear direction sticks until release.
	func move(pos: Vector2) -> int:
		if state != UNDECIDED:
			return state
		var d := pos - origin
		if d.length() < threshold:
			return state
		# Sliders need a clearly sideways drag; anything near diagonal scrolls.
		state = HORIZONTAL if absf(d.x) > absf(d.y) * 1.5 else VERTICAL
		return state

	## True when the touch ended without moving: a tap.
	func release() -> bool:
		var tapped := state == UNDECIDED
		state = NONE
		return tapped


## Maps a finger x position on a track to a value in [lo, hi].
static func value_at(x: float, track_left: float, track_width: float, lo: float, hi: float) -> float:
	if track_width <= 0.0:
		return lo
	return lo + clampf((x - track_left) / track_width, 0.0, 1.0) * (hi - lo)


## Shared touch handling: tells a row about taps and sideways drags, passes the rest on.
class TouchRow:
	extends BoxContainer
	var intent: DragIntent

	func _init(ui_scale: float, is_vertical: bool) -> void:
		vertical = is_vertical
		intent = DragIntent.new(14.0 * ui_scale)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var b := event as InputEventMouseButton
			if b.button_index != MOUSE_BUTTON_LEFT:
				return
			# Presses and releases always reach the scroll container too, so it starts and
			# ends its own drag tracking.
			if b.pressed:
				intent.press(b.global_position)
			elif intent.release():
				_tapped()
		elif event is InputEventMouseMotion and intent.state != DragIntent.NONE:
			var m := event as InputEventMouseMotion
			# Sideways drags are ours; undecided and vertical moves scroll the list.
			if intent.move(m.global_position) == DragIntent.HORIZONTAL:
				_dragged(m.global_position.x)
				accept_event()

	func _tapped() -> void:
		pass

	func _dragged(_x: float) -> void:
		pass


## A full-width row: label on the left, a large on/off switch on the right. Tap anywhere.
class TuneToggle:
	extends TouchRow
	var on: bool
	var _switch: SwitchIcon
	var _changed: Callable

	func _init(title: String, start: bool, ui_scale: float, changed: Callable) -> void:
		super(ui_scale, false)
		on = start
		_changed = changed
		custom_minimum_size = Vector2(0, 60 * ui_scale)
		add_theme_constant_override("separation", int(12 * ui_scale))
		var label := Label.new()
		label.text = title
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(label)
		_switch = SwitchIcon.new()
		_switch.custom_minimum_size = Vector2(72, 40) * ui_scale
		_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_switch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_switch.on = start
		add_child(_switch)

	func _tapped() -> void:
		on = not on
		_switch.on = on
		_switch.queue_redraw()
		_changed.call(on)


## The drawn switch: a pill track with a round knob, gold when on.
class SwitchIcon:
	extends Control
	var on: bool = false

	func _draw() -> void:
		var r := size.y / 2.0
		var track := Color.html("#ffcd75") if on else Color.html("#333c57")
		draw_circle(Vector2(r, r), r, track)
		draw_circle(Vector2(size.x - r, r), r, track)
		draw_rect(Rect2(r, 0, size.x - 2.0 * r, size.y), track)
		var knob_x := size.x - r if on else r
		draw_circle(Vector2(knob_x, r), r * 0.78, Color.html("#f4f4f4") if on else Color.html("#94b0c2"))


## Label above a chunky slider. Only a sideways drag moves it; the value follows the finger.
class TuneSlider:
	extends TouchRow
	var slider: HSlider
	var _label: Label
	var _changed: Callable

	## changed(value: float) -> String applies the value and returns the new label text.
	func _init(lo: float, hi: float, step: float, start: float, ui_scale: float,
			changed: Callable, text: String) -> void:
		super(ui_scale, true)
		_changed = changed
		add_theme_constant_override("separation", 0)
		_label = Label.new()
		_label.text = text
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_label)
		slider = HSlider.new()
		slider.min_value = lo
		slider.max_value = hi
		slider.step = step
		slider.value = start
		slider.custom_minimum_size = Vector2(0, 48 * ui_scale)
		slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slider.focus_mode = Control.FOCUS_NONE
		TouchControls.style_slider(slider, ui_scale)
		add_child(slider)
		slider.value_changed.connect(func(v: float) -> void: _label.text = str(_changed.call(v)))

	func _dragged(x: float) -> void:
		var rect := slider.get_global_rect()
		slider.value = TouchControls.value_at(x, rect.position.x, rect.size.x, slider.min_value, slider.max_value)


## Wraps a button-like control so it fires on a tap but not when the finger scrolls the list.
class TapArea:
	extends TouchRow
	var _action: Callable

	func _init(content: Control, ui_scale: float, action: Callable) -> void:
		super(ui_scale, false)
		_action = action
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.focus_mode = Control.FOCUS_NONE
		add_child(content)

	func _tapped() -> void:
		_action.call()


## Thick track, gold fill and a big round grabber.
static func style_slider(slider: HSlider, ui_scale: float) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color.html("#333c57")
	track.set_corner_radius_all(int(4 * ui_scale))
	track.content_margin_top = 4 * ui_scale
	track.content_margin_bottom = 4 * ui_scale
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color.html("#ffcd75")
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := circle_texture(int(28 * ui_scale), Color.html("#f4f4f4"))
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)


static func circle_texture(diameter: int, color: Color) -> ImageTexture:
	var d := maxi(2, diameter)
	var img := Image.create_empty(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y: int in d:
		for x: int in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(color, color.a * a))
	return ImageTexture.create_from_image(img)


## Screen taps that ignore system gestures. Android's swipe up (home, app switcher) and
## side swipes (back) start at the screen edge and still deliver a touch to the app, so a
## tap only counts when it starts inside the main area, away from the edges, and lifts
## without travelling.
class TapFilter:
	extends RefCounted
	## Pixels a finger may drift between press and release and still be a tap.
	var slop: float
	var _starts: Dictionary = {}

	func _init(slop_px: float) -> void:
		slop = slop_px

	## Call on every press: remembers it only if it started inside area.
	func press(index: int, pos: Vector2, area: Rect2) -> void:
		if area.has_point(pos):
			_starts[index] = pos
		else:
			_starts.erase(index)

	## Call on every release; true when that finger made a tap that started in the area.
	func release(index: int, pos: Vector2, canceled: bool) -> bool:
		if not _starts.has(index):
			return false
		var start: Vector2 = _starts[index]
		_starts.erase(index)
		return not canceled and start.distance_to(pos) <= slop

	## Where taps may start: the screen minus the system gesture strips along every edge.
	static func main_area(screen: Vector2, edge: float) -> Rect2:
		return Rect2(Vector2(edge, edge), screen - Vector2(edge, edge) * 2.0)
