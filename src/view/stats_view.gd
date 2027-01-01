class_name StatsView
extends MenuPage
## The tab with the hero's level and what their points went into (see [HeroStats]). Points placed since the character
## screen was opened can be taken back with -, until it is closed.

signal settings_wanted

const PANEL_H := 64.0
const PANEL_W := 108.0
## Level, XP and the points to spend over the rows.
const HEAD_TALL := 60.0
const HEAD_WIDE := 49.0
## A group's name over its rows.
const GROUP_H := 10.0
const ROW_LEAST := 23.0
const GAP := 6.0

var c_xp := Color.html("#73eff7")
var _picked: String = ""
## Points per stat when the screen was opened: those stay.
var _kept: Dictionary = {}


func begin(world: GameWorld) -> void:
	super.begin(world)
	_kept = world.stats.placed.duplicate()


func close() -> void:
	super.close()
	if _world != null:
		_world.stats.seen = points()


func points() -> int:
	return _world.stats.left(_world.leveling.level, _world.tuning())


func points_seen() -> int:
	return _world.stats.seen


func _choose(id: String) -> void:
	super._choose(id)
	if id == "settings":
		settings_wanted.emit()
	elif id.begins_with("stat:"):
		_picked = id.trim_prefix("stat:")
	elif id == "add" and _world.stats.place(_world, _pick().id):
		_sound("charge")
	elif id == "take" and _can_take(_pick().id) and _world.stats.take_back(_world, _pick().id):
		_sound("empty")


func _can_take(stat: String) -> bool:
	return _world.stats.points(stat) > int(_kept.get(stat, 0))


func _pick() -> StatDef:
	var found := _world.stats.find(_picked)
	return found if found != null else _world.stats.defs[0]


## The stats under each heading, in their order.
static func groups_of(defs: Array[StatDef]) -> Array[Array]:
	var out: Array[Array] = []
	for d: StatDef in defs:
		if out.is_empty() or (out[-1][0] as StatDef).group != d.group:
			out.append([])
		out[-1].append(d)
	return out


## What it takes at least.
static func room_for(wide: bool, defs: Array[StatDef]) -> Vector2:
	var groups := groups_of(defs)
	var longest := 0
	for g: Array in groups:
		longest = maxi(longest, g.size())
	if wide:
		return Vector2(groups.size() * (102.0 + GAP) + PANEL_W, HEAD_WIDE + longest * ROW_LEAST)
	return Vector2(170.0, HEAD_TALL + groups.size() * GROUP_H + defs.size() * ROW_LEAST + GAP + PANEL_H)


func _draw() -> void:
	if not open or _world.stats.defs.is_empty():
		return
	_rects.clear()
	var groups := groups_of(_world.stats.defs)
	var w := _size.x
	var h := _size.y
	if _is_wide():
		var left := w - PANEL_W - 10.0
		_draw_head(left)
		var longest := 0
		for g: Array in groups:
			longest = maxi(longest, g.size())
		var each := (left - GAP * (groups.size() - 1)) / groups.size()
		var tall := minf(30.0, (h - HEAD_WIDE) / longest)
		for i: int in groups.size():
			for n: int in groups[i].size():
				_draw_stat(groups[i][n], i * (each + GAP), HEAD_WIDE + n * tall, each, tall)
		_draw_panel(Rect2(w - PANEL_W, 0.0, PANEL_W, h), true)
		return
	_draw_head(w)
	var panel := h - PANEL_H
	var row := minf(29.0, (panel - GAP - HEAD_TALL - groups.size() * GROUP_H) / _world.stats.defs.size())
	var y := HEAD_TALL
	for g: Array in groups:
		var title := (g[0] as StatDef).group
		_text(title, _at(0.0, y + 2.0), _read, c_muted)
		var from := PixelText.width(_font, title) * _read / _unit + 4.0
		_box(from, y + 4.0, w - from, 1.0, c_box)
		y += GROUP_H
		for d: StatDef in g:
			_draw_stat(d, 0.0, y, w, row)
			y += row
	_draw_panel(Rect2(0.0, panel, w, PANEL_H), false)


