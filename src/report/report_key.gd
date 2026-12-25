class_name ReportKey
extends RefCounted
## The player's key for sending bug reports ([BugSender]), pasted in TUNE, Settings. David makes one for each player on the server's page
## (github.com/neistadt/pixel-rpg-server) and can revoke it. A GitHub token from before the server (Dec 25) still works. The key stays in the
## app's private storage, in a file of its own: never in the repo, the app, a report or a log.

## Named after the GitHub token it once was.
const PATH := "user://github_key"
const SERVER := "prpg_"
const GITHUB := "github_pat_"


static func is_for_server(key: String) -> bool:
	return key.begins_with(SERVER)


static func read(path: String = PATH) -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


static func keep(key: String, path: String = PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string(key)


static func forget(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## What is wrong with [param pasted], or "" if it may be a key.
static func problem(pasted: String) -> String:
	var key := pasted.strip_edges()
	if key == "":
		return "Nothing was copied yet"
	# Nothing that could break out of the header it is sent in.
	var form := RegEx.create_from_string("^(%s[a-z2-7]{32}|%s[A-Za-z0-9_]{20,250})$" % [SERVER, GITHUB])
	return "" if form.search(key) != null else "What was copied is not a key for bug reports"
