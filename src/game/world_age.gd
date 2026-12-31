class_name WorldAge
extends RefCounted
## What newer worlds have that a stored one can never get, for the label on a hero's card (David, Dec 27: UP TO DATE or OLDER
## WORLD). assets/content/world_changes.json lists those changes; a new world stores which of them it was made with.
## Changes that reach every game, or land nobody has seen yet, don't belong there: a world isn't older for those.

const FILE := "made.bin"
const PATH := "res://assets/content/world_changes.json"
## Worlds from before they stored it can still have this one: their roads tell.
const OLD_ROADS := "old_roads"


class Change:
	extends RefCounted
	var id: String = ""
	## What an older world lacks, as its card says it.
	var text: String = ""


## All of them, the oldest first.
static func changes() -> Array[Change]:
	var out: Array[Change] = []
	for d: Dictionary in PixelAssets.parse_json(PixelAssets.read_text(PATH)).get("changes", []):
		var c := Change.new()
		c.id = str(d["id"])
		c.text = str(d["text"])
		out.append(c)
	return out


## What a world made now stores: everything in it, and by which build.
static func made_now() -> PackedByteArray:
	var info: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://build_info.json"))
	return var_to_bytes({"has": changes().map(func(c: Change) -> String: return c.id), "build": int(info.get("build", 0))})


## What the world in [param folder] lacks, the newest first; empty: it is up to date.
static func missing(folder: String, def: WorldDef) -> Array[Change]:
	var path := folder.path_join(FILE)
	var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	var has: Array = (stored as Dictionary).get("has", []) if stored is Dictionary else []
	if not stored is Dictionary:
		var plan := LandStore.stored_plan(folder, def)
		if plan != null and has_old_roads(plan):
			has = [OLD_ROADS]
	var out := changes().filter(func(c: Change) -> bool: return not has.has(c.id))
	out.reverse()
	return out


## Those roads end in the open, all others in a town.
static func has_old_roads(plan: WorldPlan) -> bool:
	var towns: Dictionary[int, bool] = {}
	for f: WorldPlan.Placed in plan.features:
		if f.site != Vector2i.ZERO:
			towns[plan.index(f.cell)] = true
	return plan.roads.any(func(road: PackedInt32Array) -> bool: return not towns.has(road[-1]))
