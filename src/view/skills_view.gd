class_name SkillsView
extends MenuScreen
## The skill trees ([Skills]); the game pauses under them. One tree a page and all of it in view (David, Jan 1): it grows
## upward, or to the right held sideways. The bar in the middle fills with the points spent in the tree and opens its tiers;
## a line along the side joins two skills only where one needs the other. Touching a locked skill lights its path and says
## what is missing.

enum State { KNOWN, CAN, NEXT, FAR }

const TALL := Vector2(172.0, 358.0)
const WIDE := Vector2(376.0, 168.0)
const PANEL_H := 70.0
const PANEL_W := 108.0
const NODE := 24.0
const SMALL_NODE := 20.0
## The signature move on top of a tree.
const LEGEND := "legend"
const LEVEL_STEPS: Array[int] = [-10, -1, 1, 10]

const DARK := Color("#232840")
const FAR_FILL := Color("#1f2336")
const FAR_EDGE := Color("#3b4562")
const LINE := Color("#4a5675")
const KNOWN_FILL := Color("#7a3044")
const PATH := Color("#6b5a3c")
const CHECK := Color("#38b764")

## Picture by its path in the assets: func(path: String) -> Texture2D.
var icon: Callable = Callable()
## The dev tools are on: the button to set the level and clear the trees.
var dev: bool = false
var _world: GameWorld
var _tree: int = 0
## Tree id -> what is picked in it.
var _picked: Dictionary = {}
## Learned since the screen was opened, the last one last: that one can be undone.
var _fresh: Array[String] = []
var _dev_open: bool = false
## Dim and dark versions of the icons.
var _dims: Dictionary[Texture2D, Texture2D] = {}
var _shapes: Dictionary[Texture2D, Texture2D] = {}
# As drawn: where the screen begins, art pixels per half-size letter pixel, where each skill is.
var _corner: Vector2 = Vector2.ZERO
var _small: float = 1.0
## Art pixels for what is there to be read: between small and full size.
var _read: float = 1.0


func show_for(world: GameWorld) -> void:
	_world = world
	_fresh.clear()
	_dev_open = false
	_open()


func close() -> void:
	super.close()
	if _world != null and _world.skills.book != null:
		_world.skills.seen = _world.skills.left(_world.leveling.level, _world.tuning())
		_world.save_wanted = true


## Shows the tree [param tree_id] with [param skill_id] picked ("" = what comes first).
func turn_to(tree_id: String, skill_id: String = "") -> void:
	for i: int in _book().trees.size():
		if _book().trees[i].id == tree_id:
			_tree = i
			if skill_id != "":
				_picked[tree_id] = skill_id


func show_dev() -> void:
	_dev_open = true


func _book() -> SkillDef.Book:
	return _world.skills.book


func _here() -> SkillDef.SkillTree:
	return _book().trees[_tree]


## What is picked in this tree: at first something that can be learned now.
func _pick() -> String:
	var t := _here()
	if not _picked.has(t.id):
		for d: SkillDef in t.skills + t.passives:
			if _world.skills.can_learn(d, _world.leveling.level, _world.tuning()):
				_picked[t.id] = d.id
				break
	return str(_picked.get(t.id, t.skills[0].id))


func _choose(id: String) -> void:
	var s := _world.skills
	if id == "done":
		close()
	elif id == "dev":
		_dev_open = not _dev_open
	elif id == "clear":
		s.clear(_world)
		_fresh.clear()
		_sound("empty")
	elif id.begins_with("level:"):
		_world.leveling.jump_to(_world, _world.leveling.level + int(id.trim_prefix("level:")))
		_fresh.clear()
		_sound("charge")
	elif id.begins_with("tree:"):
		_tree = int(id.trim_prefix("tree:"))
	elif id.begins_with("skill:"):
		_picked[_here().id] = id.trim_prefix("skill:")
	elif id == "learn":
		if s.learn(_world, _pick()):
			_fresh.append(_pick())
			_sound("waypoint")
	elif id == "undo" and not _fresh.is_empty():
		s.unlearn(_world, _fresh.pop_back())
		_sound("empty")


