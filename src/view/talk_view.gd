class_name TalkView
extends ItemScreen
## What a neighbor says, or a signpost, in a box at the bottom of the screen while the world stands
## still ([Quest.Talk]). A tap shows the rest of what is being said, then goes on: a page too long for
## the box comes in parts. After the last one the hero's answers are buttons. What the hero gets, or is promised, is shown as
## pictures under the words, and a tap on one opens the closer look (David, Jan 2).

const PAD := 7.0
const WIDE := 330.0
const FACE := 48.0
const ROW := 10.0
const ANSWER := 17.0
## How much of the screen's height the box may take, without the answers.
const SHARE := 0.4
const LEAST_LINES := 3
## The pictures of what the hero gets, and the room for them.
const GIFT := 32.0
const GIFTS := 40.0
const CARD_W := 178.0
## Letters a second.
const PACE := 70.0
const WAYS: Array[String] = ["East", "North east", "North", "North west", "West", "South west", "South", "South east"]

var c_paper := Color.html("#2a2f45")
var _talk: Quest.Talk = null
var _page: int = -1
## The page in as many parts as the box needs, and which one is there.
var _parts: Array[PackedStringArray] = []
var _part: int = 0
## Told before a tap goes on or answers: func(number: int), 0 when it only goes on.
var answering: Callable = func(_number: int) -> void: pass
var _age: float = 0.0
## The head of whoever speaks.
var _face: Texture2D = null
## What the sign points along (world, y up).
var way: Vector2 = Vector2.ZERO
## The gift looked at closely ("" = none).
var _look: String = ""
## Letters shown so far.
var _shown: int = 0
## Where the box begins (screen y): the game shows the two of them above it.
var top: float = INF


func _init(font: PixelAssets.PixelFont) -> void:
	super(font)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Each frame: opens and closes with the talk in the rules.
## [param face]: the head of whoever speaks.
func follow(world: GameWorld, face: Texture2D, dt: float) -> void:
	_world = world
	var talk := world.mission.talk
	if talk == null:
		if open:
			close()
			_talk = null
		return
	if talk != _talk or talk.page != _page:
		_talk = talk
		_page = talk.page
		_part = 0
		_parts.clear()
		_look = ""
		_age = 0.0
		_face = face
		way = Vector2(world.map.home.yard_area().get_center() - world.map.home.post) if world.map.home != null else Vector2.ZERO
		_open()
	_age += dt
	_shown = int(_age * PACE)


## All of the part that is there.
func _is_read() -> bool:
	if _talk == null or _parts.is_empty():
		return false
	return _shown >= "\n".join(_parts[_part]).length()


func _is_whole() -> bool:
	return _is_read() and _part == _parts.size() - 1


## [param lines] in parts of at most [param room], about equally long.
static func parts_of(lines: PackedStringArray, room: int) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var count := maxi(1, ceili(float(lines.size()) / room))
	var each := ceili(float(lines.size()) / count)
	for i: int in count:
		out.append(lines.slice(i * each, (i + 1) * each))
	return out


## A name in lines of at most [param chars]; what follows a comma goes below it.
static func title_lines(title: String, chars: int) -> PackedStringArray:
	if title.length() <= chars:
		return PackedStringArray([title])
	var out := PackedStringArray()
	var comma := title.find(", ")
	if comma > 0:
		out.append_array(PixelText.wrap(title.left(comma + 1), chars))
	out.append_array(PixelText.wrap(title.substr(comma + 2) if comma > 0 else title, chars))
	return out


## The page is there at once (screenshots, and a tap).
func hurry() -> void:
	_age = 1000.0
	_shown = 100000


func handle(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null:
		if _look != "":
			_look = "" if key.pressed else _look
		elif key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_J):
			_go_on()
		elif key.pressed and key.keycode >= KEY_1 and key.keycode <= KEY_4 and _is_whole():
			_answer(key.keycode - KEY_1)
		return
	super.handle(event)


func _choose(id: String) -> void:
	if id.begins_with("gift:"):
		_look = id.trim_prefix("gift:")
		_world.note("gift", "looked " + _look)
	elif id in ["close", "outside"]:
		_look = ""
	elif id == "on":
		_go_on()
	elif id.begins_with("say:"):
		_answer(int(id.trim_prefix("say:")))


