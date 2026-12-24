class_name WorldPreview
extends Control
## Full-screen look at a [WorldPlan] (TUNE Worldgen): the whole world with its zones, rivers and
## features, before it can be walked. Tap a zone to read about it; NEW rolls another world,
## DANGER colors zones by difficulty, OWNERS by whose they are. Plans are made on a background thread.

const BACK := Color("#1a1c2c")
const TEXT := Color("#f4f4f4")
const GOLD := Color("#ffcd75")
const OCEAN := Color("#29447a")
const RIM := Color("#454b5e")
const WATER := Color("#41a6f6")
const FEATURE := Color("#b13e53")
const BORDER := Color("#1a1c2c")
const RIDGE := Color("#c4cad6")
const PASS := Color("#ffcd75")
const TOWN := Color("#f4f4f4")
const FREE := Color("#5a6070")
const EASY := Color("#38b764")
const MEDIUM := Color("#ffcd75")
const HARD := Color("#b13e53")
## What the picture shows, and the button that leads to each.
enum { LAND, DANGER, OWNERS }
const VIEWS: Array[String] = ["LAND", "DANGER", "OWNERS"]
## Tiles the hero walks in a minute (move speed 120 px/s, 16 px tiles).
const TILES_PER_MINUTE := 450.0
## The picture is at most about this many pixels per side.
const PICTURE := 1024

## Goes for a walk in the world shown: func(plan: WorldPlan, def: WorldDef, folder: String,
## tile: Vector2i).
var walk: Callable = Callable()
var plan: WorldPlan = null
var _def: WorldDef
var _font: PixelAssets.PixelFont
var _tuning: Tuning
var _safe: Rect2 = Rect2()
var _unit: float = 1.0
var _buttons: HBoxContainer
var _view_button: Button
var _walk_button: Button
## Where this world is stored once it is walked in.
var _folder: String = ""
var _view: int = LAND
var _picked: int = WorldPlan.NO_ZONE
var _seed: int = 0
var _race: String = ""
## Picture pixels per plan cell.
var _detail: int = 1
## One for each of [constant VIEWS].
var _pictures: Array[ImageTexture] = []
var _task: int = -1
var _made: WorldPlan = null
var _made_images: Array[Image] = []


func _init(font: PixelAssets.PixelFont, tuning: Tuning, ui_scale: float) -> void:
	_font = font
	_tuning = tuning
	# The picture hardly ever fits the screen pixel for pixel: smooth keeps thin rivers whole.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_STOP
	_def = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	if _def == null:
		push_error(PixelAssets.last_error)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", int(8 * ui_scale))
	add_child(_buttons)
	_button("NEW", ui_scale, func() -> void: _make(GameView.fresh_seed()))
	_view_button = _button(VIEWS[1], ui_scale, func() -> void: show_view((_view + 1) % VIEWS.size()))
	_walk_button = _button("WALK", ui_scale, start_walk)
	_button("CLOSE", ui_scale, func() -> void: visible = false)


func _button(title: String, ui_scale: float, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(16 * ui_scale))
	b.custom_minimum_size = Vector2(90, 48) * ui_scale
	b.pressed.connect(action)
	_buttons.add_child(b)
	return b


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Shows the world of [param seed_value] with the sizes set in TUNE, for a hero of [param race].
func open(seed_value: int, safe: Rect2, unit: float, race: String) -> void:
	_race = race
	visible = true
	layout(safe, unit)
	_make(seed_value)


## [param safe]: the part of the screen clear of the notch; [param unit]: pixels per HUD pixel.
func layout(safe: Rect2, unit: float) -> void:
	_safe = safe
	_unit = unit
	_buttons.reset_size()
	_buttons.position = Vector2(safe.end.x - _buttons.size.x, safe.end.y - _buttons.size.y - unit * 2.0)
	queue_redraw()


func show_view(view: int) -> void:
	_view = view
	_view_button.text = VIEWS[(view + 1) % VIEWS.size()]
	queue_redraw()


