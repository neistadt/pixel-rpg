class_name FortLook
extends RefCounted
## Shows the forts of the land the hero is on: from outside, or the hero's storey with its walls
## cut open. Their pictures ([FortPainter]) are painted ahead on a worker thread: the one from
## outside, the hero's storey and the ones next to it.

const T := FortPainter.T
const OUTSIDE := -1
## Walls in front of someone let this much of them show.
const COVER := 0.6
## The walls around a hidden hero open and close this fast (share a second), and are as open as they get up to this share
## of the way out.
const OPENS := 5.0
const WIDE_OPEN := 0.6

var _painter: FortPainter
## [FortSite] -> {storey or [constant OUTSIDE] -> [FortPainter.Picture]}.
var _pictures: Dictionary = {}
var _task: int = -1
var _painted: FortPainter.Picture = null
var _painting: FortSite = null
var _painting_storey: int = 0
## Walls between us and the hero give way around them, to show the ground behind (David, Dec 27): how far they have (0 to
## 1), the middle (local px), the row of the world the hero stands in, how far around (px), and how much of the walls stays.
var open: float = 0.0
var _middle: Vector2 = Vector2.ZERO
var _row: int = 0
var _reach: float = 1.0
var _left: float = 1.0


func _init(def: FortDef) -> void:
	_painter = FortPainter.new(def)


static func _forts(map: DungeonMap) -> Array[FortSite]:
	return map.forts if map.fort == null else ([map.fort] as Array[FortSite])


static func _all(map: DungeonMap) -> Array[FortSite]:
	return map.forts if not map.forts.is_empty() else _forts(map)


## Call every frame: keeps the pictures needed soon ready and forgets the others.
func refresh(world: GameWorld) -> void:
	if world.below != null or not world.map.windowed:
		return
	var map := world.map
	var forts := _all(map)
	for site: FortSite in _pictures.keys():
		if not forts.has(site) and site != _painting:
			_pictures.erase(site)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish()
	for site: FortSite in forts:
		var ready: Dictionary = _pictures.get_or_add(site, {})
		var wanted: Array[int] = [OUTSIDE]
		if map.fort == null or map.fort == site:
			wanted.append_array([map.storey, map.storey + 1, map.storey - 1])
		for storey: int in ready.keys():
			if not wanted.has(storey):
				ready.erase(storey)
		for storey: int in wanted:
			if storey >= site.plan.levels() or storey < OUTSIDE or ready.has(storey):
				continue
			_painting = site
			_painting_storey = storey
			_task = WorkerThreadPool.add_task(_paint)
			return


## Call every frame with the hero's [param body] (local px) and the row of the map they stand in. Around a hero behind a wall
## or roof it opens up to [param reach] tiles, and [param left] of it stays.
func see_through(map: DungeonMap, body: Rect2, row: int, dt: float, reach: float, left: float) -> void:
	var hidden := reach > 0.0 and hides(map, body, row, true)
	open = move_toward(open, 1.0 if hidden else 0.0, dt * OPENS)
	_middle = body.get_center()
	_reach = maxf(1.0, reach * T)
	_left = left
	if hidden:
		_row = row + map.origin.y


## Has the wall or roof in front of [param at] (local px) given way?
func shows(at: Vector2) -> bool:
	return _wall_at(at) < 1.0


## How much of a wall in front of the hero there is left at [param at] (local px).
func _wall_at(at: Vector2) -> float:
	return lerpf(1.0, _left, open * (1.0 - smoothstep(_reach * WIDE_OPEN, _reach, at.distance_to(_middle))))


## How much of [param tile] of the picture [param p] from outside (px from its lower edge up) is a wall or roof in front of
## the hero with open ground behind it. Rooms keep their roofs.
func _gives_way(site: FortSite, map: DungeonMap, p: FortPainter.Picture, tile: Vector2i) -> int:
	var own := _row - site.corner.y
	var high := T if own > 0 and p.rims.has(tile) else _in_front(site, map, p, tile, own, true)
	if high == 0:
		return 0
	var behind := _behind(map, p, tile)
	return high if behind.y >= own or not FortPainter._is_box(site.plan.at(behind, map.storey)) else 0


## The cell of the fort on the hero's storey that would be seen at [param tile] of its picture.
static func _behind(map: DungeonMap, p: FortPainter.Picture, tile: Vector2i) -> Vector2i:
	return Vector2i(tile.x + p.left / T, (p.ground - map.storey * FortPainter.STOREY) / T - 1 - tile.y)


