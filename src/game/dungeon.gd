class_name DungeonMap
extends RefCounted
## Grid of solid (rock/wall) and open (floor) cells. Outside the grid counts as solid.

var width: int
var height: int
var start_x: int
var start_y: int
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
	return tx < 0 or ty < 0 or tx >= width or ty >= height or _solid[ty * width + tx] == 1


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
static func generate(w: int, h: int, seed_value: int, floor_fraction: float = 0.35) -> DungeonMap:
	var solid := PackedByteArray()
	solid.resize(w * h)
	solid.fill(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var target := int(w * h * floor_fraction)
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
		y = clampi(y, 2, h - 3)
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
					floors += _carve(solid, w, h, x + rx - rw / 2, y + ry - rh / 2)
	return DungeonMap.new(w, h, solid, w / 2, h / 2)


## Opens one interior cell. Returns 1 if it was solid before, else 0.
static func _carve(solid: PackedByteArray, w: int, h: int, cx: int, cy: int) -> int:
	if cx < 1 or cy < 1 or cx >= w - 1 or cy >= h - 1:
		return 0
	var i := cy * w + cx
	if solid[i] == 0:
		return 0
	solid[i] = 0
	return 1