## Into the world: in the picked zone, or on the beach where a new hero wakes up.
func start_walk() -> void:
	if plan == null or not walk.is_valid():
		return
	var cell := plan.start if _picked < 0 or _picked == plan.start_zone() else plan.zones[_picked].center
	visible = false
	walk.call(plan, _def, _folder, plan.tile_of(cell))


func pick(zone: int) -> void:
	_picked = zone
	queue_redraw()


func _make(seed_value: int) -> void:
	if _task >= 0 or _def == null:
		return
	_seed = seed_value
	_picked = WorldPlan.NO_ZONE
	plan = null
	_pictures.clear()
	var options := WorldPlanner.Options.from_tuning(_tuning)
	_folder = LandStore.folder_for(seed_value, options)
	var folder := _folder
	var race := _race
	_task = WorkerThreadPool.add_task(func() -> void:
		_made = LandStore.plan_for(folder, _def, options, seed_value, race)
		_made_images = [paint(_def, _made, LAND), paint(_def, _made, DANGER), paint(_def, _made, OWNERS)], false, "plan world")
	queue_redraw()


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish()


## Waits for the world being made and shows it.
func finish() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	plan = _made
	_detail = detail(plan.size)
	for image: Image in _made_images:
		_pictures.append(ImageTexture.create_from_image(image))
	queue_redraw()


# ------------------------------------------------------------------ the picture

static func detail(cells: int) -> int:
	return clampi(PICTURE / cells, 1, 8)


## The plan as a picture, [method detail] pixels per cell, north up.
static func paint(def: WorldDef, p: WorldPlan, view: int) -> Image:
	var d := detail(p.size)
	var side := p.size * d
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	for i: int in p.kind.size():
		var c := p.cell_at(i)
		var at := Vector2i(c.x * d, (p.size - 1 - c.y) * d)
		image.fill_rect(Rect2i(at, Vector2i(d, d)), _cell_color(def, p, i, view))
	for i: int in p.kind.size():
		if p.has_river(i):
			_paint_river(image, p, i, d)
	for i: int in p.kind.size():
		var c := p.cell_at(i)
		if p.zone[i] < 0:
			continue
		var at := Vector2i(c.x * d, (p.size - 1 - c.y) * d)
		var east := p.zone_at(c + Vector2i.RIGHT)
		var south := p.zone_at(c + Vector2i.UP)
		if east >= 0 and east != p.zone[i]:
			image.fill_rect(Rect2i(at + Vector2i(d - 1, 0), Vector2i(1, d)), BORDER)
		if south >= 0 and south != p.zone[i]:
			image.fill_rect(Rect2i(at + Vector2i(0, d - 1), Vector2i(d, 1)), BORDER)
	_paint_closed(image, p, d)
	return image


## Rock along the closed borders, and a bright gap where a pass leads through.
static func _paint_closed(image: Image, p: WorldPlan, d: int) -> void:
	for i: int in p.side.size():
		var c := p.cell_at(i)
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.UP]:
			var j := p.index(c + step) if c.x + step.x < p.size and c.y + step.y >= 0 else -1
			if j < 0 or p.side[i] == p.side[j] or p.zone[i] < 0 or p.zone[j] < 0:
				continue
			var at := Vector2i(c.x * d, (p.size - 1 - c.y) * d)
			var line := Rect2i(at + Vector2i(d - 1, 0), Vector2i(2, d)) if step.x > 0 else Rect2i(at + Vector2i(0, d - 1), Vector2i(d, 2))
			image.fill_rect(line, PASS if p.is_open(i, j) else RIDGE)


