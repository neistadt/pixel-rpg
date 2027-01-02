class_name LandStore
extends RefCounted
## A larger world in storage: its plan and every chunk of land the hero has come near,
## compressed, in one folder per world. Land is made the first time it is needed and read
## back ever after, so a world stays as it was even when an update makes land differently
## (David, Dec 22). The hero's own changes to the land will go in the same place.
##
## Chunks are grouped into files of [constant GROUP] x [constant GROUP], and only the ones
## around the hero are kept in memory, so a world can be as large as it likes. Use it from
## one thread at a time ([LandStream] does).

const FOLDER := "user://worlds"
const GROUP := 8
const PLAN_FILE := "plan.bin"
const ATLAS_FILE := "map.bin"
const COVE_FILE := "cove.bin"
const HOME_FILE := "home.bin"
## The set place ([WorldDef.SetPlace]) of the [Cove].
const FIRST_BEACH := "first_beach"
const WAYPOINT_FILE := "waypoints.bin"
const BEGUN_FILE := "begun.bin"
## Added to the name of the file before the newest one, where that is kept.
const OLD := ".old"
## Chunks this far from the hero (in chunks) leave the memory.
const KEEP := 6

var plan: WorldPlan
var world: WorldDef
var terrain: TerrainDef
## Chunks made and chunks read back from storage since the start (for tests and logs).
var made: int = 0
var read: int = 0
## What stands about in this world, or null for nothing (see [method start_scene]).
var scenery: SceneryDef = null
var _start_scene: Scenery.Placed = null
## The rock around the start ([method start_cove]), and whether it was looked for yet.
var _cove: Cove = null
var _cove_known: bool = false
## Which kind it is, instead of what the world has ([method CoveDef.varied]; tests and pictures).
var cove_kind: String = ""
## The home at the end of the road from there ([method start_home]), and what it looks like.
var home_kind: String = "farm"
var homes: HomeDef = null
## What towns are made of, and what is told in them. Null: there are none.
var towns: TownDef = null
var tales: TownTales = null
## What its shops have to eat and drink.
var foods: Array[FoodDef] = []
## Lower left tile -> [TownSite].
var _towns: Dictionary[Vector2i, TownSite] = {}
## Towns besides those in the plan: [people, lower left tile] (tests and pictures).
var extra_towns: Array[Array] = []
var _home: Homestead = null
var _home_known: bool = false
## Found along with the beach ([method _cove_with_home]), not arranged yet.
var _new_home: Homestead = null
var _waypoints: WaypointSites = null
var _signs: RoadSigns = null
## Whose hero walks here, where everybody starts somewhere else ([member WorldPlan.origins]; "" = all
## start in one place). The first beach and the neighbor are theirs alone, and stored under their name.
var _people: String = ""
## Nobody of theirs ever walked in this world before.
var _new_world: bool = true
## What its dungeons, forts and towns are called.
var names: PlaceNames
## What the planned dungeons are like (none = there are none), by feature id, how many floors all of them
## get (0 = as many as their zone's difficulty says) and the most ways down per floor.
var dungeon_defs: Dictionary = {}
var dungeon_floors: int = 0
var most_stairs: int = 3
## How many trees new land gets (1 = as the data says).
var tree_amount: float = 1.0:
	set(value):
		tree_amount = value
		_maker.tree_amount = value
## How many broken branches lie about in new land (1 = as the data says).
var branch_amount: float = 1.0:
	set(value):
		branch_amount = value
		_maker.branch_amount = value
var _levels: int
## Plan cell -> [DungeonSite], or null where the land had no room.
var _dungeons: Dictionary = {}
var _maker: LandMaker
## "" = nothing is written (tests, screenshots).
var _folder: String
## Chunk -> [LandChunk].
var _chunks: Dictionary = {}
## Group -> { cell in the group -> stored bytes }.
var _groups: Dictionary = {}


## The folder of the world [param seed_value] planned with [param options]; other sizes make
## another world.
static func folder_for(seed_value: int, options: WorldPlanner.Options) -> String:
	return "%s/%d-%s" % [FOLDER, seed_value, options.key()]


## The seed of the world in [param folder], as [method folder_for] put it there.
static func seed_of(folder: String) -> int:
	return folder.get_file().get_slice("-", 0).to_int()


## The stored plan of a world, or null if it was never walked in.
static func stored_plan(folder: String, world: WorldDef) -> WorldPlan:
	var path := folder.path_join(PLAN_FILE)
	if folder == "" or not FileAccess.file_exists(path):
		return null
	return WorldPlan.from_bytes(FileAccess.get_file_as_bytes(path), world)


