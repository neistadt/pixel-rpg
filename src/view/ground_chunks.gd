class_name GroundChunks
extends RefCounted
## The outdoor ground as square chunks of [constant SIZE] cells, baked only near the
## camera ([method GroundBaker.bake_region]), so a map can be much bigger than one texture
## (phones cap textures, and a whole big map would take lots of memory). Chunks under the
## view are baked right away; the ring around them is baked one at a time on a background
## thread before you walk into it; chunks far away are dropped.

const SIZE := 32

## Chunk (x, y in chunks, y up) -> ImageTexture, for the map being drawn.
var textures: Dictionary = {}
var _map: DungeonMap = null
var _key: String = ""
## Chunks baked ahead for a map you aren't on yet (the outdoors, while in the dungeon).
var _ahead_map: DungeonMap = null
var _ahead_key: String = ""
var _ahead_look: Array = []
var _ahead_queue: Array[Vector2i] = []
var _ahead: Dictionary = {}
## Bakes on this thread; the background task uses its own baker (bakers keep state).
var _baker: GroundBaker
var _bg_baker: GroundBaker
var _task: int = -1
var _task_chunk: Vector2i = Vector2i.ZERO
var _task_key: String = ""
var _task_map: DungeonMap = null
var _task_image: Image = null
## A background bake for the drawn map landed since the last [method update].
var _dirty: bool = false


func _init(def: TerrainDef) -> void:
	_baker = GroundBaker.new(def)
	_bg_baker = GroundBaker.new(def)


## Chunks covering [param view] (cells, y up) plus [param margin] more chunks around it,
## clipped to a map of [param map_size] cells, nearest the view's center first.
static func needed(view: Rect2i, size: int, map_size: Vector2i, margin: int) -> Array[Vector2i]:
	var cx0 := maxi(0, floori(float(view.position.x) / size) - margin)
	var cy0 := maxi(0, floori(float(view.position.y) / size) - margin)
	var cx1 := mini(ceili(float(map_size.x) / size) - 1, floori(float(view.end.x - 1) / size) + margin)
	var cy1 := mini(ceili(float(map_size.y) / size) - 1, floori(float(view.end.y - 1) / size) + margin)
	var center := Vector2(view.get_center()) / size
	var out: Array[Vector2i] = []
	for cy: int in range(cy0, cy1 + 1):
		for cx: int in range(cx0, cx1 + 1):
			out.append(Vector2i(cx, cy))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(center) < (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(center))
	return out


## The cells chunk [param chunk] covers on [param map].
static func region(map: DungeonMap, chunk: Vector2i) -> Rect2i:
	var at := chunk * SIZE
	return Rect2i(at, Vector2i(mini(SIZE, map.width - at.x), mini(SIZE, map.height - at.y)))


## Keeps the chunks around [param view] (cells, y up) baked for [param map] with the bake
## settings [param look] ([cliff_shade, style, bevel, shadows, layered, pieces, tree shadows]);
## [param key] names those settings, and a new key or map starts over. Returns true if the
## set of textures changed. With [param now] false the chunks under the view are baked in
## the background too (they show up a moment later).
func update(map: DungeonMap, key: String, look: Array, view: Rect2i, now: bool = true) -> bool:
	var changed := false
	if map != _map or key != _key:
		_map = map
		_key = key
		textures.clear()
		if map == _ahead_map and key == _ahead_key:
			textures = _ahead
		_ahead = {}
		_ahead_map = null
		_ahead_queue.clear()
		changed = true
	_collect()
	var size := Vector2i(map.width, map.height)
	if now:
		for chunk: Vector2i in needed(view, SIZE, size, 0):
			if not textures.has(chunk):
				textures[chunk] = ImageTexture.create_from_image(_bake(_baker, map, chunk, look))
				changed = true
	var keep: Dictionary = {}
	for chunk: Vector2i in needed(view, SIZE, size, 2):
		keep[chunk] = true
	for chunk: Vector2i in textures.keys():
		if not keep.has(chunk):
			textures.erase(chunk)
			changed = true
	if _task < 0:
		for chunk: Vector2i in needed(view, SIZE, size, 1):
			# A window's outer chunks can't be drawn right: what is past them isn't there yet.
			var outer := map.windowed and (mini(chunk.x, chunk.y) == 0 or maxi(chunk.x, chunk.y) == LandWindow.CHUNKS - 1)
			if not textures.has(chunk) and not outer:
				_start(map, key, chunk, look)
				break
	_next_ahead()
	changed = changed or _dirty
	_dirty = false
	return changed


## The map drawn is now [param map], a window on the same land [param by] chunks further on
## (see [LandWindow]): what is baked stays, at its new place.
func move_window(map: DungeonMap, by: Vector2i) -> void:
	if _task >= 0 and _task_map == _map:
		_task_map = map
		_task_chunk -= by
	var kept: Dictionary = {}
	for chunk: Vector2i in textures:
		kept[chunk - by] = textures[chunk]
	textures = kept
	_map = map
	_dirty = true


## Bakes [param chunks] of [param map] in the background, one at a time while nothing more
## urgent is baking, ready for when that map is drawn (see [method update]).
func prefetch(map: DungeonMap, key: String, look: Array, chunks: Array[Vector2i]) -> void:
	_ahead_map = map
	_ahead_key = key
	_ahead_look = look
	_ahead = {}
	_ahead_queue = chunks.duplicate()
	_next_ahead()


## Keeps background bakes going while no map is drawn (in the dungeon).
func pump() -> void:
	_next_ahead()


## Takes a finished background bake.
func _collect() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _task_map == _map and _task_key == _key and not textures.has(_task_chunk):
		textures[_task_chunk] = ImageTexture.create_from_image(_task_image)
		_dirty = true
	elif _task_map == _ahead_map and _task_key == _ahead_key:
		_ahead[_task_chunk] = ImageTexture.create_from_image(_task_image)
	_task_image = null
	_task_map = null


func _next_ahead() -> void:
	_collect()
	if _task >= 0 or _ahead_map == null:
		return
	while not _ahead_queue.is_empty():
		var chunk: Vector2i = _ahead_queue.pop_front()
		if not _ahead.has(chunk):
			_start(_ahead_map, _ahead_key, chunk, _ahead_look)
			return


## Waits for a background bake (call before the map or the bakers go away).
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _start(map: DungeonMap, key: String, chunk: Vector2i, look: Array) -> void:
	_task_chunk = chunk
	_task_key = key
	_task_map = map
	_task = WorkerThreadPool.add_task(func() -> void:
		_task_image = _bake(_bg_baker, map, chunk, look), false, "bake ground chunk")


static func _bake(baker: GroundBaker, map: DungeonMap, chunk: Vector2i, look: Array) -> Image:
	return baker.bake_region(map, region(map, chunk), bool(look[0]), int(look[1]), bool(look[2]), bool(look[3]), bool(look[4]), bool(look[5]), bool(look[6]))
