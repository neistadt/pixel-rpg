class_name InventoryView
extends MenuPage
## The tab with the inventory (David, Dec 24): what the hero wears around their
## picture, and the bag, which takes the rest of the page (David, Jan 1). Once it is full it scrolls, up and down if the
## phone is held upright and left and right if not. A tap on an item opens a closer look at it
## with EQUIP or UNEQUIP and arrows to the other items. Items can also be dragged on, off and around the bag.
## With a staff or wand on, its spells are under the hero, and a tap on one changes it (David, Jan 2).

## The spell slot [param slot] is to be filled ([SpellsView]).
signal spells_wanted(slot: int)

const TILE := 26.0
const PITCH := 29.0
## Between what is worn and the bag, side by side, and the line over them, upright.
const GAP := 8.0
const HEAD := 20.0
## The least pockets seen at once, columns and rows, and the room for the line over them and around them.
const LEAST_SIDEWAYS := Vector2i(5, 3)
const LEAST_UPRIGHT := Vector2i(6, 5)
const BAG_HEAD := 12.0
const BAG_FOOT := 5.0
## A worn item's square with its name under it, and the room for the longest name; sideways it is tighter.
const PLACE_H := 35.0
const PLACE_W := 34.0
const PLACE_W_SIDEWAYS := 31.0
const HERO_SCALE := 3.0
## A spell slot under the hero with the gap to the next one, where there is room, and the line under them.
const SPELL := 24.0
const SPELL_GAP := 2.0
const SPELL_FOOT := 9.0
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
var item_icon: Callable = Callable()
## The hero as they look now: func() -> Texture2D.
var hero: Callable = Callable()
## The picture of a spell: func(id: String) -> Texture2D.
var spell_icon: Callable = Callable()

var c_better := Color.html("#73d06a")
var c_worse := Color.html("#ef6a5a")

## What the keys are, and their pictures: func(def: KeyDef) -> Texture2D (null = the ring).
var key_defs: Array[KeyDef] = []
var key_icon: Callable = Callable()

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
## Lines of pockets the bag is scrolled by, where that is settling, and where it was when the finger came down.
var _scroll: float = 0.0
var _scroll_to: float = 0.0
var _scroll_from: float = 0.0
var _last_tick: int = 0
## Filled while drawing: place -> square, pocket number -> square, and the two areas.
var _place_rects: Dictionary = {}
var _pocket_rects: Dictionary = {}
var _worn_area: Rect2 = Rect2()
var _bag_area: Rect2 = Rect2()


func show_page() -> void:
	_look = ""
	_keys_open = false
	_held = ""
	_touch.stop()
	_scroll = 0.0
	_scroll_to = 0.0
	_last_tick = Time.get_ticks_msec()
	_open()


## Android's back: closes the closer look or the keyring.
func back() -> bool:
	if _choosing:
		_choosing = false
	elif _look != "":
		_look = ""
	elif _keys_open:
		_keys_open = false
	else:
		return false
	return true


func is_covered() -> bool:
	return _look != "" or _keys_open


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
		var line := float(pocket / _across())
		_scroll = clampf(_scroll, line - _along() + 1.0, line)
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


## The places around the hero.
static func _worn_size(wide: bool) -> Vector2:
	var places := SIDEWAYS if wide else UPRIGHT
	return Vector2(places[0].size() * (PLACE_W_SIDEWAYS if wide else PLACE_W), places.size() * PLACE_H)


## The hero's room among them.
static func _hero_room(wide: bool) -> Vector2:
	var places := SIDEWAYS if wide else UPRIGHT
	return Vector2(places[0].size() * (PLACE_W_SIDEWAYS if wide else PLACE_W), mini(places.size(), 4) * PLACE_H)


## Where [param many] spell slots are in the hero's room: a row at its foot, between the places left and right.
static func spell_row(many: int, wide: bool) -> Array[Rect2]:
	var room := _hero_room(wide)
	var free: int = (SIDEWAYS if wide else UPRIGHT)[0].count("")
	var pitch := minf(SPELL, floorf(free * (PLACE_W_SIDEWAYS if wide else PLACE_W) / many))
	var gap := SPELL_GAP if pitch == SPELL else 0.0
	var side := pitch - gap
	var out: Array[Rect2] = []
	for i: int in many:
		out.append(Rect2((room.x - many * pitch + gap) / 2.0 + i * pitch, room.y - SPELL_FOOT - side, side, side))
	return out


