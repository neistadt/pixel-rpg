class_name InventoryView
extends MenuScreen
## The inventory, opened from the player's own menu (David, Dec 24): what the hero wears around their
## picture, and the bag, which scrolls left and right once it is full. A tap on an item opens a closer look at it
## with EQUIP or UNEQUIP and arrows to the other items. Items can also be dragged on, off and around the bag.

const TILE := 26.0
const PITCH := 29.0
## Between what is worn and the bag, side by side, and the title over them.
const GAP := 10.0
const HEAD := 32.0
## The bag's pockets fill column by column, so they keep their places when the phone is turned.
const BAG_ROWS := 2
const COLUMNS_SIDEWAYS := 5
const COLUMNS_UPRIGHT := 6
## A worn item's square with its name under it, and the room for the longest name.
const PLACE_H := 35.0
const PLACE_W := 34.0
const HERO_SCALE := 3.0
## The closer look: its width, the zoomed picture, and the height of one line about the item. It grows with the lines.
const CARD_W := 178.0
const PICTURE := 66.0
const LINE := 11.0
## The two pictures and names over a comparison.
const COMPARED := 58.0
## Keys on one page of the keyring, upright; sideways there is room for one less.
const KEYS_SHOWN := 3
## Where the places are drawn around the hero, row by row; "" = the hero's room.
const UPRIGHT: Array[Array] = [["Helmet", "", "", "", "Amulet"], ["Coat", "", "", "", "Shirt"], ["Gloves", "", "", "", "Belt"],
	["Leggings", "", "", "", "Boots"], ["Weapon 1", "Weapon 2", "", "Shield", "Quiver"]]
const SIDEWAYS: Array[Array] = [["Weapon 1", "Helmet", "", "", "Amulet", "Shield"], ["Weapon 2", "Coat", "", "", "Shirt", "Belt"],
	["Quiver", "Gloves", "", "", "Leggings", "Boots"]]

## The picture of an item: func(id: String) -> Texture2D.
var icon: Callable = Callable()
## The hero as they look now: func() -> Texture2D.
var hero: Callable = Callable()

var c_better := Color.html("#73d06a")
var c_worse := Color.html("#ef6a5a")

## What the keys are, and their pictures: func(def: KeyDef) -> Texture2D (null = the ring).
var key_defs: Array[KeyDef] = []
var key_icon: Callable = Callable()

var _world: GameWorld
## The keyring is open, at which page.
var _keys_open: bool = false
var _keys_page: int = 0
## The item looked at closely ("" = none).
var _look: String = ""
## Held against what is worn in its place; of two weapons against the other one.
var _comparing: bool = false
var _other_one: bool = false
## A third weapon is to be equipped: which of the two makes room?
var _choosing: bool = false
## Where the lines about it are.
var _details_area: Rect2 = Rect2()
var _compare_area: Rect2 = Rect2()
var _touch := BagTouch.new()
## The item under the finger, picked up or not yet.
var _held: String = ""
## Columns the bag is scrolled by, where that is settling, and where it was when the finger came down.
var _scroll: float = 0.0
var _scroll_to: float = 0.0
var _scroll_from: float = 0.0
var _last_tick: int = 0
## Filled while drawing: place -> square, pocket number -> square, and the two areas.
var _place_rects: Dictionary = {}
var _pocket_rects: Dictionary = {}
var _worn_area: Rect2 = Rect2()
var _bag_area: Rect2 = Rect2()


func show_for(world: GameWorld) -> void:
	_world = world
	_look = ""
	_keys_open = false
	_held = ""
	_touch.stop()
	_scroll = 0.0
	_scroll_to = 0.0
	_last_tick = Time.get_ticks_msec()
	_open()


## Android's back: first the closer look, then the inventory.
func back() -> void:
	if _choosing:
		_choosing = false
	elif _look != "":
		_look = ""
	elif _keys_open:
		_keys_open = false
	else:
		close()


## Opens the closer look at an item, or closes it ("").
func look_at_item(id: String) -> void:
	_look = id
	_comparing = false
	_other_one = false
	_choosing = false


