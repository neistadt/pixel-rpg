class_name QuestsView
extends MenuPage
## The tab with the hero's quests (David, Dec 24 and Jan 1): those going on and those done to pick from, what is done and what
## comes next in the one picked, and buttons to track it, which puts that on the map, and to look at it there.

## Show the map around a tile of the larger world.
signal map_wanted(tile: Vector2i)

const LIST_W := 138.0
const ROW := 22.0
const HEAD := 10.0
## Room for the one picked, upright.
const DETAIL_H := 170.0
const TICK: Array[Vector2i] = [Vector2i(0, 3), Vector2i(1, 4), Vector2i(2, 5), Vector2i(3, 4), Vector2i(4, 3), Vector2i(5, 2), Vector2i(6, 1)]
## Shown instead of a goal's place on the map.
const UNKNOWN := "Nobody has told you where that is yet."
const NONE := "Nobody has asked you for anything yet."

var c_done := Color.html("#5fe36b")
## The picture of a mark on the map: func(kind: String) -> Texture2D.
var mark: Callable = Callable()

var _picked: String = ""
## Which part of a list too long for the screen is shown.
var _page: int = 0


## Starts with the one that is tracked.
func begin(world: GameWorld) -> void:
	super.begin(world)
	_page = 0
	var all := world.quests.known()
	_picked = world.quests.tracked if world.quests.tracked != "" else all[0].def.id if not all.is_empty() else ""


func _choose(id: String) -> void:
	super._choose(id)
	if id == "track":
		_world.quests.track(_world, _picked if _world.quests.tracked != _picked else "")
	elif id == "map":
		map_wanted.emit(_place(_world.quests.by_id(_picked)).tile)
	elif id == "more":
		_page += 1
	elif id.begins_with("quest:"):
		_picked = id.trim_prefix("quest:")


## Where the quest goes on, or null if it is over or the hero doesn't know.
func _place(q: Quest) -> Quest.Site:
	var goal := q.goal(_world) if _world.land != null and not q.is_over() else ""
	return q.place(_world, goal) if goal != "" else null


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	var wide := _is_wide()
	var all := _world.quests.known()
	var q := _world.quests.by_id(_picked)
	if q == null:
		var at := minf(_size.x, 200.0)
		_lines(NONE, (_size.x - at) / 2.0 + 6.0, _size.y / 2.0 - 10.0, at - 12.0, c_muted, _unit)
		return
	_draw_list(all, LIST_W if wide else _size.x, _size.y if wide else _size.y - DETAIL_H - 6.0)
	_draw_quest(q, Rect2(LIST_W + 10.0, 0.0, _size.x - LIST_W - 10.0, _size.y) if wide else Rect2(0.0, _size.y - DETAIL_H, _size.x, DETAIL_H))


## How many pages [param count] quests take with [param rows] lines, one of them for "..." if there are several.
static func pages_of(count: int, rows: int) -> int:
	return 1 if count <= rows else ceili(float(count) / (rows - 1))


## What fits of [param title]; all of it stands beside the list.
static func shortened(title: String, chars: int) -> String:
	return title if title.length() <= chars else title.left(chars - 2).strip_edges() + ".."


func _draw_list(all: Array[Quest], w: float, room: float) -> void:
	# As if both headings were on every page.
	var rows := maxi(2, floori((room - HEAD * 2.0) / ROW))
	var pages := pages_of(all.size(), rows)
	_page = posmod(_page, pages)
	var some: Array[Quest] = all.slice(_page * (rows - 1), (_page + 1) * (rows - 1)) if pages > 1 else all
	var y := 0.0
	for i: int in some.size():
		var q := some[i]
		if i == 0 or some[i - 1].is_over() != q.is_over():
			_text("Done" if q.is_over() else "Going on", _at(0.0, y + 1.0), _read, c_muted)
			y += HEAD
		var r := Rect2(0.0, y, w, BUTTON)
		_framed(r, c_gold if q.def.id == _picked else c_outline, c_box if q.def.id == _picked else DARK)
		_rects["quest:" + q.def.id] = Rect2(_at(0.0, y - 1.0), Vector2(w, ROW) * _unit)
		if q.is_over():
			_tick(5.0, y + 6.0, c_dim)
		elif q.def.id == _world.quests.tracked:
			_framed(Rect2(6.0, y + 7.0, 6.0, 6.0), c_outline, c_gold)
		_text(shortened(q.title(), int((w - 20.0) / (_font.width + 1))), _at(17.0, y + 6.5), _unit, c_dim if q.is_over() else c_white)
		y += ROW
	if pages > 1:
		_push("more", "...", Rect2(0.0, y, w, BUTTON), true, c_box)


## Its name, the goals reached with a tick, and the next one with its mark on the map.
func _draw_quest(q: Quest, r: Rect2) -> void:
	_framed(r, c_box, c_outline)
	var x := r.position.x + 6.0
	var w := r.size.x - 12.0
	var y := _lines(q.title(), x, r.position.y + 6.0, w, c_gold, _unit)
	var from := q.from()
	if from != "":
		y = _lines("From " + from, x, y, w, c_muted)
	y += 5.0
	var text_x := x + 13.0
	var text_w := w - 13.0
	if q.is_over():
		_tick(x, y, c_done)
		_lines(q.outcome(), text_x, y, text_w, c_white, _unit)
		return
	var next := q.aim(_world)
	for g: QuestDef.Goal in q.goals():
		if g != next:
			_tick(x, y - 1.0, c_done)
			y = _lines(q.line(g.text), text_x, y, text_w, c_muted) + 4.0
			continue
		var tex: Texture2D = mark.call(g.mark) if mark.is_valid() else null
		if tex != null:
			var size := tex.get_size()
			draw_texture_rect(tex, Rect2(_at(x + 4.0 - floorf(size.x / 2.0), y + 4.0 - floorf(size.y / 2.0)), size * _unit), false)
		y = _lines(q.line(g.text), text_x, y, text_w, c_white, _unit)
		if not q.marked.has(g.at):
			_lines(UNKNOWN, text_x, y + 1.0, text_w, c_muted)
		break
	var half := (r.size.x - 13.0) / 2.0
	var on := _world.quests.tracked == _picked
	_push("track", "UNTRACK" if on else "TRACK", Rect2(r.position.x + 5.0, r.end.y - 24.0, half, BUTTON), true, c_box)
	_push("map", "SHOW MAP", Rect2(r.end.x - 5.0 - half, r.end.y - 24.0, half, BUTTON), _place(q) != null, c_gold)


func _tick(x: float, y: float, color: Color) -> void:
	for grown: float in [1.0, 0.0]:
		for p: Vector2i in TICK:
			_box(x + p.x - grown, y + p.y - grown, 1.0 + grown * 2.0, 2.0 + grown * 2.0, c_outline if grown > 0.0 else color)
