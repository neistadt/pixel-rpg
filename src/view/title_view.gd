class_name TitleView
extends Node2D
## Title screen drawn from pixel data: the rolled hero, title, blinking prompt, a dev update
## button and the build number/time. Pick MALE/FEMALE and a race, REROLL the rolled
## features, and tap anywhere else to start. Once a world was played: CONTINUE (where the
## hero left off; OTHER picks an older game), NEW WORLD or REPLAY (the last seed again from the
## start), and COPY puts the seed on the clipboard for bug reports.
## When an update is offered, the notes of every build since the installed one show under
## the button (CI writes them from the merged PR titles into latest.json).
## On the phone the top left corner copies a report of how the app last ended (see
## [AppCrashReport]); it turns gold after a crash that wasn't copied yet.

## With the game to continue, or null for a new one.
signal start_requested(game: SavedGame)

## A small file CI rewrites on every main build. Plain release downloads are not rate
## limited, unlike the GitHub API (60 requests an hour per IP without a token).
const MANIFEST_URL := "https://github.com/neistadt/pixel-rpg/releases/download/latest-build/latest.json"
const UPDATER := "PixelUpdater"
## Most note lines shown under the update button (older builds are cut first).
const MAX_NOTE_LINES := 9

## Dev screenshots: read this latest.json file instead of downloading it, and pretend to be
## this build (-1 keeps build_info.json's number).
var manifest_override: String = ""
var build_override: int = -1
## Dev screenshots: read the app report from this JSON file (see AppReport.kt).
var report_override: String = ""

var c_background := Color.html("#29366f")
var c_gold := Color.html("#ffcd75")
var c_shadow := Color.html("#b13e53")
var c_white := Color.html("#f4f4f4")
var c_outline := Color.html("#1a1c2c")
var c_muted := Color.html("#566c86")

var _font: PixelAssets.PixelFont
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
var _settings: Stores.Settings
var _creation: PaperDoll.Creation
var _hero: HeroSprites
## "sex:<id>", "race:<id>" or "reroll" -> tap area.
var _choice_rects: Dictionary = {}
## Only real taps count, so the system's edge swipes (home, app switcher, back) don't start
## the game or press buttons when they lift.
var _taps := TouchControls.TapFilter.new(16.0)
## NEW WORLD / REPLAY choices, and until when (msec) COPY shows it copied.
var _worlds: Dictionary = {}
var _copied_until: int = 0
## Games that can be continued, last played first; the one shown; and whether a tap continues it.
var _games: Array[SavedGame] = []
var _game: int = 0
var _continue: bool = false
## How the app last ended (null off the phone), and until when (msec) it shows as copied.
var _report: AppCrashReport = null
var _report_copied_until: int = 0
## Hero frame size in art pixels (from assets/characters/parts.json).
var _hero_size: Vector2 = Vector2(24.0, 24.0)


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
	_games = SavedGame.all()
	_continue = not _games.is_empty()
	_rebuild_hero()
	for id: String in ["new", "same"]:
		var c := PaperDoll.Choice.new()
		c.id = id
		c.label = "NEW WORLD" if id == "new" else "REPLAY"
		_worlds[id] = c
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
	get_viewport().size_changed.connect(queue_redraw)


func _process(_delta: float) -> void:
	queue_redraw()


func _load_report() -> void:
	if report_override != "":
		_report = AppCrashReport.parse(PixelAssets.read_text(report_override))
	elif Engine.has_singleton(UPDATER):
		_report = AppCrashReport.parse(str(Engine.get_singleton(UPDATER).call("appReport")))


## Puts the report on the clipboard, to paste in a chat.
func _copy_report() -> void:
	var trace_of := func(index: int) -> PackedByteArray:
		if not Engine.has_singleton(UPDATER):
			return PackedByteArray()
		var bytes: Variant = Engine.get_singleton(UPDATER).call("exitTrace", index)
		return bytes if bytes is PackedByteArray else PackedByteArray()
	DisplayServer.clipboard_set(_report.text(_build_number, trace_of))
	_settings.crash_seen = maxi(_settings.crash_seen, _report.latest_crash())
	_settings.save()
	_report_copied_until = Time.get_ticks_msec() + 1500


