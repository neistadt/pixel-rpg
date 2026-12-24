class_name HeroPoses
extends RefCounted
## Hero poses outside the walk cycle (assets/characters/poses.json): lying down, sitting up,
## crouching. Each is put together from the pieces of a look's normal frames, so every sex,
## race, hair style and color has them without art of its own. Pure, like [PaperDoll].


class Pose:
	extends RefCounted
	var size: Vector2i = Vector2i.ZERO
	var eyes_closed: bool = false
	## Quarter turns clockwise of the finished pose.
	var turn: int = 0
	## The pixel (after turning) that sits where the hero stands.
	var feet: Vector2i = Vector2i.ZERO
	var steps: Array[Step] = []


## One piece: part of a normal frame, or rows of its own.
class Step:
	extends RefCounted
	## Facing of the frame to copy from ("" = [member rows]).
	var from: String = ""
	var rect: Rect2i = Rect2i()
	## Left out of the copy.
	var clear: Array[Rect2i] = []
	var rows: PackedStringArray = PackedStringArray()
	var to: Vector2i = Vector2i.ZERO
	var turn: int = 0
	## The top row goes this many pixels left, the bottom row stays, those between follow.
	var lean: int = 0


## Name -> [Pose]. Empty (and PaperDoll.last_error) if the data is invalid.
static func parse(text: String) -> Dictionary:
	var d: Dictionary = PixelAssets.parse_json(text)
	var poses: Dictionary = {}
	var named: Dictionary = d.get("poses", {})
	for id: String in named:
		var from: Dictionary = named[id]
		var pose := Pose.new()
		pose.size = _pair(from.get("size", []))
		pose.feet = _pair(from.get("feet", []))
		pose.turn = int(from.get("turn", 0))
		pose.eyes_closed = str(from.get("eyes", "open")) == "closed"
		for entry: Dictionary in from.get("steps", []):
			var step := Step.new()
			step.from = str(entry.get("from", ""))
			step.to = _pair(entry.get("to", []))
			step.turn = int(entry.get("turn", 0))
			step.lean = int(entry.get("lean", 0))
			step.rect = _rect(entry.get("rect", []))
			for r: Array in entry.get("clear", []):
				step.clear.append(_rect(r))
			var rows: Array = entry.get("draw", [])
			step.rows = PackedStringArray(rows)
			if rows.is_empty() and (not PaperDoll.DIRECTIONS.has(step.from) or not step.rect.has_area()):
				PaperDoll.last_error = "Pose '%s' has a step with neither a frame's rect nor rows" % id
				return {}
			pose.steps.append(step)
		if pose.size.x <= 0 or pose.size.y <= 0 or pose.steps.is_empty():
			PaperDoll.last_error = "Pose '%s' needs a size and steps" % id
			return {}
		poses[id] = pose
	return poses


## [param pose] of [param look]. Null (and PaperDoll.last_error) if the look is invalid.
static func compose(part_set: PaperDoll.PartSet, ramps: PaperDoll.Ramps, look: PaperDoll.Look, pose: Pose) -> PixelAssets.IndexedSprite:
	var worn := look
	if pose.eyes_closed:
		worn = PaperDoll.Look.new()
		worn.ramps = look.ramps
		for id: String in look.parts:
			worn.parts.append("eyes_closed" if id.begins_with("eyes_") else id)
	var rows: Array[String] = []
	for _y: int in pose.size.y:
		rows.append(".".repeat(pose.size.x))
	var palette: Dictionary = {}
	for step: Step in pose.steps:
		var piece := step.rows
		if step.from != "":
			var frame := PaperDoll.compose(part_set, ramps, worn, step.from, 0)
			if frame == null:
				return null
			palette = frame.palette
			piece = PackedStringArray()
			for y: int in range(step.rect.position.y, step.rect.end.y):
				var row := ""
				for x: int in range(step.rect.position.x, step.rect.end.x):
					var left_out := step.clear.any(func(r: Rect2i) -> bool: return r.has_point(Vector2i(x, y)))
					row += "." if left_out else frame.pixels[y][x]
				piece.append(row)
		else:
			# Drawn in boots and the leggings of the usual clothes.
			var worn_rows := PackedStringArray()
			for row: String in piece:
				worn_rows.append(row.replace("l", look.feet).replace("q", look.legs))
			piece = worn_rows
		piece = turned(piece, step.turn)
		for y: int in piece.size():
			var ty := step.to.y + y
			var shift := roundi(step.lean * float(piece.size() - 1 - y) / maxi(1, piece.size() - 1))
			if ty < 0 or ty >= rows.size():
				continue
			var line: String = rows[ty]
			for x: int in piece[y].length():
				var tx := step.to.x + x - shift
				if piece[y][x] != "." and tx >= 0 and tx < pose.size.x:
					line[tx] = piece[y][x]
			rows[ty] = line
	var sprite := PixelAssets.IndexedSprite.new()
	sprite.pixels = turned(PackedStringArray(rows), pose.turn)
	sprite.width = sprite.pixels[0].length()
	sprite.height = sprite.pixels.size()
	sprite.palette = palette
	return sprite


## [param rows] turned clockwise by [param quarters] quarter turns.
static func turned(rows: PackedStringArray, quarters: int) -> PackedStringArray:
	var out := rows
	for _i: int in posmod(quarters, 4):
		var next := PackedStringArray()
		for x: int in out[0].length():
			var row := ""
			for y: int in range(out.size() - 1, -1, -1):
				row += out[y][x]
			next.append(row)
		out = next
	return out


static func _pair(from: Array) -> Vector2i:
	return Vector2i(int(from[0]), int(from[1])) if from.size() == 2 else Vector2i.ZERO


static func _rect(from: Array) -> Rect2i:
	return Rect2i(int(from[0]), int(from[1]), int(from[2]), int(from[3])) if from.size() == 4 else Rect2i()
