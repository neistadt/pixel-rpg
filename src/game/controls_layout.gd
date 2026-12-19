class_name ControlsLayout
extends RefCounted
## The dungeon fills the screen. The attack button floats in a bottom corner on the attack
## side; a touch anywhere else is the movement thumb. (home_x, home_y) is the mirrored
## corner, used as the trackpad center. Coordinates are screen pixels, y down.

## Which side the attack button is on. RIGHT (default) = right thumb attacks.
enum Side { LEFT, RIGHT }

var width: int = 1
var height: int = 1
var button_x: int = 0
var button_y: int = 0
var button_radius: int = 1
## The weapon set SWAP button, a smaller circle just above the attack button.
var swap_x: int = 0
var swap_y: int = 0
var swap_radius: int = 1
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
	l.swap_x = l.button_x
	l.swap_y = y - int(r * 2.15)
	return l
