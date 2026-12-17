class_name TitleView
extends Node2D
## Title screen drawn from pixel data: sword sprite, title, blinking prompt, a dev update
## button and the build number/time. Tap a hero to pick it; tap anywhere else to start.

signal start_requested

const RELEASES_URL := "https://api.github.com/repos/neistadt/pixel-rpg/releases?per_page=20"
const UPDATER := "PixelUpdater"

var c_background := Color.html("#29366f")
var c_gold := Color.html("#ffcd75")
var c_shadow := Color.html("#b13e53")
var c_white := Color.html("#f4f4f4")
var c_outline := Color.html("#1a1c2c")
var c_muted := Color.html("#566c86")

var _font: PixelAssets.PixelFont
var _sword: ImageTexture
var _sword_size: Vector2i = Vector2i(8, 16)
var _build_number: int = 0
var _footer: String = ""
var _button_label: String = "CHECKING..."
var _button_enabled: bool = false
var _button_rect: Rect2 = Rect2()
var _available: ReleaseParser.AvailableBuild = null
var _http: HTTPRequest
var _updater_connected: bool = false
var _installing: bool = false
var _settings: Stores.Settings
## Hero id -> HeroSprites, in heroes.json order.
var _heroes: Dictionary = {}
## Hero id -> tap area.
var _hero_rects: Dictionary = {}
## Hero frame size in art pixels (from assets/characters/parts.json).
var _hero_size: Vector2 = Vector2(24.0, 24.0)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = PixelAssets.parse_font(PixelAssets.read_text("res://assets/ui/font5x7.json"))
	var sword := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/ui/title_sword.json"))
	if sword != null:
		_sword = PixelAssets.make_texture(sword)
		_sword_size = Vector2i(sword.width, sword.height)
	_settings = Stores.Settings.new()
	for id: String in HeroSprites.looks().keys():
		var sprites := HeroSprites.new(id)
		_heroes[id] = sprites
		_hero_size = Vector2(sprites.width, sprites.height)
	if not _heroes.has(_settings.hero) and not _heroes.is_empty():
		_settings.hero = str(_heroes.keys()[0])
	var info: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json"))
	_build_number = int(info.get("build", 0))
	_footer = "BUILD %d - %s" % [_build_number, _format_time(int(info.get("time", 0)))] if _build_number > 0 else "DEV BUILD"
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_releases)
	_check_for_update()
	get_viewport().size_changed.connect(queue_redraw)


func _process(_delta: float) -> void:
	queue_redraw()


func _check_for_update() -> void:
	_set_button("CHECKING...", false)
	var err := _http.request(RELEASES_URL, PackedStringArray(["User-Agent: pixel-rpg-updater", "Accept: application/vnd.github+json"]))
	if err != OK:
		_set_button("CHECK FAILED - RETRY", true)