func _sound(id: String) -> void:
	if play.is_valid():
		play.call(id)


func needs() -> Vector2:
	return room_for(_screen.x > _screen.y)


static func room_for(wide: bool) -> Vector2:
	return WIDE if wide else TALL


func state_of(d: SkillDef) -> State:
	var s := _world.skills
	if s.knows(d.id):
		return State.KNOWN
	if s.can_learn(d, _world.leveling.level, _world.tuning()):
		return State.CAN
	# The tier that opens next is named as well, those above it are only shapes.
	var spent := s.spent(d.tree)
	return State.NEXT if d.tier <= 1 or _book().opens[d.tier - 2] <= spent else State.FAR


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_back, 0.98))
	if _book() == null:
		return
	var u := _unit
	_small = maxf(1.0, floorf(u * 0.5))
	_read = maxf(1.0, floorf(u * 0.7))
	var wide := _screen.x > _screen.y
	var room := _safe.size / u
	# A little looser where there is room.
	var size := Vector2(clampf(room.x - 4.0, WIDE.x - 4.0, 430.0), clampf(room.y - 2.0, WIDE.y, 212.0)) if wide else Vector2(minf(room.x - 4.0, 190.0), clampf(room.y - 4.0, TALL.y, 400.0))
	_corner = (_safe.position + (_safe.size - size * u) / 2.0).round()
	if wide:
		_draw_wide(size)
	else:
		_draw_tall(size)
	if _dev_open:
		_draw_dev(size)


## From art pixels on this screen to where that is.
func _at(x: float, y: float) -> Vector2:
	return (_corner + Vector2(x, y) * _unit).round()


func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
	var from := _at(x, y)
	draw_rect(Rect2(from, _at(x + w, y + h) - from), c)


func _head(x: float, y: float) -> void:
	var left := _world.skills.left(_world.leveling.level, _world.tuning())
	var line := "%d %s to spend" % [left, "point" if left == 1 else "points"] if left > 0 else "No points to spend"
	_centered(line, _at(0.0, y).y, _unit, c_white if left > 0 else c_muted, _at(x, 0.0).x)


func _dev_button(x: float, y: float) -> void:
	if dev:
		_button("dev", "DEV", Rect2(_at(x, y), Vector2(23.0, 13.0) * _unit), true, c_box)


func _draw_tall(size: Vector2) -> void:
	var w := size.x
	var gap := 2.0
	var tab := (w - gap * 2.0) / 3.0
	for i: int in _book().trees.size():
		_tab(i, Rect2(i * (tab + gap), 0.0, tab, 22.0), false)
	_head(w / 2.0, 28.0)
	_dev_button(w - 23.0, 25.0)
	var panel := size.y - PANEL_H
	var passives := panel - 21.0
	var bottom := passives - 13.0
	_draw_up(w, 39.0, bottom)
	_text("Passives", _at(0.0, passives - 2.5), _read, c_muted)
	_draw_passives(w / 2.0 + 12.0 - 37.5, passives)
	_draw_panel(0.0, panel, w, PANEL_H, false)


