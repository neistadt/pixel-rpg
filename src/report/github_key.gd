class_name GitHubKey
extends RefCounted
## The player's own GitHub access token, which sends their bug reports ([BugSender]). They make it on GitHub and paste it in
## TUNE, Settings (David, Dec 24). It stays in the app's private storage, in a file of its own: never in the repo, the
## app, a report or a log.

const PATH := "user://github_key"
## GitHub's page to make one, filled in as far as it lets us. The repository has to be picked there.
const PAGE := "https://github.com/settings/personal-access-tokens/new?name=Pixel+RPG+bug+reports&description=Sends+bug+reports+from+the+game&target_name=neistadt&expires_in=366&issues=write"
## How keys that can be held to one repository and to issues begin. The older kind (ghp_) can do far too much.
const BEGINS := "github_pat_"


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
	if key.begins_with("ghp_"):
		return "That is a classic token, which can do too much. Make a fine-grained one"
	# Nothing that could break out of the header it is sent in.
	var letters := RegEx.create_from_string("^%s[A-Za-z0-9_]{20,250}$" % BEGINS)
	return "" if letters.search(key) != null else "What was copied is not a GitHub key"
