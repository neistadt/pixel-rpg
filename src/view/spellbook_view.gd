class_name SpellbookView
extends MenuPage
## The tab with the hero's spells (David, Jan 2): the wheel as the attack button has it, the spell book with every spell they
## know, and the scrolls found, which teach more ([Scrolls]). Touch a slice, then the spell that goes in it. A tap on a scroll
## opens a closer look. What the hero can't cast and has no scroll of isn't shown.

const ICON := "sprites/spells/%s.json"
## The wheel from its middle to its crust, upright and sideways, and the room it takes of that.
const OUT := 66.0
const OUT_WIDE := 54.0
const FAN := Vector2(2.02, 1.6)
## What is in the slice picked, under the wheel.
const DETAIL := 26.0
const HEAD := 12.0
const GAP := 3.0
## Spells side by side, and how high a row of them and a scroll are, upright and sideways.
const ACROSS := 4
const ACROSS_WIDE := 5
const SPELL_H := 37.0
const SPELL_H_WIDE := 34.0
const SCROLL_H := 26.0
const SCROLL_H_WIDE := 22.0
const TILE := 26.0
const TILE_WIDE := 24.0
const LEARN_W := 40.0
const CARD := Vector2(172.0, 142.0)

## Which way the middle of the screen is from the attack button (-1 left, 1 right).
var inward: float = -1.0
var c_met := Color.html("#73d06a")
var c_missing := Color.html("#ef6a5a")
## The slice that is picked, and the scroll looked at ("" = none).
var _slot: int = 0
var _look: String = ""
## The middle of the wheel, as of the last frame, and how far it reaches.
var _middle: Vector2 = Vector2.ZERO
var _out: float = 0.0


func begin(world: GameWorld) -> void:
	super.begin(world)
	_slot = 0
	_look = ""


func back() -> bool:
	var had := _look != ""
	_look = ""
	return had


func is_covered() -> bool:
	return _look != ""


## From the first staff, wand or scroll on.
func is_there() -> bool:
	return _world != null and (_world.gear != null and _world.gear.has_magic() or not _scrolls().found.is_empty() or not _scrolls().learned.is_empty())


## Scrolls that can be learned.
func points() -> int:
	return _scrolls().ready(_world)


func _scrolls() -> Scrolls:
	return _world.magic.scrolls


## How many slots the staff or wand has that the hero carries.
func _slots() -> int:
	var with := _world.gear.magic_weapon() if _world.gear != null else null
	return with.spell_slots if with != null else Magic.SLOTS


func _known() -> Array[SpellDef]:
	return _world.magic.book.filter(func(d: SpellDef) -> bool: return _world.magic.knows(_world.skills, d.id))


func _button_at(pos: Vector2) -> String:
	var slot := MagicLook.slice_at(pos - _middle, _out * 1.1, _slots(), inward) if _look == "" else -1
	return "slot:%d" % slot if slot >= 0 else super._button_at(pos)


func _choose(id: String) -> void:
	super._choose(id)
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"slot":
			_slot = int(what)
		"spell":
			_sound("pickup" if _world.magic.equip(_world, _slot, what) else "empty")
		"scroll":
			_look = what
		"learn":
			if _scrolls().learn(_world, what):
				_look = ""
				_sound("charge")
		"close", "outside":
			_look = ""