## How much of [param tile] (px from its lower edge up) hides who stands in row [param own] of the fort. With [param
## but_battlement] the one they stand right at doesn't count.
static func _in_front(site: FortSite, map: DungeonMap, p: FortPainter.Picture, tile: Vector2i, own: int, but_battlement: bool) -> int:
	for whole: bool in [true, false]:
		var by := p.hidden_by(tile) if whole else p.peak_of(tile)
		if by < own and not (but_battlement and by == own - 1 and site.plan.at(Vector2i(tile.x + p.left / T, by), map.storey) == FortPlan.PARAPET):
			return T if whole else p.peak_height(tile)
	return 0


## The lowest [param high] px of [param tile].
static func _lower(tile: Vector2i, high: int) -> Rect2:
	return Rect2(tile.x * T, (tile.y + 1) * T - high, T, high)


func _paint() -> void:
	_painted = _painter.outside(_painting.plan, (_painting as HomeSite).colors if _painting is HomeSite else ({} as Dictionary[int, Color])) if _painting_storey == OUTSIDE else _painter.storey(_painting.plan, _painting_storey)


func _finish() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	(_pictures.get_or_add(_painting, {}) as Dictionary)[_painting_storey] = _painted
	_painted = null
	_painting = null


## Call before leaving: the worker mustn't outlive this.
func close() -> void:
	_finish()


func _picture(site: FortSite, storey: int) -> FortPainter.Picture:
	var ready: Dictionary = _pictures.get_or_add(site, {})
	if not ready.has(storey):
		_finish()
	if not ready.has(storey):
		_painting = site
		_painting_storey = storey
		_paint()
		ready[storey] = _painted
		_painting = null
	var p: FortPainter.Picture = ready[storey]
	if p.texture == null:
		p.texture = ImageTexture.create_from_image(p.image)
		p.image = null
	return p


## Where [param p]'s upper left corner goes (local px, y down).
static func _place(site: FortSite, map: DungeonMap, p: FortPainter.Picture) -> Vector2:
	var at := site.corner - map.origin
	return Vector2(at.x * T + p.left, -at.y * T - p.ground + map.storey * FortPainter.STOREY)


## The px of land and air [param site] takes up in the picture (local px).
static func _bounds(site: FortSite, map: DungeonMap) -> Rect2:
	var at := site.corner - map.origin
	var tall := site.plan.levels() * FortPainter.STOREY if site.plan.face == "" else (site.plan.face_hides + 1) * T
	var deep := map.storey * FortPainter.STOREY + (tall if site.plan.face == "" else 0)
	return Rect2(at.x * T, -(at.y + site.plan.size.y) * T - tall, site.plan.size.x * T, site.plan.size.y * T + tall + deep).grow(0.0 if site.plan.face == "" else 4.0 * T)


## Draws the forts within [param view] (local px): the one the hero is [param inside] cut open. From an upper storey the
## others are seen below.
func draw(on: CanvasItem, map: DungeonMap, inside: FortSite, view: Rect2) -> void:
	for site: FortSite in _all(map):
		if not _bounds(site, map).grow(10.0 * T).intersects(view):
			continue
		var p := _picture(site, map.storey if site == inside else OUTSIDE)
		if open > 0.0 and site != inside and _forts(map).has(site) and (_pictures[site] as Dictionary).has(map.storey):
			_draw_open(on, site, map, p)
		else:
			on.draw_texture(p.texture, _place(site, map, p))