## Android's back: closes the closer look.
func back() -> bool:
	var was := _look != ""
	_look = ""
	return was


func _go_on() -> void:
	if not _is_read():
		hurry()
	elif not _is_whole():
		_part += 1
		_age = 0.0
		_shown = 0
	else:
		answering.call(0)
		_world.mission.next(_world)


func _answer(number: int) -> void:
	answering.call(number)
	_world.mission.choose(_world, number)


func _draw() -> void:
	if not open or _talk == null:
		return
	_rects.clear()
	_draw_talk()
	if _look != "":
		_rects.clear()
		_draw_look()


func _draw_look() -> void:
	var u := _unit
	var w := CARD_W - 2.0 * EDGE_W
	var rows := _world.gear.details(_look)
	var card := _card(_name_of(_look), Vector2(CARD_W, 26.0 + maxf(PICTURE, rows.size() * LINE) + _story_height(_story_lines(_look, w).size()) + BUTTON + 14.0))
	_draw_details(_look, rows, card.position + Vector2(EDGE_W, 26.0) * u, w * u)
	_button("close", "BACK", Rect2(roundf(card.get_center().x - 40.0 * u), card.end.y - (BUTTON + 7.0) * u, 80.0 * u, BUTTON * u), true, c_box)
	_rects["card"] = card
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)


## The gifts side by side, from [param at] on (the left edge of the box); [param x]: where the words begin, [param end]: where they end.
func _draw_gifts(at: Vector2, x: float, end: float) -> void:
	var u := _unit
	_text("Reward" if _talk.is_promise else "You get", at + Vector2(0.0, (GIFT - _font.height) / 2.0) * u, u, c_muted)
	for id: String in _talk.gifts:
		var r := Rect2(Vector2(x, at.y).floor(), Vector2.ONE * GIFT * u)
		var is_xp := id.begins_with("xp ")
		draw_rect(r, c_outline if is_xp else c_gold)
		draw_rect(r.grow(-u), c_box)
		if is_xp:
			_centered(id.trim_prefix("xp "), r.position.y + 7.0 * u, u, c_white, r.get_center().x)
			_centered("XP", r.position.y + 17.0 * u, u, c_gold, r.get_center().x)
		else:
			_picture(id, r.grow(-2.0 * u))
			_rects["gift:" + id] = r.grow(2.0 * u)
		x = r.end.x + 5.0 * u
		if _talk.gifts.size() == 1 and not is_xp:
			# Room for its name, which can be tapped too.
			var lines := PixelText.wrap(_name_of(id), int((end - x) / u / (_font.width + 1)))
			for i: int in lines.size():
				_text(lines[i], Vector2(x, r.get_center().y + (i * ROW - lines.size() * ROW / 2.0 + 1.0) * u), u, c_white)
			_rects["gift:" + id] = Rect2(r.position, Vector2(end - r.position.x, r.size.y)).grow(2.0 * u)


