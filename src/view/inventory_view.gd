class_name InventoryView
extends MenuScreen
## The inventory, opened from the player's own menu (David, Dec 24): what the hero wears around their
## picture, what else they found in the bag, and one button to equip or unequip what is picked.

const TILE := 26.0
const PITCH := 29.0
const BAG_ROWS := 2
## A worn item's square with its name under it, and the room for the longest name.
const PLACE_H := 35.0
const PLACE_W := 34.0
const HERO_SCALE := 3.0
## Where the places are drawn around the hero, row by row; "" = the hero's room.
const UPRIGHT: Array[Array] = [["Helmet", "", "", "", "Amulet"], ["Coat", "", "", "", "Shirt"], ["Gloves", "", "", "", "Belt"],
	["Leggings", "", "", "", "Boots"], ["Weapon", "Shield", "", "Bow", "Quiver"]]
const SIDEWAYS: Array[Array] = [["Weapon", "Helmet", "", "", "Amulet", "Shield"], ["Bow", "Coat", "", "", "Shirt", "Belt"],
	["Quiver", "Gloves", "", "", "Leggings", "Boots"]]

## The picture of an item: func(id: String) -> Texture2D.
var icon: Callable = Callable()
## The hero as they look now: func() -> Texture2D.
var hero: Callable = Callable()

var _world: GameWorld
## The item picked.
var _picked: String = ""
## Which part of a bag too full for the screen is shown.
var _page: int = 0


## Starts with what was found last.
func show_for(world: GameWorld) -> void:
	_world = world
	var items := world.gear.items()
	_page = 0
	_picked = items.back() if not items.is_empty() else ""
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id == "wear":
		var on := not _world.gear.is_worn(_picked)
		if _world.gear.wear(_world, _picked, on) and play.is_valid():
			play.call("pickup" if on else "empty")
	elif id == "more":
		_page += 1
	elif id.begins_with("item:"):
		_picked = id.trim_prefix("item:")


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var u := _unit
	var bag := _world.gear.bag()
	var wide := _screen.x > _screen.y
	var places := SIDEWAYS if wide else UPRIGHT
	var columns := 5 if wide else 6
	var worn := Vector2(places[0].size() * PLACE_W, places.size() * PLACE_H) * u
	var bag_w := (columns * PITCH - (PITCH - TILE)) * u
	var details_h := (30.0 + BUTTON) * u
	var head_h := 32.0 * u
	# As many rows as it takes, if the screen has room for them; what doesn't fit is behind "...".
	var room := _safe.size.y - head_h - details_h - 12.0 * u - (0.0 if wide else worn.y)
	var rows := clampi(ceili(float(bag.size()) / columns), BAG_ROWS, maxi(BAG_ROWS, floori(room / (PITCH * u))))
	if room < BAG_ROWS * PITCH * u:
		rows = 1
	var pages := pages_of(bag.size(), rows * columns)
	_page = posmod(_page, pages)
	if pages > 1:
		bag = bag.slice(_page * (rows * columns - 1), (_page + 1) * (rows * columns - 1))
	var bag_h := (12.0 + rows * PITCH) * u
	var total := head_h + (maxf(worn.y, bag_h + details_h) if wide else worn.y + bag_h + details_h)
	var middle := _safe.get_center().x
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total) / 2.0))
	_centered("Inventory", y, u * 2.0, c_gold)
	_centered("Health %d/%d  Defense %d" % [_world.player.hp, _world.player.max_hp, roundi(_world.defense())], y + 19.0 * u, u, c_muted)
	y += head_h
	if wide:
		var gap := 10.0 * u
		var left := roundf(middle - (worn.x + gap + bag_w) / 2.0)
		_draw_worn(places, Vector2(left, y))
		left += worn.x + gap
		_draw_bag(bag, rows, columns, pages > 1, Vector2(left, y))
		_draw_details(Vector2(left, y + bag_h), bag_w)
	else:
		_draw_worn(places, Vector2(roundf(middle - worn.x / 2.0), y))
		var left := roundf(middle - bag_w / 2.0)
		_draw_bag(bag, rows, columns, pages > 1, Vector2(left, y + worn.y))
		_draw_details(Vector2(left, y + worn.y + bag_h), bag_w)


## How many pages [param count] things take with [param tiles] squares, one of them for "..." if there are several.
static func pages_of(count: int, tiles: int) -> int:
	return 1 if count <= tiles else ceili(float(count) / (tiles - 1))


func _draw_worn(places: Array[Array], at: Vector2) -> void:
	var u := _unit
	var room := Vector2(places[0].size() * PLACE_W, mini(places.size(), 4) * PLACE_H) * u
	var tex: Texture2D = hero.call()
	if tex != null:
		var size := tex.get_size() * HERO_SCALE * u
		draw_texture_rect(tex, Rect2((at + (room - size) / 2.0).floor(), size), false)
	for row: int in places.size():
		for column: int in places[row].size():
			var place := str(places[row][column])
			if place == "":
				continue
			var r := Rect2((at + Vector2(column * PLACE_W + (PLACE_W - TILE) / 2.0, row * PLACE_H) * u).floor(), Vector2.ONE * TILE * u)
			var id := _world.gear.worn(place)
			_tile(id, r)
			_small(place, r.position.y + (TILE + 1.0) * u, r.get_center().x, c_muted if id != "" else c_dim)


func _draw_bag(bag: Array[String], rows: int, columns: int, more: bool, at: Vector2) -> void:
	var u := _unit
	_text("Bag", at + Vector2(0.0, 1.0) * u, u, c_muted)
	var kg := "Carrying %.1f kg" % _world.carried_weight()
	_text(kg, at + Vector2(columns * PITCH - (PITCH - TILE) - PixelText.width(_font, kg), 1.0) * u, u, c_muted)
	for i: int in rows * columns:
		var tile := at + Vector2(i % columns * PITCH, 12.0 + i / columns * PITCH) * u
		var r := Rect2(tile, Vector2.ONE * TILE * u)
		if more and i == rows * columns - 1:
			_button("more", "...", r, true, c_box)
		else:
			_tile(bag[i] if i < bag.size() else "", r)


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
