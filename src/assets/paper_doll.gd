class_name PaperDoll
extends RefCounted
## Layered characters ("paper dolls") from assets/characters/. A look stacks parts (body,
## boots, clothes, hair...) drawn bottom to top, and fills their letters from color ramps
## (skin, hair, cloth...), so recoloring is a ramp swap. Pure: no nodes, so tests call it.
## Invalid data returns null and sets [member last_error].

const DIRECTIONS: Array[String] = ["down", "up", "side"]
## Frame 0 is idle; 1 and 2 are walk steps.
const FRAME_COUNT := 3
## Walk cycle, played while moving.
const WALK_CYCLE: Array[int] = [1, 0, 2, 0]

static var last_error: String = ""


class PartSet:
	extends RefCounted
	var width: int = 0
	var height: int = 0
	## Part id -> direction -> Array of PackedStringArray frames (1 or FRAME_COUNT).
	var parts: Dictionary = {}
	## Direction -> arm name ("right", "left", "near") -> [Arm].
	var arms: Dictionary = {}


## An arm as its own piece of the frame: its pixels and the shoulder it hangs from.
class Arm:
	extends RefCounted
	var rect: Rect2i = Rect2i()
	var shoulder: Vector2i = Vector2i.ZERO


class Ramps:
	extends RefCounted
	## Letter -> Color, always applied.
	var base: Dictionary = {}
	## Group ("skin") -> option ("tan") -> (letter -> Color).
	var groups: Dictionary = {}


class Look:
	extends RefCounted
	var id: String = ""
	var label: String = ""
	var parts: PackedStringArray = PackedStringArray()
	## Group -> chosen option.
	var ramps: Dictionary = {}
	## What the legs, the feet and the arms are drawn with where they are drawn on their own (letters of the ramps).
	var legs: String = "q"
	var feet: String = "l"
	var arms: String = "p"


static func parse_parts(text: String) -> PartSet:
	var d: Dictionary = PixelAssets.parse_json(text)
	var part_set := PartSet.new()
	part_set.width = int(d.get("width", 0))
	part_set.height = int(d.get("height", 0))
	var parts: Dictionary = d.get("parts", {})
	if part_set.width <= 0 or part_set.height <= 0 or parts.is_empty():
		last_error = "Parts need width, height and parts"
		return null
	for id: String in parts.keys():
		var part: Dictionary = parts[id]
		var directions: Dictionary = part.get("directions", {})
		var by_direction: Dictionary = {}
		for direction: String in DIRECTIONS:
			var frames_data: Array = directions.get(direction, [])
			if frames_data.size() != 1 and frames_data.size() != FRAME_COUNT:
				last_error = "Part '%s' %s needs 1 or %d frames" % [id, direction, FRAME_COUNT]
				return null
			var frames: Array[PackedStringArray] = []
			for frame_data: Variant in frames_data:
				var rows_array: Array = frame_data
				var rows := PackedStringArray(rows_array)
				if not _fits(rows, part_set.width, part_set.height):
					last_error = "Part '%s' %s frames must be %dx%d" % [id, direction, part_set.width, part_set.height]
					return null
				frames.append(rows)
			by_direction[direction] = frames
		part_set.parts[id] = by_direction
	var arms: Dictionary = d.get("arms", {})
	for direction: String in DIRECTIONS:
		var by_name: Dictionary = {}
		var entries: Dictionary = arms.get(direction, {})
		for arm_name: String in entries.keys():
			var a: Dictionary = entries[arm_name]
			var r: Array = a.get("rect", [])
			var sh: Array = a.get("shoulder", [])
			if r.size() != 4 or sh.size() != 2:
				last_error = "Arm %s %s needs rect [x, y, w, h] and shoulder [x, y]" % [direction, arm_name]
				return null
			var arm := Arm.new()
			arm.rect = Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
			arm.shoulder = Vector2i(int(sh[0]), int(sh[1]))
			by_name[arm_name] = arm
		part_set.arms[direction] = by_name
	return part_set


static func parse_ramps(text: String) -> Ramps:
	var d: Dictionary = PixelAssets.parse_json(text)
	var ramps := Ramps.new()
	ramps.base = PixelAssets.parse_palette(d.get("base", {}))
	var groups: Dictionary = d.get("groups", {})
	for group: String in groups.keys():
		var options: Dictionary = groups[group]
		var parsed: Dictionary = {}
		for option: String in options.keys():
			parsed[option] = PixelAssets.parse_palette(options[option])
		ramps.groups[group] = parsed
	return ramps