## What it takes at least, for so many spells known and scrolls found.
static func room_for(wide: bool, spells: int, scrolls: int) -> Vector2:
	var rows := ceili(float(spells) / (ACROSS_WIDE if wide else ACROSS))
	var list := HEAD + rows * (SPELL_H_WIDE if wide else SPELL_H) + (GAP + HEAD + scrolls * (SCROLL_H_WIDE if wide else SCROLL_H) if scrolls > 0 else 0.0)
	if wide:
		return Vector2(OUT_WIDE * FAN.x + 10.0 + 200.0, maxf(OUT_WIDE * FAN.y + DETAIL, list))
	return Vector2(172.0, OUT * FAN.y + DETAIL + list)


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	var wide := _is_wide()
	_slot = mini(_slot, _slots() - 1)
	var known := _known()
	var need := room_for(wide, known.size(), _scrolls().found.size())
	var out := OUT_WIDE if wide else OUT
	var fan := FAN * out
	var x := 0.0
	var y := maxf(0.0, (_size.y - need.y) / 2.0)
	if wide:
		_draw_wheel(Vector2(0.0, maxf(0.0, (_size.y - fan.y - DETAIL) / 2.0)), out)
		x = fan.x + 10.0
	else:
		_draw_wheel(Vector2((_size.x - fan.x) / 2.0, y), out)
		y += fan.y + DETAIL
	y = _draw_book(known, x, y, _size.x - x)
	if not _scrolls().found.is_empty():
		_draw_scrolls(x, y + GAP, _size.x - x)
	if _look != "":
		_draw_look()


## The wheel with its top left corner at [param at], and under it what is in the slice picked.
func _draw_wheel(at: Vector2, out: float) -> void:
	var ids := _world.magic.equipped().slice(0, _slots())
	# Its middle is a little to the outer side, and a third of it is under that.
	var middle := at + Vector2((FAN.x * 0.5 - inward * 0.07) * out, 1.06 * out)
	_middle = _at(middle.x, middle.y)
	_out = out * _unit
	MagicLook.draw_fan(self, _world.magic, ids, _middle, _out, inward, _slot, _unit)
	var ways := Gestures.SpellFlick.ways_for(ids.size(), inward)
	for i: int in ids.size():
		var to := middle + ways[i] * out * (0.73 if i == _slot else 0.68)
		if ids[i] == "":
			_line("+", to.x, to.y - 4.0, _unit, c_muted)
		else:
			_picture(ICON % ids[i], to, 1.0)
	var d := _world.magic.find(ids[_slot])
	var x := at.x + FAN.x * 0.5 * out
	var y := at.y + FAN.y * out + 1.0
	_line(d.display_name if d != null else "Empty", x, y, _unit, c_gold)
	var video := _video_of(d.id) if d != null else null
	if video != null:
		# Under the last slice, where the wheel leaves room.
		_push_icon("video:" + video.id, PLAY, Rect2(x - inward * (FAN.x * 0.5 * out - 11.0) - 11.0, y - BUTTON - 3.0, 22.0, BUTTON))
	_line(d.does if d != null else "Tap a spell to put it here", x, y + 11.0, _read, c_muted)


## Every spell the hero knows; those on the wheel have a gold corner. Returns where it ends.
func _draw_book(known: Array[SpellDef], x: float, y: float, w: float) -> float:
	var wide := _is_wide()
	var across := ACROSS_WIDE if wide else ACROSS
	var tile := TILE_WIDE if wide else TILE
	var row_h := SPELL_H_WIDE if wide else SPELL_H
	var cell := w / across
	var on_wheel := _world.magic.equipped().slice(0, _slots())
	_text("Spell book", _at(x, y + 1.0), _unit, c_muted)
	y += HEAD
	for i: int in known.size():
		var d := known[i]
		var r := Rect2(x + (i % across) * cell + (cell - tile) / 2.0, y + (i / across) * row_h, tile, tile)
		var here: bool = on_wheel[_slot] == d.id
		_framed(r, c_gold if here else c_outline, c_box)
		_picture(ICON % d.id, r.get_center(), 1.0)
		if on_wheel.has(d.id):
			_box(r.end.x - 6.0, r.position.y + 2.0, 4.0, 4.0, c_gold)
		_line(d.display_name, r.get_center().x, r.end.y + 1.0, _read, c_white if here else c_muted)
		_rects["spell:" + d.id] = Rect2(_at(x + (i % across) * cell, r.position.y - 1.0), Vector2(cell, row_h) * _unit)
	return y + ceilf(float(known.size()) / across) * row_h


