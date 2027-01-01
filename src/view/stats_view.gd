class_name StatsView
extends MenuScreen
## The screen to spend the hero's points on (see [HeroStats]); the game pauses under it. Points
## placed since it was opened can be taken back with -, until it is closed.

const ROW_H := 25.0
## Between the two columns of a wide screen.
const GAP := 20.0
const COLUMN_W := 166.0

var _world: GameWorld
## Points per stat when the screen was opened: those stay.
var _kept: Dictionary = {}


func show_for(world: GameWorld) -> void:
	_world = world
	_kept = world.stats.placed.duplicate()
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
		return
	var stat := id.substr(1)
	var changed := _world.stats.place(_world, stat) if id.begins_with("+") else (_can_take(stat) and _world.stats.take_back(_world, stat))
	if changed and play.is_valid():
		play.call("charge" if id.begins_with("+") else "empty")


func _can_take(stat: String) -> bool:
	return _world.stats.points(stat) > int(_kept.get(stat, 0))


func needs() -> Vector2:
	return room_for(_screen.x > _screen.y, _world.stats.defs.size())


static func room_for(wide: bool, stats: int) -> Vector2:
	var columns := 2 if wide else 1
	return Vector2(COLUMN_W * columns + GAP * (columns - 1) + 4.0, 46.0 + ceili(float(stats) / columns) * ROW_H + 24.0)


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var defs := _world.stats.defs
	var wide := _screen.x > _screen.y
	var columns := 2 if wide else 1
	var rows := ceili(float(defs.size()) / columns)
	var u := _unit
	var column_w := minf(COLUMN_W * u, _safe.size.x / columns - 4.0 * u)
	var total_w := column_w * columns + GAP * u * (columns - 1)
	var total_h := room_for(wide, defs.size()).y * u
	var left := roundf(_safe.get_center().x - total_w / 2.0)
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total_h) / 2.0))
	_centered("Level %d" % _world.leveling.level, y, u * 2.0, c_gold)
	var free := _world.stats.left(_world.leveling.level, _world.tuning())
	var line := "Spend your %d %s" % [free, "point" if free == 1 else "points"]
	if free == 0:
		line = "No points left"
	_centered(line, y + 21.0 * u, u, c_white if free > 0 else c_muted)
	y += 36.0 * u
	for i: int in defs.size():
		var at := Vector2(left + (i / rows) * (column_w + GAP * u), y + (i % rows) * ROW_H * u)
		_draw_stat(defs[i], at, column_w, free > 0)
	y += (rows * ROW_H + 6.0) * u
	var w := 60.0 * u
	var done := Rect2(roundf(_safe.get_center().x - w / 2.0), y, w, BUTTON * u)
	_button("done", "DONE", done, true, c_gold)


func _draw_stat(d: StatDef, at: Vector2, w: float, any_left: bool) -> void:
	var u := _unit
	var stats := _world.stats
	var fresh := _can_take(d.id)
	_text(d.display_name, at + Vector2(0.0, 2.0) * u, u, c_white)
	_text(d.does, at + Vector2(0.0, 14.0) * u, maxf(1.0, floorf(u * 0.6)), c_muted)
	var plus := Rect2(at.x + w - BUTTON * u, at.y, BUTTON * u, BUTTON * u)
	var minus := Rect2(plus.position.x - (BUTTON + 4.0) * u, at.y, BUTTON * u, BUTTON * u)
	var value := stats.text(d.id, _world.tuning())
	_text(value, Vector2(minus.position.x - (PixelText.width(_font, value) + 6.0) * u, at.y + 2.0 * u), u, c_gold if fresh else c_white)
	_button("-" + d.id, "-", minus, fresh, c_box)
	_button("+" + d.id, "+", plus, any_left and stats.points(d.id) < d.most, c_gold)
