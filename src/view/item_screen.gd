class_name ItemScreen
extends MenuPage
## What screens with items on them share ([InventoryView], [ChestView]): their pictures, and the closer look at one with
## what it does and what can be told about it.

## The closer look: the zoomed picture, and the height of one line about the item. It grows with the lines.
const PICTURE := 66.0
const LINE := 11.0
## Around the closer look, and between what it does and what is told.
const EDGE_W := 8.0
const STORY_GAP := 5.0

## The picture of an item: func(id: String) -> Texture2D.
var item_icon: Callable = Callable()
## What the keys are, and their pictures: func(def: KeyDef) -> Texture2D (null = the ring).
var key_defs: Array[KeyDef] = []
var key_icon: Callable = Callable()

## Where the lines about it are.
var _details_area: Rect2 = Rect2()


func _key_def(id: String) -> KeyDef:
	for k: KeyDef in key_defs:
		if k.id == id:
			return k
	return null


func _name_of(id: String) -> String:
	var key := _key_def(id)
	var def := _world.gear.item(id)
	return key.display_name if key != null else str(def.get("display_name")) if def != null else id


## An item as large as fits in [param r].
func _picture(id: String, r: Rect2) -> void:
	var key := _key_def(id)
	var tex: Texture2D = key_icon.call(key) if key != null else item_icon.call(id)
	if tex == null:
		return
	var size := tex.get_size() * maxf(1.0, floorf(minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())))
	draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false)


func _small_text(line: String, at: Vector2, color: Color) -> void:
	_text(line, at, _read, color)


## A card in the middle of the screen over the rest, with a title and X. [param size] in art pixels. Returns where it is.
func _card(title: String, size: Vector2, can_close: bool = true) -> Rect2:
	var u := _unit
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_outline, 0.75))
	var card := Rect2((_safe.get_center() - size * u / 2.0).floor(), size * u)
	draw_rect(card, c_muted)
	draw_rect(card.grow(-u), Color(c_back, 1.0))
	_text(title, card.position + Vector2(EDGE_W, 11.0) * u, u, c_gold)
	if can_close:
		_button("close", "X", Rect2(card.end.x - (6.0 + 16.0) * u, card.position.y + 5.0 * u, 16.0 * u, 16.0 * u), true, c_box)
	return card


## What is told about an item, in lines that fit in [param w] art pixels.
func _story_lines(id: String, w: float) -> PackedStringArray:
	var story := _world.gear.story_of(_world, id)
	return PixelText.wrap(story, int((w * _unit / _read + 1.0) / (_font.width + 1))) if story != "" else PackedStringArray()


## How high a story of so many lines is, with the gap over it (art pixels).
func _story_height(lines: int) -> float:
	return STORY_GAP + lines * _story_line() if lines > 0 else 0.0


func _story_line() -> float:
	return (_font.height + 3.0) * _read / _unit


## The zoomed picture with the lines about the item beside it, and what is told about it below. Returns the height (art pixels).
func _draw_details(id: String, rows: Array[Array], at: Vector2, w: float) -> void:
	var u := _unit
	var picture := Rect2(at, Vector2.ONE * PICTURE * u)
	draw_rect(picture, c_outline)
	draw_rect(picture.grow(-u), c_box)
	_picture(id, picture.grow(-4.0 * u))
	var x := picture.end.x + 7.0 * u
	var y := picture.position.y + u
	for row: Array in rows:
		_text(str(row[0]), Vector2(x, y), u, c_muted)
		var value := str(row[1])
		_text(value, Vector2(at.x + w - PixelText.width(_font, value) * u, y), u, c_white)
		y += LINE * u
	_details_area = Rect2(x, picture.position.y, at.x + w - x, y - picture.position.y).grow(u)
	y = maxf(picture.end.y, y) + STORY_GAP * u
	for line: String in _story_lines(id, w / u):
		_small_text(line, Vector2(at.x, y), c_gold.lerp(c_white, 0.55))
		y += _story_line() * u
