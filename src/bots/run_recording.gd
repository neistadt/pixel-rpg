class_name RunRecording
extends RefCounted
## A run (a bot's, for now) that can be watched again in the real game, on any device: the
## place, the rules' data as it was, what the thumbs did in every step ([HeroControls]), and a
## [WorldSnapshot] every few seconds. The thumbs play the game again; the snapshots put
## right what differs between machines or builds, and let you start anywhere.
##
## It is a file of plain data (no code), so one from the internet is safe to open.

const FORMAT := 1
## Rule steps between two snapshots.
const FRAME_EVERY := 240
## Nothing larger is opened.
const MOST_BYTES := 64 * 1024 * 1024
## The rules' data a recording brings along, so that later changes don't change the run.
const CONTENT: Array[String] = ["content/enemies.json", "content/animals.json", "content/weapons.json",
	"content/shields.json", "content/arrows.json", "content/pickups.json", "content/stats.json"]
const INTS_PER_CHANGE := 6
## What [member info] says "kind" is for the last moments of a player's game, sent with a bug ([PlayRecorder]).
const REPORT := "report"

## What it shows, for lists: id, bot, style, goal, result, seconds... (see [method BotRun.info]).
var info: Dictionary = {}
var tuning: Dictionary = {}
var gear: Dictionary = {}
## The hero's look ([member GameWorld.look]).
var look: Dictionary = {}
var world_seed: int = 0
## Path in assets -> its text ([constant CONTENT]).
var content: Dictionary = {}
## The larger world it was in: file name -> bytes of its folder ([LandStore]). Empty: an arena.
var land: Dictionary = {}
var arena: Dictionary = {}
## Rule steps, and how many of them make a second.
var steps: int = 0
var step_rate: int = 120
## See [member HeroControls.fine].
var fine: int = 1
## Every change of the thumbs: step, thumb x, thumb y, acts, way, stat.
var changes: PackedInt32Array = []
## [step, [WorldSnapshot], bytes of a [SavedGame] (empty in an arena)], in order.
var frames: Array[Array] = []
## Moments worth jumping to: [step, what].
var marks: Array[Array] = []
## What was on the screen when a bug was reported (WebP), or empty.
var picture: PackedByteArray = []
var _last: Vector2i = Vector2i.ZERO
var _known: Dictionary = {}


func note_controls(step: int, c: HeroControls) -> void:
	if c.thumb == _last and c.acts == 0:
		return
	_last = c.thumb
	changes.append_array([step, c.thumb.x, c.thumb.y, c.acts, c.way, c.stat])


## Adds how [param w] is before step [param step]. Enemies that did nothing since the last one take
## no room.
func add_frame(step: int, w: GameWorld, ranged: bool) -> void:
	add_snapshot(step, WorldSnapshot.take(w, ranged), SavedGame.of(w))


## The same with a [param s] from [method WorldSnapshot.take], which it changes.
func add_snapshot(step: int, s: Dictionary, game: SavedGame) -> void:
	var known: Dictionary = {}
	var list: Array = []
	for d: Dictionary in s["enemies"]:
		var uid := int(d["uid"])
		list.append(uid if _known.get(uid) == d else d)
		known[uid] = d
	_known = known
	s["enemies"] = list
	frames.append([step, s, game.to_bytes() if game != null else PackedByteArray()])


func to_bytes() -> PackedByteArray:
	var raw := var_to_bytes({
		"info": info, "tuning": tuning, "gear": gear, "look": look, "seed": world_seed, "content": content, "land": land, "arena": arena,
		"steps": steps, "rate": step_rate, "changes": changes, "frames": frames, "marks": marks, "fine": fine, "picture": picture,
	})
	return var_to_bytes([FORMAT, raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD)])


## Null if [param bytes] isn't a recording this build can show.
static func from_bytes(bytes: PackedByteArray) -> RunRecording:
	var outer: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not outer is Array or (outer as Array).size() != 3 or not (outer as Array)[0] is int or int((outer as Array)[0]) != FORMAT:
		return null
	var parts: Array = outer
	if not parts[1] is int or not parts[2] is PackedByteArray or int(parts[1]) <= 0 or int(parts[1]) > MOST_BYTES:
		return null
	var raw := (parts[2] as PackedByteArray).decompress(int(parts[1]), FileAccess.COMPRESSION_ZSTD)
	var inner: Variant = bytes_to_var(raw) if raw.size() == int(parts[1]) else null
	if not inner is Dictionary:
		return null
	var d: Dictionary = inner
	var r := RunRecording.new()
	r.info = d["info"]
	r.tuning = d["tuning"]
	if not r.tuning.has("stayDead"):
		# From before killed monsters stayed dead.
		r.tuning["stayDead"] = false
	r.gear = d["gear"]
	r.look = d["look"]
	r.world_seed = int(d["seed"])
	r.content = d["content"]
	r.land = d["land"]
	r.arena = d["arena"]
	r.steps = int(d["steps"])
	r.step_rate = int(d["rate"])
	r.changes = d["changes"]
	r.frames.assign(d["frames"])
	r.marks.assign(d["marks"])
	r.fine = maxi(1, int(d.get("fine", 1)))
	r.picture = d.get("picture", PackedByteArray())
	var known: Dictionary = {}
	for f: Array in r.frames:
		var s: Dictionary = f[1]
		var now: Dictionary = {}
		var list: Array[Dictionary] = []
		for e: Variant in s["enemies"]:
			var one: Dictionary = known[e] if e is int else e
			list.append(one)
			now[int(one["uid"])] = one
		s["enemies"] = list
		known = now
	return r


