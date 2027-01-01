class_name ControlsLayout
extends RefCounted
## The dungeon fills the screen. The attack button floats in a bottom corner on the attack
## side; a touch anywhere else is the movement thumb. (home_x, home_y) is the mirrored
## corner, used as the trackpad center. Coordinates are screen pixels, y down.

## Which side the attack button is on. RIGHT (default) = right thumb attacks.
enum Side { LEFT, RIGHT }
## One row of the panel that the food button opens, and the room around the rows (font pixels).
const FOOD_ROW := Vector2(172.0, 34.0)
const FOOD_PAD := 4.0
## How far the white arrows reach out around the SWAP button (font pixels).
const SWAP_ARROWS := 5.75

var width: int = 1
var height: int = 1
var button_x: int = 0
var button_y: int = 0
var button_radius: int = 1
## The weapon set SWAP button, a smaller circle just above the attack button.
var swap_x: int = 0
var swap_y: int = 0
var swap_radius: int = 1
## The food button, as big as SWAP: in its place until there is something to swap, then above it ([method place_food]).
var food_x: int = 0
var food_y: int = 0
var home_x: int = 0
var home_y: int = 0
## The part of the screen clear of notches, rounded corners and system bars. Buttons and
## text stay inside it; the dungeon still fills the whole screen.
var safe: Rect2i = Rect2i()


func is_portrait() -> bool:
	return height >= width


## Generous hit area: thumbs are imprecise and can't see the button under them.
func hits_button(p: Vector2) -> bool:
	var r := button_radius * 1.3
	return p.distance_squared_to(Vector2(button_x, button_y)) <= r * r


## A touch on the SWAP button (a little generous too, but never reaching into ATK's area).
func hits_swap(p: Vector2) -> bool:
	var r := swap_radius * 1.25
	return p.distance_squared_to(Vector2(swap_x, swap_y)) <= r * r


## [param up]: how far the food button has made way for SWAP (0 = in its place, 1 = above it).
func place_food(up: float) -> void:
	food_y = swap_y - int(button_radius * 1.65 * up)


func hits_food(p: Vector2) -> bool:
	return p.distance_to(Vector2(food_x, food_y)) <= swap_radius * 1.2


## The panel with [param count] things to eat: above the food button on an upright screen, else beside it towards the
## middle. [param s]: screen pixels to a font pixel.
func food_panel(count: int, s: float) -> Rect2:
	var room := _food_room(count) * s
	if height > width:
		# Its frame stays on the screen as well.
		var left := clampf(food_x - room.x / 2.0, safe.position.x + 2.0 * s, maxf(safe.position.x + 2.0 * s, safe.end.x - room.x - 2.0 * s))
		return Rect2(Vector2(left, food_y - food_gap_above() - room.y).round(), room)
	var x := button_x + food_gap() if food_x * 2 < width else button_x - food_gap() - room.x
	var y := clampf(food_y - room.y / 2.0, safe.position.y, maxf(safe.position.y, safe.end.y - room.y))
	return Rect2(Vector2(x, y).round(), room)


static func _food_room(count: int) -> Vector2:
	return Vector2(FOOD_ROW.x, FOOD_ROW.y * count) + Vector2.ONE * FOOD_PAD * 2.0


## From the middle of the attack button to a panel beside it, which leaves it free.
func food_gap() -> float:
	return button_radius * 1.35


## From the middle of the food button to a panel above it.
func food_gap_above() -> float:
	return swap_radius * 1.5


## Screen pixels to a font pixel in the panel, for a screen drawn at [param unit]: smaller if [param count] rows would
## not fit.
func food_scale(unit: float, count: int) -> float:
	var space := Vector2(safe.size.x, food_y - food_gap_above() - safe.position.y)
	if height <= width:
		space = Vector2((safe.end.x - button_x if food_x * 2 < width else button_x - safe.position.x) - food_gap(), safe.size.y)
	# The frame around it is two wide.
	var fits := space / (_food_room(count) + Vector2.ONE * 4.0)
	return maxf(1.0, floorf(minf(unit, minf(fits.x, fits.y))))


func food_row(i: int, count: int, s: float) -> Rect2:
	return Rect2(food_panel(count, s).position + Vector2(FOOD_PAD, FOOD_PAD + FOOD_ROW.y * i) * s, FOOD_ROW * s)


func contains(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x < width and p.y < height


## The safe rectangle in screen pixels: the system's safe area (empty = whole screen) shrunk
## by edge_margin (a fraction of the short side) for curved corners.
static func safe_rect(w: int, h: int, system_safe: Rect2i, edge_margin: float) -> Rect2i:
	var screen := Rect2i(0, 0, w, h)
	var area := screen if system_safe.size.x <= 0 or system_safe.size.y <= 0 else system_safe.intersection(screen)
	if area.size.x <= 0 or area.size.y <= 0:
		area = screen
	var m := int(mini(w, h) * clampf(edge_margin, 0.0, 0.2))
	# The margin only applies where the system area doesn't already keep away from the edge.
	var left := maxi(area.position.x, m)
	var top := maxi(area.position.y, m)
	var right := mini(area.end.x, w - m)
	var bottom := mini(area.end.y, h - m)
	if right <= left or bottom <= top:
		return area
	return Rect2i(left, top, right - left, bottom - top)


static func compute(w: int, h: int, side: int, safe_area: Rect2i = Rect2i()) -> ControlsLayout:
	var l := ControlsLayout.new()
	l.width = w
	l.height = h
	l.safe = safe_rect(w, h, safe_area, 0.0)
	var sx := l.safe.position.x
	var sw := l.safe.size.x
	var sh := l.safe.size.y
	var short_side := mini(w, h)
	var r := int(short_side * 0.11)
	var inset := int(r * 1.9)
	# Portrait thumbs rest a bit higher up the screen than landscape thumbs.
	var y: int = l.safe.end.y - (int(r * 2.6) if sh >= sw else inset)
	l.button_radius = r
	l.button_y = y
	l.home_y = y
	if side == Side.RIGHT:
		l.button_x = sx + sw - inset
		l.home_x = sx + int(short_side * 0.3)
	else:
		l.button_x = sx + inset
		l.home_x = sx + sw - int(short_side * 0.3)
	l.swap_radius = int(r * 0.6)
	# In line with the attack button on the side of the screen's edge, SWAP with the arrows around it (David, Jan 1).
	var out := 1 if side == Side.RIGHT else -1
	l.food_x = l.button_x + (r - l.swap_radius) * out
	l.swap_x = l.button_x + (r - l.swap_radius - roundi(SWAP_ARROWS * maxi(2, short_side / 180))) * out
	l.swap_y = y - int(r * 2.3)
	l.place_food(0.0)
	return l
