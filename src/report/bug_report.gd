class_name BugReport
extends RefCounted
## A bug a player reports from the game, as a GitHub issue: their words, what they were playing on, what happened last and,
## unless they say no, a [RunRecording] of the last half minute. The recording is text in comments under the
## issue, because the API takes no files; `scripts/bug_report.py` makes a file of it again, on GitHub too (docs/bug-reports.md).
##
## This only writes it and keeps it on the device; [BugSender] sends it.

const TITLE_PREFIX := "[Bug] "
## Only reports from the game have it.
const LABEL := "in-game bug"
const FOLDER := "user://bug_reports"
const NO_TITLE := "No title"
## GitHub takes 256 and 65536 characters.
const MOST_TITLE := 200
const MOST_WORDS := 20000
const PART := 60000
## Begins every comment with a part of the recording: number, and how many there are.
const PART_MARK := "<!-- pixel-rpg recording %d/%d -->"

var title: String = ""
var body: String = ""
var labels: Array[String] = [LABEL]
## Comments with the recording, in order.
var comments: Array[String] = []
## The issue it became (0 = none yet), and how many of the comments are there.
var number: int = 0
var commented: int = 0


## [param facts]: name -> text, for the table. [param rows]: what happened lately. [param run]: null if the player keeps it to
## themselves or there is none ([param why_not] says which).
static func write(typed_title: String, words: String, facts: Dictionary, rows: Array[PlayLog.Row], run: RunRecording, why_not: String = "") -> BugReport:
	var r := BugReport.new()
	r.title = TITLE_PREFIX + title_of(typed_title, words)
	var text := words.strip_edges().left(MOST_WORDS)
	var out: Array[String] = [text if text != "" else "_No description._", "", "| | |", "|---|---|"]
	for key: String in facts:
		out.append("| %s | %s |" % [key, _cell(str(facts[key]))])
	if run != null:
		var code := Marshalls.raw_to_base64(run.to_bytes())
		var many := ceili(float(code.length()) / PART)
		for i: int in many:
			r.comments.append("%s\n<details><summary>Recording, part %d of %d</summary>\n\n```\n%s\n```\n\n</details>" % [PART_MARK % [i + 1, many], i + 1, many, code.substr(i * PART, PART)])
		out.append_array(["", "The last %d seconds and the world around the hero are in the comments below (%d). `scripts/bug_report.py <number of this issue>` gets them." % [roundi(run.seconds()), many]])
	else:
		out.append_array(["", "No recording: %s." % why_not])
	if run != null and not rows.is_empty():
		out.append_array(["", "<details><summary>What happened last</summary>", "", "```"])
		out.append_array(history(rows))
		out.append_array(["```", "", "</details>"])
	r.body = "\n".join(out)
	return r


## What the player typed as a title, else the start of their description.
static func title_of(typed: String, words: String) -> String:
	var line := " ".join(typed.split("\n", false)).strip_edges()
	if line.to_lower().begins_with(TITLE_PREFIX.strip_edges().to_lower()):
		line = line.substr(TITLE_PREFIX.strip_edges().length()).strip_edges()
	if line == "":
		line = words.strip_edges().get_slice("\n", 0).left(60).strip_edges()
	return line.left(MOST_TITLE) if line != "" else NO_TITLE


## [param rows] as lines, the times counted back from the last one: "-12.3 s  hurt  boar bump  2  (hp 7/10, outdoors 812,340)".
static func history(rows: Array[PlayLog.Row]) -> Array[String]:
	var out: Array[String] = []
	for row: PlayLog.Row in rows.slice(-150):
		out.append("%6.1f s  %s  %s  %s  (hp %d/%d, %s %d,%d)" % [row.t - rows[-1].t, row.kind, row.what, String.num(row.amount, 2), row.hp, row.hp_max, row.place, row.tile.x, row.tile.y])
	return out


static func _cell(text: String) -> String:
	return text.replace("|", "\\|").replace("\n", " ")


func to_dict() -> Dictionary:
	return {"title": title, "body": body, "labels": labels, "comments": comments, "number": number, "commented": commented}


## Null if [param d] isn't a report.
static func from_dict(d: Dictionary) -> BugReport:
	if not d.has("title") or not d.has("body"):
		return null
	var r := BugReport.new()
	r.title = str(d["title"])
	r.body = str(d["body"])
	r.labels.assign(d.get("labels", []))
	r.comments.assign(d.get("comments", []))
	r.number = int(d.get("number", 0))
	r.commented = int(d.get("commented", 0))
	return r


# ------------------------------------------------------------------ on the device

## Keeps it until it is sent. Returns the file, or "" if there is no room.
func save(root: String = FOLDER) -> String:
	DirAccess.make_dir_recursive_absolute(root)
	var path := root.path_join("%d-%d.json" % [int(Time.get_unix_time_from_system()), Time.get_ticks_msec()])
	return path if write_to(path) else ""


## Into a new file first, which then takes the old one's place.
func write_to(path: String) -> bool:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null or not f.store_string(JSON.stringify(to_dict())):
		return false
	f.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK


## The files of the reports that wait to be sent, oldest first.
static func waiting(root: String = FOLDER) -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(root):
		for file: String in DirAccess.get_files_at(root):
			if file.ends_with(".json"):
				out.append(root.path_join(file))
	out.sort()
	return out


static func read(path: String) -> BugReport:
	return from_dict(PixelAssets.parse_json(FileAccess.get_file_as_string(path)))
