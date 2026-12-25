class_name TownSite
extends RefCounted
## A town of one of the three peoples (David, Dec 24): 7 or 8 houses around a square, each to walk into;
## whoever sells something does so at home, and sleeps upstairs or in a back room. In
## the middle of the square stands the waypoint, and in the inn room is kept for what comes later: [member heart] and [method stash].
##
## What stands where comes from the world's seed by the rules here, out of what [TownDef] has. Nothing of it
## is stored: it is laid over the land in play ([method stamp]), like a [Homestead].

## Tiles around it that are its too: walls, and roofs that reach over its edge.
const EDGE := 2
## Nothing fierce settles this close to it (tiles).
const QUIET := 14
## The middle of the square (tiles from the lower left corner).
const SQUARE := Vector2(36.0, 35.5)
## Nothing stands and nobody strolls this close to [member heart] (tiles).
const HEART_FREE := 3
## Half the width of a street, and of a path to a door.
const STREET := 1.5
const PATH := 1.0
const CROSS := 32.0


## A sign to read by walking up to it.
class Sign:
	extends RefCounted
	## Its tile in the world, what it says, and smaller below that.
	var at: Vector2i = Vector2i.ZERO
	var title: String = ""
	var below: String = ""


var people: String = ""
## Its lower left tile in the world.
var corner: Vector2i = Vector2i.ZERO
var size: Vector2i = Vector2i.ZERO
var story: TownTales.Story = null
## Which of its people's looks it has ([member TownDef.People.look]).
var look: String = ""
## How it is laid out ([member TownDef.Plan.id]).
var layout: String = ""
## The furthest north first.
var houses: Array[HomeSite] = []
var props: Array[Scenery.Prop] = []
var signs: Array[Sign] = []
## Where people walk about (tiles of the world) -> true.
var streets: Dictionary[Vector2i, bool] = {}
## The middle of the square (tile of the world): nothing stands there.
var heart: Vector2i = Vector2i.ZERO

var _def: TownDef
var _own: TownDef.People
var _plan: TownDef.Plan
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
# From here on tiles count from the corner.
var _taken: Dictionary[Vector2i, bool] = {}
var _street: Dictionary[Vector2i, bool] = {}
var _ground: Dictionary[Vector2i, String] = {}
var _trees: Dictionary[Vector2i, int] = {}


## The town of [param who] whose lower left tile is [param at]. The same world always gives the same one.
## [param called]: its name, if the world's plan has one. [param nth]: how many towns of theirs come before
## it; as long as they have looks and plans left, no two are alike.
static func build(def: TownDef, tales: TownTales, who: String, at: Vector2i, world_seed: int, called: String = "", nth: int = 0) -> TownSite:
	var t := TownSite.new()
	t._def = def
	var looks := def.peoples[who].looks
	t._own = looks[posmod(hash([world_seed, who, "look"]) + nth, looks.size())]
	t.look = t._own.look
	var plans := def.peoples[who].plans
	t._plan = plans[posmod(hash([world_seed, who, "plan"]) + nth, plans.size())]
	t.layout = t._plan.id
	t.people = who
	t.corner = at
	t.size = def.size
	t.heart = at + Vector2i(SQUARE.floor())
	t._rng.seed = hash([world_seed, at, who, "town"])
	var roles: Array[String] = ["inn"]
	roles.append_array(t._own.shops.keys())
	t.story = tales.roll(who, roles, hash([world_seed, at, who, "tales"]), called)
	t._place_houses()
	t._dress()
	t._pave()
	return t


func area() -> Rect2i:
	return Rect2i(corner, size)


func is_quiet(tile: Vector2i) -> bool:
	return area().grow(QUIET).has_point(tile)


func is_inside(tile: Vector2i) -> bool:
	return area().grow(EDGE).has_point(tile)


## The house where [param role] is ("inn", "smith"...), or null.
func house_of(role: String) -> HomeSite:
	for h: HomeSite in houses:
		if h.role == role:
			return h
	return null


