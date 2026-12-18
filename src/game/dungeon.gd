class_name DungeonMap
extends RefCounted
## Grid of solid (rock/wall) and open (floor) cells. Outside the grid counts as solid.

var width: int
var height: int
var start_x: int
var start_y: int
## The boss arena's floor in tiles (empty when the map has none), and its door: open
## floor cells in the arena wall that [member door_locked] closes.
var boss_room: Rect2i = Rect2i()
var door_cells: PackedInt32Array = PackedInt32Array()
var door_locked: bool = false
var _solid: PackedByteArray
var _floor_cells: PackedInt32Array = PackedInt32Array()
var _floor_cached: bool = false


func _init(w: int, h: int, solid: PackedByteArray, sx: int, sy: int) -> void:
	width = w
	height = h
	_solid = solid
	start_x = sx
	start_y = sy


func is_solid(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= width or ty >= height:
		return true
	var i := ty * width + tx
	return _solid[i] == 1 or (door_locked and door_cells.has(i))


func has_boss_room() -> bool:
	return boss_room.size.x > 0


func in_boss_room(tx: int, ty: int) -> bool:
	return has_boss_room() and boss_room.has_point(Vector2i(tx, ty))


## Indices (y * width + x) of all floor cells.
func floor_cells() -> PackedInt32Array:
	if not _floor_cached:
		for i: int in width * height:
			if _solid[i] == 0:
				_floor_cells.append(i)
		_floor_cached = true
	return _floor_cells


## A solid cell that touches floor is drawn as wall; other solid cells are empty darkness.
func touches_floor(tx: int, ty: int) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if not is_solid(tx + dx, ty + dy):
				return true
	return false


## Carves a cave-like floor with a random walk from the center, plus occasional rooms.
## Everything carved touches the walker's path, so the floor is always connected.
## With [param boss_arena] it also builds the boss room: a walled arena (see
## [method _add_boss_room]) at the far end, reached through one door.
static func generate(w: int, h: int, seed_value: int, floor_fraction: float = 0.35, boss_arena: bool = false) -> DungeonMap:
	var solid := PackedByteArray()
	solid.resize(w * h)
	solid.fill(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# The cave stays out of the top band, which the boss room uses.
	var top := h - 3 - (BOSS_BAND if boss_arena else 0)
	var target := int(w * h * floor_fraction * (float(top) / (h - 3)))
	var floors := 0

	var x := w / 2
	var y := h / 2
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			floors += _carve(solid, w, h, x + dx, y + dy)

	var steps := 0
	while floors < target and steps < w * h * 50:
		steps += 1
		match rng.randi_range(0, 3):
			0:
				x += 1
			1:
				x -= 1
			2:
				y += 1
			_:
				y -= 1
		x = clampi(x, 2, w - 3)
		y = clampi(y, 2, top)
		# Two-wide paths so the player and enemies never squeeze through single cells.
		floors += _carve(solid, w, h, x, y)
		floors += _carve(solid, w, h, x + 1, y)
		floors += _carve(solid, w, h, x, y + 1)
		floors += _carve(solid, w, h, x + 1, y + 1)
		if rng.randf() < 0.02:
			var rw := 3 + rng.randi_range(0, 5)
			var rh := 3 + rng.randi_range(0, 5)
			for ry: int in rh:
				for rx: int in rw:
					var cy := y + ry - rh / 2
					if cy <= top + 1:
						floors += _carve(solid, w, h, x + rx - rw / 2, cy)
	var map := DungeonMap.new(w, h, solid, w / 2, h / 2)
	if boss_arena:
		map._add_boss_room()
	return map


## Arena size in tiles (floor), and the band at the top of the map kept for it.
const ARENA_W := 20
const ARENA_H := 16
const BOSS_BAND := ARENA_H + 6


## A rectangular arena near the top edge with a two-wide door in its bottom wall and a
## corridor from the door down to the cave, so it is reached only through the door.
func _add_boss_room() -> void:
	var x0 := width / 2 - ARENA_W / 2
	var y0 := height - 2 - ARENA_H
	boss_room = Rect2i(x0, y0, ARENA_W, ARENA_H)
	for ty: int in range(y0, y0 + ARENA_H):
		for tx: int in range(x0, x0 + ARENA_W):
			_solid[ty * width + tx] = 0
	# The door: two cells in the wall row just below the arena.
	var door_y := y0 - 1
	for dx: int in [-1, 0]:
		var i := door_y * width + width / 2 + dx
		_solid[i] = 0
		door_cells.append(i)
	# Corridor straight down until it meets the cave.
	var ty := door_y - 1
	while ty > 0:
		var reached := false
		for dx: int in [-1, 0]:
			var i := ty * width + width / 2 + dx
			reached = reached or _solid[i] == 0
			_solid[i] = 0
		if reached:
			break
		ty -= 1
	_floor_cached = false
	_floor_cells = PackedInt32Array()


## Opens one interior cell. Returns 1 if it was solid before, else 0.
static func _carve(solid: PackedByteArray, w: int, h: int, cx: int, cy: int) -> int:
	if cx < 1 or cy < 1 or cx >= w - 1 or cy >= h - 1:
		return 0
	var i := cy * w + cx
	if solid[i] == 0:
		return 0
	solid[i] = 0
	return 1
