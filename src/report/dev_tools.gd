class_name DevTools
extends RefCounted
## Who gets TUNE, GEAR, LOG, the debug map and the bot runs: David and whom he gives them to on the server's page (David, Dec 31). Everybody
## else plays with the game's own values ([Stores.TuningStore]).
##
## The server says so when somebody signs in, and again with every report ([BugSender]). In between the phone remembers it:
## nothing is ever asked just because the game is opened.

const PATH := "user://dev_tools"

## Dev runs (`--player`) and tests: as somebody without them.
static var as_player: bool = false
static var _kept: bool = FileAccess.file_exists(PATH)


## Run from the sources (screenshots, tests, bots) they are always there.
static func on() -> bool:
	return not as_player and (_kept or OS.has_feature("editor"))


## What the server answered to somebody's pass: [param code] and [param said]. No answer, or one that says nothing about it, changes nothing.
static func learn(code: int, said: Dictionary) -> void:
	if code == 401 or code == 403:
		give(false)
	elif said.has("tools"):
		give(said["tools"] == true)


static func give(to: bool) -> void:
	if to == _kept:
		return
	if not to:
		DirAccess.remove_absolute(PATH)
	else:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null or not f.store_string("yes"):
			return
	_kept = to
