class_name InventoryView
extends MenuScreen
## The inventory, opened from the player's own menu (David, Dec 24): what the hero wears around their
## picture, what else they found in the bag, and one button to equip or unequip what is picked.

const TILE := 26.0
const PITCH := 29.0
const BAG_COLUMNS := 6
const BAG_ROWS := 2
## A worn item's square with its name under it.
const PLACE_H := 36.0
const WORN_W := 168.0
const HERO_SCALE := 3.0
## Where the places are drawn: left and right of the hero, top to bottom.
const LEFT: Array[String] = ["Weapon", "Bow", "Quiver"]
const RIGHT: Array[String] = ["Body", "Shield"]

## The picture of an item: func(id: String) -> Texture2D.
var icon: Callable = Callable()
## The hero as they look now: func() -> Texture2D.
var hero: Callable = Callable()

var _world: GameWorld
## The item picked.
var _picked: String = ""


## Starts with what was found last.
func show_for(world: GameWorld) -> void:
	_world = world
	var items := world.gear.items()
	_picked = items.back() if not items.is_empty() else ""
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id == "wear":
		var on := not _world.gear.is_worn(_picked)
		if _world.gear.wear(_world, _picked, on) and play.is_valid():
			play.call("pickup" if on else "empty")
	elif id.begins_with("item:"):
		_picked = id.trim_prefix("item:")


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var u := _unit
	var bag := _world.gear.bag()
	var rows := maxi(BAG_ROWS, ceili(float(bag.size()) / BAG_COLUMNS))
	var bag_w := (BAG_COLUMNS * PITCH - (PITCH - TILE)) * u
	var worn_h := PLACE_H * 3.0 * u
	var bag_h := (12.0 + rows * PITCH) * u
	var details_h := (30.0 + BUTTON) * u
	var head_h := 34.0 * u
	var wide := _screen.x > _screen.y
	var total := head_h + (maxf(worn_h, bag_h + details_h) if wide else worn_h + bag_h + details_h)
	var middle := _safe.get_center().x
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total) / 2.0))
	_centered("Inventory", y, u * 2.0, c_gold)
	_centered("Health %d/%d  Defense %d%%" % [_world.player.hp, _world.player.max_hp, roundi(_world.defense() * 100.0)], y + 20.0 * u, u, c_muted)
	y += head_h
	if wide:
		var gap := 16.0 * u
		var left := roundf(middle - (WORN_W * u + gap + bag_w) / 2.0)
		_draw_worn(Vector2(left, y))
		left += WORN_W * u + gap
		_draw_bag(bag, rows, Vector2(left, y))
		_draw_details(Vector2(left, y + bag_h), bag_w)
	else:
		_draw_worn(Vector2(roundf(middle - WORN_W * u / 2.0), y))
		var left := roundf(middle - bag_w / 2.0)
		_draw_bag(bag, rows, Vector2(left, y + worn_h))
		_draw_details(Vector2(left, y + worn_h + bag_h), bag_w)


func _draw_worn(at: Vector2) -> void:
	var u := _unit
	var tex: Texture2D = hero.call()
	if tex != null:
		var size := tex.get_size() * HERO_SCALE * u
		draw_texture_rect(tex, Rect2((at + Vector2(WORN_W * u - size.x, PLACE_H * 3.0 * u - size.y) / 2.0).floor(), size), false)
	for side: int in 2:
		var places := LEFT if side == 0 else RIGHT
		var x := at.x + (8.0 if side == 0 else WORN_W - 8.0 - TILE) * u
		for i: int in places.size():
			var r := Rect2(x, at.y + i * PLACE_H * u, TILE * u, TILE * u)
			var id := _world.gear.worn(places[i])
			_tile(id, r)
			_small(places[i], r.position.y + (TILE + 1.0) * u, r.get_center().x, c_muted if id != "" else c_dim)


func _draw_bag(bag: Array[String], rows: int, at: Vector2) -> void:
	var u := _unit
	_text("Bag", at + Vector2(0.0, 1.0) * u, u, c_muted)
	var kg := "Carrying %.1f kg" % _world.carried_weight()
	_text(kg, at + Vector2(BAG_COLUMNS * PITCH - (PITCH - TILE) - PixelText.width(_font, kg), 1.0) * u, u, c_muted)
	for i: int in rows * BAG_COLUMNS:
		var tile := at + Vector2(i % BAG_COLUMNS * PITCH, 12.0 + i / BAG_COLUMNS * PITCH) * u
		_tile(bag[i] if i < bag.size() else "", Rect2(tile, Vector2.ONE * TILE * u))


## What is picked, what it does, and the buttons.
func _draw_details(at: Vector2, w: float) -> void:
	var u := _unit
	var gear := _world.gear
	var def := gear.item(_picked)
	if def == null:
		_text("Nothing found yet", at + Vector2(0.0, 4.0) * u, u, c_muted)
	else:
		var each := " each" if def is ArrowDef else ""
		_text(str(def.get("display_name")), at + Vector2(0.0, 2.0) * u, u, c_white)
		var line := gear.does(_picked)
		if gear.is_worn(_picked) and gear.place_of(_picked) == "Shield" and not gear.melee_shield_free():
			line = "No hand free for it"
		_text(line, at + Vector2(0.0, 13.0) * u, _small_scale(), c_gold)
		_text("%.1f kg%s" % [float(def.get("weight")), each], at + Vector2(0.0, 21.0) * u, _small_scale(), c_muted)
	var y := at.y + 30.0 * u
	var done := 50.0 * u
	var wear := w - done - 5.0 * u
	if def != null:
		var on := gear.is_worn(_picked)
		_button("wear", "UNEQUIP" if on else "EQUIP", Rect2(at.x, y, wear, BUTTON * u), true, c_box if on else c_gold)
	_button("done", "DONE", Rect2(at.x + w - done, y, done, BUTTON * u), true, c_box)


## A square with an item in it, to pick it ("" = empty).
func _tile(id: String, r: Rect2) -> void:
	var u := _unit
	draw_rect(r, c_gold if id != "" and id == _picked else c_outline)
	draw_rect(r.grow(-u), c_box if id != "" else Color(c_box, 0.35))
	if id == "":
		return
	_rects["item:" + id] = r.grow(u)
	var tex: Texture2D = icon.call(id)
	if tex != null:
		# Small ones twice as large.
		var size := tex.get_size() * u
		if maxf(size.x, size.y) * 2.0 <= r.size.x:
			size *= 2.0
		draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false)


func _small_scale() -> float:
	return maxf(1.0, floorf(_unit * 0.7))


## Small text around [param x].
func _small(line: String, y: float, x: float, color: Color) -> void:
	var s := _small_scale()
	_text(line, Vector2(roundf(x - PixelText.width(_font, line) * s / 2.0), y), s, color)