## Draws [param site] from outside ([param p]), with the ground showing through where its walls give way.
func _draw_open(on: CanvasItem, site: FortSite, map: DungeonMap, p: FortPainter.Picture) -> void:
	var place := _place(site, map, p)
	var whole := Rect2i(Vector2i.ZERO, Vector2i(p.texture.get_size()))
	var from := Vector2i(((_middle - place - Vector2.ONE * _reach) / T).floor()) * T
	var to := Vector2i(((_middle - place + Vector2.ONE * _reach) / T).ceil()) * T
	var near := Rect2i(from, to - from).intersection(whole)
	if not near.has_area():
		on.draw_texture(p.texture, place)
		return
	for part: Rect2i in [Rect2i(0, 0, whole.end.x, near.position.y), Rect2i(0, near.end.y, whole.end.x, whole.end.y - near.end.y),
			Rect2i(0, near.position.y, near.position.x, near.size.y), Rect2i(near.end.x, near.position.y, whole.end.x - near.end.x, near.size.y)]:
		if part.has_area():
			on.draw_texture_rect_region(p.texture, Rect2(Vector2(part.position) + place, part.size), part)
	var floors := _picture(site, map.storey)
	var floors_place := _place(site, map, floors)
	var below := Patches.new()
	var walls := Patches.new()
	for y: int in range(near.position.y / T, ceili(near.end.y / float(T))):
		for x: int in range(near.position.x / T, ceili(near.end.x / float(T))):
			var tile := Vector2i(x, y)
			var high := _gives_way(site, map, p, tile)
			if high < T:
				var stays := Rect2(tile * T, Vector2(T, T - high))
				walls.add(Rect2(stays.position + place, stays.size), stays, func(_at: Vector2) -> float: return 1.0)
			if high == 0:
				continue
			var part := _lower(tile, high)
			var spot := Rect2(part.position + place, part.size)
			if site.plan.at(_behind(map, p, tile), map.storey) != FortPlan.VOID:
				below.add(spot, Rect2(spot.position - floors_place, part.size), func(_at: Vector2) -> float: return 1.0)
			walls.add(spot, part, _wall_at)
	below.draw(on, floors.texture)
	walls.draw(on, p.texture)


## Pieces of one picture, each corner as see-through as it should be, drawn all at once.
class Patches:
	extends RefCounted
	var _points: PackedVector2Array = []
	var _from: PackedVector2Array = []
	var _colors: PackedColorArray = []
	var _order: PackedInt32Array = []


	## [param part] of the picture (px) goes to [param spot]; [param solid]: func(at: Vector2) -> float, how solid it is there.
	func add(spot: Rect2, part: Rect2, solid: Callable) -> void:
		var first := _points.size()
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			var at := spot.position + spot.size * corner
			_points.append(at)
			_from.append(part.position + part.size * corner)
			_colors.append(Color(1.0, 1.0, 1.0, float(solid.call(at))))
		for k: int in [0, 1, 2, 0, 2, 3]:
			_order.append(first + k)


	func draw(on: CanvasItem, picture: Texture2D) -> void:
		if _order.is_empty():
			return
		var size := picture.get_size()
		for i: int in _from.size():
			_from[i] /= size
		RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), _order, _points, _colors, _from, PackedInt32Array(), PackedFloat32Array(), picture.get_rid())


## Draws the walls and roofs in front of someone over them, so that they show through. They cover
## [param body] (local px) and stand in row [param row] of the map. At most [param most] of them shows.
func cover(on: CanvasItem, map: DungeonMap, body: Rect2, row: int, most: float = COVER) -> void:
	for site: FortSite in _forts(map):
		var p := _near(site, map, body)
		if p == null:
			continue
		var place := _place(site, map, p)
		var own := row + map.origin.y - site.corner.y
		var walls := Patches.new()
		for tile: Vector2i in _tiles_of(body, place):
			var high := _in_front(site, map, p, tile, own, false)
			if high > 0:
				var part := _lower(tile, high)
				var gives_way := open > 0.0 and _gives_way(site, map, p, tile) > 0
				walls.add(Rect2(part.position + place, part.size), part, func(at: Vector2) -> float: return minf(most, _wall_at(at)) if gives_way else most)
		walls.draw(on, p.texture)
		# The battlement right in front of them.
		for x: int in range(floori(body.position.x / T), ceili(body.end.x / T)):
			var c := Vector2i(x, row - 1) + map.origin - site.corner
			if site.plan.at(c, map.storey) == FortPlan.PARAPET:
				for part: Rect2i in battlement(p, c, map.storey):
					on.draw_texture_rect_region(p.texture, Rect2(Vector2(part.position) + place, part.size), part)


## What shows of the battlement on [param c] in the picture from outside [param p] (px), a tile's
## height at a time: less where something nearer hides it. Taken from there it has the same shade
## as all around, so nothing changes as someone walks along it.
static func battlement(p: FortPainter.Picture, c: Vector2i, storey: int) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var bottom := p.ground - c.y * T - storey * FortPainter.STOREY
	var top := bottom - (FortPainter.MERLON if (c.x + c.y) % 2 == 0 else FortPainter.CRENEL)
	var row := bottom / T - 1
	while (row + 1) * T > top:
		if p.hidden_by(Vector2i(c.x, row)) >= c.y:
			var from := maxi(top, row * T)
			out.append(Rect2i(c.x * T, from, T, (row + 1) * T - from))
		row -= 1
	return out


