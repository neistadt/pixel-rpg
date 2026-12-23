class_name RunsView
extends PixelScreen
## The list of recorded bot runs, to watch one in the real game and see whether the bot plays like
## a person. A development tool: the list and the runs come from this repo's GitHub release
## "bot-runs", which the balance workflow fills (docs/bot-runs.md).

signal back_requested
signal watch_requested(run: RunRecording)

const RELEASE_URL := "https://github.com/neistadt/pixel-rpg/releases/download/bot-runs/"
const LIST := "runs.json"
const TABS: Dictionary = {"journey": "JOURNEYS", "boss": "BOSS", "group": "GROUPS", "duel": "DUELS"}

## Dev screenshots: read the list from this file instead.
var list_override: String = ""
var _http: HTTPRequest
## Entries of runs.json, and the one being downloaded.
var _runs: Array[Dictionary] = []
var _loading: Dictionary = {}
var _message: String = "LOADING..."
var _tab: String = "journey"
var _page: int = 0


func _ready() -> void:
	super()
	_http = HTTPRequest.new()
	_http.body_size_limit = RunRecording.MOST_BYTES
	add_child(_http)
	_http.request_completed.connect(_on_answer)
	if list_override != "":
		_read_list(FileAccess.get_file_as_string(list_override))
	else:
		_fetch(LIST)


func _fetch(file: String) -> void:
	_http.cancel_request()
	_message = "LOADING..."
	var err := _http.request(RELEASE_URL + file, PackedStringArray(["User-Agent: pixel-rpg-updater"]))
	if err != OK:
		_failed("E%d" % err)


func _failed(why: String) -> void:
	_message = "FAILED (%s)" % why
	_loading = {}


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if code == 404 and _loading.is_empty():
			_message = "NO RUNS YET"
		else:
			_failed("HTTP %d" % code if result == HTTPRequest.RESULT_SUCCESS else "R%d" % result)
		return
	if _loading.is_empty():
		_read_list(body.get_string_from_utf8())
		return
	var run := RunRecording.from_bytes(body)
	if run == null:
		_failed("CAN'T READ IT")
		return
	watch_requested.emit(run)


func _read_list(text: String) -> void:
	var d: Dictionary = PixelAssets.parse_json(text)
	if int(d.get("format", 0)) != RunRecording.FORMAT:
		_message = "MADE FOR ANOTHER BUILD" if d.has("format") else "NO RUNS YET"
		return
	_runs.assign(d.get("runs", []))
	_message = "" if not _runs.is_empty() else "NO RUNS YET"


## "AVERAGE BOT, SWORD: BOSS BEATEN, 1 DEATH, 13:12"
static func line(info: Dictionary) -> String:
	var parts: Array[String] = [str(info.get("result", ""))]
	var foes := str(info.get("foes", ""))
	if foes != "":
		parts.insert(0, foes.replace(" ", " + ").replace("_", " "))
	var deaths := int(info.get("deaths", 0))
	if str(info.get("kind", "")) == BotRun.JOURNEY and deaths > 0:
		parts.append("%d death%s" % [deaths, "" if deaths == 1 else "s"])
	parts.append(ReplayBar.clock(float(info.get("seconds", 0.0))))
	return ("%s bot, %s: %s" % [info.get("skill", ""), ReplayBar.style_name(str(info.get("style", ""))), ", ".join(parts)]).to_upper()


func _shown() -> Array[Dictionary]:
	return _runs.filter(func(r: Dictionary) -> bool: return str(r.get("kind", "")) == _tab)


func _choose(key: String) -> void:
	if key == "back":
		back_requested.emit()
	elif key == "more":
		_page += 1
	elif key.begins_with("tab:"):
		_tab = key.trim_prefix("tab:")
		_page = 0
	elif key.begins_with("run:") and _loading.is_empty():
		_loading = _shown()[int(key.trim_prefix("run:"))]
		_fetch(str(_loading.get("file", "")).uri_encode())


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	var widest := {}
	for id: String in TABS:
		widest["tab:" + id] = TABS[id]
	var unit := maxf(1.0, floorf(minf(size.x * 0.88 / _row_units(widest), size.y / 130.0)))
	var small := maxf(1.0, floorf(unit * 0.75))
	var row_h := (_font.height + 8.0) * unit
	var y := maxf(size.y * 0.06, 12.0 * unit)
	var title := "BOT RUNS"
	PixelText.draw(self, _font, title, Vector2(floorf((size.x - PixelText.width(_font, title) * unit) / 2.0), y), unit, c_gold)
	y += row_h
	_choice_rects.clear()
	y = _draw_button_row(y, unit, widest, "tab:" + _tab) + 2.0 * unit
	var list := _shown()
	var bottom := size.y - row_h - maxf(size.y * 0.05, 8.0 * unit)
	var line_h := row_h * 0.95
	var room := maxi(1, int((bottom - y) / line_h))
	var pages := maxi(1, ceili(float(list.size()) / room))
	_page = posmod(_page, pages)
	if _message != "":
		PixelText.draw(self, _font, _message, Vector2(floorf((size.x - PixelText.width(_font, _message) * unit) / 2.0), floorf((y + bottom) / 2.0)), unit, c_white)
	else:
		# All in letters small enough for the longest.
		var fit := small
		for r: Dictionary in list:
			fit = clampf(floorf(size.x * 0.88 / (PixelText.width(_font, line(r)) + 8.0)), 1.0, fit)
		for i: int in range(_page * room, mini(list.size(), (_page + 1) * room)):
			var text := line(list[i])
			var w := size.x * 0.9
			var rect := Rect2(floorf((size.x - w) / 2.0), y, w, line_h - 2.0 * unit)
			draw_rect(rect, c_outline)
			PixelText.draw(self, _font, text, Vector2(rect.position.x + 4.0 * fit, floorf(rect.get_center().y - _font.height * fit / 2.0)), fit, c_gold if list[i] == _loading else c_white)
			_choice_rects["run:%d" % i] = rect
			y += line_h
	var last := {"back": "BACK"}
	if pages > 1:
		last["more"] = "MORE %d/%d" % [_page + 1, pages]
	_draw_button_row(bottom, unit, last, "")