## Character creation (creation.json): pick a sex and a race, roll the rest.
class Creation:
	extends RefCounted
	## Slot names, bottom to top.
	var layers: Array[String] = []
	## Sex id -> Choice.
	var sexes: Dictionary = {}
	## Race id -> Choice.
	var races: Dictionary = {}
	## Ramp group -> option ids rolled for every character (e.g. cloth).
	var ramp_pools: Dictionary = {}
	## Sex -> the part under everything that can be put on or taken off.
	var bare: Dictionary = {}
	## Race -> sex -> names to suggest.
	var names: Dictionary = {}

	## Any of them but [param other_than].
	func suggest_name(sex: String, race: String, other_than: String = "") -> String:
		var fits: Array = ((names.get(race, {}) as Dictionary).get(sex, []) as Array).filter(func(n: String) -> bool: return n != other_than)
		return str(fits.pick_random()) if not fits.is_empty() else ""


class Choice:
	extends RefCounted
	var id: String = ""
	var label: String = ""
	## Slot -> PackedStringArray of part ids to roll from (one entry = fixed).
	var pools: Dictionary = {}
	## Ramp group -> PackedStringArray of option ids.
	var ramps: Dictionary = {}


static func parse_creation(text: String) -> Creation:
	var d: Dictionary = PixelAssets.parse_json(text)
	var creation := Creation.new()
	var layers: Array = d.get("layers", [])
	creation.layers.assign(layers)
	creation.sexes = _parse_choices(d.get("sexes", {}))
	creation.races = _parse_choices(d.get("races", {}))
	var pools: Dictionary = d.get("pools", {})
	creation.ramp_pools = _string_lists(pools.get("ramps", {}))
	creation.bare = d.get("bare", {})
	creation.names = d.get("names", {})
	if creation.layers.is_empty() or creation.sexes.is_empty() or creation.races.is_empty():
		last_error = "Creation needs layers, sexes and races"
		return null
	return creation


