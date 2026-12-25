class_name AppCrashReport
extends RefCounted
## How the app last ended on the phone, as text David can paste in a chat. The PixelUpdater
## plugin (AppReport.kt) collects the raw facts as JSON: Android's list of past exits, a diary
## of the app being opened, hidden and closed, and the last Java crash.

## Android's ApplicationExitInfo reasons, by number.
const REASONS: Array[String] = ["unknown", "closed itself", "killed by a signal", "killed: low memory",
	"CRASH (Java)", "CRASH (native)", "CRASH (not responding)", "CRASH (failed to start)", "permission change",
	"killed: too much resource use", "closed by the user", "user stopped", "dependency died", "other",
	"killed: frozen app", "app package changed", "app updated"]
const PLUGIN := "PixelUpdater"
const FIRST_CRASH := 4
const LAST_CRASH := 7
const NATIVE_CRASH := 5
## Keeps the text short enough to paste.
const MAX_TRACES := 3
const MAX_FRAMES := 30
const MAX_DIARY_LINES := 60
const MAX_TEXT_TRACE := 3000


## One time the app's process ended.
class Ending:
	extends RefCounted
	## Position in Android's list, to ask for its trace.
	var index: int = 0
	## Unix msec.
	var time: int = 0
	var pid: int = 0
	var reason: int = 0
	var status: int = 0
	## Android's importance at that moment: 100 on screen, 400 in the background.
	var importance: int = 0
	var process: String = ""
	var description: String = ""

	func is_crash() -> bool:
		return reason >= FIRST_CRASH and reason <= LAST_CRASH


var device: String = ""
## Newest first, as Android lists them.
var endings: Array[Ending] = []
var diary: PackedStringArray = PackedStringArray()
var java_crash: String = ""


static func parse(json: String) -> AppCrashReport:
	var d: Dictionary = PixelAssets.parse_json(json)
	var report := AppCrashReport.new()
	report.device = str(d.get("device", ""))
	report.java_crash = str(d.get("javaCrash", ""))
	report.diary = str(d.get("diary", "")).split("\n", false)
	var exits: Array = d.get("exits", [])
	for i: int in exits.size():
		var e: Dictionary = exits[i]
		var ending := Ending.new()
		ending.index = i
		ending.time = int(e.get("time", 0))
		ending.pid = int(e.get("pid", 0))
		ending.reason = int(e.get("reason", 0))
		ending.status = int(e.get("status", 0))
		ending.importance = int(e.get("importance", 0))
		ending.process = str(e.get("process", ""))
		ending.description = str(e.get("description", ""))
		report.endings.append(ending)
	return report


## The newest crash, null if Android remembers none.
func last_crash() -> Ending:
	var newest: Ending = null
	for e: Ending in endings:
		if e.is_crash() and (newest == null or e.time > newest.time):
			newest = e
	return newest


## When that happened (unix msec), or 0.
func latest_crash() -> int:
	var newest := last_crash()
	return newest.time if newest != null else 0


## What the updater plugin knows, or null off the phone.
static func from_phone() -> AppCrashReport:
	return parse(str(Engine.get_singleton(PLUGIN).call("appReport"))) if Engine.has_singleton(PLUGIN) else null


## Android's trace for the ending [param index], empty if there is none.
static func phone_trace(index: int) -> PackedByteArray:
	var bytes: Variant = Engine.get_singleton(PLUGIN).call("exitTrace", index) if Engine.has_singleton(PLUGIN) else null
	return bytes if bytes is PackedByteArray else PackedByteArray()


## The whole report. [param trace_of]: func(index: int) -> PackedByteArray, Android's trace
## for an ending.
func text(build: int, trace_of: Callable) -> String:
	var lines := PackedStringArray(["Pixel RPG app report, build %d" % build, device, "", "Past endings (UTC, newest first):"])
	var traces := PackedStringArray()
	var traced := 0
	for e: Ending in endings:
		var when := Time.get_datetime_string_from_unix_time(e.time / 1000, true)
		var why := REASONS[e.reason] if e.reason >= 0 and e.reason < REASONS.size() else "reason %d" % e.reason
		lines.append("%s [%d] %s, status %d, importance %d, %s %s" % [when, e.pid, why, e.status, e.importance, e.process, e.description])
		if e.is_crash() and traced < MAX_TRACES:
			var bytes: PackedByteArray = trace_of.call(e.index)
			if not bytes.is_empty():
				traced += 1
				traces.append("\nTrace [%d]:" % e.pid)
				# Native crashes come as protobuf, "not responding" as plain text.
				traces.append(Tombstone.describe(bytes, MAX_FRAMES) if e.reason == NATIVE_CRASH else bytes.get_string_from_utf8().left(MAX_TEXT_TRACE))
	if endings.is_empty():
		lines.append("(none remembered)")
	lines.append_array(traces)
	if java_crash != "":
		lines.append("\nLast Java crash (phone time):\n" + java_crash)
	lines.append("\nDiary (phone time):")
	lines.append_array(diary.slice(maxi(0, diary.size() - MAX_DIARY_LINES)))
	return "\n".join(lines)