## Scrolls the bag to an item.
func reveal(id: String) -> void:
	var pocket := _world.gear.pocketed().find(id)
	if pocket >= 0:
		_scroll = clampf(_scroll, pocket / BAG_ROWS - _columns() + 1.0, float(pocket / BAG_ROWS))
		_scroll_to = _scroll


## Where something is on the screen: a button, the lines of the closer look ("details"), or an item ("item:" and its id).
func area_of(id: String) -> Rect2:
	if id == "compare":
		return _compare_area if _look != "" else Rect2()
	if id == "room":
		return super.area_of("room:" + _world.gear.place_of(_look)) if _choosing else Rect2()
	if id == "details":
		return _details_area if _look != "" else Rect2()
	if id.begins_with("item:"):
		var item := id.trim_prefix("item:")
		if _look != "":
			return Rect2()
		if _world.gear.is_worn(item):
			return _place_rects.get(_world.gear.place_of(item), Rect2())
		return _pocket_rects.get(_world.gear.pocketed().find(item), Rect2())
	return super.area_of(id)


func refresh(screen: Vector2, safe: Rect2, unit: float) -> void:
	super.refresh(screen, safe, unit)
	if not open:
		return
	var now := Time.get_ticks_msec()
	tick(minf(0.1, (now - _last_tick) / 1000.0))
	_last_tick = now


func needs() -> Vector2:
	return room_for(_screen.x > _screen.y)


## What is worn and the bag, side by side or one over the other, with a little room around them.
static func room_for(wide: bool) -> Vector2:
	var places := SIDEWAYS if wide else UPRIGHT
	var worn := Vector2(places[0].size() * PLACE_W, places.size() * PLACE_H)
	var bag := _bag_size(wide)
	var foot := BUTTON + 2.0
	if wide:
		return Vector2(worn.x + GAP + bag.x + 4.0, HEAD + maxf(worn.y, bag.y + foot))
	return Vector2(maxf(worn.x, bag.x) + 4.0, HEAD + worn.y + bag.y + foot)


static func _bag_size(wide: bool) -> Vector2:
	return Vector2((COLUMNS_SIDEWAYS if wide else COLUMNS_UPRIGHT) * PITCH - (PITCH - TILE), 12.0 + BAG_ROWS * PITCH + 5.0)


func tick(dt: float) -> void:
	_touch.tick(dt)
	var most := float(columns_of(_world.gear.pocketed(), _columns()) - _columns())
	match _touch.doing:
		BagTouch.Doing.SCROLLING:
			_scroll = clampf(_scroll_from - (_touch.at.x - _touch.start.x) / (PITCH * _unit), 0.0, most)
			_scroll_to = roundf(_scroll)
		BagTouch.Doing.CARRYING:
			# At the edge of the bag it moves on.
			var edge := TILE * 0.6 * _unit
			if _touch.at.y > _bag_area.position.y and _touch.at.y < _bag_area.end.y:
				var way := int(_touch.at.x > _bag_area.end.x - edge) - int(_touch.at.x < _bag_area.position.x + edge and _touch.at.x > _bag_area.position.x - edge)
				_scroll = clampf(_scroll + way * 4.0 * dt, 0.0, most)
				_scroll_to = roundf(_scroll)
		_:
			_scroll_to = clampf(_scroll_to, 0.0, most)
			_scroll = move_toward(lerpf(_scroll, _scroll_to, minf(1.0, dt * 14.0)), _scroll_to, dt)


func _columns() -> int:
	return COLUMNS_SIDEWAYS if _screen.x > _screen.y else COLUMNS_UPRIGHT


## How many columns the bag has: those on the screen, and more once it is full. There is always a free pocket.
static func columns_of(pockets: Array[String], shown: int) -> int:
	var columns := maxi(shown, ceili(float(pockets.size()) / BAG_ROWS))
	var is_full := pockets.size() == columns * BAG_ROWS and not pockets.has("")
	return columns + int(is_full)


# ------------------------------------------------------------------ touch

func handle(event: InputEvent) -> void:
	if _look == "" and not _keys_open:
		_handle_items(event)
	super.handle(event)


