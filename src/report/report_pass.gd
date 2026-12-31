class_name ReportPass
extends RefCounted
## What lets this phone send bug reports ([BugSender]). The phone makes it up; signing in in the browser (Google, GitHub or a code from David) tells the server
## (github.com/neistadt/pixel-rpg-server) only its fingerprint and whose phone it is. From then on the pass counts, until David blocks the
## player or signs their phones out. It stays in the app's private storage: never in the repo, the app, a report or a log.

const PATH := "user://report_pass"
## A pass waits here until somebody has signed in with it: the app may be closed while the browser is open.
const NEW_PATH := "user://report_pass_new"
## Is there while only David can read what this phone sends. Without it reports are public issues: those are his own.
const PRIVATE_PATH := "user://report_pass_private"
const BEGINS := "prpg_"
const LETTERS := "abcdefghijklmnopqrstuvwxyz234567"
const CODE_LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
## Seconds until a sign-in that wasn't finished is forgotten. The browser's part takes ten minutes at most each way.
const PATIENCE := 1800


static func make() -> String:
	var made := BEGINS
	for byte: int in Crypto.new().generate_random_bytes(32):
		made += LETTERS[byte & 31]
	return made


## All that the browser and the server get to see of a pass before it is used.
static func fingerprint(of: String) -> String:
	return of.sha256_text()


## The four letters that the sign-in page asks about, so that nobody approves somebody else's phone. The server works them out the same way.
static func code(of: String) -> String:
	var said := ""
	for i: int in 4:
		said += CODE_LETTERS[fingerprint(of).substr(i * 2, 2).hex_to_int() & 31]
	return said


static func read(path: String = PATH) -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


static func keep(what: String, path: String = PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string(what)


static func forget(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func is_private() -> bool:
	return FileAccess.file_exists(PRIVATE_PATH)


## The pass somebody is signing in with, or "".
static func unfinished(path: String = NEW_PATH) -> String:
	if FileAccess.file_exists(path) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(path) > PATIENCE:
		forget(path)
	return read(path)