func _check_for_update() -> void:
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


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch):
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
	if _button_rect.has_point(touch.position):
		if not _button_enabled:
			return
		if _available != null:
			_start_update(_available.apk_url)
		else:
			_check_for_update()
	else:
		start_requested.emit(_games[_game] if _continue else null)


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	var title := "PIXEL RPG"
	var subtitle := "TAP TO CONTINUE" if _continue else "TAP TO START"
	var glyph_h := float(_font.height)
	var tiny := float(maxi(1, int(minf(size.x, size.y)) / 180))
	var footer_top := size.y - (glyph_h + 3.0) * tiny

	var title_units := float(PixelText.width(_font, title))
	var by_width := floorf(size.x * 0.8 / title_units)
	# As many rows as there can be, so nothing changes size or place between the choices.
	var rows := 3.0 + (2.0 if _settings.world_seed > 0 or not _games.is_empty() else 0.0) + (1.0 if not _games.is_empty() else 0.0)
	var units := _hero_size.y + 10.0 + 2.0 * glyph_h + (rows + 1.0) * (glyph_h + 8.0) / 2.0
	var by_height := floorf(footer_top / units)
	var big := maxf(1.0, minf(by_width, by_height))
	var small := maxf(1.0, floorf(big / 2.0))
	var pad_x := 4.0 * small
	var pad_y := 3.0 * small
	var row_h := glyph_h * small + 2.0 * pad_y
	var stack := (_hero_size.y + 2.0 + glyph_h + 4.0 + 4.0) * big + glyph_h * small + row_h + rows * (row_h + 2.0 * small)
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
	if _settings.world_seed > 0 or not _games.is_empty():
		y = _draw_choice_row(y, small, "world", _worlds, "" if _continue else "same" if _settings.same_world else "new")
	# A game that goes on has its hero already.
	if _creation != null and not _continue:
		y = _draw_choice_row(y, small, "sex", _creation.sexes, _settings.sex)
		y = _draw_choice_row(y, small, "race", _creation.races, _settings.race)
		var reroll_w := (PixelText.width(_font, "REROLL") + 8.0) * small
		var reroll := Rect2(floorf((size.x - reroll_w) / 2.0), y, reroll_w, row_h)
		_draw_box(reroll, "REROLL", small, false)
		_choice_rects["reroll"] = reroll
		y += row_h + 2.0 * small
	if _shown_seed() > 0:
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

	var footer_x := floorf((size.x - PixelText.width(_font, _footer) * tiny) / 2.0)
	PixelText.draw(self, _font, _footer, Vector2(footer_x, footer_top), tiny, c_muted)


## The update's notes as [text, is_heading] lines wrapped to [param max_chars], newest build
## first, cut to MAX_NOTE_LINES. Empty while no update is offered.
func _note_lines(max_chars: int) -> Array[Array]:
	var lines: Array[Array] = []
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
	var crashed := _report.latest_crash() > _settings.crash_seen
	var label := "CRASHED - COPY REPORT" if crashed else "APP REPORT"
	if Time.get_ticks_msec() < _report_copied_until:
		label = "COPIED"
	var safe := DisplayServer.get_display_safe_area().position if OS.has_feature("mobile") else Vector2i.ZERO
	var at := Vector2(maxf(40.0 * dp, safe.x + 8.0 * dp), maxf(40.0 * dp, safe.y + 8.0 * dp))
	var rect := Rect2(at, Vector2(PixelText.width(_font, label) + 8.0, float(_font.height) + 6.0) * unit)
	_draw_box(rect, label, unit, crashed)
	_choice_rects["report"] = rect.grow(6.0 * dp)


func _rebuild_hero() -> void:
	var look: Dictionary = _games[_game].look if _continue else {}
	_hero = HeroSprites.new(HeroSprites.roll(str(look.get("sex", _settings.sex)), str(look.get("race", _settings.race)), int(look.get("seed", _settings.look_seed))))
	if _hero.width > 0:
		_hero_size = Vector2(_hero.width, _hero.height)


## The seed of the world a tap goes on with, or of the last one played.
func _shown_seed() -> int:
	return _games[_game].world_seed if _continue else _settings.world_seed


