class_name BagTouch
extends RefCounted
## One finger on the inventory: is it a tap, does it scroll the bag, or does it carry an item (David,
## Dec 24)? An item is picked up by dragging it. In a bag that scrolls a swipe along it scrolls, so there an
## item is picked up by holding it a moment, or by dragging it across.

enum Doing { NOTHING, PRESSING, SCROLLING, CARRYING }

## Seconds of holding still that pick an item up.
const HOLD := 0.25

var doing: Doing = Doing.NOTHING
## Pixels a finger may drift and still be a tap.
var slop: float = 16.0
## The bag scrolls up and down, not left and right.
var upright: bool = false
var start: Vector2 = Vector2.ZERO
var at: Vector2 = Vector2.ZERO
var _finger: int = -1
var _held: float = 0.0
var _on_item: bool = false
var _scrolls: bool = false


## [param on_item]: there is an item under the finger. [param scrolls]: it is on a bag that scrolls.
func press(finger: int, pos: Vector2, on_item: bool, scrolls: bool) -> void:
	if doing != Doing.NOTHING:
		return
	_finger = finger
	start = pos
	at = pos
	_held = 0.0
	_on_item = on_item
	_scrolls = scrolls
	doing = Doing.PRESSING


func move(finger: int, pos: Vector2) -> void:
	if finger != _finger or doing == Doing.NOTHING:
		return
	at = pos
	var way := pos - start
	if doing != Doing.PRESSING or way.length() <= slop:
		return
	var along := absf(way.y) >= absf(way.x) if upright else absf(way.x) >= absf(way.y)
	if _scrolls and (along or not _on_item):
		doing = Doing.SCROLLING
	else:
		doing = Doing.CARRYING if _on_item else Doing.NOTHING


func tick(dt: float) -> void:
	if doing != Doing.PRESSING:
		return
	_held += dt
	if _on_item and _held >= HOLD:
		doing = Doing.CARRYING


## What the finger was doing until now (PRESSING = a tap); NOTHING for any other finger.
func release(finger: int, pos: Vector2, canceled: bool) -> Doing:
	if finger != _finger:
		return Doing.NOTHING
	move(finger, pos)
	var was := doing
	stop()
	return Doing.NOTHING if canceled else was


func stop() -> void:
	doing = Doing.NOTHING
	_finger = -1
