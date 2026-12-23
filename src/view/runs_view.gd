class_name RunsView
extends PixelScreen
## The list of recorded bot runs, to watch one in the real game and see whether the bot plays like
## a person. A development tool: the list and the runs come from this repo's GitHub release
## "bot-runs", which the balance workflow fills (docs/bot-runs.md). While a batch is being played, its
## finished runs are on the list too, with how far it is ([LiveBatch]). WATCH LIVE needs none of that:
## a bot plays a new game on this device ([LiveBot]).

signal back_requested
signal watch_requested(run: RunRecording)
signal live_requested(bot: LiveBot)

const RELEASE := "bot-runs"
const LIST := "runs.json"
const LIVE := "live"
const TABS: Dictionary = {LIVE: "WATCH LIVE", "journey": "JOURNEYS", "boss": "BOSS", "group": "GROUPS", "duel": "DUELS"}

## Dev screenshots: read the list from this file instead.
var list_override: String = ""
var live_override: String = ""
var _http: HTTPRequest
## Entries of runs.json, and the one being downloaded.
var _runs: Array[Dictionary] = []
var _live: LiveBatch
## The bots that can play live.
var _bots: BotSkill.Book
var _live_choices: Array[Dictionary] = []
## The runs on the screen, as last drawn.
var _rows: Array[Dictionary] = []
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
	_bots = BotSkill.parse(PixelAssets.read_text("res://assets/content/bots.json"))
	for skill: BotSkill in _bots.skills:
		for style: BotSkill.Style in _bots.styles:
			_live_choices.append({"kind": LIVE, "skill": skill.id, "style": style.id})
	_live = LiveBatch.new()
	# Its last runs are in the list now.
	_live.over.connect(func() -> void:
		if _loading.is_empty():
			_fetch(LIST)
	)
	if list_override != "":
		_read_list(FileAccess.get_file_as_string(list_override))
		_live.show_file(live_override)
	else:
		_fetch(LIST)
		add_child(_live)


static func url(release: String, file: String) -> String:
	return "https://github.com/neistadt/pixel-rpg/releases/download/%s/%s" % [release, file]


func _fetch(file: String, release: String = RELEASE) -> void:
	_http.cancel_request()
	_message = "LOADING..."
	var err := _http.request(url(release, file), PackedStringArray(["User-Agent: pixel-rpg-updater"]))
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
	if str(info.get("kind", "")) == LIVE:
		return ("%s bot, %s" % [info.get("skill", ""), ReplayBar.style_name(str(info.get("style", "")))]).to_upper()
	var parts: Array[String] = [str(info.get("result", ""))]
	var foes := str(info.get("foes", ""))
	if foes != "":
		parts.insert(0, foes.replace(" ", " + ").replace("_", " "))
	var deaths := int(info.get("deaths", 0))
	if str(info.get("kind", "")) == BotRun.JOURNEY and deaths > 0:
		parts.append("%d death%s" % [deaths, "" if deaths == 1 else "s"])
	parts.append(ReplayBar.clock(float(info.get("seconds", 0.0))))
	return ("%s%s bot, %s: %s" % ["new: " if info.has("release") else "", info.get("skill", ""), ReplayBar.style_name(str(info.get("style", ""))), ", ".join(parts)]).to_upper()


## A bot for a new game of its own.
func live_bot(skill: String, style: String) -> LiveBot:
	return LiveBot.new(_bots.skill(skill), _bots.style(style), _bots.view, randi_range(1, 999999), _bots.pace)


## The batch that is playing first.
func _shown() -> Array[Dictionary]:
	if _tab == LIVE:
		return _live_choices
	return (_live.runs() + _runs).filter(func(r: Dictionary) -> bool: return str(r.get("kind", "")) == _tab)


func _choose(key: String) -> void:
	if key == "back":
		back_requested.emit()
	elif key == "more":
		_page += 1
	elif key.begins_with("tab:"):
		_tab = key.trim_prefix("tab:")
		_page = 0
	elif key.begins_with("run:") and _loading.is_empty():
		var picked := _rows[int(key.trim_prefix("run:"))]
		if _tab == LIVE:
			live_requested.emit(live_bot(str(picked["skill"]), str(picked["style"])))
			return
		_loading = picked
		_fetch(str(_loading.get("file", "")).uri_encode(), str(_loading.get("release", RELEASE)))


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
	var progress := _live.line()
	if progress != "":
		var fit := clampf(floorf(size.x * 0.9 / PixelText.width(_font, progress)), 1.0, unit)
		PixelText.draw(self, _font, progress, Vector2(floorf((size.x - PixelText.width(_font, progress) * fit) / 2.0), y - 2.0 * unit), fit, c_white)
		y += (_font.height + 4.0) * fit
	_choice_rects.clear()
	y = _draw_button_row(y, unit, widest, "tab:" + _tab) + 2.0 * unit
	var list := _shown()
	_rows = list
	var bottom := size.y - row_h - maxf(size.y * 0.05, 8.0 * unit)
	var line_h := row_h * 0.95
	var room := maxi(1, int((bottom - y) / line_h))
	var pages := maxi(1, ceili(float(list.size()) / room))
	_page = posmod(_page, pages)
	if _message != "" and (list.is_empty() or not _loading.is_empty()):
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
