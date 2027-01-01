extends TestCase
## What changed since the player last looked, however many updates they skipped.

const NEWS := """{"builds": [
	{"build": 1460, "time": 1798800000, "changes": ["Third"]},
	{"build": 1456, "time": 1798796400, "changes": ["Second", "Second too"]},
	{"build": 1451, "time": 1798700000, "changes": ["First"]}]}"""


func test_only_what_came_since_is_unread() -> void:
	var news := WhatsNew.parse(NEWS)
	eq(news.newest(), 1460)
	eq([news.unread(0), news.unread(1451), news.unread(1455), news.unread(1456), news.unread(1460), news.unread(1500)], [4, 3, 3, 1, 0, 0])
	eq(WhatsNew.parse("{\"builds\": []}").newest(), 0, "a build that wasn't made by CI")


func test_how_far_google_play_is_behind() -> void:
	var news := WhatsNew.parse(NEWS)
	eq(news.behind(1460), "Google Play has all of this")
	eq(news.behind(1470), "Google Play has all of this", "only things behind the scenes came since")
	eq(news.behind(1457), "Google Play is 1 version behind (build 1457)")
	eq(news.behind(1451), "Google Play is 2 versions behind (build 1451)")
	eq(news.behind(0), "Google Play: couldn't check")


func test_day_by_day() -> void:
	var told: Array = WhatsNew.parse(NEWS).days(1456, 0).map(func(d: WhatsNew.Day) -> Array: return [d.label, d.unread, d.changes.size()])
	eq(told, [["JANUARY 1, 2027", true, 1], ["JANUARY 1, 2027", false, 2], ["DECEMBER 31, 2026", false, 1]])
	eq(WhatsNew.parse(NEWS).days(0, 0).size(), 2, "one day is one heading when none of it was read")
	eq(WhatsNew.parse(NEWS).days(0, -24 * 60)[0].label, "DECEMBER 31, 2026", "by the clock on the wall")


func test_the_notes_of_this_build_can_be_read() -> void:
	var font := PixelAssets.parse_font(PixelAssets.read_text("res://assets/ui/font5x7.json"))
	for b: WhatsNew.Build in WhatsNew.load_own().builds:
		for change: String in b.changes:
			for letter: String in change.to_upper():
				check(font.glyphs.has(letter), "the font has no %s: %s" % [letter, change])


func _unread_on_title(seen: int, games: Array[SavedGame]) -> int:
	var title := TitleView.new()
	title._settings = Stores.Settings.new()
	title._settings.whats_new_seen = seen
	title._games = games
	title._load_whats_new(WhatsNew.parse(NEWS))
	var count := title._unread
	title.free()
	return count


func test_what_the_title_counts() -> void:
	eq(_unread_on_title(-1, [] as Array[SavedGame]), 0, "nothing is a change to a new player")
	eq(_unread_on_title(-1, [SavedGame.new()] as Array[SavedGame]), 4, "somebody who played before this screen existed")
	eq(_unread_on_title(1456, [SavedGame.new()] as Array[SavedGame]), 1)


func test_it_scrolls_to_the_end_and_is_read() -> void:
	var path := Stores.Settings.PATH
	var kept := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var long: Array[Dictionary] = []
	for i: int in 200:
		long.append({"build": 1000 + i, "time": 1798800000, "changes": ["Something else is different now"]})
	var view := WhatsNewView.new()
	view.news = WhatsNew.parse(JSON.stringify({"builds": long}))
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	if not view.is_node_ready():
		view._ready()
	eq(Stores.Settings.new().whats_new_seen, 1199, "read once it was open")
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	view._input(finger)
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(0.0, -50.0)
	view._input(drag)
	eq(view._at, 50.0, "follows the finger")
	drag.relative = Vector2(0.0, 500.0)
	view._input(drag)
	eq(view._at, 0.0, "not past the top")
	drag.relative = Vector2(0.0, -1000000.0)
	view._input(drag)
	near(view._at, view._high - view._window.size.y, 0.01, "nor past the end")
	check(view._at > 0.0, "there was something to scroll")
	view.free()
	if kept.is_empty():
		DirAccess.remove_absolute(path)
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(kept)
		f.close()
