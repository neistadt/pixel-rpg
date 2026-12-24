class_name Steering
extends RefCounted
## How the movement thumb becomes a direction.
## - point: the hero runs toward the spot under your thumb.
## - trackpad: thumb offset from a fixed home spot in its corner sets the direction.
## - drag: thumb offset from where it first touched sets the direction.

const POINT := "point"
const TRACKPAD := "trackpad"
const DRAG := "drag"
const MODES: Array[String] = [POINT, TRACKPAD, DRAG]


static func mode_of(id: String) -> String:
	return id if MODES.has(id) else POINT


## Where the knob of the drawn joystick is: under the thumb, but never further than [param reach] from the middle.
static func knob(finger: Vector2, center: Vector2, reach: float) -> Vector2:
	return center + (finger - center).limit_length(reach)


## Maps a thumb offset on screen (pixels, y down) to a world offset (y up), so that a thumb
## [param radius_px] away from [param center] asks for full speed.
static func pad_offset(finger: Vector2, center: Vector2, radius_px: float, full_speed_distance: float) -> Vector2:
	var k := full_speed_distance / maxf(radius_px, 1.0)
	return Vector2((finger.x - center.x) * k, -(finger.y - center.y) * k)