func _handle_items(event: InputEvent) -> void:
	_touch.slop = 8.0 * _unit
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_touch.move(drag.index, drag.position)
		return
	if not event is InputEventScreenTouch:
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		if _touch.doing != BagTouch.Doing.NOTHING:
			return
		_held = _item_at(touch.position)
		_scroll_from = _scroll
		var scrolls := _bag_area.has_point(touch.position) and columns_of(_world.gear.pocketed(), _columns()) > _columns()
		_touch.press(touch.index, touch.position, _held != "", scrolls)
		return
	# Where the finger got to since the last frame counts too.
	var start_x := _touch.start.x
	match _touch.release(touch.index, touch.position, touch.canceled):
		BagTouch.Doing.PRESSING:
			look_at_item(_held)
		BagTouch.Doing.CARRYING:
			_drop(_held, touch.position)
		BagTouch.Doing.SCROLLING:
			_scroll_to = roundf(_scroll_from - (touch.position.x - start_x) / (PITCH * _unit))


## The item under a finger, or "".
func _item_at(pos: Vector2) -> String:
	for place: String in _place_rects:
		if (_place_rects[place] as Rect2).has_point(pos):
			return _world.gear.worn(place)
	var pocket := _pocket_at(pos)
	var pockets := _world.gear.pocketed()
	return pockets[pocket] if pocket >= 0 and pocket < pockets.size() else ""


func _pocket_at(pos: Vector2) -> int:
	for pocket: int in _pocket_rects:
		if (_pocket_rects[pocket] as Rect2).has_point(pos):
			return pocket
	return -1


func _place_at(pos: Vector2) -> String:
	for place: String in _place_rects:
		if (_place_rects[place] as Rect2).has_point(pos):
			return place
	return ""


## Whether the item can go in that place.
func _fits(id: String, place: String) -> bool:
	var kind := _world.gear.kind_of(id)
	return Equipment.WEAPON_PLACES.has(place) if kind == Equipment.WEAPON else place == kind


## A weapon from the bag, and both places are taken.
func _needs_room(id: String) -> bool:
	return _world.gear.kind_of(id) == Equipment.WEAPON and not _world.gear.is_worn(id) and _world.gear.has_two_weapons()


## Lets go of an item: over the hero it is put on, over the bag it goes in that pocket. Elsewhere it stays where it was.
## A weapon goes in the place it is dropped on; over the rest of the hero the player is asked which of the two makes room.
func _drop(id: String, pos: Vector2) -> void:
	var gear := _world.gear
	var was_on := gear.is_worn(id)
	if _worn_area.has_point(pos):
		var place := _place_at(pos)
		var there := _fits(id, place)
		if was_on:
			if there and gear.worn(place) != id:
				gear.trade_places(_world)
				if play.is_valid():
					play.call("pickup")
		elif _needs_room(id) and not there:
			look_at_item(id)
			_choosing = true
		else:
			_wear(id, true, place)
	elif _bag_area.has_point(pos):
		var pocket := _pocket_at(pos)
		if pocket < 0:
			if was_on:
				_wear(id, false)
		elif gear.put_in(_world, id, pocket) and play.is_valid():
			play.call("empty")


func _wear(id: String, on: bool, place: String = "") -> void:
	if _world.gear.wear(_world, id, on, place) and play.is_valid():
		play.call("pickup" if on else "empty")


## What a button does.
func _choose(id: String) -> void:
	if id == "room":
		id = "room:" + _world.gear.place_of(_look)
	if id.begins_with("room:"):
		_wear(_look, true, id.trim_prefix("room:"))
		look_at_item("")
		return
	match id:
		"done":
			close()
		"wear" when _needs_room(_look):
			_choosing = not _choosing
		"wear":
			_wear(_look, not _world.gear.is_worn(_look))
			_look = ""
		"compare":
			# What it replaces by itself, then the other of the two, then back.
			var more := _comparing and not _other_one and _needs_room(_look)
			_comparing = not _comparing or more
			_other_one = more
			if _comparing and not more:
				_world.note("gear", "compare " + _look)
		"next", "before":
			var all := in_order()
			_look = all[posmod(all.find(_look) + (1 if id == "next" else -1), all.size())]
			_other_one = false
		"close", "outside":
			_look = ""
			_keys_open = false
		"keys":
			_keys_open = true
			_keys_page = 0
			_world.note("key", "looked")
		"keys_on":
			_keys_page = (_keys_page + 1) % _key_pages()


