class_name SettingsView
extends PixelScreen
## The player's settings ([SettingsPanel]) as a screen of its own, from SETTINGS on the title.

signal back_requested
## The bots' recorded runs, from the debug settings.
signal runs_requested

## Dev screenshots: the size of a phone's controls.
var ui_scale_override: float = 0.0

var _panel: SettingsPanel
var _sound: SoundFx


func _ready() -> void:
	super()
	var all: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://assets/audio/sfx.json"))
	_sound = SoundFx.new(JSON.stringify({"pickup": all["pickup"]}))
	add_child(_sound)
	_panel = SettingsPanel.new(_settings, ui_scale_override if ui_scale_override > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0))
	_panel.stand_on(backdrop != null)
	_panel.runs_wanted.connect(func() -> void: runs_requested.emit())
	_panel.closed.connect(func() -> void: back_requested.emit())
	_panel.changed.connect(_lay_out)
	_panel.volume_tried.connect(func() -> void: _sound.play("pickup"))
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_panel)
	get_viewport().size_changed.connect(_lay_out)
	_lay_out()


func _lay_out() -> void:
	_sound.set_volume(_settings.sound, _settings.sfx_volume)
	if backdrop != null:
		backdrop.sound.set_volume(_settings.sound, _settings.sfx_volume)
	var size := Vector2i(get_viewport_rect().size)
	var system := DisplayServer.get_display_safe_area() if OS.has_feature("mobile") else Rect2i(Vector2i.ZERO, size)
	var safe := ControlsLayout.safe_rect(size.x, size.y, system, _settings.edge_margin)
	_panel.set_insets(safe.position.x, safe.position.y, size.x - safe.end.x, size.y - safe.end.y)


func _process(delta: float) -> void:
	super(delta)
	# A layer doesn't take it over from here.
	_panel.modulate.a = self_modulate.a


func _draw() -> void:
	_draw_background()
	_draw_panel(_panel.content_rect().grow(8.0 * _panel_unit()), _panel_unit())


func _panel_unit() -> float:
	var size := get_viewport_rect().size
	return maxf(1.0, floorf(minf(size.x, size.y) / 180.0))