## The world [param seed_value] planned with [param options]: as it was stored in
## [param folder] if it was ever walked in, else planned now. [param people] is the hero's race.
static func plan_for(folder: String, world: WorldDef, options: WorldPlanner.Options, seed_value: int, people: String = "", progress: WorldPlanner.Progress = null) -> WorldPlan:
	var stored := stored_plan(folder, world)
	if stored == null:
		return WorldPlanner.plan(world, options, seed_value, people, progress)
	stored.begin(people)
	return stored


## [param world_plan] knows whose hero it is ([method WorldPlan.begin]).
func _init(world_plan: WorldPlan, world_def: WorldDef, terrain_def: TerrainDef, folder: String = "") -> void:
	plan = world_plan
	world = world_def
	terrain = terrain_def
	names = PlaceNames.new(world, plan)
	_levels = world.difficulty_levels
	_folder = folder
	# Worlds from before all towns were joined get those roads now, for good.
	if PeoplePlanner.new(plan, world, 0.0).join_towns() and _folder != "" and FileAccess.file_exists(_folder.path_join(PLAN_FILE)):
		_write(PLAN_FILE, plan.to_bytes(world))
	_maker = LandMaker.new(plan, world, terrain)
	_new_world = _folder == "" or not FileAccess.file_exists(_folder.path_join(PLAN_FILE))
	if _folder != "" and _new_world:
		DirAccess.make_dir_recursive_absolute(_folder)
		_write(PLAN_FILE, plan.to_bytes(world))
		_write(WorldAge.FILE, WorldAge.made_now())
	if plan.people != "":
		_people = plan.people
		_new_world = _folder == "" or not FileAccess.file_exists(_folder.path_join(_own(BEGUN_FILE)))
		if _folder != "" and _new_world:
			_write(_own(BEGUN_FILE), PackedByteArray([1]))


func folder() -> String:
	return _folder


## The name of a file about the start, which each people has its own of.
func _own(file: String) -> String:
	return file if _people == "" else "%s_%s" % [_people, file]


## The land at [param at]: from memory, from storage, or made now.
func chunk(at: Vector2i) -> LandChunk:
	var c := _known(at)
	if c != null:
		return c
	# Land from before an update, and land fitted to it, is as it is: grow out of it.
	var beside: Dictionary = {}
	for side: Vector2i in LandMaker.SIDES:
		var other := _known(at + side)
		if other != null and other.version != LandMaker.VERSION:
			beside[side] = other
	c = _maker.make(at, beside)
	made += 1
	_chunks[at] = c
	return c


## See [method LandMaker.lay_roads].
func lay_roads(area: Rect2i, ground: PackedByteArray, solid: PackedByteArray, trees: PackedByteArray) -> PackedByteArray:
	return _maker.lay_roads(area, ground, solid, trees)


## See [method LandMaker.has_road_by].
func has_road_by(tile: Vector2i, reach: float) -> bool:
	return _maker.has_road_by(tile, reach)


## See [member LandMaker.bridges].
func bridges() -> Array[LandMaker.Bridge]:
	return _maker.bridges


## See [member LandMaker.traced].
func roads() -> Array[PackedVector2Array]:
	return _maker.traced


## See [member LandMaker.wear].
func road_wear() -> RoadWear:
	return _maker.wear


## Every road there is, also the one to the first neighbor's: pairs of points (tiles).
func road_lines() -> PackedVector2Array:
	var out := PackedVector2Array()
	var cove := start_cove()
	var lines := _maker.road_lines()
	for k: int in range(0, lines.size(), 2):
		# None on the first beach and its way out.
		if cove == null or cove.at(Vector2i(lines[k])) == Cove.NOTHING:
			out.append_array([lines[k], lines[k + 1]])
	var home := start_home()
	if home != null:
		for way: Array[Vector2i] in [home.road, home.branch, home.path]:
			for k: int in range(1, way.size()):
				# They are two wide, from these tiles on.
				out.append_array([Vector2(way[k - 1] + Vector2i.ONE), Vector2(way[k] + Vector2i.ONE)])
	return out


## Where the hero washed ashore: the wreck and the tile beside it.
func start_scene() -> Scenery.Placed:
	if _start_scene == null:
		_start_scene = Scenery.Placed.new()
		_start_scene.hero = plan.tile_of(plan.start)
		if scenery != null and scenery.scenes.has("shipwreck"):
			_start_scene = Scenery.on_shore(self, scenery.scenes["shipwreck"], _start_scene.hero)
	return _start_scene


