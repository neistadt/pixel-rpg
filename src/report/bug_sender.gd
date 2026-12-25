class_name BugSender
extends Node
## Sends the [BugReport]s kept on the device with the player's key ([ReportKey]). The server (github.com/neistadt/pixel-rpg-server) takes a
## report whole and files it on GitHub. With a GitHub token it goes there directly: the issue, then the recording as comments under
## it. A report is deleted once all of it is there. A lost connection in the middle neither loses it nor sends it twice: the server
## knows it by its id, and for GitHub it is written down how far it came.

## A report went through (its issue's number), or nothing more is sent for now and why.
signal sent(number: int)
signal stopped(why: String)

const REPO := "/repos/neistadt/pixel-rpg"
const NO_CONNECTION := "no connection"
const BAD_KEY := "the key doesn't work any more, paste a new one in TUNE, Settings"
## Seconds between two comments: GitHub doesn't like them all at once.
const PAUSE := 1.0

## Where the server and GitHub are (tests: stand-ins), where the key is and where the reports wait.
var server: String = "https://pixel-rpg-server.netlify.app"
var api: String = "https://api.github.com"
var key_path: String = ReportKey.PATH
var folder: String = BugReport.FOLDER
var pause: float = PAUSE
var _busy: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sends everything that waits, oldest first. One that is turned down doesn't hold up the others.
func send_all() -> void:
	if _busy or ReportKey.read(key_path) == "":
		return
	_busy = true
	var why := ""
	var tried: Array[String] = []
	while why != NO_CONNECTION and why != BAD_KEY:
		# Looked up again each time: another may have been written meanwhile.
		var left: Array[String] = []
		for path: String in BugReport.waiting(folder):
			if path not in tried:
				left.append(path)
		if left.is_empty():
			break
		tried.append(left[0])
		var problem: String = await _send(tried[-1])
		if problem != "":
			why = problem
	_busy = false
	if why != "":
		stopped.emit(why)


## Sends the report in the file [param path], or what is left of it. Returns why it stopped, "" if it is all there.
func _send(path: String) -> String:
	var report := BugReport.read(path)
	if report == null:
		# Half written when the phone died: nothing to be saved.
		DirAccess.remove_absolute(path)
		return ""
	var key := ReportKey.read(key_path)
	if ReportKey.is_for_server(key):
		# The same id however often it is tried: its file's name.
		var whole := {"id": path.get_file().get_basename(), "title": report.title, "body": report.body, "comments": report.comments}
		var got: Array = await _ask(HTTPClient.METHOD_POST, server + "/api/bug-reports", whole, key)
		if int(got[0]) != 200 and int(got[0]) != 201:
			return why_not_server(int(got[0]))
		DirAccess.remove_absolute(path)
		sent.emit(int((got[1] as Dictionary).get("number", 0)))
		return ""
	if report.number == 0:
		var answer: Array = await _ask(HTTPClient.METHOD_POST, api + REPO + "/issues", {"title": report.title, "body": report.body, "labels": report.labels}, key)
		if int(answer[0]) != 201:
			return why_not(int(answer[0]))
		report.number = int((answer[1] as Dictionary).get("number", 0))
		report.write_to(path)
	while report.commented < report.comments.size():
		if pause > 0.0:
			await get_tree().create_timer(pause).timeout
		var answer: Array = await _ask(HTTPClient.METHOD_POST, "%s/issues/%d/comments" % [api + REPO, report.number], {"body": report.comments[report.commented]}, key)
		if int(answer[0]) != 201:
			return why_not(int(answer[0]))
		report.commented += 1
		report.write_to(path)
	DirAccess.remove_absolute(path)
	sent.emit(report.number)
	return ""


## Does [param key] work? Returns "" or what is wrong.
func check(key: String) -> String:
	if ReportKey.is_for_server(key):
		var me: Array = await _ask(HTTPClient.METHOD_GET, server + "/api/me", {}, key)
		match int(me[0]):
			200:
				return ""
			401:
				return "The server doesn't know this key"
		return why_not_server(int(me[0]))
	# Asks for an issue without a title, which GitHub turns down (422) only for those who may write one.
	var answer: Array = await _ask(HTTPClient.METHOD_POST, api + REPO + "/issues", {}, key)
	match int(answer[0]):
		422:
			return ""
		401:
			return "GitHub doesn't know this key"
		403, 404:
			return "This key may not write issues in pixel-rpg: pick that repository and Issues, read and write"
	return why_not(int(answer[0]))


static func why_not(code: int) -> String:
	match code:
		0:
			return NO_CONNECTION
		401, 403, 404:
			return BAD_KEY
	return "GitHub answered %d" % code


static func why_not_server(code: int) -> String:
	match code:
		0:
			return NO_CONNECTION
		401:
			return BAD_KEY
		409:
			return "the server is still working on it"
		429:
			return "that was a lot of reports, try again tomorrow"
	return "the server answered %d" % code


## [status code (0 = no answer), what it said].
func _ask(method: HTTPClient.Method, url: String, body: Dictionary, key: String) -> Array:
	var http := HTTPRequest.new()
	# The server may take a minute to file a whole report.
	http.timeout = 70.0
	# The key goes where we send it and nowhere it might send us on to.
	http.max_redirects = 0
	add_child(http)
	var headers := PackedStringArray(["User-Agent: pixel-rpg", "Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28", "Content-Type: application/json", "Authorization: Bearer " + key])
	if http.request(url, headers, method, JSON.stringify(body) if method == HTTPClient.METHOD_POST else "") != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	if int(got[0]) != HTTPRequest.RESULT_SUCCESS:
		return [0, {}]
	return [int(got[1]), PixelAssets.parse_json((got[3] as PackedByteArray).get_string_from_utf8())]
