class_name BugSender
extends Node
## Sends the [BugReport]s kept on the device to GitHub with the player's key ([GitHubKey]): the issue, then the recording as
## comments under it. A report is deleted once all of it is there. How far it came is written down, so that a lost connection
## in the middle neither loses it nor sends it twice.

## A report went through (its issue's number), or nothing more is sent for now and why.
signal sent(number: int)
signal stopped(why: String)

const REPO := "/repos/neistadt/pixel-rpg"
const NO_CONNECTION := "no connection"
const BAD_KEY := "the GitHub key has expired or may not write issues, make a new one in TUNE, Settings"
## Seconds between two comments: GitHub doesn't like them all at once.
const PAUSE := 1.0

## Where GitHub is (tests: a stand-in), where the key is and where the reports wait.
var api: String = "https://api.github.com"
var key_path: String = GitHubKey.PATH
var folder: String = BugReport.FOLDER
var pause: float = PAUSE
var _busy: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sends everything that waits, oldest first. One that GitHub won't have doesn't hold up the others.
func send_all() -> void:
	if _busy or GitHubKey.read(key_path) == "":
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
	var key := GitHubKey.read(key_path)
	if report.number == 0:
		var answer: Array = await _ask(HTTPClient.METHOD_POST, REPO + "/issues", {"title": report.title, "body": report.body, "labels": report.labels}, key)
		if int(answer[0]) != 201:
			return why_not(int(answer[0]))
		report.number = int((answer[1] as Dictionary).get("number", 0))
		report.write_to(path)
	while report.commented < report.comments.size():
		if pause > 0.0:
			await get_tree().create_timer(pause).timeout
		var answer: Array = await _ask(HTTPClient.METHOD_POST, "%s/issues/%d/comments" % [REPO, report.number], {"body": report.comments[report.commented]}, key)
		if int(answer[0]) != 201:
			return why_not(int(answer[0]))
		report.commented += 1
		report.write_to(path)
	DirAccess.remove_absolute(path)
	sent.emit(report.number)
	return ""


## Can [param key] write issues? Asks for one without a title, which GitHub turns down (422) only for those who may.
## Returns "" or what is wrong.
func check(key: String) -> String:
	var answer: Array = await _ask(HTTPClient.METHOD_POST, REPO + "/issues", {}, key)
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


## [status code (0 = no answer), what it said].
func _ask(method: HTTPClient.Method, path: String, body: Dictionary, key: String) -> Array:
	var http := HTTPRequest.new()
	http.timeout = 30.0
	# The key goes to GitHub and nowhere it might send us on to.
	http.max_redirects = 0
	add_child(http)
	var headers := PackedStringArray(["User-Agent: pixel-rpg", "Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28", "Content-Type: application/json", "Authorization: Bearer " + key])
	if http.request(api + path, headers, method, JSON.stringify(body)) != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	if int(got[0]) != HTTPRequest.RESULT_SUCCESS:
		return [0, {}]
	return [int(got[1]), PixelAssets.parse_json((got[3] as PackedByteArray).get_string_from_utf8())]