## Is the start on a beach that is shut in ([method start_cove])? Without working that out.
func is_shut_in() -> bool:
	return scenery != null and scenery.cove != null and (_new_world or (_folder != "" and FileAccess.file_exists(_folder.path_join(_own(COVE_FILE)))))


## The rock around the beach where the hero washed ashore, or null: worlds from before it was
## built stay as they are, and in some there is no room for it.
func start_cove() -> Cove:
	if _cove_known:
		return _cove
	_cove_known = true
	var path := _folder.path_join(_own(COVE_FILE))
	if _folder != "" and FileAccess.file_exists(path):
		_cove = Cove.from_bytes(FileAccess.get_file_as_bytes(path))
		if _cove != null:
			_cove.join_gate()
			_cove.open_sea(self)
	elif _new_world and scenery != null and scenery.cove != null:
		_cove = _cove_with_home()
		if _cove != null and _folder != "":
			_write(_own(COVE_FILE), _cove.to_bytes())
	return _cove


## The beach whose way out leads to where the first home and its road have room (David, Dec 24: one ended on a
## headland, with neither). Where no way does, the best one.
func _cove_with_home() -> Cove:
	var best: Cove = null
	var but: Array[Vector2i] = []
	# Each start of each world has its own kind of beach and valley.
	var def := scenery.cove.varied(hash([plan.world_seed, plan.people]), cove_kind)
	# The world is planned around it, with land kept for it this way. In worlds planned before that it has to look for some.
	var kept := plan.place_of(FIRST_BEACH, plan.people)
	if kept != null:
		but = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
		but.erase(kept.inland)
	while but.size() < 4:
		var c := Cove.around(self, start_scene(), def, but, kept != null)
		if c == null:
			break
		if best == null:
			best = c
		if homes == null:
			break
		_new_home = Homestead.around(self, c.exit, c)
		if _new_home != null:
			return c
		but.append(c.inland)
	return best


## The home of the hero's first neighbor with its road and the ruins, or null: worlds from before it
## was built, and those with no room for it.
func start_home() -> Homestead:
	if _home_known:
		return _home
	_home_known = true
	if scenery == null or homes == null or not homes.kinds.has(home_kind) or not scenery.scenes.has("home_" + home_kind):
		return null
	var path := _folder.path_join(_own(HOME_FILE))
	var known := _folder != "" and FileAccess.file_exists(path)
	if known:
		_home = Homestead.from_bytes(FileAccess.get_file_as_bytes(path))
	# One from before houses had rooms needs another place.
	if _home == null and (known or _new_world):
		var cove := start_cove()
		_home = _new_home if _new_home != null else Homestead.around(self, cove.exit if cove != null else start_scene().hero, cove)
		if _home != null and _folder != "":
			_write(_own(HOME_FILE), _home.to_bytes())
	if _home != null and not _home.knows_camp and scenery.scenes.has("hunter_camp"):
		_home.find_camp(self)
		if _folder != "":
			_write(_own(HOME_FILE), _home.to_bytes())
	if _home != null and not _home.knows_road and scenery.scenes.has("frozen_cart"):
		var k := plan.roads.find(plan.road_to(plan.first_town(plan.people)))
		_home.find_road_stops(self, roads()[k] if k >= 0 else PackedVector2Array())
		if _folder != "":
			_write(_own(HOME_FILE), _home.to_bytes())
	if _home != null and not _home.knows_ox and scenery.scenes.has("ox_grove"):
		_home.find_ox(self)
		if _folder != "":
			_write(_own(HOME_FILE), _home.to_bytes())
	if _home != null:
		_home.arrange(home_kind, scenery, homes)
	return _home


## The waypoints in [param area] (tiles of the world) or right beside it.
func waypoints_in(area: Rect2i) -> Array[WaypointSites.Site]:
	var path := _folder.path_join(_own(WAYPOINT_FILE))
	if _waypoints == null and _folder != "" and FileAccess.file_exists(path):
		_waypoints = WaypointSites.from_bytes(FileAccess.get_file_as_bytes(path))
	var settled: Array[bool] = [_waypoints == null]
	if _waypoints == null:
		_waypoints = WaypointSites.of(plan, start_home())
	var out := _waypoints.within(self, area, settled)
	if settled[0] and _folder != "":
		_write(_own(WAYPOINT_FILE), _waypoints.to_bytes())
	return out


