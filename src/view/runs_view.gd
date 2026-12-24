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
const LIVE := RunCard.LIVE
const TABS: Dictionary = {LIVE: "WATCH LIVE", "journey": "JOURNEYS", "boss": "BOSS", "group": "GROUPS", "duel": "DUELS"}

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
var _scroll: ScrollContainer
var _cards: GridContainer
## What the list was last laid out for.
var _laid_out: Array = []
## The run that PLAY starts, if any.
var _picked: Dictionary = {}
var _loading: Dictionary = {}
var _message: String = "LOADING..."
var _tab: String = "journey"


func _ready() -> void:
	super()
	# A drag scrolls the list and never starts anything.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = int(8.0 * maxf(1.0, DisplayServer.screen_get_dpi() / 160.0))
	add_child(_scroll)
	_cards = GridContainer.new()
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_cards)
	_http = HTTPRequest.new()
	_http.body_size_limit = RunRecording.MOST_BYTES
	add_child(_http)
	_http.request_completed.connect(_on_answer)
	_bots = BotSkill.parse(PixelAssets.read_text("res://assets/content/bots.json"))
	for skill: BotSkill in _bots.skills:
		for style: BotSkill.Style in _bots.styles:
			_live_choices.append({"kind": LIVE, "skill": skill.id, "style": style.id, "seed": _live_choices.size() + 1})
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


## A bot for a new game of its own.
func live_bot(skill: String, style: String) -> LiveBot:
	return LiveBot.new(_bots.skill(skill), _bots.style(style), _bots.view, randi_range(1, 999999), _bots.pace)


## The runs of the open tab: the newest build first, and its newest run.
func _shown() -> Array[Dictionary]:
	if _tab == LIVE:
		return _live_choices
	return newest_first((_live.runs() + _runs).filter(func(r: Dictionary) -> bool: return str(r.get("kind", "")) == _tab))


static func newest_first(list: Array[Dictionary]) -> Array[Dictionary]:
	var out := list.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var build := int(a.get("build", 0)) - int(b.get("build", 0))
		return build > 0 if build != 0 else int(a.get("played", 0)) > int(b.get("played", 0))
	)
	return out


## Tells runs apart, also those of two batches.
static func key_of(info: Dictionary) -> String:
	return "%s %s %s %s %s" % [info.get("run", ""), info.get("skill", ""), info.get("style", ""), info.get("build", 0), info.get("played", 0)]


func _choose(key: String) -> void:
	if key == "back":
		back_requested.emit()
	elif key.begins_with("tab:") and key != "tab:" + _tab:
		_tab = key.trim_prefix("tab:")
		_picked = {}
		_scroll.scroll_vertical = 0
	elif key == "play" and _loading.is_empty() and not _picked.is_empty():
		if _tab == LIVE:
			live_requested.emit(live_bot(str(_picked["skill"]), str(_picked["style"])))
			return
		_loading = _picked
		_fetch(str(_loading.get("file", "")).uri_encode(), str(_loading.get("release", RELEASE)))


## A tap on a card only picks it; PLAY starts it.
func _tapped(at: Vector2) -> void:
	if not _scroll.get_global_rect().has_point(at) or not _loading.is_empty():
		return
	for card: RunCard in _cards.get_children():
		if card.get_global_rect().grow(_cards.get_theme_constant("v_separation") / 2.0).has_point(at):
			_picked = card.info
	for card: RunCard in _cards.get_children():
		card.picked = key_of(card.info) == key_of(_picked)


## Puts the cards of the open tab on the list, in [param area], if anything changed.
func _lay_out(area: Rect2, columns: int, gap: float) -> void:
	_scroll.position = area.position
	_scroll.size = area.size
	var list := _shown()
	var now := [list.map(key_of), area.size, columns]
	if now == _laid_out:
		return
	_laid_out = now
	for card: Node in _cards.get_children():
		_cards.remove_child(card)
		card.queue_free()
	_cards.columns = columns
	_cards.add_theme_constant_override("h_separation", int(gap))
	_cards.add_theme_constant_override("v_separation", int(gap))
	var width := floorf((area.size.x - (columns - 1) * gap) / columns)
	var unit := maxf(1.0, floorf(width / RunCard.units()))
	for info: Dictionary in list:
		var card := RunCard.new(info, _font)
		card.fit(width, unit)
		card.picked = not _picked.is_empty() and key_of(info) == key_of(_picked)
		_cards.add_child(card)


## The rows of tab buttons: all in one if the screen is wide.
func _tab_rows(wide: bool) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [{}]
	for id: String in TABS:
		if not wide and rows[-1].size() == (2 if rows.size() == 1 else 3):
			rows.append({})
		rows[-1]["tab:" + id] = TABS[id]
	return rows


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	var wide := size.x > size.y
	var rows := _tab_rows(wide)
	var unit := 9.0
	for row: Dictionary in rows:
		unit = minf(unit, floorf(size.x * 0.94 / _row_units(row)))
	unit = maxf(1.0, minf(unit, floorf(minf(size.x, size.y) / 130.0)))
	# Taps don't count closer to the edges ([PixelScreen]).
	var edge := maxf(size.y * 0.04, 36.0 * maxf(1.0, DisplayServer.screen_get_dpi() / 160.0))
	var y := edge
	var progress := _live.line()
	if progress != "":
		var small := maxf(1.0, unit - 1.0)
		if PixelText.width(_font, progress) * small > size.x * 0.94:
			progress = progress.replace(", ", "\n")
		for text: String in progress.split("\n"):
			_draw_centered(text, y, small)
			y += (_font.height + 3.0) * small
		y += 2.0 * unit
	_choice_rects.clear()
	for row: Dictionary in rows:
		y = _draw_button_row(y, unit, row, "tab:" + _tab) + unit
	var bottom := size.y - (_font.height + 6.0) * unit - edge
	var end := bottom - 3.0 * unit
	var empty := _shown().is_empty()
	if _message != "" and not empty and _loading.is_empty():
		end -= (_font.height + 3.0) * unit
		_draw_centered(_message, end + 3.0 * unit, unit)
	_lay_out(Rect2(floorf(size.x * 0.03), y, floorf(size.x * 0.94), end - y), 2 if wide else 1, 2.0 * unit)
	if _message != "" and empty:
		_draw_centered(_message, floorf((y + end) / 2.0), unit)
	var play := "PLAY" if not _picked.is_empty() else "PICK ONE"
	if not _loading.is_empty():
		play = _message
	_draw_button_row(bottom, unit, {"back": "BACK", "play": play}, "play" if not _picked.is_empty() else "")


func _draw_centered(text: String, top: float, unit: float) -> void:
	PixelText.draw(self, _font, text, Vector2(floorf((get_viewport_rect().size.x - PixelText.width(_font, text) * unit) / 2.0), top), unit, c_white)
