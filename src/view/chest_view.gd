class_name ChestView
extends ItemScreen
## An open chest ([Chest]; David, Jan 2): everything in it side by side, TAKE ALL, and a closer look at each thing with arrows to
## the others. The world stands still under it.

const CARD_W := 178.0
const TILE := 40.0
## A thing with its name under it, and how many are in a row.
const ROW := 54.0
const IN_ROW := 3
const HEAD := 42.0

## Told before something is done: func(choice: int), see [method Chest.use].
var choosing: Callable = func(_choice: int) -> void: pass
## The chest's picture.
var picture: Texture2D = null
var _chest: Chest = null
## The number of the thing looked at closely (-1 = none).
var _look: int = -1


## Each frame: opens and closes with the chest in the rules. True if it just opened.
func follow(world: GameWorld) -> bool:
	_world = world
	var now := world.mission.chest
	if now == _chest:
		return false
	_chest = now
	_look = -1
	if now == null:
		close()
		return false
	_open()
	return true


## Android's back.
func back() -> bool:
	if _look >= 0:
		_look = -1
	else:
		_use(Chest.LEAVE)
	return true


## What is in it, in the order it is shown.
func things() -> Array[String]:
	return _chest.things if _chest != null else ([] as Array[String])


## Opens the closer look at a thing.
func look_at_thing(number: int) -> void:
	_look = number


## Where something is on the screen: a button, a thing ("thing:" and its number), or the lines of the closer look ("details").
func area_of(id: String) -> Rect2:
	return _details_area if id == "details" and _look >= 0 else super.area_of(id)


func handle(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_J):
		_choose("take" if _look >= 0 else "all")
		return
	super.handle(event)


func _use(choice: int) -> void:
	if _chest == null:
		return
	choosing.call(choice)
	_chest.use(_world, choice)


func _choose(id: String) -> void:
	if id.begins_with("thing:"):
		_look = int(id.trim_prefix("thing:"))
		return
	match id:
		"all":
			_use(Chest.ALL)
		"take":
			var taken := _look
			_look = -1
			_use(taken)
		"next", "before":
			_look = posmod(_look + (1 if id == "next" else -1), things().size())
		"close", "outside":
			if _look >= 0:
				_look = -1
			elif id == "close":
				_use(Chest.LEAVE)


func _draw() -> void:
	if not open or _chest == null:
		return
	_rects.clear()
	if _look >= things().size():
		# Somebody else took it (a recorded run).
		_look = -1
	if _look >= 0:
		_draw_look(things()[_look])
	else:
		_draw_all()


func _draw_all() -> void:
	var u := _unit
	var all := things()
	var rows := ceili(float(all.size()) / IN_ROW)
	var card := _card("", Vector2(CARD_W, HEAD + rows * ROW + BUTTON + 10.0), not _chest.must_empty)
	var x := card.position.x + EDGE_W * u
	if picture != null:
		draw_texture_rect(picture, Rect2(Vector2(x, card.position.y + 8.0 * u).floor(), picture.get_size() * u), false)
		x += (picture.get_width() + 7.0) * u
	_text("Old chest", Vector2(x, card.position.y + 11.0 * u), u, c_gold)
	_text("%d thing%s inside" % [all.size(), "" if all.size() == 1 else "s"], Vector2(x, card.position.y + 23.0 * u), u, c_muted)
	for i: int in all.size():
		var row := i / IN_ROW
		var in_row := mini(IN_ROW, all.size() - row * IN_ROW)
		var middle := card.position.x + card.size.x * (0.5 + (i % IN_ROW - (in_row - 1) / 2.0) / IN_ROW)
		var r := Rect2(Vector2(middle - TILE / 2.0 * u, card.position.y + (HEAD + row * ROW) * u).floor(), Vector2.ONE * TILE * u)
		draw_rect(r, c_outline)
		draw_rect(r.grow(-u), c_box)
		_picture(all[i], r.grow(-3.0 * u))
		_centered(_name_of(all[i]), r.end.y + 3.0 * u, _read, c_white, middle)
		_rects["thing:%d" % i] = r.grow(2.0 * u)
	var wide := 90.0 * u
	_button("all", "TAKE ALL" if all.size() > 1 else "TAKE", Rect2(roundf(card.get_center().x - wide / 2.0), card.end.y - (BUTTON + 7.0) * u, wide, BUTTON * u), true, c_gold)


func _draw_look(id: String) -> void:
	var u := _unit
	var w := CARD_W - 2.0 * EDGE_W
	var key := _key_def(id)
	var rows: Array[Array] = []
	if key == null:
		rows = _world.gear.details(id)
	elif key.opens != "":
		rows.append(["Opens", ""])
		for line: String in PixelText.wrap(key.opens.format(_chest.words), int((w - PICTURE - 7.0) / (_font.width + 1))):
			rows.append(["", line])
	var size := Vector2(CARD_W, 26.0 + maxf(PICTURE, rows.size() * LINE) + _story_height(_story_lines(id, w).size()) + BUTTON + 14.0)
	var card := _card(_name_of(id), size)
	var at := card.position + Vector2(EDGE_W, 26.0) * u
	_draw_details(id, rows, at, w * u)
	var y := card.end.y - (BUTTON + 7.0) * u
	var arrow := 28.0 * u
	var several := things().size() > 1
	_button("before", "<", Rect2(at.x, y, arrow, BUTTON * u), several, c_box)
	_button("next", ">", Rect2(at.x + w * u - arrow, y, arrow, BUTTON * u), several, c_box)
	_button("take", "TAKE", Rect2(at.x + arrow + 6.0 * u, y, w * u - 2.0 * (arrow + 6.0 * u), BUTTON * u), true, c_gold)
	_rects["card"] = card
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)