## Every item as the arrows go through them: what is worn, then the bag.
func in_order() -> Array[String]:
	var gear := _world.gear
	var out: Array[String] = []
	for place: String in Equipment.PLACES:
		out.append(gear.worn(place))
	out.append_array(gear.pocketed())
	return out.filter(func(id: String) -> bool: return id != "")


## Screenshots: a finger that drags the tunic, or scrolls the bag.
func stage(what: String) -> void:
	var from: Vector2 = (_place_rects["Shirt"] as Rect2).get_center() if what == "drag" else (_pocket_rects[8] as Rect2).get_center()
	var to: Vector2 = (_pocket_rects[3] as Rect2).get_center() if what == "drag" else from - Vector2(PITCH * 2.0 * _unit, 0.0)
	var press := InputEventScreenTouch.new()
	press.position = from
	press.pressed = true
	handle(press)
	var drag := InputEventScreenDrag.new()
	drag.position = to
	handle(drag)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not open:
		return
	_rects.clear()
	_place_rects.clear()
	_pocket_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var u := _unit
	var wide := _screen.x > _screen.y
	var places := SIDEWAYS if wide else UPRIGHT
	var worn := Vector2(places[0].size() * PLACE_W, places.size() * PLACE_H) * u
	var bag := _bag_size(wide) * u
	var head := HEAD * u
	var total := room_for(wide).y * u
	var middle := _safe.get_center().x
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total) / 2.0))
	_centered("Inventory", y, u * 2.0, c_gold)
	_centered("Health %d/%d  Defense %d" % [_world.player.hp, _world.player.max_hp, roundi(_world.defense())], y + 19.0 * u, u, c_muted)
	y += head
	var gap := GAP * u
	var worn_at := Vector2(roundf(middle - (worn.x + gap + bag.x if wide else worn.x) / 2.0), y)
	var bag_at := Vector2(worn_at.x + worn.x + gap, y) if wide else Vector2(roundf(middle - bag.x / 2.0), y + worn.y)
	_worn_area = Rect2(worn_at, worn)
	_bag_area = Rect2(bag_at, bag)
	# The bag first: what scrolls out of it goes under the rest.
	_draw_bag(bag_at, bag.x)
	_draw_worn(places, worn_at)
	# In the gap under the hero, or beside the title.
	var ring := Vector2(roundf(middle - TILE * u / 2.0), worn_at.y + (UPRIGHT.size() - 1) * PLACE_H * u)
	if wide:
		ring = Vector2(bag_at.x + bag.x - TILE * u, bag_at.y - 34.0 * u)
	_draw_ring(Rect2(ring.floor(), Vector2.ONE * TILE * u))
	var done := 50.0 * u
	var foot_y := bag_at.y + bag.y
	_small_text("Tap: closer look", Vector2(bag_at.x, foot_y + 3.0 * u), c_dim)
	_small_text("Drag: put on, move", Vector2(bag_at.x, foot_y + 11.0 * u), c_dim)
	_button("done", "DONE", Rect2(bag_at.x + bag.x - done, foot_y, done, BUTTON * u), true, c_box)
	if _touch.doing == BagTouch.Doing.CARRYING:
		# A little above the finger, to be seen.
		_picture(_held, Rect2(_touch.at - Vector2(TILE, TILE * 1.5) * u, Vector2.ONE * TILE * 2.0 * u))
	if _keys_open:
		_draw_keys()
	elif _look != "":
		_draw_look()


