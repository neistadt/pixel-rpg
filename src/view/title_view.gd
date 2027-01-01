class_name TitleView
extends PixelScreen
## Title screen: the beach with the storm far out at sea ([TitleSceneView]) and, a little later or at once
## with a tap, the menu on its sand. As little as most games have (David, Jan 1): CONTINUE, to all heroes ([HeroesView]), once there
## is one; NEW GAME, to make a hero ([HeroView]); and under them SETTINGS ([SettingsView]), where the dev tools are too.
## When there is an update a button offers it, in the version from GitHub with the notes of every build since the installed one
## (CI writes them from the merged PR titles into new-app.json).
## Top right is WHAT'S NEW (gold while there is something they haven't read, [WhatsNew]).

signal heroes_requested
## The hero step comes next.
signal new_game_requested
## The player's settings ([SettingsView]).
signal settings_requested
## What changed ([WhatsNewView]), and up to which build the player has read it.
signal whats_new_requested(seen: int)

## The version from Google Play is updated by Play: it has no update button and no recorded bot runs.
static var from_play: bool = OS.has_feature("play")
## Faethorne Test, the red app from GitHub that David plays first (Jan 1).
static var is_test: bool = OS.has_feature("test")

## A small file CI rewrites on every main build. Plain release downloads are not rate
## limited, unlike the GitHub API (60 requests an hour per IP without a token).
## (latest.json next to it stays as it is, for the game's old app: see docs/context.md.)
const MANIFEST_URL := "https://github.com/neistadt/pixel-rpg/releases/download/latest-build/new-app.json"
const UPDATER := "PixelUpdater"
## Most note lines shown under the update button (older builds are cut first).
const MAX_NOTE_LINES := 9
const MAIN: Dictionary[String, String] = {"continue": "CONTINUE", "new": "NEW GAME", "settings": "SETTINGS"}
## Down from here an upright picture is dry sand (share of its height).
const SAND := 0.76

## Dev screenshots: read this latest.json file instead of downloading it, and pretend to be
## this build (-1 keeps build_info.json's number).
var manifest_override: String = ""
var build_override: int = -1

var _build_number: int = 0
var _footer: String = ""
var _button_label: String = "CHECKING..."
var _button_enabled: bool = false
## Download progress 0..1 drawn as a fill inside the button; -1 hides it.
var _button_progress: float = -1.0
var _button_rect: Rect2 = Rect2()
var _available: ReleaseParser.AvailableBuild = null
var _http: HTTPRequest
var _updater_connected: bool = false
var _installing: bool = false
## Games that can be continued: without any there is no CONTINUE.
var _games: Array[SavedGame] = []
## What changed in the builds up to this one, and how much of it the player hasn't read.
var _whats_new: WhatsNew = null
var _unread: int = 0


func _ready() -> void:
	super()
	_games = SavedGame.all()
	var info: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json"))
	_build_number = int(info.get("build", 0)) if build_override < 0 else build_override
	_footer = ("TEST " if is_test else "") + "BUILD %d - %s" % [_build_number, _format_time(int(info.get("time", 0)))] if _build_number > 0 else "DEV BUILD"
	_load_whats_new(WhatsNew.load_own())
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_releases)
	if manifest_override.is_empty():
		_check_for_update()
	else:
		_apply_manifest(PixelAssets.read_text(manifest_override))


## The menu waits for the name when the app has just started.
func _visible_part() -> float:
	return minf(super(), backdrop.scene.menu_shown())


func _wants_name() -> bool:
	return true


func _input(event: InputEvent) -> void:
	if backdrop != null and backdrop.scene.menu_shown() <= 0.0:
		# The first tap only brings the menu.
		var touch := event as InputEventScreenTouch
		if touch != null and touch.pressed:
			backdrop.scene.hurry()
		return
	super(event)


