class_name TitleView
extends PixelScreen
## Title screen drawn from pixel data: title, the hero, blinking prompt, a dev update button
## and the build number/time. NEW GAME and REPLAY (the shown seed again from the start) go on
## to [HeroView] to make the hero. Once a game was played: CONTINUE, or a tap anywhere else,
## goes straight back to where the last hero left off; HEROES shows all of them ([HeroesView]); COPY puts the
## seed on the clipboard for bug reports.
## When an update is offered, the notes of every build since the installed one show under
## the button (CI writes them from the merged PR titles into latest.json).
## On the phone the top left corner copies a report of how the app last ended (see
## [AppCrashReport]); it turns gold after a crash that wasn't copied yet, and sends it if the player signed in ([BugReporter]).

signal continue_requested(game: SavedGame)
signal heroes_requested
## The hero step comes next. Whether it is a REPLAY is in [member Stores.Settings.same_world].
signal new_game_requested
## The recorded bot runs ([RunsView]).
signal runs_requested

## A small file CI rewrites on every main build. Plain release downloads are not rate
## limited, unlike the GitHub API (60 requests an hour per IP without a token).
const MANIFEST_URL := "https://github.com/neistadt/pixel-rpg/releases/download/latest-build/latest.json"
## The same for the game's new app. The game gets another package name, which Android takes for another app: once this
## file is there, the button installs that one, and it fetches the saved games from here (SavesProvider.kt).
const NEW_APP_URL := "https://github.com/neistadt/pixel-rpg/releases/download/latest-build/new-app.json"
const MOVING: Array[String] = ["The game has a new app.", "Your saved games come along.", "After that you can remove this one."]
const UPDATER := "PixelUpdater"
## Most note lines shown under the update button (older builds are cut first).
const MAX_NOTE_LINES := 9
## Font pixels for the line that says who goes on.
const WHO := 11.0

## Dev screenshots: read this latest.json file instead of downloading it, and pretend to be
## this build (-1 keeps build_info.json's number).
var manifest_override: String = ""
var build_override: int = -1
## Dev screenshots: read the app report from this JSON file (see AppReport.kt).
var report_override: String = ""

var _build_number: int = 0
var _footer: String = ""
var _button_label: String = "CHECKING..."
var _button_enabled: bool = false
## Download progress 0..1 drawn as a fill inside the button; -1 hides it.
var _button_progress: float = -1.0
var _button_rect: Rect2 = Rect2()
var _available: ReleaseParser.AvailableBuild = null
var _http: HTTPRequest
## Whether the answer awaited is about the new app.
var _asking_new_app: bool = false
var _updater_connected: bool = false
var _installing: bool = false
## Until when (msec) COPY shows it copied.
var _copied_until: int = 0
## Games that can be continued, last played first: that one is shown.
var _games: Array[SavedGame] = []
## How the app last ended (null off the phone), and until when (msec) it shows as copied.
var _report: AppCrashReport = null
var _report_copied_until: int = 0
## Nothing was written of its newest crash that could be sent ([CrashReport]).
var _is_news: bool = false


func _ready() -> void:
	super()
	_games = SavedGame.all()
	_show_hero()
	var info: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json"))
	_build_number = int(info.get("build", 0)) if build_override < 0 else build_override
	_footer = "BUILD %d - %s" % [_build_number, _format_time(int(info.get("time", 0)))] if _build_number > 0 else "DEV BUILD"
	_load_report()
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_releases)
	if manifest_override.is_empty():
		_check_for_update()
	else:
		_apply_manifest(PixelAssets.read_text(manifest_override))


func _load_report() -> void:
	if report_override != "":
		_report = AppCrashReport.parse(PixelAssets.read_text(report_override))
	else:
		_report = AppCrashReport.from_phone()
	_is_news = _report != null and CrashReport.is_new(_report)


## Is there a crash that can be sent from here ([BugReporter])?
func _has_crash() -> bool:
	var bugs := get_tree().get_first_node_in_group(BugReporter.GROUP) as BugReporter
	return bugs != null and bugs.has_crash()


## Puts the report on the clipboard, to paste in a chat.
func _copy_report() -> void:
	DisplayServer.clipboard_set(_report.text(_build_number, AppCrashReport.phone_trace))
	_settings.crash_seen = maxi(_settings.crash_seen, _report.latest_crash())
	_settings.save()
	_report_copied_until = Time.get_ticks_msec() + 1500