## The last moments of a player's game, not a bot's run.
func is_report() -> bool:
	return str(info.get("kind", "")) == REPORT


func seconds() -> float:
	return float(steps) / step_rate


## The last snapshot at or before [param step].
func frame_before(step: int) -> int:
	var k := 0
	while k + 1 < frames.size() and int(frames[k + 1][0]) <= step:
		k += 1
	return k


## Reads the file [param path] of the assets as it was then.
func text(path: String) -> String:
	return str(content.get(path, ""))


## Writes the land into the empty folder [param folder].
func unpack_land(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for old: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(old))
	for file: String in land:
		# Names only, never a path out of the folder.
		if not file.is_valid_filename() or not file.ends_with(".bin"):
			continue
		var f := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
		if f != null:
			f.store_buffer(land[file])


## Takes the world in [param folder] along, as if nobody had seen any of it or cleared anything away yet.
func pack_land(folder: String, terrain: TerrainDef, fort: FortDef) -> void:
	for file: String in DirAccess.get_files_at(folder):
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
		if file == LandStore.PLAN_FILE or file.ends_with(LandStore.COVE_FILE) or file.ends_with(LandStore.HOME_FILE) or file.ends_with(LandStore.BEGUN_FILE):
			land[file] = bytes
		elif file.begins_with("land_"):
			var chunks: Dictionary = bytes_to_var(bytes)
			for at: Vector2i in chunks:
				var c := LandChunk.from_bytes(chunks[at], terrain)
				c.seen.fill(0)
				for i: int in LandChunk.CELLS:
					c.trees[i] &= ~LandChunk.CUT
				chunks[at] = c.to_bytes(terrain)
			land[file] = var_to_bytes(chunks)
		elif file.begins_with("dungeon_"):
			var site := DungeonSite.from_bytes(bytes, fort)
			if site != null:
				var none := PackedByteArray()
				none.resize(site.map.width * site.map.height)
				land[file] = site.to_bytes(none)


## Takes along the part of the world in [param folder] that was in play while the hero was on [param tiles], as it is now.
func pack_land_near(folder: String, def: WorldDef, tiles: Array[Vector2i]) -> void:
	var plan := LandStore.stored_plan(folder, def)
	var chunks: Dictionary[Vector2i, bool] = {}
	var around := Rect2i(tiles[0], Vector2i.ONE)
	for tile: Vector2i in tiles:
		# One more on each side: the window in play moves with the hero.
		var corner := LandStream.corner_for(tile) - Vector2i.ONE
		for y: int in LandWindow.CHUNKS + 2:
			for x: int in LandWindow.CHUNKS + 2:
				chunks[corner + Vector2i(x, y)] = true
		around = around.merge(Rect2i(corner * LandChunk.SIZE, Vector2i.ONE * (LandWindow.CHUNKS + 2) * LandChunk.SIZE))
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".bin") or file == SavedGame.FILE:
			continue
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
		var name := file.get_basename().split("_")
		if name[0] == "land":
			var group := Vector2i(int(name[1]), int(name[2]))
			var stored: Variant = bytes_to_var(bytes) if around.intersects(Rect2i(group * LandStore.GROUP * LandChunk.SIZE, Vector2i.ONE * LandStore.GROUP * LandChunk.SIZE)) else null
			var near: Dictionary = {}
			for at: Vector2i in stored if stored is Dictionary else {}:
				if chunks.has(at):
					near[at] = stored[at]
			if near.is_empty():
				continue
			bytes = var_to_bytes(near)
		elif name[0] == "dungeon" and not around.grow(FortSite.FAR + FortPlan.MOST).has_point(plan.tile_of(Vector2i(int(name[1]), int(name[2])))):
			continue
		elif file == LandStore.PLAN_FILE:
			# Rivers and slopes look a little further than the land they are on.
			var from := around.position / plan.cell_tiles
			plan.keep_only(Rect2i(from, around.end / plan.cell_tiles - from).grow(12))
			bytes = plan.to_bytes(def)
		land[file] = bytes


## The arena [param map] as data, and back.
static func pack_arena(map: DungeonMap) -> Dictionary:
	return {"size": Vector2i(map.width, map.height), "solid": map._solid, "start": Vector2i(map.start_x, map.start_y),
		"boss": map.boss_room, "doors": map.door_cells}


static func unpack_arena(d: Dictionary) -> DungeonMap:
	var size: Vector2i = d["size"]
	var start: Vector2i = d["start"]
	var map := DungeonMap.new(size.x, size.y, d["solid"], start.x, start.y)
	map.boss_room = d["boss"]
	map.door_cells = d["doors"]
	return map