## Level and XP, the settings beside them, and the points to spend.
func _draw_head(w: float) -> void:
	var wide := _is_wide()
	var lv := _world.leveling
	var t := _world.tuning()
	var middle := _at(w / 2.0, 0.0).x
	_push_icon("settings", "sprites/menu/settings.json", Rect2(w - 22.0, 0.0, 22.0, BUTTON))
	_centered("Level %d" % lv.level, _at(0.0, 0.0).y, _unit * 2.0, c_gold, middle)
	var bar := Rect2(27.0, 17.0, w - 54.0, 6.0) if wide else Rect2(0.0, 24.0, w, 6.0)
	_framed(bar, c_outline, c_box)
	_box(bar.position.x + 1.0, bar.position.y + 1.0, roundf((bar.size.x - 2.0) * lv.fraction(t)), 4.0, c_xp)
	var line := "The highest level"
	if lv.level < Leveling.MAX_LEVEL:
		line = "%d of %d XP to level %d" % [lv.xp, Leveling.cost(lv.level, t), lv.level + 1]
	_centered(line, _at(0.0, bar.end.y + 2.0).y, _read, c_muted, middle)
	var free := points()
	var spend := "%d %s to spend" % [free, "point" if free == 1 else "points"] if free > 0 else "No points to spend"
	_centered(spend, _at(0.0, 36.0 if wide else 47.0).y, _unit, c_white if free > 0 else c_muted, middle)


func _draw_stat(d: StatDef, x: float, y: float, w: float, h: float) -> void:
	var on := d.id == _pick().id
	if on:
		_framed(Rect2(x, y, w, h - 1.0), c_gold, c_box)
	_rects["stat:" + d.id] = Rect2(_at(x, y), Vector2(w, h) * _unit)
	_pic(d.icon_path, x + 12.0, y + (h - 1.0) / 2.0)
	var n := _world.stats.points(d.id)
	_text(d.display_name, _at(x + 24.0, y + 4.0), _unit, c_white)
	var value := _world.stats.text(d.id, _world.tuning())
	_text(value, _at(x + w - 5.0, y + 4.0) - Vector2(PixelText.width(_font, value) * _unit, 0.0), _unit, c_gold if n > 0 else c_muted)
	# A little piece for every point it can take.
	var each := (w - 29.0) / d.most
	for i: int in d.most:
		_box(x + 24.0 + i * each, y + h - 8.0, each - 1.0, 3.0, c_gold if i < n else c_dim if on else EDGE)


func _draw_panel(r: Rect2, tall: bool) -> void:
	_framed(r, c_box, c_outline)
	var d := _pick()
	var stats := _world.stats
	var t := _world.tuning()
	var x := r.position.x + 6.0
	_text(d.display_name, _at(x, r.position.y + 5.0), _unit, c_gold)
	var y := _lines(d.does, x, r.position.y + 16.0, r.size.x - 12.0, c_white if tall else c_muted)
	var full := stats.points(d.id) >= d.most
	var now := "Now " + stats.text(d.id, t)
	var next := "the most there is" if full else "next " + stats.text_after(d.id, t)
	if tall:
		_text(now, _at(x, y + 4.0), _unit, c_gold)
		_lines(next.left(1).to_upper() + next.substr(1), x, y + 15.0, r.size.x - 12.0, c_gold, _unit)
	else:
		_text(now + ", " + next, _at(x, y + 1.0), _read, c_gold)
	y = r.end.y - 24.0
	_push("take", "-", Rect2(r.position.x + 5.0, y, 22.0, BUTTON), _can_take(d.id), c_box)
	var right := r.end.x - 5.0
	var video := _video_of(d.id)
	if video != null:
		_push_icon("video:" + video.id, PLAY, Rect2(right - 22.0, y, 22.0, BUTTON))
		right -= 25.0
	_push("add", "ADD" if tall else "ADD A POINT", Rect2(r.position.x + 30.0, y, right - r.position.x - 30.0, BUTTON), points() > 0 and not full, c_gold)
