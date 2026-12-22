class_name WarpMenu
extends PanelContainer
## Asks where to go after a tap on the debug map: one button per place there
## ([method LandMap.places_at]). A long list scrolls.

var _ui_scale: float
var _list: VBoxContainer
var _scroll: ScrollContainer


func _init(ui_scale: float) -> void:
	_ui_scale = ui_scale
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = MapView.BACK
	style.border_color = MapView.BORDER
	style.set_border_width_all(maxi(1, int(2 * ui_scale)))
	style.set_content_margin_all(8 * ui_scale)
	add_theme_stylebox_override("panel", style)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", int(6 * ui_scale))
	_scroll.add_child(_list)


## Offers [param places] beside [param at], inside [param room]; the one picked goes to
## [param go]: func(place: LandMap.Destination).
func ask(places: Array[LandMap.Destination], at: Vector2, room: Rect2, go: Callable) -> void:
	for old: Node in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	for place: LandMap.Destination in places:
		var b := Button.new()
		b.text = place.name
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", int(16 * _ui_scale))
		b.custom_minimum_size = Vector2(200, 48) * _ui_scale
		b.pressed.connect(func() -> void:
			visible = false
			go.call(place))
		_list.add_child(b)
	var need := _list.get_combined_minimum_size()
	var margin := 16.0 * _ui_scale
	_scroll.custom_minimum_size = Vector2(need.x + margin, minf(need.y, room.size.y * 0.6))
	size = get_combined_minimum_size()
	position = at.clamp(room.position, (room.end - size).max(room.position)).round()
	visible = true