## The spot in the inn nothing stands on (tiles of the world).
func stash() -> Rect2i:
	var inn := house_of("inn")
	for t: FortPlan.Thing in inn.plan.things:
		if t.piece.id == "stash_spot":
			return Rect2i(inn.corner + t.at, t.piece.size)
	return Rect2i()


# ------------------------------------------------------------------ houses and streets

func _place_houses() -> void:
	var flip := _rng.randf() < 0.5
	# Who still wants a house: [role, kind].
	var shops: Array = []
	for role: String in _own.shops:
		shops.append([role, _own.shops[role]])
	shops = _shuffled(shops)
	var has_far := _own.far != "" and _plan.slots.any(func(s: TownDef.Slot) -> bool: return s.who == "far")
	var homes: Array = []
	for kind: String in _own.homes:
		if not has_far or kind != _own.far:
			homes.append(["home", kind])
	homes = _shuffled(homes)
	var last: Rect2i = Rect2i()
	var doors: Array[PackedVector2Array] = []
	# Whoever may stand anywhere does so in any order.
	var few := _plan.slots.filter(func(s: TownDef.Slot) -> bool: return s.who == "shop").size()
	var free := _plan.slots.filter(func(s: TownDef.Slot) -> bool: return s.who == "any").size()
	var rest := shops.slice(few)
	rest.append_array(homes.slice(0, maxi(0, free - rest.size())))
	rest = _shuffled(rest)
	for slot: TownDef.Slot in _plan.slots:
		var one: Array = []
		match slot.who:
			"inn":
				one = ["inn", _own.inn]
			"far":
				one = ["home", _own.far]
			"shop":
				one = shops.pop_front()
			"home":
				one = homes.pop_front()
			_:
				one = rest.pop_front()
		var kind := str(one[1])
		if kind == "":
			continue
		var plan := _plan_of(kind)
		var wide := plan.size.x
		var grows := -slot.grows if flip else slot.grows
		var x := slot.x
		if x < 0:
			var gap := _own.gap + (_rng.randi_range(0, 1) if _own.gap > 0 else 0) + 1
			x = last.end.x + gap if grows > 0 else last.position.x - gap
		else:
			x = (size.x - x if flip else x) + grows * _rng.randi_range(0, 1)
		x = clampi(x if grows > 0 else x - wide if grows < 0 else x - wide / 2 + _rng.randi_range(-1, 1), 1, size.x - 1 - wide)
		var y := maxi(slot.y.x, mini(_rng.randi_range(slot.y.x, slot.y.y), slot.top - plan.size.y - plan.face_hides))
		if slot.who == "far" and _cells(Rect2i(x, y - 1, wide, plan.size.y + 1)).any(func(c: Vector2i) -> bool: return _taken.has(c)):
			continue
		var h := _put(kind, str(one[0]), x, y)
		last = Rect2i(x, y, wide, plan.size.y)
		var door := Vector2(x + h.plan.gate + 1.0, y)
		var way := PackedVector2Array([door, Vector2(door.x, slot.lane)])
		if slot.along >= 0.0:
			way.append(Vector2(size.x - slot.along if flip else slot.along, slot.lane))
		doors.append(way)
	_lay_streets(flip, doors)
	houses.sort_custom(func(a: HomeSite, b: HomeSite) -> bool: return a.corner.y > b.corner.y)


func _shuffled(from: Array) -> Array:
	var out: Array = []
	for i: int in from.size():
		out.insert(_rng.randi_range(0, i), from[i])
	return out


func _plan_of(kind: String) -> FortPlan:
	return ((_def.homes.kinds[kind] as Array)[0] as HomeDef.Layout).plan


## A house with its lower left corner at ([param x], [param y]).
func _put(kind: String, role: String, x: int, y: int) -> HomeSite:
	var layouts: Array[HomeDef.Layout] = _def.homes.kinds[kind]
	var h := HomeSite.build(layouts[_rng.randi_range(0, layouts.size() - 1)], corner + Vector2i(x, y))
	h.kind = kind
	h.role = role
	h.colors = _own.colors
	houses.append(h)
	for c: Vector2i in _cells(Rect2i(x - 1, y, h.plan.size.x + 2, h.plan.size.y + h.plan.face_hides)):
		_taken[c] = true
	return h