## The signposts along the roads in [param area] (tiles).
func road_signs_in(area: Rect2i) -> Array[TownSite.Sign]:
	return road_signs().within(self, area) if scenery != null else ([] as Array[TownSite.Sign])


func road_signs() -> RoadSigns:
	if _signs == null:
		_signs = RoadSigns.of(plan, _maker.traced, _maker.bends, start_home(), names)
	return _signs


## The towns that reach into [param area] (tiles).
func towns_in(area: Rect2i) -> Array[TownSite]:
	var out: Array[TownSite] = []
	if towns == null or tales == null:
		return out
	var before: Dictionary[String, int] = {}
	for f: WorldPlan.Placed in plan.features:
		if towns.peoples.has(f.people) and f.site == towns.size:
			var nth: int = before.get(f.people, 0)
			before[f.people] = nth + 1
			_add_town(out, area, f.people, plan.site_of(f).position, f.name, nth)
	for one: Array in extra_towns:
		_add_town(out, area, str(one[0]), one[1], "", int(one[2]) if one.size() > 2 else 0)
	return out


func _add_town(to: Array[TownSite], area: Rect2i, people: String, at: Vector2i, called: String, nth: int) -> void:
	if not Rect2i(at, towns.size).grow(TownSite.EDGE).intersects(area):
		return
	if not _towns.has(at):
		_towns[at] = TownSite.build(towns, tales, people, at, plan.world_seed, called, nth)
	to.append(_towns[at])


## There are dungeons like [param defs] in this world.
func add_dungeons(defs: Array[DungeonDef]) -> void:
	for def: DungeonDef in defs:
		dungeon_defs[def.id] = def


## The dungeons whose rock reaches into [param area] (tiles).
func dungeons_in(area: Rect2i) -> Array[DungeonSite]:
	var out: Array[DungeonSite] = []
	var near := area.grow(FortSite.FAR + FortPlan.MOST)
	for f: WorldPlan.Placed in plan.features:
		if not dungeon_defs.has(f.feature) or not near.has_point(plan.tile_of(f.cell)):
			continue
		var site := _dungeon(f)
		if site != null and site.area().intersects(area):
			out.append(site)
	return out


## The dungeon planned in [param cell], or null.
func dungeon_in(cell: Vector2i) -> DungeonSite:
	for f: WorldPlan.Placed in plan.features:
		if f.cell == cell and dungeon_defs.has(f.feature):
			return _dungeon(f)
	return null


## The planned dungeon [param f]: from storage, or made now.
func _dungeon(f: WorldPlan.Placed) -> DungeonSite:
	if _dungeons.has(f.cell):
		return _dungeons[f.cell]
	var path := _folder.path_join(_dungeon_file(f.cell))
	var site: DungeonSite = null
	if _folder != "" and FileAccess.file_exists(path):
		site = DungeonSite.from_bytes(FileAccess.get_file_as_bytes(path), (dungeon_defs[f.feature] as DungeonDef).fort)
	if site == null:
		var def: DungeonDef = dungeon_defs[f.feature]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([plan.world_seed, f.cell, "floors"])
		var floors := dungeon_floors if dungeon_floors > 0 else def.floors_in_zone(plan.zones[f.zone].difficulty, _levels, rng)
		site = DungeonSite.make(self, f.cell, def, floors, most_stairs)
		if site != null:
			write_dungeon(site, site.map.seen)
	_dungeons[f.cell] = site
	return site


## Stores a dungeon with the cells of it the hero has [param seen].
func write_dungeon(site: DungeonSite, seen: PackedByteArray) -> void:
	if _folder != "":
		_write(_dungeon_file(site.cell), site.to_bytes(seen))


static func _dungeon_file(at: Vector2i) -> String:
	return "dungeon_%d_%d.bin" % [at.x, at.y]


## The chunk if it exists already (in memory or stored), else null.
func _known(at: Vector2i) -> LandChunk:
	if _chunks.has(at):
		return _chunks[at]
	var stored: Dictionary = _group(_group_of(at))
	if not stored.has(at):
		return null
	var c := LandChunk.from_bytes(stored[at], terrain)
	if c != null:
		read += 1
		_chunks[at] = c
	return c


## Marks [param seen] cells (as in [method LandChunk.seen]) of the chunk at [param at].
func remember_seen(at: Vector2i, seen: PackedByteArray) -> void:
	var c := chunk(at)
	if c.seen != seen:
		c.seen = seen
		c.changed = true


