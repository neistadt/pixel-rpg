class_name BugSender
extends Node
## Sends the [BugReport]s kept on the device to the server (github.com/neistadt/pixel-rpg-server), which files David's on GitHub
## and keeps everybody else's for him. It lets this phone in by its [ReportPass]. A report is deleted once all of it is there. A lost connection in the middle neither loses it nor
## sends it twice: the server knows it by its id and goes on where it stopped.

## A report went through (its number at the server, or its issue's), or nothing more is sent for now and why.
signal sent(number: int)
signal stopped(why: String)

const NO_CONNECTION := "no connection"
const SIGNED_OUT := "this phone was signed out, sign in again in TUNE, Settings"
const WAITING := "you still have to be approved"
const BLOCKED := "you can't send any"
## After these the next report would fare no better.
const FOR_ALL: Array[String] = [NO_CONNECTION, SIGNED_OUT, WAITING, BLOCKED]

## Where the server is (tests: a stand-in), where the pass is and where the reports wait.
var server: String = "https://pixel-rpg-server.netlify.app"
var pass_path: String = ReportPass.PATH
var folder: String = BugReport.FOLDER
## Only David can read what is sent from here ([method check] finds out).
var is_private: bool = false
var _busy: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sends everything that waits, oldest first. One that is turned down doesn't hold up the others.
func send_all() -> void:
	if _busy or ReportPass.read(pass_path) == "":
		return
	_busy = true
	var why := ""
	var tried: Array[String] = []
	while why not in FOR_ALL:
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
	# The same id however often it is tried: its file's name.
	var whole := report.to_dict()
	whole["id"] = path.get_file().get_basename()
	var got: Array = await _ask(HTTPClient.METHOD_POST, "/api/bug-reports", whole, ReportPass.read(pass_path))
	if int(got[0]) != 200 and int(got[0]) != 201:
		return why_not(int(got[0]), got[1] as Dictionary)
	DirAccess.remove_absolute(path)
	sent.emit(int((got[1] as Dictionary).get("number", 0)))
	return ""


## Has somebody signed in with [param new_pass]? "" if they have and may send reports, or why not.
func check(new_pass: String) -> String:
	var me: Array = await _ask(HTTPClient.METHOD_GET, "/api/me", {}, new_pass)
	var said := me[1] as Dictionary
	is_private = said.get("private") == true
	if int(me[0]) == 200 and said.get("state") == "approved":
		return ""
	return why_not(403 if int(me[0]) == 200 else int(me[0]), said)


static func why_not(code: int, said: Dictionary = {}) -> String:
	match code:
		0:
			return NO_CONNECTION
		401:
			return SIGNED_OUT
		403:
			return BLOCKED if said.get("state") == "blocked" else WAITING
		409:
			return "the server is still working on it"
		429:
			return "that was a lot of reports, try again tomorrow"
	return "the server answered %d" % code


## [status code (0 = no answer), what it said].
func _ask(method: HTTPClient.Method, path: String, body: Dictionary, with_pass: String) -> Array:
	var http := HTTPRequest.new()
	# The server may take a minute to file a whole report.
	http.timeout = 70.0
	# The pass goes where we send it and nowhere it might send us on to.
	http.max_redirects = 0
	add_child(http)
	var headers := PackedStringArray(["User-Agent: pixel-rpg", "Content-Type: application/json", "Authorization: Bearer " + with_pass])
	if http.request(server + path, headers, method, JSON.stringify(body) if method == HTTPClient.METHOD_POST else "") != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	if int(got[0]) != HTTPRequest.RESULT_SUCCESS:
		return [0, {}]
	return [int(got[1]), PixelAssets.parse_json((got[3] as PackedByteArray).get_string_from_utf8())]