## The tree growing upward between [param top] and [param bottom].
func _draw_up(w: float, top: float, bottom: float) -> void:
	# Tight, it takes 212.
	var k := clampf((bottom - top) / 212.0, 1.0, 1.15)
	var rows: Array[float] = [bottom - 25.0]
	for step: float in [38.0, 38.0, 46.0, 36.0]:
		rows.append(rows[-1] - step * k)
	var mid := w / 2.0
	var marks: Array[float] = [bottom - 5.0]
	for i: int in 4:
		marks.append((rows[i] + rows[i + 1]) / 2.0 + 3.0)
	var legend := rows[4] - 18.0 * k
	_box(mid - 3.0, legend + 11.0, 6.0, marks[0] - legend - 11.0, c_outline)
	_box(mid - 2.0, legend + 11.0, 4.0, marks[0] - legend - 12.0, FAR_EDGE)
	var full := _filled(marks, legend + 12.0)
	_box(mid - 2.0, full, 4.0, maxf(0.0, marks[0] - 1.0 - full), c_gold)
	var columns: Array[float] = [w * 0.25, w * 0.75]
	for d: SkillDef in _here().skills:
		if d.needs != "":
			var edge := 3.0 if d.side == 0 else w - 3.0
			var from := columns[d.side] + (-12.0 if d.side == 0 else 12.0)
			var low := rows[_book().find(d.needs).tier - 1]
			var high := rows[d.tier - 1]
			var c := c_gold if _path().has(d.id) else LINE
			for y: float in [low, high]:
				_box(minf(from, edge), y - 1.0, absf(edge - from) + 1.0, 2.0, c)
			_box(edge - 1.0, high - 1.0, 2.0, low - high + 2.0, c)
	_draw_gates(func(i: int) -> Vector2: return Vector2(mid, marks[i]), func(i: int) -> Vector2: return Vector2(mid + 19.0, marks[i] + 1.0))
	for d: SkillDef in _here().skills:
		_draw_skill(d, columns[d.side], rows[d.tier - 1], 15.0)
	_draw_legend(mid, legend)


func _draw_wide(size: Vector2) -> void:
	var middle := size.y / 2.0
	for i: int in _book().trees.size():
		_tab(i, Rect2(0.0, middle - 61.0 + i * 42.0, 30.0, 38.0), true)
	var x := 36.0
	var w := size.x - x - PANEL_W - 10.0
	_head(x + w / 2.0, middle - 83.0)
	_dev_button(0.0, middle - 83.0)
	var line := middle - 12.0
	var part := (w - 24.0) / 5.0
	var columns: Array[float] = []
	var marks: Array[float] = [x]
	for i: int in 5:
		columns.append(x + part * (i + 0.5))
		if i > 0:
			marks.append(x + part * i)
	var legend := x + w - 12.0
	_box(x, line - 3.0, legend - 11.0 - x, 6.0, c_outline)
	_box(x + 1.0, line - 2.0, legend - 12.0 - x, 4.0, FAR_EDGE)
	_box(x + 1.0, line - 2.0, maxf(0.0, _filled(marks, legend - 12.0) - x - 1.0), 4.0, c_gold)
	var rows: Array[float] = [line - 38.0, line + 37.0]
	for d: SkillDef in _here().skills:
		if d.needs != "":
			# Over the upper ones, under the names of the lower ones.
			var near := rows[d.side] + (-12.0 if d.side == 0 else 20.0)
			var out := rows[d.side] + (-19.0 if d.side == 0 else 24.0)
			var from := columns[_book().find(d.needs).tier - 1]
			var to := columns[d.tier - 1]
			var c := c_gold if _path().has(d.id) else LINE
			for at: float in [from, to]:
				_box(at - 1.0, minf(near, out), 2.0, absf(out - near) + 1.0, c)
			_box(from - 1.0, out - 1.0, to - from + 2.0, 2.0, c)
	_draw_gates(func(i: int) -> Vector2: return Vector2(marks[i], line), func(i: int) -> Vector2: return Vector2(marks[i], line + 11.5))
	for d: SkillDef in _here().skills:
		_draw_skill(d, columns[d.tier - 1], rows[d.side], 15.0)
	_draw_legend(legend, line)
	_text("Passives", _at(x, middle + 68.0), _small, c_muted)
	_draw_passives(x + 46.0, middle + 70.0)
	_draw_panel(size.x - PANEL_W, 0.0, PANEL_W, size.y, true)


