class_name LandStream
extends RefCounted
## Keeps the land around the hero ready in a larger world: makes (or reads back) the next
## [LandWindow] on a background thread before the hero gets there, and stores what is new.
## [GameWorld] asks it every step, and moves over when a window is ready.

const S := LandChunk.SIZE
## The next window is made once the hero is this close (cells) to leaving the middle chunk...
const AHEAD := 11
## ...and taken this far past it, so pacing around on the line doesn't switch back and forth.
const PAST := 4

var store: LandStore
## What the hero knows of the whole world.
var atlas: WorldAtlas
## Work to do on the background thread with a new window before it is used (the view paints
## its shading): func(map: DungeonMap) -> Variant. Its result is in [member dressed].
var dresser: Callable = Callable()
## What [member dresser] made for the window last handed out.
var dressed: Variant = null
## Waiting for a whole new place ([method go_to]): the world stands still.
var loading: bool = false
## Where the hero goes once that is ready (tile in the world).
var target: Vector2i = Vector2i.ZERO
## Where the hero woke up, and comes back to (tile in the world).
var home: Vector2i = Vector2i.ZERO
## Tests: do the work right away instead of on another thread.
var in_step: bool = false
## A recorded run is played again ([RunPlayer]): the next window comes in the very step it did
## then, even if that means waiting for it.
var punctual: bool = false
## Dungeons the hero has been in since they were last stored -> the cells seen of them.
var _explored: Dictionary = {}
## Tiles the hero cleared since the store was last told ([method uproot]).
var _uprooted: Array[Vector2i] = []
var _task: int = -1
## Writing where the hero is ([method keep]).
var _game_task: int = -1
var _corner: Vector2i = Vector2i.ZERO
var _made: DungeonMap = null
var _made_dressed: Variant = null


func _init(land: LandStore) -> void:
	store = land
	atlas = WorldAtlas.new(land.plan)
	atlas.restore(land.read_atlas())


## The window corner that has [param tile] in its middle chunk.
static func corner_for(tile: Vector2i) -> Vector2i:
	return LandChunk.of_tile(tile) - Vector2i.ONE * (LandWindow.CHUNKS / 2)


## Moves the hero to a tile anywhere in the world, once its land is ready.
func go_to(tile: Vector2i) -> void:
	target = tile
	loading = true


## A tile you can stand on, as near as possible to [param tile] in the window [param map].
static func standing_spot(map: DungeonMap, tile: Vector2i) -> Vector2i:
	var at := tile - map.origin
	for r: int in LandWindow.CELLS / 2:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var g := map.ground_at(at.x + dx, at.y + dy)
				if g != null and g.walkable and not g.wade and not g.mire and not map.is_solid(at.x + dx, at.y + dy):
					return Vector2i(at.x + dx, at.y + dy)
	return at


## Each step: [param cell] is the hero's cell on [param map], [param seen] what they have
## seen of it. Returns the window to move to, or null.
func update(map: DungeonMap, cell: Vector2i, seen: PackedByteArray) -> DungeonMap:
	_collect()
	var tile := target if loading else cell + map.origin
	var here := corner_for(tile)
	if _task < 0:
		var want := here
		if not loading and here * S == map.origin:
			# Still in the middle: look at the side(s) the hero is close to.
			var inside := tile - LandChunk.of_tile(tile) * S
			want += Vector2i(int(inside.x >= S - AHEAD) - int(inside.x < AHEAD), int(inside.y >= S - AHEAD) - int(inside.y < AHEAD))
		if (loading or want * S != map.origin) and (_made == null or _corner != want):
			_start(want, map.origin, seen)
	if punctual and _task >= 0 and not loading and here * S != map.origin:
		_finish_land()
		if _corner != here:
			_start(here, map.origin, seen)
			_finish_land()
	# While the work goes on, what it makes isn't ours yet, not even to look at.
	if _task >= 0 or _made == null or _corner != here or here * S == map.origin and not loading:
		return null
	if not loading:
		var middle := here + Vector2i.ONE * (LandWindow.CHUNKS / 2)
		var gone := tile - middle * S
		var moved := here - map.origin / S
		# How deep into the new middle chunk the hero is, from the side they came in.
		var deep := Vector2i(gone.x if moved.x > 0 else S - 1 - gone.x if moved.x < 0 else S, gone.y if moved.y > 0 else S - 1 - gone.y if moved.y < 0 else S)
		if maxi(absi(moved.x), absi(moved.y)) == 1 and mini(deep.x, deep.y) < PAST:
			return null
	var next := _made
	if home == store.plan.tile_of(store.plan.start):
		# The start is planned roughly; now that its land exists it is beside the wreck.
		home = store.start_scene().hero
		if loading and target == store.plan.tile_of(store.plan.start):
			target = home
	for s: Stairwell in next.stairs:
		# Going to where a dungeon was planned means going to its entrance.
		if loading and target == store.plan.tile_of(s.site.cell):
			target = s.site.front()
	dressed = _made_dressed
	# It was made before these went.
	for gone_from: Vector2i in _uprooted:
		next.uproot(gone_from)
	_made = null
	loading = false
	return next