func _draw_worn(places: Array[Array], at: Vector2) -> void:
	var u := _unit
	var room := Vector2(places[0].size() * PLACE_W, mini(places.size(), 4) * PLACE_H) * u
	var tex: Texture2D = hero.call()
	if tex != null:
		var size := tex.get_size() * HERO_SCALE * u
		draw_texture_rect(tex, Rect2((at + (room - size) / 2.0).floor(), size), false)
	var carrying := _touch.doing == BagTouch.Doing.CARRYING
	# The one in hand, if SWAP could make it the other.
	var in_hand := Equipment.WEAPON_PLACES[_world.gear.in_use()] if _world.gear.can_swap() else ""
	for row: int in places.size():
		for column: int in places[row].size():
			var place := str(places[row][column])
			if place == "":
				continue
			var r := Rect2((at + Vector2(column * PLACE_W + (PLACE_W - TILE) / 2.0, row * PLACE_H) * u).floor(), Vector2.ONE * TILE * u)
			var id := _world.gear.worn(place)
			_place_rects[place] = r.grow(u)
			_tile(id, r, 1.0, carrying and _fits(_held, place))
			var s := _small_scale()
			_small_text(place, Vector2(roundf(r.get_center().x - PixelText.width(_font, place) * s / 2.0), r.end.y + u), c_gold if place == in_hand else c_muted if id != "" else c_dim)


## The keyring: how many keys hang on it.
func _draw_ring(r: Rect2) -> void:
	var u := _unit
	var many := _world.keyring.keys.size()
	draw_rect(r, c_outline)
	draw_rect(r.grow(-u), c_box if many > 0 else c_box.lerp(c_back, 0.65))
	var tex: Texture2D = key_icon.call(null)
	if tex != null:
		var size := tex.get_size() * u
		draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false, Color(1.0, 1.0, 1.0, 1.0 if many > 0 else 0.3))
	var s := _small_scale()
	if many > 1:
		var count := str(many)
		_small_text(count, Vector2(r.end.x - PixelText.width(_font, count) * s - 2.0 * u, r.end.y - 7.0 * s - 2.0 * u), c_white)
	_small_text("Keys", Vector2(roundf(r.get_center().x - PixelText.width(_font, "Keys") * s / 2.0), r.end.y + u), c_muted if many > 0 else c_dim)
	_rects["keys"] = r.grow(2.0 * u)


func _keys_shown() -> int:
	return KEYS_SHOWN - int(_screen.x > _screen.y)


func _key_pages() -> int:
	return maxi(1, ceili(float(_world.keyring.keys.size()) / _keys_shown()))


## The keyring opened: every key by name, where it is from and what it opens.
func _draw_keys() -> void:
	var u := _unit
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_outline, 0.75))
	var w := (CARD_W - 16.0) * u
	var text_x := (TILE + 6.0) * u
	var chars := int((w - text_x) / u / (_font.width + 1))
	# The phone may have been turned.
	_keys_page = mini(_keys_page, _key_pages() - 1)
	var shown := _world.keyring.keys.slice(_keys_page * _keys_shown(), (_keys_page + 1) * _keys_shown())
	# The lines of each key: [text, color].
	var blocks: Array[Array] = []
	var tall := 0.0
	for held: Keyring.Held in shown:
		var def := _key_def(held.id)
		if def == null:
			continue
		var lines: Array[Array] = [[def.display_name, c_gold]]
		for line: String in PixelText.wrap("From: " + def.from.format(held.words), chars):
			lines.append([line, c_muted])
		var opens := def.opens.format(held.words) if def.opens != "" else "Nobody knows yet"
		for line: String in PixelText.wrap(("Opened: " if held.used else "Opens: ") + opens, chars):
			lines.append([line, c_dim if held.used else c_white])
		blocks.append([def, lines, held.used])
		tall += maxf(TILE, lines.size() * 10.0) + 7.0
	if blocks.is_empty():
		tall = 24.0
	var pages := _key_pages()
	var size := Vector2(CARD_W, 28.0 + tall + (BUTTON + 6.0 if pages > 1 else 2.0)) * u
	var card := Rect2((_safe.get_center() - size / 2.0).floor(), size)
	draw_rect(card, c_muted)
	draw_rect(card.grow(-u), c_back)
	var at := card.position + Vector2(8.0, 8.0) * u
	_text("Keyring", at + Vector2(0.0, 3.0) * u, u, c_gold)
	_button("close", "X", Rect2(card.end.x - (6.0 + 16.0) * u, card.position.y + 5.0 * u, 16.0 * u, 16.0 * u), true, c_box)
	var y := at.y + 19.0 * u
	if blocks.is_empty():
		_text("No keys yet.", Vector2(at.x, y + 3.0 * u), u, c_muted)
	for block: Array in blocks:
		var r := Rect2(Vector2(at.x, y), Vector2.ONE * TILE * u)
		draw_rect(r, c_outline)
		draw_rect(r.grow(-u), c_box)
		var tex: Texture2D = key_icon.call(block[0])
		if tex != null:
			var icon_size := tex.get_size() * u
			draw_texture_rect(tex, Rect2((r.get_center() - icon_size / 2.0).floor(), icon_size), false, Color(1.0, 1.0, 1.0, 0.5 if bool(block[2]) else 1.0))
		var lines: Array[Array] = block[1]
		for i: int in lines.size():
			_text(str(lines[i][0]), Vector2(at.x + text_x, y + i * 10.0 * u), u, lines[i][1])
		y += (maxf(TILE, lines.size() * 10.0) + 7.0) * u
	if pages > 1:
		_button("keys_on", "%d/%d >" % [_keys_page + 1, pages], Rect2(card.end.x - 58.0 * u, card.end.y - (BUTTON + 6.0) * u, 50.0 * u, BUTTON * u), true, c_box)
	_rects["card"] = card
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)


