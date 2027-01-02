class_name SpellsView
extends MenuScreen
## The screen to put spells in the hero's slots ([Magic]); the game pauses under it. The slots lie as the wheel on the
## attack button has them. Touch a slot, then the spell that goes in it.

const SLOT := 30.0
## From the button in the middle to the slots around it, and the room they take all together.
const OUT := 44.0
const FAN := Vector2(106.0, 80.0)
const ROW_H := 23.0
const GAP := 16.0
const LIST_W := 170.0

## Spell id -> picture: func(id: String) -> Texture2D.
var icon: Callable = Callable()
var _world: GameWorld
var _inward: float = -1.0
var _picked: int = 0


## [param inward]: which way the middle of the screen is from the attack button (-1 left, 1 right). [param slot]: the one touched.
func show_for(world: GameWorld, inward: float, slot: int = 0) -> void:
	_world = world
	_inward = inward
	_picked = slot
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
	_centered("Touch a slot, then a spell", y + 20.0 * u, u, c_muted)
	y += 34.0 * u
	var left := roundf(_safe.get_center().x - body.x / 2.0)
	var corner := Vector2(left, y + (body.y - fan.y) / 2.0) if wide else Vector2(roundf(_safe.get_center().x - fan.x / 2.0), y)
	# The button is down in the fan, nearer to its outer side.
	_draw_slots((corner + Vector2(fan.x * 0.5 - _inward * 6.5 * u, fan.y - (SLOT * 0.5 + 6.0) * u)).round())
	var at := Vector2(left + fan.x + GAP * u, y + (body.y - list.y) / 2.0) if wide else Vector2(roundf(_safe.get_center().x - list.x / 2.0), y + fan.y + GAP * u)
	for i: int in m.book.size():
		_draw_spell(m.book[i], Rect2(at + Vector2(0.0, i * ROW_H * u), Vector2(list.x, (ROW_H - 3.0) * u)))
	var w := 60.0 * u
	_button("done", "DONE", Rect2(roundf(_safe.get_center().x - w / 2.0), y + body.y + 6.0 * u, w, BUTTON * u), true, c_gold)


func _draw_slots(middle: Vector2) -> void:
	var u := _unit
	var ids := _world.magic.equipped()
	var with := _world.gear.magic_weapon() if _world.gear != null else _world.weapon
	var usable := with.spell_slots if with != null and with.magic else Magic.SLOTS
	# Only what the staff or wand they carry has, where its wheel has them.
	var ways := Gestures.SpellFlick.ways_for(usable, _inward)
	for i: int in usable:
		var r := Rect2(middle + ways[i] * OUT * u - Vector2.ONE * (SLOT / 2.0 - 1.0) * u, Vector2.ONE * (SLOT - 2.0) * u)
		_rects["slot:%d" % i] = r
		draw_rect(r, c_gold if i == _picked else c_outline)
		draw_rect(r.grow(-u * (2.0 if i == _picked else 1.0)), c_box)
		_draw_icon(ids[i], r.get_center(), 1.0)
		_text(str(i + 1), r.position + Vector2(3.0, 2.0) * u, maxf(1.0, floorf(u * 0.6)), c_muted)
	var held := "STAFF" if usable == Magic.SLOTS else "WAND"
	_centered(held, middle.y - _font.height * u * 0.5, maxf(1.0, floorf(u * 0.6)), c_muted, middle.x)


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