static func _cells(r: Rect2i) -> Array[Vector2i]:
	return FortPlan._of(r)


## [param doors]: the way from each.
func _lay_streets(flip: bool, doors: Array[PackedVector2Array]) -> void:
	var middle := SQUARE.x
	_line([Vector2(-1.0, CROSS), Vector2(size.x + 1.0, CROSS)], STREET, _own.wobble * 0.6)
	_line([Vector2(middle, -1.0), Vector2(middle, CROSS)], STREET, _own.wobble * 0.5)
	if _plan.north == "straight":
		_line([Vector2(middle, size.y + 1.0), Vector2(middle, 38.0)], STREET, 0.0)
	else:
		# Around the inn.
		var inn := house_of("inn")
		var at := inn.corner - corner
		var behind := minf(float(at.y + inn.plan.size.y + inn.plan.face_hides) + 2.0, 62.0)
		for side: int in ([-1, 1] if _plan.north == "both" else [1 if flip else -1]):
			var around := float(at.x + inn.plan.size.x) + 2.5 if side > 0 else at.x - 2.5
			_line([Vector2(middle, size.y + 1.0), Vector2(middle, behind), Vector2(around, behind), Vector2(around, 40.0), Vector2(middle + side * 6.0, 38.0)], STREET, 0.0)
	for lane: PackedVector2Array in _plan.lanes:
		var points: Array[Vector2] = []
		for p: Vector2 in lane:
			points.append(Vector2(size.x - p.x if flip else p.x, p.y))
		# Only the one in the south has room to be crooked.
		_line(points, STREET, _own.wobble * 0.5 if points.size() == 2 and points[0].y < 10.0 else 0.0)
	for way: PackedVector2Array in doors:
		var points: Array[Vector2] = []
		points.assign(way)
		_line(points, PATH, 0.0)
	for h: HomeSite in houses:
		for c: Vector2i in _cells(Rect2i(h.corner - corner, h.plan.size)):
			_street.erase(c)


## Marks all tiles within [param half] of the way through [param points] as street, a little crooked.
func _line(points: Array[Vector2], half: float, wobble: float) -> void:
	for k: int in points.size() - 1:
		var from := points[k]
		var way := points[k + 1] - from
		var steps := int(way.length() * 3.0) + 1
		for i: int in steps + 1:
			var share := float(i) / steps
			var p := from + way * share
			if wobble > 0.0:
				p += Vector2(way.y, way.x).normalized() * sin((p.x + p.y) * 0.23 + absi(corner.x) % 7) * wobble * sin(share * PI)
			for y: int in range(floori(p.y - half), ceili(p.y + half)):
				for x: int in range(floori(p.x - half), ceili(p.x + half)):
					if absf(x + 0.5 - p.x) <= half and absf(y + 0.5 - p.y) <= half:
						_street[Vector2i(x, y)] = true


func _on_square(c: Vector2, more: float = 0.0) -> bool:
	var d := (c + Vector2(0.5, 0.5) - SQUARE) / (_own.reach + Vector2.ONE * more)
	if _own.is_box:
		return absf(d.x) < 1.0 and absf(d.y) < 1.0
	return d.length_squared() < 1.0


# ------------------------------------------------------------------ what stands about

func _is_free(at: Vector2, room: Vector2i, on_street: bool, pad: int = 0) -> bool:
	for c: Vector2i in _cells(Rect2i(Vector2i(at.floor()), room).grow(pad)):
		if _taken.has(c) or not Rect2i(Vector2i.ZERO, size).has_point(c) or (not on_street and (_street.has(c) or _on_square(c))):
			return false
	return true


func _add(def: SceneryDef.PropDef, at: Vector2) -> void:
	var p := Scenery.Prop.new()
	p.def = def
	p.at = Vector2(corner) + at
	props.append(p)
	for c: Vector2i in def.blocks:
		_taken[Vector2i(at.floor()) + c] = true


## If there is room for it.
func _try_add(def: SceneryDef.PropDef, at: Vector2, on_street: bool) -> bool:
	if not _is_free(at, Vector2i(maxi(1, def.size.x), maxi(1, def.size.y)), on_street):
		return false
	_add(def, at)
	return true


