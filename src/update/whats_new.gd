class_name WhatsNew
extends RefCounted
## What changed in each build up to this one, for players. CI writes whats_new.json from the titles of the merged pull
## requests before it builds the game (scripts/whats_new.py), so it needs no network.

const PATH := "res://whats_new.json"
const MONTHS: PackedStringArray = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]


class Build:
	extends RefCounted
	var number: int = 0
	## Unix seconds.
	var time: int = 0
	var changes: Array[String] = []


## What changed on one day, and whether the player has read it.
class Day:
	extends RefCounted
	var label: String = ""
	var unread: bool = false
	var changes: Array[String] = []


## Newest first.
var builds: Array[Build] = []


static func load_own() -> WhatsNew:
	return parse(PixelAssets.read_text(PATH))


static func parse(json: String) -> WhatsNew:
	var news := WhatsNew.new()
	var list: Array = PixelAssets.parse_json(json).get("builds", [])
	for d: Dictionary in list:
		var b := Build.new()
		b.number = int(d["build"])
		b.time = int(d["time"])
		b.changes.assign(d["changes"] as Array)
		news.builds.append(b)
	news.builds.sort_custom(func(a: Build, b: Build) -> bool: return a.number > b.number)
	return news


## The newest build that changed something for players (0 = none).
func newest() -> int:
	return 0 if builds.is_empty() else builds[0].number


## Where the newest build on Google Play is from here, in words. "Versions" are the builds that changed something for players.
## [param on_play]: 0 if that couldn't be found out.
func behind(on_play: int) -> String:
	if on_play <= 0:
		return "Google Play: couldn't check"
	var count := builds.filter(func(b: Build) -> bool: return b.number > on_play).size()
	if count == 0:
		return "Google Play has all of this"
	return "Google Play is %d %s behind (build %d)" % [count, "version" if count == 1 else "versions", on_play]


## How many changes came after build [param seen].
func unread(seen: int) -> int:
	var count := 0
	for b: Build in builds:
		if b.number > seen:
			count += b.changes.size()
	return count


## Day by day, newest first, by a clock [param bias] minutes from UTC. A day of which only a part was read comes twice.
func days(seen: int, bias: int) -> Array[Day]:
	var found: Array[Day] = []
	for b: Build in builds:
		var date: Dictionary = Time.get_date_dict_from_unix_time(b.time + bias * 60)
		var label := "%s %d, %d" % [MONTHS[int(date["month"]) - 1], int(date["day"]), int(date["year"])]
		var is_unread := b.number > seen
		if found.is_empty() or found[-1].label != label or found[-1].unread != is_unread:
			var day := Day.new()
			day.label = label
			day.unread = is_unread
			found.append(day)
		found[-1].changes.append_array(b.changes)
	return found