## How far along the bar the points spent in this tree reach. [param marks]: where it starts and where each tier opens.
func _filled(marks: Array[float], end: float) -> float:
	var opens := _book().opens
	var spent := float(_world.skills.spent(_here().id))
	for i: int in range(1, opens.size()):
		if spent < opens[i]:
			# Beside the number, not under it.
			var gone := (spent - opens[i - 1]) / float(opens[i] - opens[i - 1])
			var away := signf(marks[i] - marks[i - 1]) * (0.0 if spent == 0.0 else 7.0)
			return lerpf(marks[i - 1] + (away if i > 1 else 0.0), marks[i] - away, gone)
	return end


## The numbers on the bar, and how many points are missing until the next one. Where: func(tier index) -> Vector2.
func _draw_gates(mark: Callable, note_at: Callable) -> void:
	var s := _world.skills
	var opens := _book().opens
	var spent := s.spent(_here().id)
	var picked := _book().find(_pick())
	var wanted := picked.tier - 1 if picked != null and s.short_of(picked) > 0 else -1
	var shown := wanted
	for i: int in range(1, opens.size()):
		var at: Vector2 = mark.call(i)
		var is_open := spent >= opens[i]
		_box(at.x - 8.0, at.y - 6.0, 16.0, 12.0, c_outline)
		_box(at.x - 7.0, at.y - 5.0, 14.0, 10.0, c_gold if is_open else c_box)
		_ink(str(opens[i]), at.x, at.y - 3.5, 1.0, c_outline if is_open else c_muted)
		if shown < 0 and not is_open:
			shown = i
	if shown < 0:
		return
	var at: Vector2 = note_at.call(shown)
	var missing := opens[shown] - spent
	var wide := _screen.x > _screen.y
	var half := 23.0 if wide else 10.5
	_box(at.x - half, at.y - 4.0, half * 2.0, 8.0, c_gold if wanted >= 0 else c_outline)
	_ink(("%d more" % missing) + ("" if not wide else " point" if missing == 1 else " points"), at.x, at.y - 1.7, 0.5, c_outline if wanted >= 0 else c_muted)


## Plain letters without a shadow, [param x] is their middle.
func _ink(line: String, x: float, y: float, scale: float, c: Color) -> void:
	var k := _unit if scale == 1.0 else _read if scale > 0.5 else _small
	var at := _at(x, y)
	PixelText.draw(self, _font, line, Vector2(roundf(at.x - PixelText.width(_font, line) * k / 2.0), at.y), k, c)


func _tab(i: int, r: Rect2, wide: bool) -> void:
	var t := _book().trees[i]
	var on := i == _tree
	_box(r.position.x, r.position.y, r.size.x, r.size.y, c_gold if on else c_outline)
	_box(r.position.x + 1.0, r.position.y + 1.0, r.size.x - 2.0, r.size.y - 2.0, c_box if on else DARK)
	_rects["tree:%d" % i] = Rect2(_at(r.position.x, r.position.y), r.size * _unit)
	var spent := _world.skills.spent(t.id)
	var mode := State.KNOWN if on else State.NEXT
	if wide:
		_icon(t.icon_path, r.position.x + 15.0, r.position.y + 13.0, mode)
		_ink(t.display_name, r.position.x + 15.0, r.position.y + 24.5, 0.5, c_white if on else c_muted)
		_ink(str(spent), r.position.x + 15.0, r.position.y + 30.5, 0.5, c_gold if on else c_dim)
		return
	_icon(t.icon_path, r.position.x + 9.0, r.position.y + 11.0, mode)
	_text(t.display_name, _at(r.position.x + 18.0, r.position.y + 4.0), _unit, c_white if on else c_muted)
	_text("%d %s" % [spent, "point" if spent == 1 else "points"], _at(r.position.x + 18.0, r.position.y + 13.5), _read, c_gold if on else c_dim)


func _draw_legend(x: float, y: float) -> void:
	_frame(x, y, 22.0, State.FAR, _pick() == LEGEND, false)
	_ink("?", x, y - 3.5, 1.0, LINE)
	_rects["skill:" + LEGEND] = Rect2(_at(x - 13.0, y - 13.0), Vector2(26.0, 26.0) * _unit)


