class_name CrashReport
extends RefCounted
## The [BugReport] of a crash, written when the app is opened again: Android's trace of it ([AppCrashReport]), the last half minute to
## play again and the last ten minutes ([PlayBackup]), and what the engine wrote. It waits in a folder of its own until the player lets
## it go. David, Dec 25: one button, with all that is needed to see and understand it.

const FOLDER := "user://crash_reports"
## When the newest crash happened that a report was written of (unix msec).
const SEEN := "seen"
const LOGS := "user://logs"
## Bytes of the engine's log.
const MOST_LOG := 100000
const MOST_CALLS := 40
## Of the crashed thread, in the issue itself.
const CALLS_SHOWN := 12
const MOST_TRACE := 400000


## Begins the engine's log of every process.
static func first_line(build: int, pid: int) -> String:
	return "Pixel RPG build %d, process %d." % [build, pid]


static func is_new(ended: AppCrashReport, root: String = FOLDER) -> bool:
	return ended.latest_crash() > int(FileAccess.get_file_as_string(root.path_join(SEEN)) if FileAccess.file_exists(root.path_join(SEEN)) else "0")


## Writes the report of the newest crash in [param ended], instead of one that is still here. [param trace_of] as in
## [method AppCrashReport.text]. True if it can be sent.
static func keep(ended: AppCrashReport, trace_of: Callable, build_now: int, root: String = FOLDER, play: String = PlayBackup.FOLDER, logs: String = LOGS) -> bool:
	DirAccess.make_dir_recursive_absolute(root)
	# First of all: should this crash too, it isn't tried again.
	var f := FileAccess.open(root.path_join(SEEN), FileAccess.WRITE)
	if f == null or not f.store_string(str(ended.latest_crash())):
		return false
	f.close()
	for old: String in BugReport.waiting(root):
		DirAccess.remove_absolute(old)
	return write(ended, trace_of, build_now, play, logs).save(root) != ""


## The player lets it be sent: from now on it waits with the others.
static func let_go(root: String = FOLDER, to: String = BugReport.FOLDER) -> bool:
	DirAccess.make_dir_recursive_absolute(to)
	var all_moved := true
	for path: String in BugReport.waiting(root):
		all_moved = DirAccess.rename_absolute(path, to.path_join(path.get_file())) == OK and all_moved
	return all_moved


static func write(ended: AppCrashReport, trace_of: Callable, build_now: int, play: String = PlayBackup.FOLDER, logs: String = LOGS) -> BugReport:
	var crash := ended.last_crash()
	var trace: PackedByteArray = trace_of.call(crash.index)
	var is_native := crash.reason == AppCrashReport.NATIVE_CRASH
	var what := Tombstone.signal_name(trace) if is_native else ""
	if what == "":
		what = AppCrashReport.REASONS[crash.reason].trim_prefix("CRASH (").trim_suffix(")")
	var log_text := log_of(crash.pid, logs)
	var build := _build_in(log_text, crash.pid)
	var kept := PlayBackup.read(crash.pid, play)
	var facts := {
		"Build": str(build) if build > 0 else "not known, reported by %d" % build_now,
		"Device": ended.device, "Crashed": Time.get_datetime_string_from_unix_time(crash.time / 1000, true) + " UTC",
	}
	var along: Dictionary[String, PackedByteArray] = {"crash.txt": _whole_text(ended, crash, trace, trace_of, build_now).to_utf8_buffer(), "log.txt": log_text}
	var rows: Array[PlayLog.Row] = []
	if kept != null:
		facts.merge(kept.facts)
		facts["Menu"] = kept.menu if kept.menu != "" else "none open"
		rows = kept.rows
		var run := PlayRecorder.crashed(kept, WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json")))
		if run != null:
			run.info["build"] = build
			run.info["played"] = crash.time / 1000
			along["bug.run"] = run.to_bytes()
		along["state.json"] = JSON.stringify({"saved": bytes_to_var(kept.pieces[-1].game.to_bytes()), "now": kept.pieces[-1].snapshot, "tuning": kept.tuning}, "\t").to_utf8_buffer()
		along["history.txt"] = "\n".join(BugReport.history(rows)).to_utf8_buffer()
	for name: String in along.keys():
		if along[name].is_empty():
			along.erase(name)
	var words := "The game crashed (%s). This report was written by the game when it was opened again." % what
	if is_native and not trace.is_empty():
		words += "\n\n```\n%s\n```" % Tombstone.describe(trace, CALLS_SHOWN).replace("```", "")
	return BugReport.write("Crash (%s)" % what, words, facts, rows, along)


## The crash with every thread, then the usual report: the endings before it, and when the app was opened and hidden.
static func _whole_text(ended: AppCrashReport, crash: AppCrashReport.Ending, trace: PackedByteArray, trace_of: Callable, build_now: int) -> String:
	var said := "Android kept no trace of it." if trace.is_empty() else Tombstone.describe(trace, MOST_CALLS, true) if crash.reason == AppCrashReport.NATIVE_CRASH else trace.get_string_from_utf8()
	return "%s\n\n----\n\n%s" % [said.left(MOST_TRACE), ended.text(build_now, trace_of)]


## The end of what the engine wrote in the process [param pid]. It begins a new file every time and keeps a few old ones.
static func log_of(pid: int, logs: String = LOGS) -> PackedByteArray:
	if DirAccess.dir_exists_absolute(logs):
		for file: String in DirAccess.get_files_at(logs):
			var f := FileAccess.open(logs.path_join(file), FileAccess.READ)
			if f != null and f.get_buffer(4000).get_string_from_utf8().contains(", process %d." % pid):
				return end_of(logs.path_join(file))
	return PackedByteArray()


static func end_of(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	f.seek(maxi(0, f.get_length() - MOST_LOG))
	return f.get_buffer(MOST_LOG)


## The build that wrote [param log_text] ([method first_line]), 0 if it doesn't say.
static func _build_in(log_text: PackedByteArray, pid: int) -> int:
	var found := RegEx.create_from_string("Pixel RPG build (\\d+), process %d\\." % pid).search(log_text.get_string_from_utf8())
	return int(found.get_string(1)) if found != null else 0