func _load_whats_new(news: WhatsNew) -> void:
	_whats_new = news
	if _settings.whats_new_seen < 0:
		# To a new player nothing is a change. Kept once they start a game.
		_settings.whats_new_seen = news.newest() if _games.is_empty() else 0
	_unread = news.unread(_settings.whats_new_seen)


func _check_for_update() -> void:
	if from_play:
		if Engine.has_singleton(UPDATER):
			_updater().call("findUpdate")
		return
	_set_button("CHECKING...", false)
	_http.cancel_request()
	var err := _http.request(MANIFEST_URL, PackedStringArray(["User-Agent: pixel-rpg-updater"]))
	if err != OK:
		_set_button("CHECK FAILED (E%d) - RETRY" % err, true)


func _on_releases(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_available = null
		# Show why, so a phone screenshot is enough to diagnose it.
		var reason := "HTTP %d" % code if result == HTTPRequest.RESULT_SUCCESS else "R%d" % result
		_set_button("CHECK FAILED (%s) - RETRY" % reason, true)
		return
	_apply_manifest(body.get_string_from_utf8())


func _apply_manifest(text: String) -> void:
	var latest := ReleaseParser.from_manifest(text, _build_number)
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
	# Google Play shows its own screen over the game, and coming back from that has to ask again.
	_installing = not from_play
	_updater().call("downloadAndInstall", url)


func _updater() -> Object:
	var updater: Object = Engine.get_singleton(UPDATER)
	if not _updater_connected:
		updater.connect("update_status", _on_update_status)
		_updater_connected = true
	return updater


## Only while there is something to do or to wait for: a newer build, a download, or a check that failed.
func _has_update_button() -> bool:
	return _available != null or (not from_play and (_button_enabled or _installing))


func _on_update_status(status: String) -> void:
	var parsed := UpdateStatus.parse(status)
	if parsed.kind == "downloading" or parsed.kind == "installing":
		_set_button(parsed.label, false)
		_button_progress = parsed.fraction
		return
	_installing = false
	if parsed.kind == "available" or parsed.kind == "none":
		_available = null
		if parsed.kind == "available":
			_available = ReleaseParser.AvailableBuild.new()
			_available.build_number = parsed.build_number
		_set_button(parsed.label, _available != null)
		return
	if parsed.kind == "error":
		push_warning("Update failed: " + status)
	_set_button(parsed.label, parsed.kind == "needs_permission" or parsed.kind == "error")


func _notification(what: int) -> void:
	# Re-check when coming back to the app (for example after allowing installs).
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and not _installing:
		_check_for_update()


func _set_button(label: String, enabled: bool) -> void:
	_button_label = label
	_button_enabled = enabled
	_button_progress = -1.0


func _tapped(at: Vector2) -> void:
	if not _button_rect.has_point(at) or not _button_enabled:
		return
	if _available != null:
		_start_update(_available.apk_url)
	else:
		_check_for_update()


func _draw() -> void:
	var size := get_viewport_rect().size
	if _font == null:
		return
	_draw_background()
	var tiny := float(maxi(1, int(minf(size.x, size.y)) / 180))
	var glyph_h := float(_font.height)
	# Small, in the middle and up from the edge: the screen's corners are round.
	var fine := maxf(1.0, floorf(tiny / 2.0))
	var footer_top := floorf(size.y * 0.975 - glyph_h * fine)
	var wide := size.x > size.y
	var small := tiny if wide else maxf(1.0, floorf(size.x / 150.0))
	var row_h := (glyph_h + 6.0) * small
	var gap := (2.0 if wide else 3.0) * small
	# From the bottom up: the menu stands on the sand, so that the boat and the storm stay free.
	var rows := (1.0 if wide else _main_buttons().size() + 1.0) + (1.0 if _has_update_button() else 0.0)
	var y := floorf(footer_top - rows * (row_h + gap) - gap)
	if not wide:
		# Short menus stand halfway up the sand.
		y = floorf(minf(y, (y + size.y * SAND) / 2.0))

	# Update notes: over the menu on tall screens, on wide ones smaller in a column on the right, under the name.
	var note := maxf(1.0, floorf(tiny * 0.7)) if wide else tiny
	var note_line_h := (glyph_h + 3.0) * note
	var notes_left := floorf(size.x * 0.66) if wide else 0.0
	var notes := _note_lines(int(floorf((size.x - notes_left) * 0.9 / ((_font.width + 1) * note))))
	var notes_h := notes.size() * note_line_h
	_choice_rects.clear()
	_button_rect = Rect2()
	var notes_y := y - notes_h - 6.0 * note
	if wide:
		_draw_wide_rows(size, y, small, row_h)
	else:
		_draw_tall_rows(size, y, small, row_h)
	var notes_w := 0.0
	for line: Array in notes:
		notes_w = maxf(notes_w, PixelText.width(_font, str(line[0])) * note)
	var notes_x := floorf(notes_left + (size.x - notes_left - notes_w) / 2.0)
	if not notes.is_empty():
		var panel := Rect2(notes_x, notes_y, notes_w, notes_h).grow(4.0 * note)
		draw_rect(panel, Color(c_outline, 0.75))
	for line: Array in notes:
		PixelText.draw(self, _font, str(line[0]), Vector2(notes_x, notes_y), note, c_gold if bool(line[1]) else c_white)
		notes_y += note_line_h

	_draw_right_corner(size)
	_draw_text(_footer, Vector2(_centered(_footer, fine), footer_top), fine, c_white)


## One under the other, all as wide as each other.
func _draw_tall_rows(size: Vector2, top: float, unit: float, row_h: float) -> void:
	var y := top
	var w := (PixelText.width(_font, "CONTINUE") + 24.0) * unit
	for id: String in _main_buttons() + (["settings"] as Array[String]):
		if id == "settings" and _has_update_button():
			_draw_update_button(size.x / 2.0, y, unit, row_h)
			y += row_h + 3.0 * unit
		var rect := Rect2(floorf((size.x - w) / 2.0), y, w, row_h)
		_draw_box(rect, MAIN[id], unit, id == _main_buttons()[0])
		_choice_rects[id] = rect
		y += row_h + 3.0 * unit


## Side by side: there is little sand under a wide picture.
func _draw_wide_rows(size: Vector2, top: float, unit: float, row_h: float) -> void:
	var labels: Dictionary = {}
	for id: String in _main_buttons() + (["settings"] as Array[String]):
		labels[id] = MAIN[id]
	var y := _draw_button_row(top, unit, labels, _main_buttons()[0])
	if _has_update_button():
		_draw_update_button(size.x / 2.0, y, unit, row_h)


func _main_buttons() -> Array[String]:
	return ["new"] if _games.is_empty() else ["continue", "new"]


func _centered(text: String, unit: float) -> float:
	return floorf((get_viewport_rect().size.x - PixelText.width(_font, text) * unit) / 2.0)


## Text with a dark edge on a dark strip, to be read on sand, sea and foam.
func _draw_text(text: String, at: Vector2, unit: float, color: Color) -> void:
	draw_rect(Rect2(at, Vector2(PixelText.width(_font, text), _font.height) * unit).grow(2.0 * unit), Color(c_outline, 0.45))
	for off: Vector2 in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]:
		PixelText.draw(self, _font, text, at + off * unit, unit, c_outline)
	PixelText.draw(self, _font, text, at, unit, color)