## What is worn and the bag, side by side or one over the other.
static func room_for(wide: bool) -> Vector2:
	var worn := _worn_size(wide)
	var bag := _bag_size(LEAST_SIDEWAYS if wide else LEAST_UPRIGHT)
	if wide:
		# The keyring is under the bag.
		return Vector2(worn.x + GAP + bag.x, maxf(worn.y, bag.y + PLACE_H))
	return Vector2(maxf(worn.x, bag.x), HEAD + worn.y + bag.y)


static func _bag_size(pockets: Vector2i) -> Vector2:
	return Vector2(pockets.x * PITCH - (PITCH - TILE), BAG_HEAD + pockets.y * PITCH + BAG_FOOT)


## How many pockets are seen at once on a page of that size, columns and rows: as many as fit.
static func pockets_in(size: Vector2, wide: bool) -> Vector2i:
	var least := LEAST_SIDEWAYS if wide else LEAST_UPRIGHT
	var more := ((size - room_for(wide)) / PITCH).floor()
	return least + Vector2i(more.max(Vector2.ZERO))


func _shown() -> Vector2i:
	return pockets_in(_size, _is_wide())


## The pockets fill line by line: rows if the bag scrolls up and down, columns if it scrolls left and right. How many
## are in a line, and how many lines are seen at once?
func _across() -> int:
	return _shown().y if _is_wide() else _shown().x


func _along() -> int:
	return _shown().x if _is_wide() else _shown().y


func tick(dt: float) -> void:
	_touch.tick(dt)
	var most := float(lines_of(_world.gear.pocketed(), _across(), _along()) - _along())
	match _touch.doing:
		BagTouch.Doing.SCROLLING:
			_scroll = clampf(_scroll_from - _along_bag(_touch.at - _touch.start) / (PITCH * _unit), 0.0, most)
			_scroll_to = roundf(_scroll)
		BagTouch.Doing.CARRYING:
			# At the edge of the bag it moves on.
			var edge := TILE * 0.6 * _unit
			var from := _bag_area.position + (Vector2.ZERO if _is_wide() else Vector2(0.0, BAG_HEAD * _unit))
			if _bag_area.grow_individual(edge, 0.0, edge, edge).has_point(_touch.at):
				var spot := _along_bag(_touch.at)
				var way := int(spot > _along_bag(_bag_area.end) - edge) - int(spot < _along_bag(from) + edge)
				_scroll = clampf(_scroll + way * 4.0 * dt, 0.0, most)
				_scroll_to = roundf(_scroll)
		_:
			_scroll_to = clampf(_scroll_to, 0.0, most)
			_scroll = move_toward(lerpf(_scroll, _scroll_to, minf(1.0, dt * 14.0)), _scroll_to, dt)


## The part of [param v] that goes the way the bag scrolls.
func _along_bag(v: Vector2) -> float:
	return v.x if _is_wide() else v.y


## How many lines of [param across] pockets the bag has: those on the screen, and more once it is full. There is always a
## free pocket.
static func lines_of(pockets: Array[String], across: int, shown: int) -> int:
	var lines := maxi(shown, ceili(float(pockets.size()) / across))
	var is_full := pockets.size() == lines * across and not pockets.has("")
	return lines + int(is_full)


# ------------------------------------------------------------------ touch

func handle(event: InputEvent) -> void:
	if _look == "" and not _keys_open:
		_handle_items(event)
	super.handle(event)


