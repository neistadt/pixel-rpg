class_name FortLook
extends RefCounted
## Shows the forts of the land the hero is on: from outside, or the hero's storey with its walls
## cut open. Their pictures ([FortPainter]) are painted ahead on a worker thread: the one from
## outside, the hero's storey and the ones next to it.

const T := FortPainter.T
const OUTSIDE := -1
## Walls in front of someone let this much of them show.
const COVER := 0.6

var _painter: FortPainter
## [FortSite] -> {storey or [constant OUTSIDE] -> [FortPainter.Picture]}.
var _pictures: Dictionary = {}
var _task: int = -1
var _painted: FortPainter.Picture = null
var _painting: FortSite = null
var _painting_storey: int = 0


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
		on.draw_texture(p.texture, _place(site, map, p))


## Draws the walls and roofs in front of someone over them, so that they show through. They cover
## [param body] (local px) and stand in row [param row] of the map.
func cover(on: CanvasItem, map: DungeonMap, body: Rect2, row: int) -> void:
	for site: FortSite in _forts(map):
		var p := _near(site, map, body)
		if p == null:
			continue
		var place := _place(site, map, p)
		var own := row + map.origin.y - site.corner.y
		for tile: Vector2i in _tiles_of(body, place):
			if p.hidden_by(tile) < own:
				var part := Rect2(Vector2(tile * T), Vector2(T, T))
				on.draw_texture_rect_region(p.texture, Rect2(part.position + place, part.size), part, Color(1.0, 1.0, 1.0, COVER))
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


## Is anything of [param body], standing in row [param row], behind a wall or roof?
func hides(map: DungeonMap, body: Rect2, row: int) -> bool:
	for site: FortSite in _forts(map):
		var p := _near(site, map, body)
		if p == null:
			continue
		for tile: Vector2i in _tiles_of(body, _place(site, map, p)):
			if p.hidden_by(tile) < row + map.origin.y - site.corner.y:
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