## While a download shows a bar, as wide as the widest label so it doesn't jitter.
func _update_width(unit: float) -> float:
	var sizing_label := "DOWNLOADING 100%" if _button_progress >= 0.0 and _button_label.length() < 16 else _button_label
	return (PixelText.width(_font, sizing_label) + 8.0) * unit


## Around [param center_x], [param h] high, from [param y] on.
func _draw_update_button(center_x: float, y: float, small: float, h: float) -> void:
	var w := _update_width(small)
	var left := floorf(center_x - w / 2.0)
	_button_rect = Rect2(left, y, w, h)
	draw_rect(_button_rect, c_outline if _button_enabled else c_muted)
	var inner := Rect2(left + small, y + small, w - 2.0 * small, h - 2.0 * small)
	draw_rect(inner, c_gold if _button_enabled else c_background)
	var label_color := c_outline if _button_enabled else c_muted
	if _button_progress >= 0.0:
		draw_rect(Rect2(inner.position, Vector2(floorf(inner.size.x * _button_progress), inner.size.y)), c_shadow)
		label_color = c_white
	var label_x := floorf(left + (w - PixelText.width(_font, _button_label) * small) / 2.0)
	PixelText.draw(self, _font, _button_label, Vector2(label_x, y + 3.0 * small), small, label_color)