func _handle_items(event: InputEvent) -> void:
	_touch.slop = 8.0 * _unit
	_touch.upright = not _is_wide()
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
		var scrolls := _bag_area.has_point(touch.position) and lines_of(_world.gear.pocketed(), _across(), _along()) > _along()
		_touch.press(touch.index, touch.position, _held != "", scrolls)
		return
	# Where the finger got to since the last frame counts too.
	var start := _touch.start
	match _touch.release(touch.index, touch.position, touch.canceled):
		BagTouch.Doing.PRESSING:
			look_at_item(_held)
		BagTouch.Doing.CARRYING:
			_drop(_held, touch.position)
		BagTouch.Doing.SCROLLING:
			_scroll_to = roundf(_scroll_from - _along_bag(touch.position - start) / (PITCH * _unit))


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
	if id.begins_with("slot:"):
		spells_wanted.emit(int(id.trim_prefix("slot:")))
		return
	match id:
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
	var to: Vector2 = (_pocket_rects[3] as Rect2).get_center() if what == "drag" else from - (Vector2.RIGHT if _is_wide() else Vector2.DOWN) * PITCH * _unit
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
	var u := _unit
	var wide := _is_wide()
	var places := SIDEWAYS if wide else UPRIGHT
	var worn := _worn_size(wide) * u
	var bag := _bag_size(_shown()) * u
	var middle := _safe.get_center().x
	var tall := maxf(worn.y, bag.y + PLACE_H * u) if wide else HEAD * u + worn.y + bag.y
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - tall) / 2.0))
	if not wide:
		_centered("Health %d/%d  Defense %d" % [_world.player.hp, _world.player.max_hp, roundi(_world.defense())], y + 2.0 * u, u, c_muted)
		y += HEAD * u
	var gap := GAP * u
	var worn_at := Vector2(roundf(middle - (worn.x + gap + bag.x if wide else worn.x) / 2.0), y)
	# Upright, what shows how far it is scrolled is beside it.
	var bag_at := Vector2(worn_at.x + worn.x + gap, y) if wide else Vector2(roundf(middle - bag.x / 2.0 - u), y + worn.y)
	if wide:
		worn_at.y = roundf(y + (tall - worn.y) / 2.0)
	_worn_area = Rect2(worn_at, worn)
	_bag_area = Rect2(bag_at, bag)
	# The bag first: what scrolls out of it goes under the rest.
	_draw_bag(bag_at, bag)
	_draw_worn(places, worn_at)
	# In the gap under the hero, or under the bag, beside what else there is to know.
	var ring := Vector2(roundf(middle - TILE * u / 2.0), worn_at.y + (UPRIGHT.size() - 1) * PLACE_H * u)
	if wide:
		ring = bag_at + Vector2(bag.x - TILE * u, bag.y)
		_text("Health %d/%d" % [_world.player.hp, _world.player.max_hp], Vector2(bag_at.x, ring.y + 4.0 * u), u, c_muted)
		_text("Defense %d" % roundi(_world.defense()), Vector2(bag_at.x, ring.y + 15.0 * u), u, c_muted)
	_draw_ring(Rect2(ring.floor(), Vector2.ONE * TILE * u))
	if _touch.doing == BagTouch.Doing.CARRYING:
		# A little above the finger, to be seen.
		_picture(_held, Rect2(_touch.at - Vector2(TILE, TILE * 1.5) * u, Vector2.ONE * TILE * 2.0 * u))
	if _keys_open:
		_draw_keys()
	elif _look != "":
		_draw_look()


func _draw_worn(places: Array[Array], at: Vector2) -> void:
	var u := _unit
	var cell := PLACE_W_SIDEWAYS if _is_wide() else PLACE_W
	var room := _hero_room(_is_wide()) * u
	var magic := _world.gear.magic_weapon()
	if magic != null:
		var row := spell_row(magic.spell_slots, _is_wide())
		_draw_spells(row, at)
		# The hero stands over them.
		room.y = row[0].position.y * u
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
			var r := Rect2((at + Vector2(column * cell + (cell - TILE) / 2.0, row * PLACE_H) * u).floor(), Vector2.ONE * TILE * u)
			var id := _world.gear.worn(place)
			_place_rects[place] = r.grow(u)
			_tile(id, r, 1.0, carrying and _fits(_held, place))
			var s := _read
			_small_text(place, Vector2(roundf(r.get_center().x - PixelText.width(_font, place) * s / 2.0), r.end.y + u), c_gold if place == in_hand else c_muted if id != "" else c_dim)