func _choose(key: String) -> void:
	if key == "continue":
		start_requested.emit(_games[_game])
		return
	if key == "other":
		_game = (_game + 1) % _games.size() if _continue else _game
		_continue = true
		_rebuild_hero()
		return
	if key == "copy":
		DisplayServer.clipboard_set(str(_shown_seed()))
		_copied_until = Time.get_ticks_msec() + 1500
		return
	if key == "report":
		_copy_report()
		return
	if key.begins_with("world:"):
		_settings.same_world = key == "world:same"
		_settings.save()
		_continue = false
		_rebuild_hero()
		return
	if key == "reroll":
		_settings.look_seed = randi()
	elif key.begins_with("sex:"):
		_settings.sex = key.trim_prefix("sex:")
	elif key.begins_with("race:"):
		_settings.race = key.trim_prefix("race:")
	_settings.save()
	_rebuild_hero()


## The rolled hero walking in place, turning through its directions.
func _draw_hero_preview(top: float, unit: float) -> void:
	if _hero == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var turns: Array[String] = ["down", "side", "up", "side"]
	var turn := int(t / 1.5) % turns.size()
	var tex := _hero.texture(turns[turn], PaperDoll.walk_frame(true, t))
	if tex == null:
		return
	var w := _hero_size.x * unit
	var rect := Rect2(floorf((get_viewport_rect().size.x - w) / 2.0), top, w, _hero_size.y * unit)
	if turn == 3:
		# Mirror around the hero's own center line, so facing left stays centered.
		var mid := rect.position.x + w / 2.0
		draw_set_transform(Vector2(2.0 * mid, 0.0), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect(tex, rect, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_texture_rect(tex, rect, false)


## CONTINUE, which goes on right away, and OTHER to look through the games when there are more.
func _draw_continue_row(top: float, unit: float) -> float:
	var label := "CONTINUE" if _games.size() == 1 else "CONTINUE %d/%d" % [_game + 1, _games.size()]
	var h := (float(_font.height) + 6.0) * unit
	var gap := 4.0 * unit
	var w := (PixelText.width(_font, label) + 8.0) * unit
	var other_w := (PixelText.width(_font, "OTHER") + 8.0) * unit if _games.size() > 1 else -gap
	var x := floorf((get_viewport_rect().size.x - w - gap - other_w) / 2.0)
	var box := Rect2(x, top, w, h)
	_draw_box(box, label, unit, _continue)
	_choice_rects["continue"] = box
	if _games.size() > 1:
		var other := Rect2(x + w + gap, top, other_w, h)
		_draw_box(other, "OTHER", unit, false)
		_choice_rects["other"] = other
	return top + h + 2.0 * unit


## A centered row of toggle boxes; the picked one is gold. Returns the next row's top.
func _draw_choice_row(top: float, unit: float, kind: String, choices: Dictionary, picked: String) -> float:
	var gap := 4.0 * unit
	var widths: Array[float] = []
	var total := -gap
	for id: String in choices.keys():
		var choice: PaperDoll.Choice = choices[id]
		var w := (PixelText.width(_font, choice.label) + 8.0) * unit
		widths.append(w)
		total += w + gap
	var x := floorf((get_viewport_rect().size.x - total) / 2.0)
	var h := (float(_font.height) + 6.0) * unit
	var i := 0
	for id: String in choices.keys():
		var choice: PaperDoll.Choice = choices[id]
		var rect := Rect2(x, top, widths[i], h)
		_draw_box(rect, choice.label, unit, id == picked)
		_choice_rects["%s:%s" % [kind, id]] = rect
		x += widths[i] + gap
		i += 1
	return top + h + 2.0 * unit


func _draw_box(rect: Rect2, label: String, unit: float, picked: bool) -> void:
	draw_rect(rect, c_gold if picked else c_muted)
	draw_rect(rect.grow(-unit), c_gold if picked else c_background)
	var tx := floorf(rect.position.x + (rect.size.x - PixelText.width(_font, label) * unit) / 2.0)
	PixelText.draw(self, _font, label, Vector2(tx, rect.position.y + 3.0 * unit), unit, c_outline if picked else c_white)


## Unix seconds to local "YYYY-MM-DD HH:MM".
func _format_time(unix_seconds: int) -> String:
	var bias_minutes := int(Time.get_time_zone_from_system().get("bias", 0))
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_seconds + bias_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"])]
