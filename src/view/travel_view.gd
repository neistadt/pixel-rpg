class_name TravelView
extends MenuScreen
## The waypoints the hero woke, to travel to (David, Dec 24): a list, the nearest first, and a piece of the map
## with their gems. A tap on either picks one, TRAVEL goes there. Only those that are awake: nothing says that
## there are others. The list scrolls by dragging.

const ROW := 24.0
const LIST_W := 172.0
const MAP_H := 104.0
const HEAD := 24.0
const GAP := 8.0
## The map shows at least this much land (tiles), and this much around the gems.
const LEAST := 240.0
const AROUND := 40.0
## A tap this close (HUD px) to a gem picks it.
const NEAR := 12.0
const TILES_PER_MINUTE := 450.0
const GEM := Color("#73eff7")

## The gem on the map, and func() -> Texture2D: the land seen ([method LandMap.picture]).
var icon: Texture2D = null
var picture: Callable = Callable()

var _world: GameWorld
var _land: Texture2D = null
var _here: String = ""
var _picked: String = ""
## All but the one the hero is at, the nearest first.
var _ids: Array[String] = []
## How far the list is scrolled (HUD px), and where and since when a finger drags it.
var _scroll: float = 0.0
var _finger: int = -1
var _list: Rect2 = Rect2()
var _map: Rect2 = Rect2()


func show_for(world: GameWorld) -> void:
	_world = world
	var from := world.waypoints.near(world)
	if from == null:
		return
	_here = from.id
	_ids = others(world.waypoints.awake, _here)
	_picked = _ids[0] if not _ids.is_empty() else ""
	_scroll = 0.0
	_finger = -1
	_land = picture.call() if picture.is_valid() else null
	_open()


## The waypoints [param awake] without [param here], those near it first.
static func others(awake: Dictionary[String, Vector2i], here: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in awake:
		if id != here:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return awake[a].distance_squared_to(awake[here]) < awake[b].distance_squared_to(awake[here]))
	return ids


## How long the walk would be.
static func walk_for(tiles: float) -> String:
	var minutes := tiles / TILES_PER_MINUTE
	return "%d s walk" % (maxi(1, roundi(minutes * 6.0)) * 10) if minutes < 0.95 else "%d min walk" % roundi(minutes)


func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger < 0 and _list.has_point(touch.position):
			_finger = touch.index
		elif not touch.pressed and touch.index == _finger:
			_finger = -1
		if not touch.pressed and _map.has_point(touch.position):
			_pick_on_map(touch.position)
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _finger:
		_scroll -= (event as InputEventScreenDrag).relative.y / _unit
	super(event)


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id == "travel":
		close()
		_world.waypoints.travel(_world, _picked)
	elif id.begins_with("to:"):
		_picked = id.trim_prefix("to:")
		if play.is_valid():
			play.call("pickup")


func _pick_on_map(at: Vector2) -> void:
	var least := NEAR * _unit
	for id: String in _ids:
		var far := _on_map(_world.waypoints.awake[id]).distance_to(at)
		if far < least:
			least = far
			_picked = id
			# Into view in the list.
			var top := _ids.find(id) * ROW
			_scroll = clampf(_scroll, top + ROW - _list.size.y / _unit, top)


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	var u := _unit
	var back := Color(c_back, 1.0)
	draw_rect(Rect2(Vector2.ZERO, _screen), back)
	var wide := _safe.size.x > _safe.size.y
	var room := _safe.grow(-4.0 * u)
	var w := minf(room.size.x, (LIST_W * 2.0 + GAP) * u if wide else 200.0 * u)
	var left := roundf(room.get_center().x - w / 2.0)
	var body := room.size.y - (HEAD + BUTTON + GAP) * u
	var top := room.position.y + HEAD * u
	var rows := maxi(1, _ids.size()) * ROW * u
	if wide:
		_list = Rect2(left, top, floorf((w - GAP * u) / 2.0), body)
		_map = Rect2(_list.end.x + GAP * u, top, _list.size.x, body)
	else:
		# Everything in the middle of the screen while the list is short.
		var list_h := minf(maxf(rows, ROW * 4.0 * u), body - (MAP_H + GAP) * u)
		top += roundf((body - list_h - (MAP_H + GAP) * u) / 2.0)
		_map = Rect2(left, top, w, MAP_H * u)
		_list = Rect2(left, _map.end.y + GAP * u, w, list_h)
	_scroll = clampf(_scroll, 0.0, maxf(0.0, rows / u - _list.size.y / u))
	_draw_list()
	# What sticks out of the list above and below.
	draw_rect(Rect2(_list.position.x - u, _list.position.y - ROW * u, _list.size.x + 2.0 * u, ROW * u), back)
	draw_rect(Rect2(_list.position.x - u, _list.end.y, _list.size.x + 2.0 * u, ROW * u), back)
	_draw_map()
	_centered("Travel", (_list if wide else _map).position.y - HEAD * u, u * 2.0, c_gold)
	var y := _list.end.y + GAP * u
	var half := floorf((w - GAP * u) / 2.0)
	_button("travel", "TRAVEL", Rect2(left, y, half, BUTTON * u), _picked != "", c_gold)
	_button("done", "STAY HERE", Rect2(left + w - half, y, half, BUTTON * u), true, c_box)