static func _parse_choices(value: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in value.keys():
		var c: Dictionary = value[id]
		var choice := Choice.new()
		choice.id = id
		choice.label = str(c.get("label", id.to_upper()))
		choice.pools = _string_lists(c.get("parts", {}))
		choice.pools.merge(_string_lists(c.get("pools", {})))
		choice.ramps = _string_lists(c.get("ramps", {}))
		out[id] = choice
	return out


static func _string_lists(value: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in value.keys():
		var items: Array = value[key]
		out[key] = PackedStringArray(items)
	return out


## Rolls a look for a sex and race. The same seed always gives the same look. Each layer
## slot takes a part from the sex's pool, else the race's; ramps come from the race, then
## the shared pools. Null if the sex or race is unknown.
static func roll(creation: Creation, sex: String, race: String, seed_value: int) -> Look:
	if not creation.sexes.has(sex) or not creation.races.has(race):
		last_error = "Unknown sex '%s' or race '%s'" % [sex, race]
		return null
	var sex_choice: Choice = creation.sexes[sex]
	var race_choice: Choice = creation.races[race]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var look := Look.new()
	look.id = "%s_%s" % [sex, race]
	look.label = "%s %s" % [race_choice.label, sex_choice.label]
	for slot: String in creation.layers:
		var pool: PackedStringArray = sex_choice.pools.get(slot, race_choice.pools.get(slot, PackedStringArray()))
		if not pool.is_empty():
			look.parts.append(pool[rng.randi_range(0, pool.size() - 1)])
	var ramp_pools: Dictionary = creation.ramp_pools.duplicate()
	ramp_pools.merge(race_choice.ramps, true)
	var groups: Array = ramp_pools.keys()
	groups.sort()
	for group: String in groups:
		var options: PackedStringArray = ramp_pools[group]
		if not options.is_empty():
			look.ramps[group] = options[rng.randi_range(0, options.size() - 1)]
	return look


## The same look with [param worn] on instead of the clothes it was rolled with: parts by the slot they are worn in,
## over what is under everything.
static func dressed(creation: Creation, look: Look, sex: String, worn: Dictionary) -> Look:
	var out := Look.new()
	out.ramps = look.ramps.duplicate()
	out.label = look.label
	var clothes: PackedStringArray = [str(creation.bare.get(sex, ""))]
	for slot: String in ["Leggings", "Boots", "Shirt", "Coat", "Belt", "Gloves", "Amulet"]:
		clothes.append(str(worn.get(slot, "")))
	out.id = "%s_%s" % [look.id, "_".join(clothes)]
	var pools: Dictionary = (creation.sexes[sex] as Choice).pools
	var took_off := PackedStringArray()
	for slot: String in ["boots", "tunic"]:
		took_off.append_array(pools.get(slot, PackedStringArray()))
	for part: String in look.parts:
		if not took_off.has(part):
			out.parts.append(part)
		if pools.get("body", PackedStringArray()).has(part):
			for id: String in clothes:
				if id != "":
					out.parts.append(id)
	out.legs = "l" if str(worn.get("Leggings", "")) != "" else "a"
	out.feet = "l" if str(worn.get("Boots", "")) != "" else "a"
	out.arms = "p" if str(worn.get("Shirt", "")) + str(worn.get("Coat", "")) != "" else "a"
	return out


## Base colors plus the look's chosen ramps. Null if a ramp choice doesn't exist.
static func palette_for(ramps: Ramps, look: Look) -> Variant:
	var palette: Dictionary = ramps.base.duplicate()
	for group: String in look.ramps.keys():
		var option := str(look.ramps[group])
		var options: Dictionary = ramps.groups.get(group, {})
		if not options.has(option):
			last_error = "No %s ramp '%s'" % [group, option]
			return null
		var colors: Dictionary = options[option]
		palette.merge(colors, true)
	return palette


## Stacks the look's parts into one sprite for a direction and frame. Later parts cover
## earlier ones. A part with a single frame uses it for every frame.
static func compose(part_set: PartSet, ramps: Ramps, look: Look, direction: String, frame: int) -> PixelAssets.IndexedSprite:
	var palette_value: Variant = palette_for(ramps, look)
	if palette_value == null:
		return null
	var palette: Dictionary = palette_value
	var rows: Array[String] = []
	for y: int in part_set.height:
		rows.append(".".repeat(part_set.width))
	for id: String in look.parts:
		if not part_set.parts.has(id):
			last_error = "Unknown part '%s'" % id
			return null
		var by_direction: Dictionary = part_set.parts[id]
		var frames: Array[PackedStringArray] = by_direction[direction]
		var layer: PackedStringArray = frames[frame if frames.size() > frame else 0]
		for y: int in part_set.height:
			var src: String = layer[y]
			var dst: String = rows[y]
			for x: int in part_set.width:
				var c: String = src[x]
				if c == ".":
					continue
				if not palette.has(c):
					last_error = "Part '%s' letter '%s' has no color" % [id, c]
					return null
				dst[x] = c
			rows[y] = dst
	var sprite := PixelAssets.IndexedSprite.new()
	sprite.width = part_set.width
	sprite.height = part_set.height
	sprite.palette = palette
	sprite.pixels = PackedStringArray(rows)
	return sprite


## [param sprite] with the pixels in [param rect] lifted out (an arm drawn on its own). Where
## that leaves the rest of the figure without an edge, the freed pixel becomes outline ('o').
static func without(sprite: PixelAssets.IndexedSprite, rect: Rect2i) -> PixelAssets.IndexedSprite:
	var rows: PackedStringArray = sprite.pixels.duplicate()
	for y: int in range(rect.position.y, rect.end.y):
		var row: String = rows[y]
		for x: int in range(rect.position.x, rect.end.x):
			row[x] = "."
		rows[y] = row
	var out: PackedStringArray = rows.duplicate()
	for y: int in range(rect.position.y, rect.end.y):
		var row: String = out[y]
		for x: int in range(rect.position.x, rect.end.x):
			for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := x + n.x
				var ny := y + n.y
				if nx < 0 or ny < 0 or nx >= sprite.width or ny >= sprite.height or rect.has_point(Vector2i(nx, ny)):
					continue
				var c: String = rows[ny][nx]
				if c != "." and c != "o":
					row[x] = "o"
					break
		out[y] = row
	var result := PixelAssets.IndexedSprite.new()
	result.width = sprite.width
	result.height = sprite.height
	result.palette = sprite.palette
	result.pixels = out
	return result


## Which way a character faces for a steering/aim vector (y up). Side art faces right;
## the caller mirrors it when [method faces_left] is true.
static func direction_for(aim: Vector2) -> String:
	if absf(aim.x) >= absf(aim.y):
		return "side"
	return "up" if aim.y > 0.0 else "down"


static func faces_left(aim: Vector2) -> bool:
	return direction_for(aim) == "side" and aim.x < 0.0


static func walk_frame(moving: bool, time: float) -> int:
	if not moving:
		return 0
	return WALK_CYCLE[int(time * 8.0) % WALK_CYCLE.size()]


static func _fits(rows: PackedStringArray, width: int, height: int) -> bool:
	if rows.size() != height:
		return false
	for row: String in rows:
		if row.length() != width:
			return false
	return true