func _dress() -> void:
	var middle := heart - corner
	_add(_own.plaza, Vector2(middle) - Vector2(4.5, 4.5))
	for c: Vector2i in _cells(Rect2i(middle, Vector2i.ONE).grow(HEART_FREE)):
		_taken[c] = true
	# Every sign and way in comes first, then what may be left out.
	for h: HomeSite in houses:
		if h.role != "home":
			_put_sign(h)
	for item: TownDef.Item in _own.site:
		_try_add(item.prop, item.at, true)
	_put_town_signs()
	for item: TownDef.Item in _own.square:
		_try_add(item.prop, SQUARE.floor() + item.at, true)
	for h: HomeSite in houses:
		_dress_door(h)
	_plant_gardens()
	if _own.wall_along != null:
		_build_wall()
	_plant_trees()
	for _i: int in _own.flowers:
		for _try: int in 20:
			var at := Vector2(_rng.randi_range(0, size.x - 3), _rng.randi_range(0, size.y - 2))
			if _is_free(at, Vector2i(2, 1), false):
				_add(_def.flowers, at)
				break
	# In the order they are drawn: whatever stands further north is behind.
	props.sort_custom(func(a: Scenery.Prop, b: Scenery.Prop) -> bool: return a.at.y > b.at.y if a.at.y != b.at.y else a.at.x < b.at.x)


## Beside the door, on the side with more wall.
func _put_sign(h: HomeSite) -> void:
	var at := h.corner - corner
	for x: int in [h.plan.gate + 3, h.plan.gate - 2, h.plan.gate + 4, h.plan.gate - 3]:
		var spot := at + Vector2i(x, -1)
		if _is_free(spot, Vector2i.ONE, true):
			_add(_def.signs[h.role], spot)
			signs.append(_sign(spot, story.shops[h.role], ""))
			return


## One beside each of the four ways in, wherever there is room for it.
func _put_town_signs() -> void:
	var prop := _def.signs["town"]
	var edge := Vector2i(size.x - 1, size.y - 1)
	for side: int in 4:
		var found := false
		# Clear of the posts at the gate.
		for off: int in range(5 if side < 2 else 3, 20):
			for deep: int in range(1 if side < 2 else 2, 5 if side < 2 else 16):
				for turn: int in [1, -1]:
					var across := off if turn > 0 else -off - 2
					var at := Vector2i(35 + across, deep if side == 0 else edge.y - deep) if side < 2 else Vector2i(deep if side == 2 else edge.x - deep - 2, 31 + (off if turn > 0 else -off))
					if not found and _is_free(at, Vector2i(3, 1), false):
						found = true
						_add(prop, at)
						signs.append(_sign(at + Vector2i(1, 0), story.name, story.known))


func _sign(at: Vector2i, title: String, below: String) -> Sign:
	var s := Sign.new()
	s.at = corner + at
	s.title = title
	s.below = below
	return s


func _dress_door(h: HomeSite) -> void:
	var at := h.corner - corner
	var beside: Array[SceneryDef.PropDef] = _own.doors[h.role]
	var spots: Array[int] = [h.plan.size.x - 2, h.plan.size.x - 4, 0]
	for i: int in mini(beside.size(), spots.size()):
		_try_add(beside[i], at + Vector2i(spots[i], -1), false)


func _plant_gardens() -> void:
	const ROOM := Vector2i(7, 5)
	var planted := 0
	for _i: int in 400:
		var at := Vector2i(_rng.randi_range(1, size.x - 8), _rng.randi_range(2, size.y - 7))
		if planted >= _own.gardens:
			return
		if not _is_free(at, ROOM, false, 1):
			continue
		planted += 1
		for item: TownDef.Item in _own.garden:
			_add(item.prop, Vector2(at) + item.at)
		for c: Vector2i in _cells(Rect2i(at, ROOM)):
			_taken[c] = true