func _key_def(id: String) -> KeyDef:
	for k: KeyDef in key_defs:
		if k.id == id:
			return k
	return null


func _draw_bag(at: Vector2, w: float) -> void:
	var u := _unit
	_text("Bag", at + Vector2(0.0, 1.0) * u, u, c_muted)
	var kg := "Carrying %.1f kg" % _world.carried_weight()
	_text(kg, at + Vector2(w - PixelText.width(_font, kg) * u, u), u, c_muted)
	var pockets := _world.gear.pocketed()
	var shown := _columns()
	var columns := columns_of(pockets, shown)
	var over := _pocket_at_finger()
	for i: int in columns * BAG_ROWS:
		var column := i / BAG_ROWS - _scroll
		# Those half out of the bag fade.
		var seen := 1.0 - 2.0 * maxf(maxf(-column, column - (shown - 1)), 0.0)
		if seen <= 0.0:
			continue
		var r := Rect2((at + Vector2(column * PITCH, 12.0 + i % BAG_ROWS * PITCH) * u).floor(), Vector2.ONE * TILE * u)
		if seen > 0.5:
			_pocket_rects[i] = r.grow(u)
		_tile(pockets[i] if i < pockets.size() else "", r, seen, i == over)
	if columns > shown:
		var track := Rect2(at.x, at.y + (12.0 + BAG_ROWS * PITCH) * u, w, 2.0 * u)
		draw_rect(track, Color(c_box, 0.5))
		draw_rect(Rect2(track.position.x + w * _scroll / columns, track.position.y, w * shown / columns, track.size.y), c_muted)


## The pocket an item carried by the finger would go in, or -1. From the squares of the last frame.
func _pocket_at_finger() -> int:
	if _touch.doing != BagTouch.Doing.CARRYING or not _bag_area.has_point(_touch.at):
		return -1
	var u := _unit
	var spot := (_touch.at - _bag_area.position) / u - Vector2(0.0, 12.0)
	var row := floori(spot.y / PITCH)
	return roundi(floorf(spot.x / PITCH + _scroll)) * BAG_ROWS + row if row >= 0 and row < BAG_ROWS else -1