static func _cell_color(def: WorldDef, p: WorldPlan, i: int, view: int) -> Color:
	match p.kind[i]:
		WorldPlan.OCEAN:
			return OCEAN
		WorldPlan.RIM:
			return RIM
		WorldPlan.LAKE:
			return WATER
	var z := p.zones[p.zone[i]]
	var c := def.lands[z.land].color
	if view == DANGER:
		var t := (z.difficulty - 1.0) / maxi(1, def.difficulty_levels - 1)
		c = EASY.lerp(MEDIUM, t * 2.0) if t < 0.5 else MEDIUM.lerp(HARD, t * 2.0 - 1.0)
	elif view == OWNERS:
		var owner := def.people(z.people)
		c = owner.color if owner != null else FREE
	else:
		# Mountains and hills show through whatever the zone is.
		if p.kind[i] == WorldPlan.MOUNTAIN:
			c = c.lerp(Color("#8b93a3"), 0.75)
		elif p.kind[i] == WorldPlan.HILL:
			c = c.lerp(Color("#8a9a4b"), 0.5)
	# Lit from the upper left.
	var cell := p.cell_at(i)
	var behind := p.index((cell + Vector2i(-1, 1)).clamp(Vector2i.ZERO, Vector2i.ONE * (p.size - 1)))
	return Color(c * clampf(0.95 + (p.height[i] - p.height[behind]) * 5.0, 0.7, 1.25), 1.0).clamp()


## The river through cell [param i], wider the more land drains into it.
static func _paint_river(image: Image, p: WorldPlan, i: int, d: int) -> void:
	var wide := clampi(roundi(d * 0.17 * pow(float(p.flow[i]) / p.river_flow, 0.4)), 1, maxi(1, d * 3 / 4))
	var curves := p.river_curves(i)
	for k: int in range(0, curves.size(), 3):
		var steps := d * 2
		for step: int in steps + 1:
			var t := float(step) / steps
			var at := curves[k].lerp(curves[k + 1], t).lerp(curves[k + 1].lerp(curves[k + 2], t), t)
			var px := Vector2i(int(at.x * d - wide / 2.0), int((p.size - at.y) * d - wide / 2.0))
			image.fill_rect(Rect2i(px, Vector2i(wide, wide)), WATER)


# ------------------------------------------------------------------ the screen

## Where the picture is: the largest square clear of the buttons and the text about a zone,
## which go beside it on a wide screen and under it on a tall one.
func _picture_rect() -> Rect2:
	var room := _safe.grow(-_unit * 4.0)
	if room.size.x > room.size.y:
		return Rect2(room.position, Vector2.ONE * minf(room.size.y, room.size.x * 0.6))
	var top := _unit * 14.0
	var side := minf(room.size.x, room.size.y - top - _buttons.size.y - _unit * 60.0)
	return Rect2(room.position + Vector2((room.size.x - side) / 2.0, top), Vector2.ONE * side)


func _gui_input(event: InputEvent) -> void:
	var tap := event as InputEventMouseButton
	if tap == null or not tap.pressed or tap.button_index != MOUSE_BUTTON_LEFT or plan == null:
		return
	var r := _picture_rect()
	if r.has_point(tap.position):
		var at := (tap.position - r.position) / r.size.x * plan.size
		pick(plan.zone_at(Vector2i(int(at.x), plan.size - 1 - int(at.y))))
	accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var r := _picture_rect()
	var wide := _safe.size.x > _safe.size.y
	var column := Vector2(r.end.x + _unit * 5.0, r.position.y) if wide else Vector2(_safe.position.x + _unit * 4.0, r.end.y + _unit * 5.0)
	if plan == null:
		_text("MAKING THE WORLD...", r.get_center() - Vector2(PixelText.width(_font, "MAKING THE WORLD...") * _unit / 2.0, 0.0), GOLD)
		return
	draw_texture_rect(_pictures[_view], r, false)
	var cell := r.size.x / plan.size
	if _picked >= 0:
		_outline(_picked, r, cell)
	for f: WorldPlan.Placed in plan.features:
		if f.name == "":
			_marker(_on_screen(f.cell, r, cell), FEATURE)
	_draw_towns(r, cell)
	_marker(_on_screen(plan.start, r, cell), TEXT)
	var room := _safe.end.x - column.x - _unit * 2.0
	for line: Array in _lines():
		for piece: String in PixelText.wrap(line[0], int(room / (6.0 * _unit))):
			_text(piece, column, line[1])
			column.y += _unit * 10.0
	if not wide:
		_text(_headline(), Vector2(r.position.x, _safe.position.y + _unit * 5.0), GOLD)