## A wall with a way through in the middle of each side.
func _build_wall() -> void:
	const LONG := 8
	const HIGH := 4
	for y: int in [-EDGE, size.y]:
		for part: Vector2i in [Vector2i(-EDGE, 32), Vector2i(39, size.x + 1)]:
			var x := part.x
			while x <= part.y:
				_add(_own.wall_along, Vector2(mini(x, part.y - LONG + 1), y))
				x += LONG
		for x: int in [33, 38]:
			_add(_own.wall_post, Vector2(x, y))
	for x: int in [-EDGE, size.x + 1]:
		for part: Vector2i in [Vector2i(1 - EDGE, 28), Vector2i(35, size.y - 1)]:
			var y := part.x
			while y <= part.y:
				_add(_own.wall_up, Vector2(x, mini(y, part.y - HIGH + 1)))
				y += HIGH
		for y: int in [29, 34]:
			_add(_own.wall_post, Vector2(x, y))


func _plant_trees() -> void:
	for _i: int in 2500:
		if _trees.size() >= _own.tree_count:
			return
		var at := Vector2i(_rng.randi_range(1, size.x - 2), _rng.randi_range(1, size.y - 2))
		# Room to walk around it, and for its crown.
		if not _is_free(at - Vector2i.ONE, Vector2i(3, 5), false):
			continue
		if _trees.keys().any(func(o: Vector2i) -> bool: return absi(o.x - at.x) < 3 and absi(o.y - at.y) < 3):
			continue
		_trees[at] = _own.trees[_rng.randi_range(0, _own.trees.size() - 1)] + 1


# ------------------------------------------------------------------ on the land

func _pave() -> void:
	var near := FastNoiseLite.new()
	near.seed = _rng.randi() & 0xffff
	near.frequency = 0.12
	for c: Vector2i in _cells(Rect2i(Vector2i.ZERO, size)):
		var share := near.get_noise_2d(c.x, c.y) * 0.5 + 0.5
		if _street.has(c):
			_ground[c] = _own.ground["street"]
			if _own.ground.has("stones") and (c.x + c.y) % 2 == 0 and _rng.randf() < 0.62:
				_ground[c] = _own.ground["stones"]
		else:
			var far := 99
			for h: HomeSite in houses:
				var r := Rect2i(h.corner - corner, h.plan.size)
				far = mini(far, maxi(maxi(r.position.x - c.x, c.x - r.end.x + 1), maxi(r.position.y - c.y, c.y - r.end.y + 1)))
			if far <= 0.8 + share * 1.8:
				_ground[c] = _own.ground["near"]
			elif _own.ground.has("patches") and share > 0.66:
				_ground[c] = _own.ground["patches"]
			else:
				# Kept short, whatever grew there.
				_ground[c] = _own.ground["lawn"] if share < 0.5 else _own.ground["meadow"]
		if _on_square(c, 0.6):
			_ground[c] = _own.ground["square"]
		if (_street.has(c) or _on_square(c)) and not _taken.has(c):
			streets[corner + c] = true
	# Under what lies in the middle no grass hangs in.
	for c: Vector2i in _street:
		if not _ground.has(c) and not Rect2i(Vector2i.ZERO, size).has_point(c):
			_ground[c] = _own.ground["street"]


## Puts it on [param map], whose plants [param trees] are still to come ([method Woods.lay]).
func stamp(map: DungeonMap, trees: PackedByteArray) -> void:
	var room := Rect2i(map.origin, Vector2i(map.width, map.height))
	if not area().grow(EDGE).intersects(room):
		return
	for c: Vector2i in _cells(area().grow(EDGE).intersection(room)):
		trees[(c.y - map.origin.y) * map.width + c.x - map.origin.x] = _trees.get(c - corner, 0)
	for c: Vector2i in _ground:
		var at := c + corner
		if not room.has_point(at):
			continue
		var i := (at.y - map.origin.y) * map.width + at.x - map.origin.x
		if map._solid[i] == 0:
			map.ground[i] = map.terrain.ground_index(_ground[c])
	for h: HomeSite in houses:
		h.stamp(map)
	map.towns.append(self)
	for p: Scenery.Prop in props:
		if room.grow(8).has_point(Vector2i(p.at.floor())):
			map.props.append(p)