func _draw_skill(d: SkillDef, x: float, y: float, name_below: float) -> void:
	var state := state_of(d)
	var size := NODE if d.tier < 5 else SMALL_NODE
	var on_path := _path().has(d.id)
	_frame(x, y, size, state, _pick() == d.id, on_path and state != State.KNOWN)
	_icon(d.icon_path, x, y, state)
	_rects["skill:" + d.id] = Rect2(_at(x - 16.0, y - 15.0), Vector2(32.0, 35.0) * _unit)
	if state == State.KNOWN:
		_check(x + size / 2.0 - 5.0, y - size / 2.0 - 3.0)
	elif state != State.FAR:
		var left := x + size / 2.0 - 5.0
		var above := y - size / 2.0 - 5.0
		_box(left - 1.0, above - 1.0, 9.0, 13.0, c_outline)
		_box(left, above, 7.0, 11.0, c_gold if state == State.CAN else c_dim)
		_ink(str(_world.skills.cost(d)), left + 3.5, above + 2.0, 1.0, c_outline)
	if state != State.FAR:
		var c := c_gold if state == State.KNOWN else c_white if state == State.CAN else c_muted if on_path else c_dim
		_centered(d.display_name, _at(0.0, y + name_below).y, _small if _screen.x > _screen.y else _read, c, _at(x, 0.0).x)


func _draw_passives(x: float, y: float) -> void:
	var s := _world.skills
	var n := 0
	for d: SkillDef in _here().passives:
		var at := x + n * 25.0
		var state := State.KNOWN if s.knows(d.id) else State.CAN if s.can_learn(d, _world.leveling.level, _world.tuning()) else State.NEXT
		_frame(at, y, SMALL_NODE, state, _pick() == d.id, false)
		_icon(d.icon_path, at, y, state)
		for i: int in d.most():
			_box(at - 8.0 + i * 6.0, y + 13.0, 4.0, 3.0, c_gold if i < s.rank(d.id) else c_dim)
		_rects["skill:" + d.id] = Rect2(_at(at - 12.5, y - 12.0), Vector2(25.0, 30.0) * _unit)
		n += 1


func _frame(x: float, y: float, size: float, state: State, picked: bool, on_path: bool) -> void:
	var half := size / 2.0
	if picked or on_path:
		_box(x - half - 2.0, y - half - 2.0, size + 4.0, size + 4.0, PATH)
	_box(x - half - 1.0, y - half - 1.0, size + 2.0, size + 2.0, c_outline)
	var edge := c_gold if on_path else ([c_gold, c_white, c_dim, FAR_EDGE] as Array[Color])[state]
	_box(x - half, y - half, size, size, edge)
	_box(x - half + 1.0, y - half + 1.0, size - 2.0, size - 2.0, ([KNOWN_FILL, c_box, DARK, FAR_FILL] as Array[Color])[state])
	if not picked:
		return
	var out := half + 2.0
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var c := Vector2(x, y) + side * out
		_box(minf(c.x, c.x - side.x * 6.0), minf(c.y, c.y - side.y * 1.5), 6.0, 1.5, c_white)
		_box(minf(c.x, c.x - side.x * 1.5), minf(c.y, c.y - side.y * 6.0), 1.5, 6.0, c_white)


func _check(x: float, y: float) -> void:
	_box(x - 1.0, y - 1.0, 10.0, 10.0, c_outline)
	_box(x, y, 8.0, 8.0, CHECK)
	for p: Vector2 in [Vector2(1, 3), Vector2(2, 4), Vector2(3, 5), Vector2(4, 4), Vector2(5, 3), Vector2(6, 2)]:
		_box(x + p.x, y + p.y - 0.5, 1.0, 1.5, c_white)