## The hero cleared away what grew on [param tile] (of the world): it stays gone.
func uproot(tile: Vector2i) -> void:
	var at := LandChunk.of_tile(tile)
	var c := chunk(at)
	var inside := tile - at * LandChunk.SIZE
	c.trees[inside.y * LandChunk.SIZE + inside.x] |= LandChunk.CUT
	c.changed = true


## Writes what changed.
func save() -> void:
	if _folder == "":
		return
	var touched: Dictionary = {}
	for at: Vector2i in _chunks:
		var c: LandChunk = _chunks[at]
		if c.changed:
			var g := _group_of(at)
			_group(g)[at] = c.to_bytes(terrain)
			c.changed = false
			touched[g] = true
	for g: Vector2i in touched:
		_write(_file_of(g), var_to_bytes(_groups[g]))


## What was stored of the hero's map of this world (empty = nothing), and storing it.
func read_atlas() -> PackedByteArray:
	var path := _folder.path_join(ATLAS_FILE)
	return FileAccess.get_file_as_bytes(path) if _folder != "" and FileAccess.file_exists(path) else PackedByteArray()


func write_atlas(bytes: PackedByteArray) -> void:
	if _folder != "":
		_write(ATLAS_FILE, bytes)


## Stores where the hero is ([SavedGame]), keeping the one before it: this file is written over
## and over, and a phone that dies right then can leave the new one empty. Touches nothing
## else here, so it may run beside other work.
func write_game(bytes: PackedByteArray) -> void:
	if _folder == "":
		return
	var path := _folder.path_join(SavedGame.FILE)
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + OLD)
	_write(SavedGame.FILE, bytes)


## The folders of all stored worlds.
static func worlds(root: String = FOLDER) -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(root):
		for name: String in DirAccess.get_directories_at(root):
			out.append(root.path_join(name))
	return out


## Deletes the stored worlds played longest ago until [param keep] are left (0 = keeps all),
## never [param current]. Returns how many went.
static func forget_worlds(keep: int, current: String, root: String = FOLDER) -> int:
	var gone := 0
	for path: String in too_many(keep, current, root):
		if remove_world(path):
			gone += 1
	return gone


## Deletes the stored world [param path] and its hero for good.
static func remove_world(path: String) -> bool:
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	return DirAccess.remove_absolute(path) == OK


## The worlds [method forget_worlds] would delete.
static func too_many(keep: int, current: String, root: String = FOLDER) -> PackedStringArray:
	var out := PackedStringArray()
	if keep <= 0:
		return out
	var others: Array[Array] = []
	for path: String in worlds(root):
		if path != current:
			others.append([_last_played(path), path])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i: int in range(keep - 1, others.size()):
		out.append(others[i][1])
	return out


## When anything was last stored in the world folder [param path] (unix seconds).
static func _last_played(path: String) -> int:
	var last := 0
	for file: String in DirAccess.get_files_at(path):
		last = maxi(last, FileAccess.get_modified_time(path.path_join(file)))
	return last


## Drops the chunks far from [param at] from memory (call after [method save]).
func forget_far(at: Vector2i) -> void:
	if _folder == "":
		return
	for c: Vector2i in _chunks.keys():
		if maxi(absi(c.x - at.x), absi(c.y - at.y)) > KEEP:
			_chunks.erase(c)
	for g: Vector2i in _groups.keys():
		var middle := g * GROUP + Vector2i(GROUP, GROUP) / 2
		if maxi(absi(middle.x - at.x), absi(middle.y - at.y)) > KEEP + GROUP:
			_groups.erase(g)


static func _group_of(at: Vector2i) -> Vector2i:
	return Vector2i(floori(float(at.x) / GROUP), floori(float(at.y) / GROUP))


static func _file_of(group: Vector2i) -> String:
	return "land_%d_%d.bin" % [group.x, group.y]


func _group(at: Vector2i) -> Dictionary:
	if not _groups.has(at):
		_groups[at] = {}
		var path := _folder.path_join(_file_of(at))
		if _folder != "" and FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
			if stored is Dictionary:
				_groups[at] = stored
	return _groups[at]


## Into a new file first, which then takes the old one's place: a phone that dies halfway
## leaves the old file whole.
func _write(file: String, bytes: PackedByteArray) -> void:
	var path := _folder.path_join(file)
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_error("Can't write %s (error %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_buffer(bytes)
	f.close()
	var error := DirAccess.rename_absolute(path + ".new", path)
	if error != OK:
		push_error("Can't replace %s (error %d)" % [path, error])