## The closer look: a card over the rest.
func _draw_look() -> void:
	var u := _unit
	var gear := _world.gear
	var def := gear.item(_look)
	if def == null:
		_look = ""
		return
	# Only the card's own buttons work under it.
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_outline, 0.75))
	if _choosing:
		_draw_choice()
		return
	var held_to := _place_to_compare(_other_one)
	var against := gear.compare(_look, held_to)
	var comparing := _comparing and not against.is_empty()
	var rows := against if comparing else gear.details(_look)
	var size := Vector2(CARD_W, 26.0 + (COMPARED + rows.size() * LINE if comparing else maxf(PICTURE, rows.size() * LINE)) + (BUTTON + 5.0) * 2.0 + 9.0) * u
	var card := Rect2((_safe.get_center() - size / 2.0).floor(), size)
	draw_rect(card, c_muted)
	draw_rect(card.grow(-u), c_back)
	var at := card.position + Vector2(8.0, 8.0) * u
	var w := card.size.x - 16.0 * u
	_text("Compare" if comparing else str(def.get("display_name")), at + Vector2(0.0, 3.0) * u, u, c_gold)
	_button("close", "X", Rect2(card.end.x - (6.0 + 16.0) * u, card.position.y + 5.0 * u, 16.0 * u, 16.0 * u), true, c_box)
	if comparing:
		_draw_comparison(rows, held_to, at + Vector2(0.0, 18.0) * u, w)
	else:
		_draw_details(rows, at + Vector2(0.0, 18.0) * u, w)
	var y := card.end.y - (BUTTON + 7.0) * u
	var several := in_order().size() > 1
	var arrow := 28.0 * u
	_button("before", "<", Rect2(at.x, y, arrow, BUTTON * u), several, c_box)
	_button("next", ">", Rect2(at.x + w - arrow, y, arrow, BUTTON * u), several, c_box)
	var on := gear.is_worn(_look)
	var middle := Rect2(at.x + arrow + 6.0 * u, y, w - 2.0 * (arrow + 6.0 * u), BUTTON * u)
	_button("wear", "UNEQUIP" if on else "EQUIP", middle, true, c_box if on else c_gold)
	middle.position.y -= (BUTTON + 5.0) * u
	var label := "COMPARE"
	if comparing:
		label = "DETAILS"
		if _needs_room(_look) and not _other_one:
			label = "VS " + str(gear.item(gear.worn(_place_to_compare(true))).get("display_name")).to_upper()
	_button("compare", label, middle, not against.is_empty(), c_box)
	# Pointed at even while there is nothing to compare it with.
	_compare_area = middle
	_rects["card"] = card
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)


## What the item is held against: what it would replace by itself, or ([param other]) the other of the two weapons.
func _place_to_compare(other: bool) -> String:
	var place := _world.gear.place_to_compare(_look)
	if other and _needs_room(_look):
		return Equipment.WEAPON_PLACES[1 - Equipment.WEAPON_PLACES.find(place)]
	return place


## Which of the two weapons makes room for this one? A tap on it puts it in the bag.
func _draw_choice() -> void:
	var u := _unit
	var size := Vector2(CARD_W, 26.0 + COMPARED + LINE + (BUTTON + 5.0) + 9.0) * u
	var card := Rect2((_safe.get_center() - size / 2.0).floor(), size)
	draw_rect(card, c_muted)
	draw_rect(card.grow(-u), c_back)
	var at := card.position + Vector2(8.0, 8.0) * u
	var w := card.size.x - 16.0 * u
	_text("Which makes room?", at + Vector2(0.0, 3.0) * u, u, c_gold)
	_button("close", "X", Rect2(card.end.x - (6.0 + 16.0) * u, card.position.y + 5.0 * u, 16.0 * u, 16.0 * u), true, c_box)
	at.y += 18.0 * u
	var side := 34.0 * u
	for i: int in 2:
		var place := Equipment.WEAPON_PLACES[i]
		var id := _world.gear.worn(place)
		var middle := at.x + w * (0.25 + 0.5 * i)
		var box := Rect2(Vector2(roundf(middle - side / 2.0), at.y), Vector2(side, side))
		draw_rect(box, c_gold)
		draw_rect(box.grow(-u), c_box)
		_picture(id, box.grow(-2.0 * u))
		_centered(place, at.y + side + 2.0 * u, u, c_muted, middle)
		_centered(str(_world.gear.item(id).get("display_name")), at.y + side + 12.0 * u, _small_scale(), c_white, middle)
		# The whole half of the card, names and all.
		_rects["room:" + place] = Rect2(at.x + w * 0.5 * i, at.y, w * 0.5, (COMPARED - 4.0) * u)
	_centered("Tap the one for the bag", at.y + COMPARED * u, u, c_muted, at.x + w / 2.0)
	var wide := 60.0 * u
	_button("wear", "BACK", Rect2(at.x + (w - wide) / 2.0, card.end.y - (BUTTON + 7.0) * u, wide, BUTTON * u), true, c_box)
	_rects["card"] = card
	_rects["outside"] = Rect2(Vector2.ZERO, _screen)