func _icon(path: String, x: float, y: float, state: State) -> void:
	var tex: Texture2D = icon.call(path) if icon.is_valid() else null
	if tex == null:
		return
	if state == State.NEXT:
		tex = _dimmed(tex)
	elif state == State.FAR:
		tex = _shape(tex)
	var size := tex.get_size()
	draw_texture_rect(tex, Rect2(_at(x - size.x / 2.0, y - size.y / 2.0), size * _unit), false)


## The same in dim blue-grey.
func _dimmed(tex: Texture2D) -> Texture2D:
	if not _dims.has(tex):
		_dims[tex] = _recolored(tex, func(c: Color) -> Color:
			var g := c.r * 0.3 + c.g * 0.6 + c.b * 0.1
			return Color(0.14 + g * 0.38, 0.16 + g * 0.42, 0.24 + g * 0.46))
	return _dims[tex]


## Only its shape.
func _shape(tex: Texture2D) -> Texture2D:
	if not _shapes.has(tex):
		_shapes[tex] = _recolored(tex, func(_c: Color) -> Color: return FAR_EDGE)
	return _shapes[tex]


static func _recolored(tex: Texture2D, by: Callable) -> Texture2D:
	var img := tex.get_image()
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, by.call(c))
	return ImageTexture.create_from_image(img)


## What has to be learned for the locked skill that is picked, and that skill (none: nothing is in its way).
func _path() -> Array[String]:
	var out: Array[String] = []
	var d := _book().find(_pick())
	if d != null and d.needs != "" and not _world.skills.knows(d.needs):
		out.assign([d.id, d.needs])
	return out


# ------------------------------------------------------------------ what is picked

func _draw_panel(x: float, y: float, w: float, h: float, tall: bool) -> void:
	_box(x, y, w, h, c_box)
	_box(x + 1.0, y + 1.0, w - 2.0, h - 2.0, c_outline)
	var d := _book().find(_pick())
	var in_x := x + 6.0
	var title := d.display_name if d != null else "Signature move"
	_text(title, _at(in_x, y + 5.0), _unit, c_gold)
	var line := y + 16.0
	line = _lines(d.does if d != null else "A master teaches it to whoever fills this tree.", in_x, line, w - 12.0, c_white if tall else c_muted)
	var needed: Array[String] = []
	if d != null:
		if d.how != "":
			line = _lines(d.how, in_x, line + 1.0, w - 12.0, c_gold)
		if d.is_passive():
			line = _lines(_upgrades(d), in_x, line + 1.0, w - 12.0, c_gold)
		needed = _missing(d)
	if not needed.is_empty() and not tall:
		var along := in_x
		for what: String in needed:
			_box(along, line + 2.0, 5.0, 5.0, c_dim)
			_text(what, _at(along + 8.0, line + 2.0), _read, c_white)
			along += 16.0 + PixelText.width(_font, what) * _read / _unit
	elif not needed.is_empty():
		line = _lines("You need", in_x, line + 4.0, w - 12.0, c_muted)
		for what: String in needed:
			_box(in_x, line + 2.0, 7.0, 7.0, c_box)
			_text(what, _at(in_x + 11.0, line + 2.0), _unit, c_white)
			line += 10.0
	var main := _main_button(d)
	var undo := not _fresh.is_empty() and d != null and _fresh[-1] == d.id
	var u := _unit
	if tall:
		var full := Vector2(w - 10.0, BUTTON) * u
		_button(str(main[0]), str(main[1]), Rect2(_at(x + 5.0, y + h - 47.0), full), main[0] != "", c_gold)
		var half := Vector2((w - 13.0) / 2.0, BUTTON) * u
		if undo:
			_button("undo", "UNDO", Rect2(_at(x + 5.0, y + h - 24.0), half), true, c_box)
		_button("done", "DONE", Rect2(_at(x + w - 5.0 - half.x / u, y + h - 24.0), half) if undo else Rect2(_at(x + 5.0, y + h - 24.0), full), true, c_box)
		return
	var side := 33.0
	_button("done", "DONE", Rect2(_at(x + 4.0, y + h - 23.0), Vector2(side, BUTTON) * u), true, c_box)
	var from := x + 4.0 + side + 3.0
	if undo:
		_button("undo", "UNDO", Rect2(_at(from, y + h - 23.0), Vector2(side, BUTTON) * u), true, c_box)
		from += side + 3.0
	_button(str(main[0]), str(main[1]), Rect2(_at(from, y + h - 23.0), Vector2(x + w - 4.0 - from, BUTTON) * u), main[0] != "", c_gold)


