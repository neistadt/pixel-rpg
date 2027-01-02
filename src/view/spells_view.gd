class_name SpellsView
extends MenuScreen
## The screen to put spells in the hero's slots ([Magic]); the game pauses under it. It shows the wheel as the attack
## button has it (David, Jan 2). Touch a slice, then the spell that goes in it.

## The wheel from its middle to its crust, and the room it takes.
const OUT := 52.0
const FAN := Vector2(106.0, 84.0)
const ROW_H := 23.0
const GAP := 16.0
const LIST_W := 170.0

## Spell id -> picture: func(id: String) -> Texture2D.
var icon: Callable = Callable()
var _world: GameWorld
var _inward: float = -1.0
var _picked: int = 0
## The middle of the wheel, as of the last frame.
var _middle: Vector2 = Vector2.ZERO


## [param inward]: which way the middle of the screen is from the attack button (-1 left, 1 right).
func show_for(world: GameWorld, inward: float) -> void:
	_world = world
	_inward = inward
	_picked = 0
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id.begins_with("slot:"):
		_picked = int(id.trim_prefix("slot:"))
	elif not _world.skills.knows_spell(id.trim_prefix("spell:")):
		if play.is_valid():
			play.call("empty")
	elif _world.magic.equip(_world, _picked, id.trim_prefix("spell:")) and play.is_valid():
		play.call("pickup")


func _button_at(pos: Vector2) -> String:
	var slot := MagicLook.slice_at(pos - _middle, OUT * 1.1 * _unit, _usable(), _inward)
	return "slot:%d" % slot if slot >= 0 else super._button_at(pos)


## How many slots the staff or wand they carry has.
func _usable() -> int:
	var with := _world.gear.magic_weapon() if _world.gear != null else _world.weapon
	return with.spell_slots if with != null and with.magic else Magic.SLOTS


func needs() -> Vector2:
	return room_for(_screen.x > _screen.y, _world.magic.book.size())


static func room_for(wide: bool, spells: int) -> Vector2:
	var list := Vector2(LIST_W, ROW_H * spells)
	var body := Vector2(FAN.x + GAP + list.x, maxf(FAN.y, list.y)) if wide else Vector2(maxf(FAN.x, list.x), FAN.y + GAP + list.y)
	return body + Vector2(4.0, 34.0 + 6.0 + BUTTON)


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var m := _world.magic
	var u := _unit
	var wide := _screen.x > _screen.y
	var fan := FAN * u
	var list := Vector2(minf(LIST_W * u, _safe.size.x - 8.0 * u), ROW_H * m.book.size() * u)
	var body := Vector2(fan.x + GAP * u + list.x, maxf(fan.y, list.y)) if wide else Vector2(maxf(fan.x, list.x), fan.y + GAP * u + list.y)
	var total := room_for(wide, m.book.size()).y * u
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total) / 2.0))
	_centered("Spells", y, u * 2.0, c_gold)
	_centered("Touch a slice, then a spell", y + 20.0 * u, u, c_muted)
	y += 34.0 * u
	var left := roundf(_safe.get_center().x - body.x / 2.0)
	var corner := Vector2(left, y + (body.y - fan.y) / 2.0) if wide else Vector2(roundf(_safe.get_center().x - fan.x / 2.0), y)
	# Its middle is a little to the outer side, and half the wheel is the room under it.
	_middle = (corner + Vector2(fan.x * 0.5 - _inward * OUT * 0.07 * u, fan.y - OUT * 0.53 * u)).round()
	_draw_wheel()
	var at := Vector2(left + fan.x + GAP * u, y + (body.y - list.y) / 2.0) if wide else Vector2(roundf(_safe.get_center().x - list.x / 2.0), y + fan.y + GAP * u)
	for i: int in m.book.size():
		_draw_spell(m.book[i], Rect2(at + Vector2(0.0, i * ROW_H * u), Vector2(list.x, (ROW_H - 3.0) * u)))
	var w := 60.0 * u
	_button("done", "DONE", Rect2(roundf(_safe.get_center().x - w / 2.0), y + body.y + 6.0 * u, w, BUTTON * u), true, c_gold)


func _draw_wheel() -> void:
	var u := _unit
	var ids := _world.magic.equipped().slice(0, _usable())
	MagicLook.draw_fan(self, _world.magic, ids, _middle, OUT * u, _inward, _picked, u)
	var ways := Gestures.SpellFlick.ways_for(ids.size(), _inward)
	for i: int in ids.size():
		var at := _middle + ways[i] * OUT * (0.73 if i == _picked else 0.68) * u
		if ids[i] == "":
			_centered("+", at.y - _font.height * u / 2.0, u, c_muted, at.x)
		_draw_icon(ids[i], at, 1.0)


func _draw_spell(d: SpellDef, r: Rect2) -> void:
	var u := _unit
	var here := _world.magic.equipped()[_picked] == d.id
	var known := _world.skills.knows_spell(d.id)
	_rects["spell:" + d.id] = r
	draw_rect(r, c_gold if here else c_outline)
	draw_rect(r.grow(-u), c_box)
	_draw_icon(d.id, r.position + Vector2(12.0 * u, r.size.y / 2.0), 1.0 if known else 0.3)
	_text(d.display_name, r.position + Vector2(25.0, 2.0) * u, u, c_white if known else c_dim)
	_text(d.does if known else "Learn it under Skills", r.position + Vector2(25.0, 13.0) * u, maxf(1.0, floorf(u * 0.6)), c_muted)


func _draw_icon(id: String, at: Vector2, alpha: float) -> void:
	var tex: Texture2D = icon.call(id) if id != "" and icon.is_valid() else null
	if tex != null:
		var size := tex.get_size() * _unit
		draw_texture_rect(tex, Rect2((at - size / 2.0).round(), size), false, Color(1.0, 1.0, 1.0, alpha))