## Stores everything now: the game may be about to close.
## [param game] is where the hero is (null: nowhere to come back to).
func save(map: DungeonMap, seen: PackedByteArray, game: SavedGame = null) -> void:
	finish()
	if game != null:
		store.write_game(game.to_bytes())
	_remember(map.origin, seen)
	for tile: Vector2i in _uprooted:
		store.uproot(tile)
		if _made != null:
			_made.uproot(tile)
	_uprooted.clear()
	_store_explored(_explored)
	_explored = {}
	store.save()
	store.write_atlas(WorldAtlas.pack(atlas.snapshot()))


## Stores where the hero is, in the background: often, so little is lost if the app dies.
func keep(game: SavedGame) -> void:
	_finish_game()
	var bytes := game.to_bytes()
	if in_step:
		store.write_game(bytes)
	else:
		_game_task = WorkerThreadPool.add_task(func() -> void: store.write_game(bytes), false, "save game")


func _finish_game() -> void:
	if _game_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_game_task)
		_game_task = -1


## The hero cleared away what grew on [param tile] (of the world): stored with the next land.
func uproot(tile: Vector2i) -> void:
	_uprooted.append(tile)


## The hero has [param seen] these cells of a dungeon: stored with the next land.
func explored(site: DungeonSite, seen: PackedByteArray) -> void:
	_explored[site] = seen.duplicate()


func _store_explored(dungeons: Dictionary) -> void:
	for site: DungeonSite in dungeons:
		store.write_dungeon(site, dungeons[site])


## The dungeon planned in [param cell] of the plan, wherever the hero is.
func dungeon_at(cell: Vector2i) -> DungeonSite:
	# The background work uses the store too.
	_finish_land()
	return store.dungeon_in(cell)


## The towns that reach into [param area] (tiles of the world), wherever the hero is.
func towns_in(area: Rect2i) -> Array[TownSite]:
	_finish_land()
	return store.towns_in(area)


## Waits for the work in the background.
func finish() -> void:
	_finish_game()
	_finish_land()


func _finish_land() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _collect() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_land()


func _start(corner: Vector2i, origin: Vector2i, seen: PackedByteArray) -> void:
	_corner = corner
	_made = null
	var kept := seen.duplicate()
	var known := atlas.snapshot()
	var dungeons := _explored
	var uprooted := _uprooted
	_uprooted = []
	_explored = {}
	var work := func() -> void:
		_remember(origin, kept)
		for tile: Vector2i in uprooted:
			store.uproot(tile)
		_store_explored(dungeons)
		var map := LandWindow.build(store, corner)
		if dresser.is_valid():
			_made_dressed = dresser.call(map)
		store.save()
		store.write_atlas(WorldAtlas.pack(known))
		store.forget_far(corner + Vector2i.ONE * (LandWindow.CHUNKS / 2))
		_made = map
	if in_step:
		work.call()
	else:
		_task = WorkerThreadPool.add_task(work, false, "make land")


## Notes what the hero has seen of the window at [param origin] in its chunks.
func _remember(origin: Vector2i, seen: PackedByteArray) -> void:
	if seen.size() != LandWindow.CELLS * LandWindow.CELLS:
		return
	for cy: int in LandWindow.CHUNKS:
		for cx: int in LandWindow.CHUNKS:
			var cells := PackedByteArray()
			for y: int in S:
				var from := (cy * S + y) * LandWindow.CELLS + cx * S
				cells.append_array(seen.slice(from, from + S))
			store.remember_seen(origin / S + Vector2i(cx, cy), cells)
