class_name MoveIn
extends RefCounted
## The game moved to an app with another package name, which starts empty: its first start brings the saved games over from the
## old app (SavesReader.kt in the updater plugin). Has to run before anything reads or writes user://.

const PLUGIN := "PixelUpdater"

## What the title says about it, until the app is closed.
static var news: Array[String] = []


static func run() -> void:
	if Engine.has_singleton(PLUGIN):
		var result := str(Engine.get_singleton(PLUGIN).call("bringSavesOver"))
		if result != "":
			print("Moving in: ", result)
		news = lines(result)


## [param result] in words (see SavesReader.bring).
static func lines(result: String) -> Array[String]:
	if result.begins_with("brought:"):
		return ["Your saved games are here now.", "You can remove the old Pixel RPG app."]
	if result == "old_app_too_old":
		return ["Your saved games are still in the old Pixel RPG app.", "Open it, update it, then start this one again."]
	if result.begins_with("error:"):
		return ["Your saved games couldn't be brought over from the old app.", "Keep it, and start this one again to retry."]
	return []