## The scrolls found: what each asks for, and LEARN where the hero has it all.
func _draw_scrolls(x: float, y: float, w: float) -> void:
	var tall := SCROLL_H_WIDE if _is_wide() else SCROLL_H
	_text("Scrolls", _at(x, y + 1.0), _unit, c_muted)
	y += HEAD
	for id: String in _scrolls().found:
		var d := _world.magic.find(id)
		_framed(Rect2(x, y, w, tall - 2.0), c_outline, DARK)
		_picture(ICON % ("scroll_" + id), Vector2(x + 13.0, y + tall / 2.0 - 1.0), 1.0)
		_text(d.display_name, _at(x + 27.0, y + 2.0), _unit, c_white)
		var left := x + 27.0
		for need: Scrolls.Need in _scrolls().needs(_world, d):
			_text(need.text, _at(left, y + tall - 11.0), _read, c_met if need.met else c_missing)
			left += PixelText.width(_font, need.text) * _read / _unit + 7.0
		if _scrolls().can_learn(_world, id):
			_push("learn:" + id, "LEARN", Rect2(x + w - LEARN_W - 2.0, y + 2.0, LEARN_W, tall - 6.0), true, c_gold)
		_rects["scroll:" + id] = Rect2(_at(x, y), Vector2(w, tall) * _unit)
		y += tall


## The closer look at a scroll.
func _draw_look() -> void:
	var d := _world.magic.find(_look)
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_outline, 0.75))
	var at := ((_size - CARD) / 2.0).floor()
	_framed(Rect2(at, CARD), c_muted, Color(c_back, 1.0))
	_text("Scroll of " + d.display_name, _at(at.x + 8.0, at.y + 9.0), _unit, c_gold)
	_push("close", "X", Rect2(at.x + CARD.x - 22.0, at.y + 5.0, 16.0, 16.0), true, c_box)
	_framed(Rect2(at.x + 8.0, at.y + 26.0, 60.0, 60.0), c_outline, c_box)
	var tex: Texture2D = icon.call(ICON % ("scroll_" + _look))
	if tex != null:
		var size := tex.get_size() * 3.0 * _unit
		draw_texture_rect(tex, Rect2((_at(at.x + 38.0, at.y + 56.0) - size / 2.0).round(), size), false)
	var x := at.x + 75.0
	var y := at.y + 27.0
	for line: String in PixelText.wrap(d.does, int((CARD.x - 81.0) / (_font.width + 1))):
		_text(line, _at(x, y), _unit, c_white)
		y += 10.0
	y += 5.0
	_text("To learn it:", _at(x, y), _unit, c_muted)
	for need: Scrolls.Need in _scrolls().needs(_world, d):
		y += 10.0
		_text(need.text, _at(x, y), _unit, c_met if need.met else c_missing)
	_push("learn:" + _look, "LEARN", Rect2(at.x + (CARD.x - 78.0) / 2.0, at.y + CARD.y - 27.0, 78.0, BUTTON), _scrolls().can_learn(_world, _look), c_gold)
	var video := _video_of(_look)
	if video != null:
		_push_icon("video:" + video.id, PLAY, Rect2(at.x + CARD.x - 30.0, at.y + CARD.y - 27.0, 22.0, BUTTON))
	_rects["card"] = Rect2(_at(at.x, at.y), CARD * _unit)
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)


func _picture(path: String, middle: Vector2, alpha: float) -> void:
	var tex: Texture2D = icon.call(path)
	if tex != null:
		var size := tex.get_size() * _unit
		draw_texture_rect(tex, Rect2((_at(middle.x, middle.y) - size / 2.0).round(), size), false, Color(1.0, 1.0, 1.0, alpha))


## A line around [param x].
func _line(line: String, x: float, y: float, size: float, color: Color) -> void:
	_centered(line, _at(x, y).y, size, color, _at(x, y).x)