func _headline() -> String:
	return "%d ZONES, SEED %d" % [plan.zones.size(), _seed]


## What to say: about the world, then about the picked zone. Each is [text, color].
func _lines() -> Array[Array]:
	var lines: Array[Array] = []
	if _safe.size.x > _safe.size.y:
		lines.append([_headline(), GOLD])
	if _picked < 0:
		lines.append(["TAP A ZONE. WHITE: START. RED: DUNGEON. ROUND: TOWN. WALK GOES TO THE ZONE YOU TAPPED, OR TO THE START.", TEXT])
		return lines
	var z := plan.zones[_picked]
	lines.append([z.name, GOLD])
	lines.append(["%s, DIFFICULTY %d%s" % [_def.lands[z.land].name, z.difficulty, " (POCKET)" if z.pocket else ""], TEXT])
	if _def.people(z.people) != null:
		lines.append(["LAND OF THE " + _def.people(z.people).name, TEXT])
	lines.append(["ABOUT %.1f MIN ACROSS" % (plan.zone_width_tiles(_picked) / TILES_PER_MINUTE), TEXT])
	var here := PackedStringArray()
	if _picked == plan.start_zone():
		here.append("START")
	for f: WorldPlan.Placed in plan.features:
		if f.zone == _picked:
			here.append(_def.feature(f.feature).name if f.name == "" else "%s %s" % [_def.feature(f.feature).name, f.name])
	if not here.is_empty():
		lines.append([", ".join(here), TEXT])
	return lines


func _on_screen(cell: Vector2i, r: Rect2, px: float) -> Vector2:
	return r.position + Vector2(cell.x + 0.5, plan.size - cell.y - 0.5) * px


## Towns in the color of their people, capitals larger, and the roads there are.
func _draw_towns(r: Rect2, px: float) -> void:
	for road: PackedInt32Array in plan.roads:
		var line := PackedVector2Array()
		for i: int in road:
			line.append(_on_screen(plan.cell_at(i), r, px))
		draw_polyline(line, PASS, maxf(1.0, _unit * 0.7))
	for f: WorldPlan.Placed in plan.features:
		var owner := _def.people(f.people)
		if owner == null:
			continue
		var at := _on_screen(f.cell, r, px)
		var half := _unit * (3.5 if f.feature == "capital" else 2.5)
		draw_circle(at, half + _unit, BACK)
		draw_circle(at, half, TOWN)
		draw_circle(at, half - _unit, owner.color.darkened(0.2))


func _marker(at: Vector2, color: Color) -> void:
	var half := _unit * 2.0
	draw_rect(Rect2(at - Vector2.ONE * (half + _unit), Vector2.ONE * (half + _unit) * 2.0), BACK)
	draw_rect(Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0), color)


## A bright line around zone [param id].
func _outline(id: int, r: Rect2, px: float) -> void:
	var lines := PackedVector2Array()
	for i: int in plan.zone.size():
		if plan.zone[i] != id:
			continue
		var c := plan.cell_at(i)
		var corner := r.position + Vector2(c.x, plan.size - 1 - c.y) * px
		if plan.zone_at(c + Vector2i.LEFT) != id:
			lines.append_array([corner, corner + Vector2(0, px)])
		if plan.zone_at(c + Vector2i.RIGHT) != id:
			lines.append_array([corner + Vector2(px, 0), corner + Vector2(px, px)])
		if plan.zone_at(c + Vector2i.DOWN) != id:
			lines.append_array([corner, corner + Vector2(px, 0)])
		if plan.zone_at(c + Vector2i.UP) != id:
			lines.append_array([corner + Vector2(0, px), corner + Vector2(px, px)])
	draw_multiline(lines, TEXT, _unit)


func _text(text: String, at: Vector2, color: Color) -> void:
	PixelText.draw(self, _font, text, at.round(), _unit, color)
