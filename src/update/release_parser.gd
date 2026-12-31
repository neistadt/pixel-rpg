class_name ReleaseParser
extends RefCounted
## Finds the newest dev build: from CI's latest.json manifest, or from the GitHub releases list.


class AvailableBuild:
	extends RefCounted
	var build_number: int = 0
	var apk_url: String = ""
	## What changed since the installed build, newest first: one entry per build.
	var notes: Array[BuildNote] = []
	## Only when the game has moved to another app: that app's package name, and what it is called.
	var package: String = ""
	var app_name: String = ""


class BuildNote:
	extends RefCounted
	var build_number: int = 0
	## One line per merged change, already cleaned up for the pixel font.
	var changes: Array[String] = []


## Returns null when no usable release exists.
static func latest_build(releases_json: String, tag_prefix: String = "build-") -> AvailableBuild:
	var data: Variant = JSON.parse_string(releases_json)
	if typeof(data) != TYPE_ARRAY:
		return null
	var releases: Array = data
	var best: AvailableBuild = null
	for release: Dictionary in releases:
		if bool(release.get("draft", false)):
			continue
		var tag := str(release.get("tag_name", ""))
		if not tag.begins_with(tag_prefix):
			continue
		var number_text := tag.substr(tag_prefix.length())
		if not number_text.is_valid_int():
			continue
		var number := number_text.to_int()
		var assets: Array = release.get("assets", [])
		for asset: Dictionary in assets:
			if str(asset.get("name", "")).ends_with(".apk"):
				if best == null or number > best.build_number:
					best = AvailableBuild.new()
					best.build_number = number
					best.apk_url = str(asset.get("browser_download_url", ""))
				break
	return best


## Reads CI's latest.json: {"build": N, "apk_url": "...", "notes": [{"build": N, "changes":
## ["..."]}, ...]}; new-app.json also has "package" and "name". Notes are kept only for builds newer than [param installed_build].
## Returns null when unusable.
static func from_manifest(manifest_json: String, installed_build: int = 0) -> AvailableBuild:
	var data: Variant = JSON.parse_string(manifest_json)
	if typeof(data) != TYPE_DICTIONARY:
		return null
	var manifest: Dictionary = data
	var number := int(manifest.get("build", 0))
	var url := str(manifest.get("apk_url", ""))
	if number <= 0 or not url.ends_with(".apk"):
		return null
	var build := AvailableBuild.new()
	build.build_number = number
	build.apk_url = url
	build.package = str(manifest.get("package", ""))
	build.app_name = str(manifest.get("name", ""))
	var notes: Variant = manifest.get("notes", [])
	if typeof(notes) == TYPE_ARRAY:
		var entries: Array = notes
		for entry: Variant in entries:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var note := _parse_note(entry as Dictionary)
			if note != null and note.build_number > installed_build:
				build.notes.append(note)
	build.notes.sort_custom(func(a: BuildNote, b: BuildNote) -> bool: return a.build_number > b.build_number)
	return build


static func _parse_note(entry: Dictionary) -> BuildNote:
	var note := BuildNote.new()
	note.build_number = int(entry.get("build", 0))
	var changes: Variant = entry.get("changes", [])
	if note.build_number <= 0 or typeof(changes) != TYPE_ARRAY:
		return null
	var lines: Array = changes
	for line: Variant in lines:
		var text := clean_change(str(line))
		if not text.is_empty():
			note.changes.append(text)
	return note


## A commit subject made readable on the title: drops the trailing PR number "(#50)".
static func clean_change(subject: String) -> String:
	var text := subject.strip_edges()
	var re := RegEx.create_from_string("\\s*\\(#\\d+\\)$")
	return re.sub(text, "").strip_edges()
