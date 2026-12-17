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
var home_x: int = 0
var home_y: int = 0


func is_portrait() -> bool:
	return height >= width


## Generous hit area: thumbs are imprecise and can't see the button under them.
func hits_button(p: Vector2) -> bool:
	var r := button_radius * 1.3
	return p.distance_squared_to(Vector2(button_x, button_y)) <= r * r


func contains(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x < width and p.y < height


static func compute(w: int, h: int, side: Side) -> ControlsLayout:
	var l := ControlsLayout.new()
	l.width = w
	l.height = h
	var short_side := mini(w, h)
	var r := int(short_side * 0.11)
	var inset := int(r * 1.9)
	# Portrait thumbs rest a bit higher up the screen than landscape thumbs.
	var y: int = h - int(r * 2.6) if h >= w else h - inset
	l.button_radius = r
	l.button_y = y
	l.home_y = y
	if side == Side.RIGHT:
		l.button_x = w - inset
		l.home_x = int(short_side * 0.3)
	else:
		l.button_x = inset
		l.home_x = w - int(short_side * 0.3)
	return l