func _check_for_update() -> void:
	_set_button("CHECKING...", false)
	_ask(true)


func _ask(new_app: bool) -> void:
	_asking_new_app = new_app
	_http.cancel_request()
	var err := _http.request(NEW_APP_URL if new_app else MANIFEST_URL, PackedStringArray(["User-Agent: pixel-rpg-updater"]))
	if err != OK:
		_set_button("CHECK FAILED (E%d) - RETRY" % err, true)


func _on_releases(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _asking_new_app and result == HTTPRequest.RESULT_SUCCESS and code == 404:
		_ask(false)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_available = null
		# Show why, so a phone screenshot is enough to diagnose it.
		var reason := "HTTP %d" % code if result == HTTPRequest.RESULT_SUCCESS else "R%d" % result
		_set_button("CHECK FAILED (%s) - RETRY" % reason, true)
		return
	_apply_manifest(body.get_string_from_utf8())


func _apply_manifest(text: String) -> void:
	var latest := ReleaseParser.from_manifest(text, _build_number)
	if latest != null and latest.package != "":
		_available = latest
		_set_button("GET " + latest.app_name, true)
	elif latest != null and latest.build_number > _build_number:
		_available = latest
		_set_button("UPDATE TO BUILD %d" % latest.build_number, true)
	else:
		_available = null
		_set_button("UP TO DATE", false)


## Goes to the new app if it is installed already.
func _open_new_app() -> bool:
	return _available.package != "" and Engine.has_singleton(UPDATER) and bool(Engine.get_singleton(UPDATER).call("openApp", _available.package))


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
	var parsed := UpdateStatus.parse(status)
	if parsed.kind == "downloading" or parsed.kind == "installing":
		_set_button(parsed.label, false)
		_button_progress = parsed.fraction
		return
	_installing = false
	if parsed.kind == "installed" and _available != null:
		_set_button("OPEN " + _available.app_name, true)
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
	if _button_rect.has_point(at):
		if not _button_enabled:
			return
		if _available != null:
			if not _open_new_app():
				_start_update(_available.apk_url)
		else:
			_check_for_update()
	else:
		_choose("new" if _games.is_empty() else "continue")


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	var title := "PIXEL RPG"
	var subtitle := "TAP TO START" if _games.is_empty() else "TAP TO CONTINUE"
	var glyph_h := float(_font.height)
	var tiny := float(maxi(1, int(minf(size.x, size.y)) / 180))
	var footer_top := size.y - (glyph_h + 3.0) * tiny

	var title_units := float(PixelText.width(_font, title))
	var by_width := floorf(size.x * 0.8 / title_units)
	# CONTINUE; NEW GAME and the seed. Before the first game there is only the prompt.
	var rows := (2.0 if _shown_seed() > 0 else 0.0) + (0.0 if _games.is_empty() else 1.0)
	var who_h := 0.0 if _games.is_empty() else WHO
	var units := _hero_size.y + 10.0 + 2.0 * glyph_h + (rows + 1.0) * (glyph_h + 8.0) / 2.0 + who_h / 2.0
	var by_height := floorf(footer_top / units)
	var big := maxf(1.0, minf(by_width, by_height))
	var small := maxf(1.0, floorf(big / 2.0))
	var pad_x := 4.0 * small
	var pad_y := 3.0 * small
	var row_h := glyph_h * small + 2.0 * pad_y
	var stack := (_hero_size.y + 2.0 + glyph_h + 4.0 + 4.0) * big + glyph_h * small + row_h + rows * (row_h + 2.0 * small) + who_h * small
	# Update notes at footer size: under the button on tall screens, in a column on the right
	# on wide ones (the stack already fills their height). As many lines as fit.
	var wide := size.x > size.y
	var note_line_h := (glyph_h + 3.0) * tiny
	var notes_left := floorf(size.x * 0.66) if wide else 0.0
	var note_chars := int(floorf((size.x - notes_left) * 0.9 / ((_font.width + 1) * tiny)))
	var notes := _note_lines(note_chars)
	var room_h := footer_top - 2.0 * small if wide else footer_top - stack - 3.0 * small
	var room := int(floorf(room_h / note_line_h))
	if notes.size() > room:
		notes = notes.slice(0, maxi(0, room))
	var notes_h := notes.size() * note_line_h
	var below_h := 0.0 if wide or notes.is_empty() else 3.0 * small + notes_h
	var y := maxf(0.0, floorf((footer_top - stack - below_h) / 2.0))

	_draw_hero_preview(y, big)
	y += (_hero_size.y + 2.0) * big

	var title_x := floorf((size.x - title_units * big) / 2.0)
	PixelText.draw(self, _font, title, Vector2(title_x + big, y + big), big, c_shadow)
	PixelText.draw(self, _font, title, Vector2(title_x, y), big, c_gold)
	y += (glyph_h + 4.0) * big

	_choice_rects.clear()
	if not _games.is_empty():
		y = _draw_continue_row(y, small)
	if _shown_seed() > 0:
		y = _draw_button_row(y, small, {"new": "NEW GAME", "replay": "REPLAY"}, "new" if _games.is_empty() else "")
		var copy_label := "COPIED" if Time.get_ticks_msec() < _copied_until else "COPY"
		var seed_label := "SEED %d" % _shown_seed()
		var seed_w := PixelText.width(_font, seed_label) * small
		var copy_w := (PixelText.width(_font, "COPIED") + 8.0) * small
		var seed_x := floorf((size.x - seed_w - 4.0 * small - copy_w) / 2.0)
		PixelText.draw(self, _font, seed_label, Vector2(seed_x, y + 3.0 * small), small, c_white)
		var copy := Rect2(seed_x + seed_w + 4.0 * small, y, copy_w, row_h)
		_draw_box(copy, copy_label, small, false)
		_choice_rects["copy"] = copy
		y += row_h + 2.0 * small
	y += 2.0 * big

	if int(Time.get_ticks_msec() / 600) % 2 == 0:
		var sub_x := floorf((size.x - PixelText.width(_font, subtitle) * small) / 2.0)
		PixelText.draw(self, _font, subtitle, Vector2(sub_x, y), small, c_white)
	y += glyph_h * small + 4.0 * big

	# While a download shows a bar, size the button for the widest label so it doesn't jitter.
	var sizing_label := "DOWNLOADING 100%" if _button_progress >= 0.0 and _button_label.length() < 16 else _button_label
	var label_w := PixelText.width(_font, sizing_label) * small
	var w := label_w + 2.0 * pad_x
	var h := glyph_h * small + 2.0 * pad_y
	var left := floorf((size.x - w) / 2.0)
	_button_rect = Rect2(left, y, w, h)
	draw_rect(_button_rect, c_outline if _button_enabled else c_muted)
	var inner := Rect2(left + small, y + small, w - 2.0 * small, h - 2.0 * small)
	draw_rect(inner, c_gold if _button_enabled else c_background)
	var label_color := c_outline if _button_enabled else c_muted
	if _button_progress >= 0.0:
		draw_rect(Rect2(inner.position, Vector2(floorf(inner.size.x * _button_progress), inner.size.y)), c_shadow)
		label_color = c_white
	var label_x := floorf(left + (w - PixelText.width(_font, _button_label) * small) / 2.0)
	PixelText.draw(self, _font, _button_label, Vector2(label_x, y + pad_y), small, label_color)
	var notes_w := 0.0
	for line: Array in notes:
		notes_w = maxf(notes_w, PixelText.width(_font, str(line[0])) * tiny)
	var notes_x := floorf(notes_left + (size.x - notes_left - notes_w) / 2.0)
	var notes_y := floorf((footer_top - notes_h) / 2.0) if wide else y + h + 3.0 * small
	for line: Array in notes:
		# The stack estimate can run short: never draw over the footer.
		if notes_y + note_line_h > footer_top:
			break
		PixelText.draw(self, _font, str(line[0]), Vector2(notes_x, notes_y), tiny, c_gold if bool(line[1]) else c_white)
		notes_y += note_line_h

	if _report != null:
		_draw_report_button(size)

	_draw_runs_button(size)

	var footer_x := floorf((size.x - PixelText.width(_font, _footer) * tiny) / 2.0)
	PixelText.draw(self, _font, _footer, Vector2(footer_x, footer_top), tiny, c_muted)


## The update's notes as [text, is_heading] lines wrapped to [param max_chars], newest build
## first, cut to MAX_NOTE_LINES. Empty while no update is offered. While the game moves to its new app: about that instead.
func _note_lines(max_chars: int) -> Array[Array]:
	var lines: Array[Array] = []
	var moving := MOVING if _available != null and _available.package != "" else MoveIn.news
	if not moving.is_empty() and not _installing:
		for line: String in moving:
			var parts := PixelText.wrap(line, max_chars - 2)
			for i: int in parts.size():
				lines.append([("- " if i == 0 else "  ") + parts[i], false])
		return lines
	if _available == null or _installing:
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


## Top left, clear of the notch and of the edge strips where taps don't count.
func _draw_report_button(size: Vector2) -> void:
	var dp := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	var unit := float(maxi(1, int(minf(size.x, size.y)) / 270))
	var crashed := _is_news and _report.latest_crash() > _settings.crash_seen
	var label := "CRASHED - COPY REPORT" if crashed else "APP REPORT"
	if _has_crash():
		crashed = true
		label = "CRASHED - SEND REPORT"
	if Time.get_ticks_msec() < _report_copied_until:
		label = "COPIED"
	var safe := DisplayServer.get_display_safe_area().position if OS.has_feature("mobile") else Vector2i.ZERO
	var at := Vector2(maxf(40.0 * dp, safe.x + 8.0 * dp), maxf(40.0 * dp, safe.y + 8.0 * dp))
	var rect := Rect2(at, Vector2(PixelText.width(_font, label) + 8.0, float(_font.height) + 6.0) * unit)
	_draw_box(rect, label, unit, crashed)
	_choice_rects["report"] = rect.grow(6.0 * dp)


## Top right, as small as the app report: the bots' recorded runs.
func _draw_runs_button(size: Vector2) -> void:
	var dp := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	var unit := float(maxi(1, int(minf(size.x, size.y)) / 270))
	var safe := DisplayServer.get_display_safe_area() if OS.has_feature("mobile") else Rect2i(Vector2i.ZERO, Vector2i(size))
	var w := (PixelText.width(_font, "BOT RUNS") + 8.0) * unit
	var at := Vector2(minf(size.x - 40.0 * dp, safe.end.x - 8.0 * dp) - w, maxf(40.0 * dp, safe.position.y + 8.0 * dp))
	var rect := Rect2(at, Vector2(w, (float(_font.height) + 6.0) * unit))
	_draw_box(rect, "BOT RUNS", unit, false)
	_choice_rects["runs"] = rect.grow(6.0 * dp)


## The hero of the game CONTINUE goes on with, or the last one made.
func _show_hero() -> void:
	var look: Dictionary = {} if _games.is_empty() else _games[0].look
	_roll_hero(str(look.get("sex", _settings.sex)), str(look.get("race", _settings.race)), int(look.get("seed", _settings.look_seed)))


## The seed of the game shown, or of the last world played (0 = none yet).
func _shown_seed() -> int:
	return _settings.world_seed if _games.is_empty() else _games[0].world_seed


func _choose(key: String) -> void:
	match key:
		"continue":
			continue_requested.emit(_games[0])
		"heroes":
			heroes_requested.emit()
		"new", "replay":
			_settings.same_world = key == "replay"
			if _settings.same_world:
				_settings.world_seed = _shown_seed()
				_settings.world_folder = "" if _games.is_empty() else _games[0].folder
			_settings.save()
			new_game_requested.emit()
		"copy":
			DisplayServer.clipboard_set(str(_shown_seed()))
			_copied_until = Time.get_ticks_msec() + 1500
		"runs":
			runs_requested.emit()
		"report":
			if _has_crash():
				(get_tree().get_first_node_in_group(BugReporter.GROUP) as BugReporter).ask_about_crash()
			else:
				_copy_report()


## Who goes on, CONTINUE, which does so right away, and HEROES to see them all.
func _draw_continue_row(top: float, unit: float) -> float:
	var who := HeroesView.about(_games[0])
	if _games[0].hero_name() != "":
		who = "%s, %s" % [_games[0].hero_name(), who]
	PixelText.draw(self, _font, who, Vector2(floorf((get_viewport_rect().size.x - PixelText.width(_font, who) * unit) / 2.0), top), unit, c_white)
	return _draw_button_row(top + WHO * unit, unit, {"continue": "CONTINUE", "heroes": "HEROES"}, "continue")


## Unix seconds to local "YYYY-MM-DD HH:MM".
func _format_time(unix_seconds: int) -> String:
	var bias_minutes := int(Time.get_time_zone_from_system().get("bias", 0))
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_seconds + bias_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"])]