## The spells of the staff or wand, each slot in its spell's color.
func _draw_spells(row: Array[Rect2], at: Vector2) -> void:
	var u := _unit
	var ids := _world.magic.equipped()
	for i: int in row.size():
		var r := Rect2((at + row[i].position * u).floor(), row[i].size * u)
		var d := _world.magic.find(ids[i])
		draw_rect(r, c_outline)
		draw_rect(r.grow(-u), d.color.darkened(0.35) if d != null else c_box)
		var tex: Texture2D = spell_icon.call(ids[i]) if d != null else null
		if tex != null:
			var size := tex.get_size() * u
			draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false)
		else:
			_centered("+", r.get_center().y - _font.height * u / 2.0, u, c_muted, r.get_center().x)
		# With the line under them.
		_rects["slot:%d" % i] = r.grow_individual(u, 2.0 * u, u, SPELL_FOOT * u)
	_centered("Spells", at.y + (row[0].end.y + 1.0) * u, _read, c_muted, at.x + (row[0].position.x + row[-1].end.x) / 2.0 * u)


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
	var s := _read
	if many > 1:
		var count := str(many)
		_small_text(count, Vector2(r.end.x - PixelText.width(_font, count) * s - 2.0 * u, r.end.y - 7.0 * s - 2.0 * u), c_white)
	_small_text("Keys", Vector2(roundf(r.get_center().x - PixelText.width(_font, "Keys") * s / 2.0), r.end.y + u), c_muted if many > 0 else c_dim)
	_rects["keys"] = r.grow(2.0 * u)


func _keys_shown() -> int:
	return KEYS_SHOWN - int(_is_wide())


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


func _draw_bag(at: Vector2, size: Vector2) -> void:
	var u := _unit
	var wide := _is_wide()
	var pockets := _world.gear.pocketed()
	var across := _across()
	var shown := _along()
	var lines := lines_of(pockets, across, shown)
	var over := _pocket_at_finger()
	for i: int in lines * across:
		var line := i / across - _scroll
		# Those going out of the bag fade.
		var seen := 1.0 - 3.0 * maxf(maxf(-line, line - (shown - 1)), 0.0)
		if seen <= 0.0:
			continue
		var spot := Vector2(line, i % across) if wide else Vector2(i % across, line)
		var r := Rect2((at + (Vector2(0.0, BAG_HEAD) + spot * PITCH) * u).floor(), Vector2.ONE * TILE * u)
		if seen > 0.5:
			_pocket_rects[i] = r.grow(u)
		_tile(pockets[i] if i < pockets.size() else "", r, seen, i == over)
	_text("Bag", at + Vector2(0.0, 1.0) * u, u, c_muted)
	var kg := "Carrying %.1f kg" % _world.carried_weight()
	_text(kg, at + Vector2(size.x - PixelText.width(_font, kg) * u, u), u, c_muted)
	if lines > shown:
		var track := Rect2(at + Vector2(0.0, size.y - BAG_FOOT * u), Vector2(size.x, 2.0 * u))
		if not wide:
			track = Rect2(at + Vector2(size.x + u, BAG_HEAD * u), Vector2(2.0 * u, size.y - (BAG_HEAD + BAG_FOOT + PITCH - TILE) * u))
		draw_rect(track, Color(c_box, 0.5))
		var way := Vector2.RIGHT if wide else Vector2.DOWN
		var part := track.size * (way * shown / lines + Vector2.ONE - way)
		draw_rect(Rect2(track.position + track.size * way * _scroll / lines, part), c_muted)


## The pocket an item carried by the finger would go in, or -1. From the squares of the last frame.
func _pocket_at_finger() -> int:
	if _touch.doing != BagTouch.Doing.CARRYING or not _bag_area.has_point(_touch.at):
		return -1
	var u := _unit
	var spot := ((_touch.at - _bag_area.position) / u - Vector2(0.0, BAG_HEAD)) / PITCH
	var line := floori(_along_bag(spot) + _scroll)
	var beside := floori(spot.y if _is_wide() else spot.x)
	return line * _across() + beside if line >= 0 and beside >= 0 and beside < _across() else -1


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
		_centered(str(_world.gear.item(id).get("display_name")), at.y + side + 12.0 * u, _read, c_white, middle)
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
		var s := _read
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
		var tex: Texture2D = item_icon.call(id)
		if tex != null:
			# Small ones twice as large.
			var size := tex.get_size() * _unit
			if maxf(size.x, size.y) * 2.0 <= r.size.x:
				size *= 2.0
			draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false, Color(1.0, 1.0, 1.0, seen))


## An item as large as fits in [param r].
func _picture(id: String, r: Rect2) -> void:
	var tex: Texture2D = item_icon.call(id)
	if tex == null:
		return
	var size := tex.get_size() * maxf(1.0, floorf(minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())))
	draw_texture_rect(tex, Rect2((r.get_center() - size / 2.0).floor(), size), false)


func _small_text(line: String, at: Vector2, color: Color) -> void:
	_text(line, at, _read, color)