func _draw_talk() -> void:
	var u := _unit
	var is_sign := _talk.who == "sign"
	var w := minf(WIDE * u, _safe.size.x - 8.0 * u)
	var chars := int((w / u - PAD * 3.0 - FACE) / (_font.width + 1))
	var called := _talk.title if _talk.title != "" else "Signpost" if is_sign else str(_world.mission.story[_talk.who if _talk.who in ["child", "hunter", "carter"] else "npc"])
	var title := title_lines(called, chars)
	var above := 4.0 + title.size() * ROW
	_parts = parts_of(PixelText.wrap(_talk.text(), chars), maxi(LEAST_LINES, floori((_safe.size.y * SHARE / u - PAD * 2.0 - 8.0 - above) / ROW)))
	_part = mini(_part, _parts.size() - 1)
	var lines := _parts[_part]
	# The answers are there from the last page on, once it has been read; side by side where they fit.
	var answers: Array[PackedStringArray] = []
	var in_row := 2 if _talk.answers.size() > 1 and w / u > 260.0 else 1
	var each := (w - (PAD * 2.0 + 4.0 * (in_row - 1)) * u) / in_row
	var most := int((each / u - 10.0) / (_font.width + 1))
	var rows: Array[float] = []
	for a: String in _talk.answers if _talk.is_last() and _part == _parts.size() - 1 else ([] as Array[String]):
		var wrapped := PixelText.wrap(a, most)
		if answers.size() % in_row == 0:
			rows.append(0.0)
		rows[-1] = maxf(rows[-1], ANSWER + (wrapped.size() - 1) * ROW)
		answers.append(wrapped)
	var high := 0.0
	for r: float in rows:
		high += r + 3.0
	# As high as its longest part, the first.
	var body := maxf(FACE, above + _parts[0].size() * ROW)
	var has_gifts := not _talk.gifts.is_empty() and _talk.page == _talk.gifts_page and _part == _parts.size() - 1
	var text_high := body
	if has_gifts:
		body += GIFTS
	var size := Vector2(w, (PAD * 2.0 + body + (high + 4.0 if high > 0.0 else 8.0)) * u)
	var box := Rect2(Vector2(roundf(_safe.get_center().x - w / 2.0), _safe.end.y - size.y - 4.0 * u).round(), size)
	top = box.position.y
	draw_rect(box, c_outline)
	draw_rect(box.grow(-u), c_gold)
	draw_rect(box.grow(-2.0 * u), Color(c_paper, 1.0))
	var face := Rect2(box.position + Vector2.ONE * PAD * u, Vector2.ONE * FACE * u)
	draw_rect(face, c_outline)
	draw_rect(face.grow(-u), c_dim)
	if is_sign:
		_draw_way(face)
	elif _face != null:
		draw_texture_rect(_face, face.grow(-u), false)
	var at := Vector2(face.end.x + PAD * u, box.position.y + PAD * u)
	for line: String in title:
		_text(line, at, u, c_gold)
		at.y += ROW * u
	at.y += 4.0 * u
	var left := _shown
	for line: String in lines:
		_text(line.left(maxi(0, left)), at, u, c_white)
		left -= line.length() + 1
		at.y += ROW * u
	if has_gifts:
		_draw_gifts(box.position + Vector2(PAD, PAD + text_high + 5.0) * u, face.end.x + PAD * u, box.end.x - PAD * u)
	if not _is_read():
		_rects["on"] = Rect2(Vector2.ZERO, _screen)
		return
	if answers.is_empty():
		# More to come.
		if fmod(_age, 0.8) < 0.5 or _age > 900.0:
			var tip := Vector2(box.end.x - 14.0 * u, box.end.y - 9.0 * u)
			for k: int in 4:
				draw_rect(Rect2(tip + Vector2(k, k) * u, Vector2(8.0 - k * 2.0, 1.0) * u), c_gold)
		_rects["on"] = Rect2(Vector2.ZERO, _screen)
		return
	var y := box.position.y + (PAD + body + 6.0) * u
	for i: int in answers.size():
		var r := Rect2(box.position.x + PAD * u + i % in_row * (each + 4.0 * u), y, each, rows[i / in_row] * u)
		draw_rect(r, c_outline)
		draw_rect(r.grow(-u), c_box)
		for k: int in answers[i].size():
			_text(answers[i][k], r.position + Vector2(6.0, 5.0 + k * ROW) * u, u, c_white)
		_rects["say:%d" % i] = r.grow(u)
		if i % in_row == in_row - 1:
			y += r.size.y + 3.0 * u


## Which way the sign points: an arrow, and the word for it.
func _draw_way(face: Rect2) -> void:
	var u := _unit
	var dir := Vector2(way.x, -way.y).normalized()
	var turn := posmod(roundi(-dir.angle() / (TAU / 8.0)), 8)
	dir = Vector2.from_angle(-turn * TAU / 8.0)
	var mid := face.get_center() - Vector2(0.0, 3.0 * u)
	var side := dir.orthogonal()
	for grown: float in [2.0 * u, 0.0]:
		var c := c_outline if grown > 0.0 else c_gold
		draw_line(mid - dir * (13.0 * u + grown), mid + dir * 4.0 * u, c, 6.0 * u + grown * 2.0)
		draw_colored_polygon(PackedVector2Array([mid + dir * (16.0 * u + grown * 1.4), mid + side * (10.0 * u + grown * 1.6) + dir * (2.0 * u - grown), mid - side * (10.0 * u + grown * 1.6) + dir * (2.0 * u - grown)]), c)
	var words := WAYS[turn].split(" ")
	_centered("-".join(Array(words).map(func(s: String) -> String: return s.left(1))) if words.size() > 1 else words[0], face.end.y - 10.0 * u, u, c_white, face.get_center().x)