## The zoomed picture and the lines about the item.
func _draw_details(rows: Array[Array], at: Vector2, w: float) -> void:
	var u := _unit
	var picture := Rect2(at, Vector2.ONE * PICTURE * u)
	draw_rect(picture, c_outline)
	draw_rect(picture.grow(-u), c_box)
	_picture(_look, picture.grow(-4.0 * u))
	var x := picture.end.x + 7.0 * u
	var y := picture.position.y + u
	for row: Array in rows:
		_text(str(row[0]), Vector2(x, y), u, c_muted)
		var value := str(row[1])
		_text(value, Vector2(at.x + w - PixelText.width(_font, value) * u, y), u, c_white)
		y += LINE * u
	_details_area = Rect2(x, picture.position.y, at.x + w - x, y - picture.position.y).grow(u)


## What is worn on the left, the item on the right, line by line; green is better, red is worse.
func _draw_comparison(rows: Array[Array], place: String, at: Vector2, w: float) -> void:
	var u := _unit
	var side := 34.0 * u
	var ids: Array[String] = [_world.gear.worn(place), _look]
	for i: int in 2:
		var middle := at.x + w * (0.25 + 0.5 * i)
		var box := Rect2(Vector2(roundf(middle - side / 2.0), at.y), Vector2(side, side))
		draw_rect(box, c_gold if i == 1 else c_outline)
		draw_rect(box.grow(-u), c_box)
		_picture(ids[i], box.grow(-2.0 * u))
		_centered("On now" if i == 0 else "This one", at.y + side + 2.0 * u, u, c_muted, middle)
		var id_name := str(_world.gear.item(ids[i]).get("display_name"))
		var s := _small_scale()
		_centered(id_name, at.y + side + 12.0 * u, s, c_gold if i == 1 else c_white, middle)
	var y := at.y + COMPARED * u
	for row: Array in rows:
		_centered(str(row[0]), y, u, c_muted, at.x + w / 2.0)
		_text(str(row[1]), Vector2(at.x, y), u, c_white)
		var value := str(row[2])
		var better := int(row[3])
		_text(value, Vector2(at.x + w - PixelText.width(_font, value) * u, y), u, c_better if better > 0 else c_worse if better < 0 else c_white)
		y += LINE * u
	_details_area = Rect2(at, Vector2(w, y - at.y)).grow(u)


## A square with an item in it ("" = empty). [param seen]: how solid it is. [param chosen]: an item carried could go here.
func _tile(id: String, r: Rect2, seen: float, chosen: bool) -> void:
	var is_carried := id != "" and id == _held and _touch.doing == BagTouch.Doing.CARRYING
	draw_rect(r, Color(c_gold if chosen else c_outline, seen))
	draw_rect(r.grow(-_unit), Color(c_box if id != "" and not is_carried else c_box.lerp(c_back, 0.65), seen))
	if id != "" and not is_carried:
		var tex: Texture2D = icon.call(id)
		if tex != null:
			# Small ones twice as large.
			var size := tex.get_size() * _unit
			if maxf(size.x, size.y) * 2.0 <= r.size.x:
				size *= 2.0
			draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false, Color(1.0, 1.0, 1.0, seen))


## An item as large as fits in [param r].
func _picture(id: String, r: Rect2) -> void:
	var tex: Texture2D = icon.call(id)
	if tex == null:
		return
	var size := tex.get_size() * maxf(1.0, floorf(minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())))
	draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false)


func _small_scale() -> float:
	return maxf(1.0, floorf(_unit * 0.7))


func _small_text(line: String, at: Vector2, color: Color) -> void:
	_text(line, at, _small_scale(), color)