## Is anything of [param body], standing in row [param row], behind a wall or roof? With [param but_battlement] the one
## they stand right at doesn't count.
func hides(map: DungeonMap, body: Rect2, row: int, but_battlement: bool = false) -> bool:
	for site: FortSite in _forts(map):
		var p := _near(site, map, body)
		if p == null:
			continue
		var place := _place(site, map, p)
		for tile: Vector2i in _tiles_of(body, place):
			var own := row + map.origin.y - site.corner.y
			var high := _in_front(site, map, p, tile, own, but_battlement)
			if high > 0 and _lower(tile, high).intersects(Rect2(body.position - place, body.size)):
				return true
	return false


func _near(site: FortSite, map: DungeonMap, body: Rect2) -> FortPainter.Picture:
	if not _bounds(site, map).intersects(body):
		return null
	return _picture(site, OUTSIDE)


static func _tiles_of(body: Rect2, place: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var from := Vector2i(((body.position - place) / T).floor())
	var to := Vector2i(((body.end - place) / T).ceil())
	for y: int in range(from.y, to.y):
		for x: int in range(from.x, to.x):
			out.append(Vector2i(x, y))
	return out


## How far (px) up the steps of a flight someone at [param at] (world px) stands: only where the
## picture shows them raised.
static func lift(map: DungeonMap, at: Vector2) -> float:
	for site: FortSite in _forts(map):
		var here := site.cell_of(map, at)
		for f: FortFlight in site.plan.flights:
			if f.level == map.storey and f.way != FortFlight.Way.NORTH and Rect2(f.rect).has_point(here):
				var long := FortFlight.LONG[f.way]
				var share := clampf(f.past_middle(here) / long + 0.5, 0.0, 1.0)
				return roundf(share * (40.0 if f.way == FortFlight.Way.WEST else 26.0))
	return 0.0


## Lets daylight fall in through the windows and doors of [param site] on the hero's storey:
## makes [param bytes] (how much each spot is inside, [param fine] by cell, the north first)
## smaller there.
static func add_beams(map: DungeonMap, site: FortSite, bytes: PackedByteArray, fine: int) -> void:
	var at := site.corner - map.origin
	for w: FortPlan.Pane in site.plan.windows:
		if w.level == map.storey:
			_beam(map, bytes, fine, Vector2(at + w.at) + Vector2(0.5, 0.5), -Vector2(w.out), 0.14 if w.slit else 0.36, 5.0 if w.out.y != 0 else 5.5)
	for o: FortPlan.Doorway in site.plan.openings:
		if o.level == map.storey and site.plan.at(o.rect.position + Vector2i(0, -1), o.level) in [FortPlan.OPEN, FortPlan.VOID]:
			_beam(map, bytes, fine, Vector2(at + o.rect.position) + Vector2(o.rect.size.x / 2.0, 0.5), Vector2(0.0, 1.0), 0.95, 5.0)


static func _beam(map: DungeonMap, bytes: PackedByteArray, fine: int, from: Vector2, into: Vector2, half: float, long: float) -> void:
	# The sun stands to the south west, so light slants.
	var slant := Vector2(0.42, 0.0) if into.y != 0.0 else Vector2(0.0, -0.3)
	var side := Vector2(into.y, into.x).abs()
	var wide := map.width * fine
	var steps := int(long * fine)
	for k: int in range(-fine / 2, steps):
		var deep := (k + 0.5) / fine
		var middle := from + (into + slant) * deep
		var cell := Vector2i(middle.floor())
		if k > fine / 2 and map.is_solid(cell.x, cell.y) and map.blocks_flight(cell.x, cell.y):
			return
		var light := 0.62 * (1.0 - deep / long)
		var reach := half + maxf(0.0, deep) * 0.05
		var n := maxi(1, ceili(reach * fine))
		for j: int in range(-n, n):
			var spot := Vector2i(((middle + side * ((j + 0.5) / n * reach)) * fine).floor())
			var i := (map.height * fine - 1 - spot.y) * wide + spot.x
			if spot.x >= 0 and spot.x < wide and i >= 0 and i < bytes.size():
				bytes[i] = mini(bytes[i], int(255.0 * (1.0 - light)))
