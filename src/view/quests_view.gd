class_name QuestsView
extends MenuScreen
## The hero's quests, opened from their own menu (David, Dec 24): all of them to pick from, what is done and
## what comes next in the one picked, and a button to track it, which puts that on the map.

const LIST_W := 132.0
const DETAIL_W := 196.0
const ROW := 23.0
const LINE := 10.0
## Room for the goals of the one picked.
const DETAIL_H := 84.0
const TICK: Array[Vector2i] = [Vector2i(0, 3), Vector2i(1, 4), Vector2i(2, 5), Vector2i(3, 4), Vector2i(4, 3), Vector2i(5, 2), Vector2i(6, 1)]
## Shown instead of a goal's place on the map.
const UNKNOWN := "Nobody has told you where that is yet."

var c_done := Color.html("#5fe36b")
## The picture of a mark on the map: func(kind: String) -> Texture2D.
var icon: Callable = Callable()

var _world: GameWorld
var _picked: String = ""
## Which part of a list too long for the screen is shown.
var _page: int = 0


## Starts with the one that is tracked.
func show_for(world: GameWorld) -> void:
	_world = world
	_page = 0
	var all := world.quests.known()
	_picked = world.quests.tracked if world.quests.tracked != "" else all[0].def.id if not all.is_empty() else ""
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id == "track":
		_world.quests.track(_world, _picked if _world.quests.tracked != _picked else "")
	elif id == "more":
		_page += 1
	elif id.begins_with("quest:"):
		_picked = id.trim_prefix("quest:")


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var u := _unit
	var wide := _safe.size.x > (LIST_W + DETAIL_W + 18.0) * u
	var all := _world.quests.known()
	var buttons := (BUTTON + 6.0) * u
	var head := 24.0 * u
	var room := _safe.size.y - head - buttons - 8.0 * u - (0.0 if wide else DETAIL_H * u)
	var rows := clampi(floori(room / (ROW * u)), 1, maxi(1, all.size()))
	var list_h := rows * ROW * u
	var body := maxf(list_h, DETAIL_H * u) if wide else list_h + DETAIL_H * u
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - head - body - buttons) / 2.0))
	_centered("Quests", y, u * 2.0, c_gold)
	y += head
	var w := (LIST_W + 10.0 + DETAIL_W) * u if wide else minf(DETAIL_W * u, _safe.size.x - 8.0 * u)
	var left := roundf(_safe.get_center().x - w / 2.0)
	var q := _world.quests.by_id(_picked)
	if q == null:
		_centered("Nobody has asked you for anything yet.", y + 20.0 * u, u, c_muted)
	else:
		_draw_list(all, rows, Vector2(left, y), LIST_W * u if wide else w)
		_draw_quest(q, Vector2(left + (LIST_W + 10.0) * u, y) if wide else Vector2(left, y + list_h + 4.0 * u), DETAIL_W * u if wide else w)
	y += body
	var half := floorf((w - 5.0 * u) / 2.0)
	if q != null and not q.is_over():
		var on := _world.quests.tracked == _picked
		_button("track", "UNTRACK" if on else "TRACK", Rect2(left, y, half, BUTTON * u), true, c_box if on else c_gold)
		_button("done", "DONE", Rect2(left + w - half, y, half, BUTTON * u), true, c_box)
	else:
		_button("done", "DONE", Rect2(roundf(_safe.get_center().x - half / 2.0), y, half, BUTTON * u), true, c_box)


## How many pages [param count] quests take with [param rows] lines, one of them for "..." if there are several.
static func pages_of(count: int, rows: int) -> int:
	return 1 if count <= rows else ceili(float(count) / (rows - 1))


## What fits of [param title]; all of it stands beside the list.
static func shortened(title: String, chars: int) -> String:
	return title if title.length() <= chars else title.left(chars - 2).strip_edges() + ".."


func _draw_list(all: Array[Quest], rows: int, at: Vector2, w: float) -> void:
	var u := _unit
	var pages := pages_of(all.size(), rows) if rows > 1 else 1
	_page = posmod(_page, pages)
	var some: Array[Quest] = all.slice(_page * (rows - 1), (_page + 1) * (rows - 1)) if pages > 1 else all.slice(0, rows)
	for i: int in some.size():
		var q := some[i]
		var r := Rect2(at + Vector2(0.0, i * ROW * u), Vector2(w, BUTTON * u))
		draw_rect(r, c_gold if q.def.id == _picked else c_outline)
		draw_rect(r.grow(-u), c_box if not q.is_over() else c_outline.lerp(c_box, 0.4))
		_rects["quest:" + q.def.id] = r.grow(u)
		var mid := r.position + Vector2(5.0 * u, r.size.y / 2.0)
		if q.is_over():
			_tick(mid - Vector2(0.0, 3.0 * u), c_dim)
		elif q.def.id == _world.quests.tracked:
			draw_rect(Rect2(mid + Vector2(0.0, -3.0) * u, Vector2.ONE * 6.0 * u), c_outline)
			draw_rect(Rect2(mid + Vector2(1.0, -2.0) * u, Vector2.ONE * 4.0 * u), c_gold)
		_text(shortened(q.title(), int((w / u - 20.0) / (_font.width + 1))), mid + Vector2(11.0, -3.0) * u, u, c_dim if q.is_over() else c_white)
	if pages > 1:
		_button("more", "...", Rect2(at + Vector2(0.0, (rows - 1) * ROW * u), Vector2(w, BUTTON * u)), true, c_box)


## Its name, the goals reached with a tick, and the next one with its mark on the map.
func _draw_quest(q: Quest, at: Vector2, w: float) -> void:
	var u := _unit
	_text(q.title(), at + Vector2(0.0, 2.0) * u, u, c_gold)
	var y := at.y + 16.0 * u
	var chars := int((w / u - 14.0) / (_font.width + 1))
	if q.is_over():
		_tick(Vector2(at.x + u, y), c_done)
		_lines(q.outcome(), Vector2(at.x + 14.0 * u, y), chars, c_white)
		return
	var next := q.aim(_world)
	for g: QuestDef.Goal in q.goals():
		if g != next:
			_tick(Vector2(at.x + u, y), c_done)
			y = _lines(q.line(g.text), Vector2(at.x + 14.0 * u, y), chars, c_muted) + 4.0 * u
			continue
		var tex: Texture2D = icon.call(g.mark)
		if tex != null:
			var size := tex.get_size() * u
			draw_texture_rect(tex, Rect2(Vector2(at.x + 5.0 * u, y + 4.0 * u) - (size / 2.0).floor(), size), false)
		y = _lines(q.line(g.text), Vector2(at.x + 14.0 * u, y), chars, c_white)
		if not q.marked.has(g.at):
			_lines(UNKNOWN, Vector2(at.x + 14.0 * u, y), chars, c_muted)
		return


## Returns where the next line goes.
func _lines(text: String, at: Vector2, chars: int, color: Color) -> float:
	for line: String in PixelText.wrap(text, chars):
		_text(line, at, _unit, color)
		at.y += LINE * _unit
	return at.y


func _tick(at: Vector2, color: Color) -> void:
	for grown: float in [1.0, 0.0]:
		for p: Vector2i in TICK:
			draw_rect(Rect2(at + Vector2(p) * _unit, Vector2(1.0, 2.0) * _unit).grow(grown * _unit), c_outline if grown > 0.0 else color)