## Small lines; returns where the next one goes.
func _lines(text: String, x: float, y: float, w: float, c: Color) -> float:
	for line: String in PixelText.wrap(text, int((w * _unit / _read + 1.0) / 6.0)):
		_text(line, _at(x, y), _read, c)
		y += (_font.height + 3.0) * _read / _unit
	return y


func _upgrades(d: SkillDef) -> String:
	var at := _world.skills.rank(d.id)
	if at == 0:
		return "First upgrade: " + d.text(1)
	return "Now %s" % d.text(at) + (", next %s" % d.text(at + 1) if at < d.most() else "")


## What is in the way of learning [param d], besides points to spend.
func _missing(d: SkillDef) -> Array[String]:
	var s := _world.skills
	var out: Array[String] = []
	if s.is_full(d):
		return out
	if d.needs != "" and not s.knows(d.needs):
		out.append(_book().find(d.needs).display_name)
	var short := s.short_of(d)
	if short > 0:
		out.append("%d more %s" % [short, "point" if short == 1 else "points"])
	return out


## The big button: [what it does ("" = nothing now), what it says].
func _main_button(d: SkillDef) -> Array[String]:
	var s := _world.skills
	if d == null:
		return ["", "Not yet"]
	if s.is_full(d):
		return ["", "Learned"]
	if d.needs != "" and not s.knows(d.needs):
		return ["skill:" + d.needs, _book().find(d.needs).display_name if _screen.x > _screen.y else "Go to " + _book().find(d.needs).display_name]
	if d.later:
		return ["", "Coming later"]
	if s.can_learn(d, _world.leveling.level, _world.tuning()):
		return ["learn", "%s for %d" % ["Upgrade" if s.knows(d.id) else "Learn", s.cost(d)]]
	return ["", "Costs %d" % s.cost(d)]


# ------------------------------------------------------------------ the dev tools

## Sets the hero's level and clears the trees (David, Jan 1), to try skills out.
func _draw_dev(size: Vector2) -> void:
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_back, 0.8))
	var w := 168.0
	var h := 106.0
	var x := (size.x - w) / 2.0
	var y := (size.y - h) / 2.0
	_box(x, y, w, h, c_gold)
	_box(x + 1.0, y + 1.0, w - 2.0, h - 2.0, c_outline)
	var middle := x + w / 2.0
	_ink("Level %d" % _world.leveling.level, middle, y + 8.0, 1.0, c_gold)
	var stat := _world.stats.left(_world.leveling.level, _world.tuning())
	_ink("%d skill, %d stat points left" % [_world.skills.left(_world.leveling.level, _world.tuning()), stat], middle, y + 18.5, 0.7, c_muted)
	for i: int in LEVEL_STEPS.size():
		var by := LEVEL_STEPS[i]
		var can := _world.leveling.level > 1 if by < 0 else _world.leveling.level < Leveling.MAX_LEVEL
		_button("level:%d" % by, ("+%d" if by > 0 else "%d") % by, Rect2(_at(x + 6.0 + i * 39.5, y + 28.0), Vector2(37.5, BUTTON) * _unit), can, c_box)
	_button("clear", "Clear all trees", Rect2(_at(x + 6.0, y + 53.0), Vector2(w - 12.0, BUTTON) * _unit), not _world.skills.learned.is_empty(), c_box)
	_button("dev", "BACK", Rect2(_at(x + 6.0, y + 80.0), Vector2(w - 12.0, BUTTON) * _unit), true, c_gold)