func _on_releases(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_available = null
		_set_button("CHECK FAILED - RETRY", true)
		return
	var latest := ReleaseParser.latest_build(body.get_string_from_utf8())
	if latest != null and latest.build_number > _build_number:
		_available = latest
		_set_button("UPDATE TO BUILD %d" % latest.build_number, true)
	else:
		_available = null
		_set_button("UP TO DATE", false)


## Uses the native PixelUpdater plugin (Android) to download and install in place.
## Without it (desktop, older builds) the APK opens in the browser instead.
func _start_update(url: String) -> void:
	if not Engine.has_singleton(UPDATER):
		OS.shell_open(url)
		_set_button("OPENING DOWNLOAD...", false)
		return
	var updater: Object = Engine.get_singleton(UPDATER)
	if not _updater_connected:
		updater.connect("update_status", _on_update_status)
		_updater_connected = true
	_installing = true
	updater.call("downloadAndInstall", url)


func _on_update_status(status: String) -> void:
	if status == "downloading":
		_set_button("DOWNLOADING...", false)
	elif status == "installing":
		_set_button("INSTALLING...", false)
	elif status == "needs_permission":
		_installing = false
		_set_button("ALLOW INSTALLS THEN TAP", true)
	else:
		_installing = false
		push_warning("Update failed: " + status)
		_set_button("UPDATE FAILED - RETRY", true)


func _notification(what: int) -> void:
	# Re-check when coming back to the app (for example after allowing installs).
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and not _installing:
		_check_for_update()


func _set_button(label: String, enabled: bool) -> void:
	_button_label = label
	_button_enabled = enabled


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch):
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		return
	for id: String in _hero_rects.keys():
		var rect: Rect2 = _hero_rects[id]
		if rect.has_point(touch.position):
			_settings.hero = id
			_settings.save()
			return
	if _button_rect.has_point(touch.position):
		if not _button_enabled:
			return
		if _available != null:
			_start_update(_available.apk_url)
		else:
			_check_for_update()
	else:
		start_requested.emit()


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	var title := "PIXEL RPG"
	var subtitle := "TAP TO START"
	var glyph_h := float(_font.height)
	var tiny := float(maxi(1, int(minf(size.x, size.y)) / 180))
	var footer_top := size.y - (glyph_h + 3.0) * tiny

	var title_units := float(PixelText.width(_font, title))
	var by_width := floorf(size.x * 0.8 / title_units)
	var by_height := floorf(footer_top * 0.9 / 70.0)
	var big := maxf(1.0, minf(by_width, by_height))
	var small := maxf(1.0, floorf(big / 2.0))
	var pad_x := 4.0 * small
	var pad_y := 3.0 * small
	var stack := (_sword_size.y + 3.0 + glyph_h + 4.0 + 4.0) * big + glyph_h * small + (glyph_h * small + 2.0 * pad_y) \
		+ _hero_row_height(small) + 4.0 * big
	var y := maxf(0.0, floorf((footer_top - stack) / 2.0))

	if _sword != null:
		var sw := _sword_size.x * big
		draw_texture_rect(_sword, Rect2(floorf((size.x - sw) / 2.0), y, sw, _sword_size.y * big), false)
	y += (_sword_size.y + 3.0) * big

	var title_x := floorf((size.x - title_units * big) / 2.0)
	PixelText.draw(self, _font, title, Vector2(title_x + big, y + big), big, c_shadow)
	PixelText.draw(self, _font, title, Vector2(title_x, y), big, c_gold)
	y += (glyph_h + 4.0) * big

	_draw_heroes(y, small)
	y += _hero_row_height(small) + 4.0 * big

	if int(Time.get_ticks_msec() / 600) % 2 == 0:
		var sub_x := floorf((size.x - PixelText.width(_font, subtitle) * small) / 2.0)
		PixelText.draw(self, _font, subtitle, Vector2(sub_x, y), small, c_white)
	y += glyph_h * small + 4.0 * big

	var label_w := PixelText.width(_font, _button_label) * small
	var w := label_w + 2.0 * pad_x
	var h := glyph_h * small + 2.0 * pad_y
	var left := floorf((size.x - w) / 2.0)
	_button_rect = Rect2(left, y, w, h)
	draw_rect(_button_rect, c_outline if _button_enabled else c_muted)
	draw_rect(Rect2(left + small, y + small, w - 2.0 * small, h - 2.0 * small), c_gold if _button_enabled else c_background)
	PixelText.draw(self, _font, _button_label, Vector2(left + pad_x, y + pad_y), small, c_outline if _button_enabled else c_muted)

	var footer_x := floorf((size.x - PixelText.width(_font, _footer) * tiny) / 2.0)
	PixelText.draw(self, _font, _footer, Vector2(footer_x, footer_top), tiny, c_muted)


func _hero_row_height(unit: float) -> float:
	return (_hero_size.y + 4.0 + float(_font.height)) * unit if not _heroes.is_empty() else 0.0


## The hero choice: each look standing on a tile, the picked one framed in gold and walking.
func _draw_heroes(top: float, unit: float) -> void:
	_hero_rects.clear()
	var size := get_viewport_rect().size
	var cell_w := (_hero_size.x + 20.0) * unit
	var left := floorf((size.x - cell_w * _heroes.size()) / 2.0)
	var i := 0
	for id: String in _heroes.keys():
		var hero: HeroSprites = _heroes[id]
		var picked := id == _settings.hero
		var cell := Rect2(left + i * cell_w, top, cell_w, _hero_row_height(unit))
		_hero_rects[id] = cell
		var frame := PaperDoll.walk_frame(picked, Time.get_ticks_msec() / 1000.0)
		var tex := hero.texture("down", frame)
		var box := Rect2(cell.position.x + 8.0 * unit, top, _hero_size.x + 4.0, _hero_size.y + 2.0)
		box = Rect2(box.position, box.size * unit)
		if picked:
			draw_rect(box, c_gold)
			draw_rect(box.grow(-unit), c_outline)
		if tex != null:
			var tint := Color.WHITE if picked else Color(1, 1, 1, 0.45)
			draw_texture_rect(tex, Rect2(box.position + Vector2(2.0, 1.0) * unit, Vector2(tex.get_width(), tex.get_height()) * unit), false, tint)
		var label := hero.look.label
		var label_x := floorf(cell.position.x + (cell_w - PixelText.width(_font, label) * unit) / 2.0)
		PixelText.draw(self, _font, label, Vector2(label_x, top + (_hero_size.y + 4.0) * unit), unit, c_gold if picked else c_muted)
		i += 1


## Unix seconds to local "YYYY-MM-DD HH:MM".
func _format_time(unix_seconds: int) -> String:
	var bias_minutes := int(Time.get_time_zone_from_system().get("bias", 0))
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_seconds + bias_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"])]
