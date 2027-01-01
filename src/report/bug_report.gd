class_name BugReport
extends RefCounted
## A bug or an idea that a player sends from the game: their words, what they were playing on and, unless they say no, files. With a bug
## that is all that is needed to see it again, and what happened last; with an idea only the picture. The server keeps them
## for David alone; `scripts/bug_report.py` gets them (docs/bug-reports.md).
##
## This only writes it and keeps it on the device; [BugSender] sends it.

const TITLE_PREFIX := "[Bug] "
const IDEA_PREFIX := "[Idea] "
const FOLDER := "user://bug_reports"
const NO_TITLE := "No title"
## GitHub takes 256 and 65536 characters.
const MOST_TITLE := 200
const MOST_WORDS := 20000
## The server puts the picture and the links to the files here.
const FILES := "<!-- files -->"

var title: String = ""
var body: String = ""
## Name (.webp, .run, .json or .txt) -> bytes.
var files: Dictionary[String, PackedByteArray] = {}


## [param facts]: name -> text, for the table. [param rows]: what happened lately. [param along]: what goes along, empty if the player
## keeps it to themselves or there is nothing ([param why_not] says which).
static func write(typed_title: String, words: String, facts: Dictionary, rows: Array[PlayLog.Row], along: Dictionary[String, PackedByteArray], why_not: String = "", is_idea: bool = false) -> BugReport:
	var r := BugReport.new()
	r.title = (IDEA_PREFIX if is_idea else TITLE_PREFIX) + title_of(typed_title, words)
	r.files = along
	var text := words.strip_edges().left(MOST_WORDS)
	var out: Array[String] = [text if text != "" else "_No description._", "", FILES if not along.is_empty() else "No %s: %s." % ["picture" if is_idea else "recording", why_not], "", "| | |", "|---|---|"]
	for key: String in facts:
		out.append("| %s | %s |" % [key, _cell(str(facts[key]))])
	if not along.is_empty() and not rows.is_empty():
		out.append_array(["", "<details><summary>What happened last</summary>", "", "```"])
		out.append_array(history(rows.filter(func(row: PlayLog.Row) -> bool: return row.t >= rows[-1].t - PlayRecorder.KEEP)).slice(-150))
		out.append_array(["```", "", "</details>"])
	r.body = "\n".join(out)
	return r


## What the player typed as a title, else the start of their description.
static func title_of(typed: String, words: String) -> String:
	var line := " ".join(typed.split("\n", false)).strip_edges()
	for prefix: String in [TITLE_PREFIX.strip_edges(), IDEA_PREFIX.strip_edges()]:
		if line.to_lower().begins_with(prefix.to_lower()):
			line = line.substr(prefix.length()).strip_edges()
	if line == "":
		line = words.strip_edges().get_slice("\n", 0).left(60).strip_edges()
	return line.left(MOST_TITLE) if line != "" else NO_TITLE


## [param rows] as lines, the times counted back from the last one: "-12.3 s  hurt  boar bump  2  (hp 7/10, outdoors 812,340)".
static func history(rows: Array[PlayLog.Row]) -> Array[String]:
	var out: Array[String] = []
	for row: PlayLog.Row in rows:
		out.append("%6.1f s  %s  %s  %s  (hp %d/%d, %s %d,%d)" % [row.t - rows[-1].t, row.kind, row.what, String.num(row.amount, 2), row.hp, row.hp_max, row.place, row.tile.x, row.tile.y])
	return out


## Which of the two apps this is.
static func app() -> String:
	return "from Google Play" if TitleView.from_play else "Faethorne Test" if TitleView.is_test else "run from the sources"


## For a report from outside a game.
static func last_world() -> String:
	var last := Stores.Settings.new().world_seed
	return "seed %d, the last one played" % last if last > 0 else "none yet"


static func _cell(text: String) -> String:
	return text.replace("|", "\\|").replace("\n", " ")


func to_dict() -> Dictionary:
	var texts: Dictionary[String, String] = {}
	for name: String in files:
		texts[name] = Marshalls.raw_to_base64(files[name])
	return {"title": title, "body": body, "files": texts}


## Null if [param d] isn't a report.
static func from_dict(d: Dictionary) -> BugReport:
	if not d.has("title") or not d.has("body"):
		return null
	var r := BugReport.new()
	r.title = str(d["title"])
	r.body = str(d["body"])
	var texts: Dictionary = d.get("files", {})
	for name: String in texts:
		r.files[name] = Marshalls.base64_to_raw(str(texts[name]))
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