## The update's notes as [text, is_heading] lines wrapped to [param max_chars], newest build
## first, cut to MAX_NOTE_LINES. Empty while no update is offered. After moving in from the old app: about that instead.
func _note_lines(max_chars: int) -> Array[Array]:
	var lines: Array[Array] = []
	if not MoveIn.news.is_empty() and not _installing:
		for line: String in MoveIn.news:
			var parts := PixelText.wrap(line, max_chars - 2)
			for i: int in parts.size():
				lines.append([("- " if i == 0 else "  ") + parts[i], false])
		return lines
	# From Google Play the button alone says it.
	if _available == null or _installing or from_play:
		return lines
	# Whole changes only: stop at the first one that doesn't fit.
	var full := false
	for note: ReleaseParser.BuildNote in _available.notes:
		if note.changes.is_empty():
			continue
		if lines.size() + 2 > MAX_NOTE_LINES:
			break
		lines.append(["BUILD %d" % note.build_number, true])
		for change: String in note.changes:
			var parts := PixelText.wrap(change, max_chars - 2)
			if lines.size() + parts.size() > MAX_NOTE_LINES:
				full = true
				break
			for i: int in parts.size():
				lines.append([("- " if i == 0 else "  ") + parts[i], false])
		if full or lines.size() >= MAX_NOTE_LINES:
			break
	# Don't end on a heading with nothing under it.
	if not lines.is_empty() and bool(lines.back()[1]):
		lines.pop_back()
	return lines


## Top right and small: what's new. Clear of the notch and of the edge strips where taps don't count.
func _draw_right_corner(size: Vector2) -> void:
	if _whats_new.builds.is_empty():
		return
	var dp := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	var unit := float(maxi(1, int(minf(size.x, size.y)) / 270))
	var safe := DisplayServer.get_display_safe_area() if OS.has_feature("mobile") else Rect2i(Vector2i.ZERO, Vector2i(size))
	var end := Vector2(minf(size.x - 40.0 * dp, safe.end.x - 8.0 * dp), maxf(40.0 * dp, safe.position.y + 8.0 * dp))
	var label := "WHAT'S NEW" if _unread == 0 else "WHAT'S NEW (%d)" % _unread
	var box := Vector2(PixelText.width(_font, label) + 8.0, _font.height + 6.0) * unit
	var rect := Rect2(Vector2(end.x - box.x, end.y), box)
	_draw_box(rect, label, unit, _unread > 0)
	_choice_rects["news"] = rect.grow(6.0 * dp)


func _choose(key: String) -> void:
	match key:
		"continue":
			heroes_requested.emit()
		"new":
			new_game_requested.emit()
		"settings":
			settings_requested.emit()
		"news":
			whats_new_requested.emit(_settings.whats_new_seen)


## Unix seconds to local "YYYY-MM-DD HH:MM".
func _format_time(unix_seconds: int) -> String:
	var bias_minutes := int(Time.get_time_zone_from_system().get("bias", 0))
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_seconds + bias_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"])]
