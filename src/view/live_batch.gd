class_name LiveBatch
extends Node
## The batch of bot runs that GitHub is playing right now, if any, for [RunsView]. The release
## "bot-runs" then has a live.json that says which batch it is and on how many machines it plays. Every
## machine keeps a live-<number>.json with its results on the batch's own release
## (scripts/live_bot_runs.py). These are plain downloads: GitHub's API would allow only 60 an hour.

## The batch is done (or was called off).
signal over

const POINTER := "live.json"
## Looks again after this long (s): for news of a batch, and for a new one.
const NEWS_EVERY := 20.0
const LOOK_EVERY := 45.0
## No batch takes this long (s): something went wrong.
const TOO_OLD := 3.0 * 3600.0

## What live.json says, and each machine's results.
var batch: Dictionary = {}
var machines: Dictionary = {}
var _http: HTTPRequest
## The machine being asked (-1 = the pointer).
var _asking: int = -1
var _wait: float = 0.0


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.body_size_limit = 4 * 1024 * 1024
	_http.timeout = 20.0
	add_child(_http)
	_http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_on_answer(result == HTTPRequest.RESULT_SUCCESS, code, body.get_string_from_utf8())
	)
	_ask(-1)


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_ask(-1)


func _ask(machine: int) -> void:
	_asking = machine
	var url := RunsView.url(RunsView.RELEASE, POINTER) if machine < 0 else RunsView.url(release(), "live-%d.json" % machine)
	if _http.request(url, PackedStringArray(["User-Agent: pixel-rpg-updater"])) != OK:
		_wait = NEWS_EVERY


func _on_answer(arrived: bool, code: int, text: String) -> void:
	if _asking < 0:
		if arrived:
			point_to(text if code == 200 else "", Time.get_unix_time_from_system())
	elif arrived and code == 200:
		add_results(_asking, text)
	# A machine that has nothing yet, or whose results are just being replaced, has news next time.
	if _asking + 1 < int(batch.get("machines", 0)):
		_ask(_asking + 1)
	else:
		_wait = LOOK_EVERY if batch.is_empty() else NEWS_EVERY


## [param text]: live.json, "" if there is none. [param now]: Unix time.
func point_to(text: String, now: float) -> void:
	var d: Dictionary = {} if text == "" else PixelAssets.parse_json(text)
	if int(d.get("format", 0)) != RunRecording.FORMAT or now - float(d.get("started", 0.0)) > TOO_OLD:
		d = {}
	if int(d.get("batch", 0)) == int(batch.get("batch", 0)):
		return
	var was_playing := not batch.is_empty()
	batch = d
	machines.clear()
	if was_playing:
		over.emit()


func add_results(machine: int, text: String) -> void:
	var d: Dictionary = PixelAssets.parse_json(text)
	if int(d.get("format", 0)) == RunRecording.FORMAT:
		machines[machine] = d


func release() -> String:
	return "%s-%d" % [RunsView.RELEASE, int(batch.get("batch", 0))]


## Its finished recordings, each with the release it is on.
func runs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in machines.values():
		for info: Dictionary in m.get("runs", []):
			out.append(info.merged({"release": release()}))
	return out


## "PLAYING NOW: 340 OF 1350 RUNS DONE, 5 BOSSES BEATEN", or "" if nothing plays.
func line() -> String:
	if batch.is_empty():
		return ""
	var done := 0
	var won := 0
	var total := 0
	for m: Dictionary in machines.values():
		done += int(m.get("done", 0))
		won += int(m.get("won", 0))
		total = maxi(total, int(m.get("total", 0)))
	if total == 0:
		return "A NEW BATCH IS STARTING"
	return "PLAYING NOW: %d OF %d RUNS DONE, %d BOSS%s BEATEN" % [done, total, won, "" if won == 1 else "ES"]


## Dev screenshots: {"live": what live.json says, "machines": [results]}.
func show_file(path: String) -> void:
	if path == "":
		return
	var d: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(path))
	batch = d["live"]
	for i: int in (d["machines"] as Array).size():
		machines[i] = d["machines"][i]