func _name(id: String) -> String:
	return WaypointSites.name_of(_world.land.atlas.plan, id)


func _draw_list() -> void:
	var u := _unit
	if _ids.is_empty():
		var y := _list.position.y + 8.0 * u
		for line: String in PixelText.wrap("This is the only waypoint awake so far. Walk up to another one and you can travel between them.", int(_list.size.x / u / (_font.width + 1)) - 2):
			_text(line, Vector2(_list.position.x + 4.0 * u, y), u, c_muted)
			y += 11.0 * u
		return
	for i: int in _ids.size():
		var id := _ids[i]
		var r := Rect2(_list.position + Vector2(0.0, roundf(i * ROW - _scroll) * u), Vector2(_list.size.x, (ROW - 3.0) * u))
		if r.end.y <= _list.position.y or r.position.y >= _list.end.y:
			continue
		draw_rect(r, c_gold if id == _picked else c_outline)
		draw_rect(r.grow(-u), c_box)
		_rects["to:" + id] = r.intersection(_list)
		if icon != null:
			draw_texture_rect(icon, Rect2(r.position + Vector2(5.0, 6.0) * u, icon.get_size() * u), false)
		var way := Vector2(_world.waypoints.awake[id] - _world.waypoints.awake[_here])
		_text(_name(id), r.position + Vector2(18.0, 2.0) * u, u, c_white)
		_text(("Town, " if id.begins_with("town:") else "") + walk_for(way.length()), r.position + Vector2(18.0, 11.0) * u, u, c_muted)
	var most := _ids.size() * ROW - _list.size.y / u
	if most > 0.0:
		var share := _list.size.y / (_ids.size() * ROW * u)
		draw_rect(Rect2(_list.end.x + 2.0 * u, _list.position.y + (_list.size.y * (1.0 - share)) * (_scroll / most), 2.0 * u, _list.size.y * share), c_dim)


## The land shown (tiles): all the gems, in the shape of the map's frame.
func _shown() -> Rect2:
	var area := Rect2(_world.waypoints.awake[_here], Vector2.ZERO)
	for id: String in _ids:
		area = area.expand(_world.waypoints.awake[id])
	area = area.grow(AROUND)
	var across := maxf(LEAST, area.size.y)
	across = maxf(across, area.size.x * _map.size.y / _map.size.x)
	var size := Vector2(across * _map.size.x / _map.size.y, across)
	return Rect2(area.get_center() - size / 2.0, size)


func _on_map(tile: Vector2) -> Vector2:
	var land := _shown()
	var part := (tile + Vector2(0.5, 0.5) - land.position) / land.size
	return _map.position + Vector2(part.x, 1.0 - part.y) * _map.size


func _draw_map() -> void:
	var u := _unit
	draw_rect(_map.grow(u), c_dim)
	draw_rect(_map, MapView.BACK)
	if _land != null:
		var atlas := _world.land.atlas
		var land := _shown()
		var from := LandMap.pixel_of(atlas, Vector2(land.position.x, land.end.y))
		var whole := Rect2(from, land.size / WorldAtlas.SPOT)
		var part := whole.intersection(Rect2(Vector2.ZERO, _land.get_size()))
		if part.has_area():
			var px := _map.size.x / whole.size.x
			draw_texture_rect_region(_land, Rect2(_map.position + (part.position - from) * px, part.size * px), part)
	var here := _on_map(_world.waypoints.awake[_here])
	if _picked != "":
		var to := _on_map(_world.waypoints.awake[_picked])
		var beat := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		var steps := maxi(1, int(here.distance_to(to) / (5.0 * u)))
		for k: int in steps:
			draw_rect(Rect2(here.lerp(to, (k + fmod(beat * 2.0, 1.0)) / steps).round() - Vector2.ONE * u / 2.0, Vector2.ONE * u), GEM)
		draw_arc(to, u * (5.0 + 4.0 * beat), 0.0, TAU, 32, Color(c_gold, 1.0 - beat), u)
	# The gems stay on top of the name.
	var name := _name(_here)
	var x := clampf(here.x - PixelText.width(_font, name) * u / 2.0, _map.position.x + 2.0 * u, maxf(_map.position.x + 2.0 * u, _map.end.x - (PixelText.width(_font, name) + 2.0) * u))
	_text(name, Vector2(x, minf(here.y + 11.0 * u, _map.end.y - 9.0 * u)).round(), u, c_white)
	for id: String in _ids:
		_gem(_on_map(_world.waypoints.awake[id]))
	_gem(here)
	draw_rect(Rect2(here + Vector2(-2.0, 6.0) * u, Vector2(4.0, 4.0) * u), c_outline)
	draw_rect(Rect2(here + Vector2(-1.0, 7.0) * u, Vector2(2.0, 2.0) * u), c_white)


func _gem(at: Vector2) -> void:
	if icon != null:
		var size := icon.get_size() * _unit
		draw_texture_rect(icon, Rect2((at - size / 2.0).round(), size), false)
