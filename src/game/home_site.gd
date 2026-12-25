class_name HomeSite
extends FortSite
## A house people live in (David, Dec 23: "with proper space for basic furniture, just like the fort"). It is
## built like a fort, so what you see from outside is exactly what fits inside, but drawn by hand
## ([HomeDef]) and one or two storeys high. You walk in through its door.


## What it is ([member HomeDef.kinds]): "farm", "den"...
var kind: String = ""
## In a town: "inn", what is sold there ("smith", "food"...), or "home".
var role: String = ""
## Colors of its picture from outside (RGBA32) -> what they are on this one.
var colors: Dictionary[int, Color] = {}


static func build(layout: HomeDef.Layout, at: Vector2i) -> HomeSite:
	var h := HomeSite.new()
	h.plan = layout.plan
	h.corner = at
	h.cell = at
	return h


func stamp(window: DungeonMap) -> void:
	var room := Rect2i(0, 0, window.width, window.height)
	var at := corner - window.origin
	var here := Rect2i(at, plan.size).intersection(room)
	if not here.has_area():
		return
	level = window.tiers[here.position.y * window.width + here.position.x]
	_make_zones(window)
	window.halls.append(here)
	_lay_out(window, at, room)


## Its roof is no place to go.
func raise(window: DungeonMap) -> Array[DungeonMap]:
	return super.raise(window) if plan.levels() > 1 else ([] as Array[DungeonMap])


## The two cells of its door, and the way in front of it, that have to stay free (tiles of the world).
func doorstep() -> Rect2i:
	return Rect2i(corner + Vector2i(plan.gate, -2), Vector2i(2, 3))


## The free cell the furthest straight in from the door (tiles of the world).
func far_end() -> Vector2i:
	var free := plan.walkable(0)
	var c := Vector2i(plan.gate, 1)
	while free.has(c + Vector2i(0, 1)):
		c.y += 1
	return corner + c


## The land its roof (or crown) hides: whatever grew there would stick out of it.
func behind() -> Rect2i:
	return Rect2i(corner + Vector2i(-1, plan.size.y), Vector2i(plan.size.x + 2, plan.face_hides))


## A free cell in the middle of its rooms (tiles of the world).
func hearth_side() -> Vector2i:
	var middle := Vector2(plan.size) / 2.0
	var best := Vector2i(plan.gate, 1)
	for c: Vector2i in plan.walkable(0):
		if Vector2(c).distance_to(middle) < Vector2(best).distance_to(middle):
			best = c
	return corner + best
