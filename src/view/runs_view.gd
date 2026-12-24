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

var c_good := Color.html("#a7f070")
var c_bad := Color.html("#ef7d57")
var c_faint := Color.html("#94b0c2")
## Dev screenshots: read the list from this file instead, and open this tab.
var tab_override: String = ""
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
	if tab_override != "":
		_tab = tab_override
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
	run.info.merge({"played": _loading.get("played", 0)})
	watch_requested.emit(run)


func _read_list(text: String) -> void:
	var d: Dictionary = PixelAssets.parse_json(text)
	if int(d.get("format", 0)) != RunRecording.FORMAT:
		_message = "MADE FOR ANOTHER BUILD" if d.has("format") else "NO RUNS YET"
		return
	_runs.assign(d.get("runs", []))
	for r: Dictionary in _runs:
		# Older lists only say when the whole batch was made.
		r.merge({"played": d.get("made", 0)})
	_message = "" if not _runs.is_empty() else "NO RUNS YET"


## What the card of a run says: "head" (how it ended) and "time" in large letters, then its "lines"; the last
## says when and on which build it was played.
static func card(info: Dictionary) -> Dictionary:
	var bot := "%s bot" % info.get("skill", "")
	var style := ReplayBar.style_name(str(info.get("style", "")))
	if str(info.get("kind", "")) == LIVE:
		return {"head": bot, "time": "", "lines": [style]}
	var level := int(info.get("level", 1))
	var lines: Array[String] = ["%s, %s" % [bot, style]]
	var foes := str(info.get("foes", ""))
	if foes != "":
		lines.append("vs " + foes.replace(" ", " + ").replace("_", " "))
	if str(info.get("kind", "")) == BotRun.JOURNEY:
		var deaths := int(info.get("deaths", 0))
		lines.append("level %d, %d death%s" % [level, deaths, "" if deaths == 1 else "s"])
		var found := float(info.get("dungeon_at", -1.0))
		lines.append("no dungeon found" if found < 0.0 else "dungeon found at " + ReplayBar.clock(found))
	else:
		lines.append("level %d, health %d of %d" % [level, int(info.get("hp", 0)), int(info.get("hp_max", 0))])
	lines.append(ReplayBar.made(info))
	return {"head": ("new: " if info.has("release") else "") + str(info.get("result", "")), "time": ReplayBar.clock(float(info.get("seconds", 0.0))), "lines": lines}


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
	elif key == "less":
		_page -= 1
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
	var y := maxf(size.y * 0.04, 6.0 * unit)
	var progress := _live.line()
	if progress != "":
		var fit := clampf(floorf(size.x * 0.9 / PixelText.width(_font, progress)), 1.0, maxf(1.0, floorf(unit * 0.65)))
		PixelText.draw(self, _font, progress, Vector2(floorf((size.x - PixelText.width(_font, progress) * fit) / 2.0), y - 2.0 * unit), fit, c_white)
		y += (_font.height + 4.0) * fit
	_choice_rects.clear()
	y = _draw_button_row(y, unit, widest, "tab:" + _tab) + 2.0 * unit
	var list := _shown()
	_rows = list
	var bottom := size.y - (_font.height + 6.0) * unit - maxf(size.y * 0.03, 4.0 * unit)
	# Few large cards at a time, so that they can be read on a phone.
	var columns := 3 if _tab == LIVE else 2
	var rows := 3 if _tab == LIVE else 2
	var room := columns * rows
	var pages := maxi(1, ceili(float(list.size()) / room))
	_page = posmod(_page, pages)
	if _message != "" and (list.is_empty() or not _loading.is_empty()):
		PixelText.draw(self, _font, _message, Vector2(floorf((size.x - PixelText.width(_font, _message) * unit) / 2.0), floorf((y + bottom) / 2.0)), unit, c_white)
	else:
		var gap := 3.0 * unit
		var area := Rect2(size.x * 0.05, y, size.x * 0.9, bottom - gap - y)
		var box := ((area.size - Vector2(columns - 1, rows - 1) * gap) / Vector2(columns, rows)).floor()
		# All in letters of the same size, small enough for the longest line on any page.
		var fit := 100.0
		for r: Dictionary in list:
			fit = minf(fit, _card_fit(card(r), box))
		for i: int in range(_page * room, mini(list.size(), (_page + 1) * room)):
			var at := i - _page * room
			var rect := Rect2((area.position + Vector2(at % columns, at / columns) * (box + Vector2(gap, gap))).floor(), box)
			_draw_card(card(list[i]), rect, fit, _color_of(list[i]))
			_choice_rects["run:%d" % i] = rect
	var last := {"back": "BACK"}
	if pages > 1:
		last["less"] = "PREVIOUS"
		last["more"] = "NEXT %d/%d" % [_page + 1, pages]
	_draw_button_row(bottom, unit, last, "")


## How large the letters of [param c] can be in [param box]. Its head is half as large again.
func _card_fit(c: Dictionary, box: Vector2) -> float:
	var lines: Array = c["lines"]
	var widest := (PixelText.width(_font, str(c["head"]) + " " + str(c["time"]))) * 1.5
	for text: String in lines:
		widest = maxf(widest, PixelText.width(_font, text))
	# In between: 3 units, and 3 above and below.
	var high := _font.height * (1.5 + lines.size()) + 3.0 * lines.size() + 6.0
	return maxf(1.0, floorf(minf(box.x / (widest + 12.0), box.y / high)))


func _draw_card(c: Dictionary, rect: Rect2, fit: float, color: Color) -> void:
	draw_rect(rect, c_outline)
	draw_rect(Rect2(rect.position, Vector2(2.0 * fit, rect.size.y)), color)
	var lines: Array = c["lines"]
	var big := maxf(1.0, floorf(fit * 1.5))
	var high := _font.height * (big + fit * lines.size()) + 3.0 * fit * lines.size()
	var x := rect.position.x + 6.0 * fit
	var y := floorf(rect.get_center().y - high / 2.0)
	PixelText.draw(self, _font, str(c["head"]), Vector2(x, y), big, color)
	var time := str(c["time"])
	PixelText.draw(self, _font, time, Vector2(rect.end.x - 5.0 * fit - PixelText.width(_font, time) * big, y), big, c_white)
	y += _font.height * big + 3.0 * fit
	for i: int in lines.size():
		PixelText.draw(self, _font, str(lines[i]), Vector2(x, y), fit, c_white if i < lines.size() - 1 or lines.size() == 1 else c_faint)
		y += (_font.height + 3.0) * fit


func _color_of(info: Dictionary) -> Color:
	match str(info.get("result", "")):
		"boss beaten", "won":
			return c_good
		"died":
			return c_bad
	return c_gold
