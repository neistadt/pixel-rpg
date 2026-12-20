class_name EyeWash
extends Node2D
## Draws [EyeAdaptation] over the game (under the HUD): stepping outdoors a warm white glare
## is added on top, washing the colors out; stepping inside the screen starts nearly black.

## Strongest glare and dark (1 = pure white or black).
const GLARE := 0.85
const DARK := 0.92

var eyes := EyeAdaptation.new()
var screen := Vector2.ONE
var _add: CanvasItemMaterial
var _mix: CanvasItemMaterial


func _init() -> void:
	_add = CanvasItemMaterial.new()
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_mix = CanvasItemMaterial.new()


func advance(dt: float) -> void:
	var was := eyes.active()
	eyes.advance(dt)
	if was or eyes.active():
		queue_redraw()


func _draw() -> void:
	var a := eyes.amount()
	if a <= 0.0:
		return
	if eyes.to_bright:
		material = _add
		draw_rect(Rect2(Vector2.ZERO, screen), Color(1.0, 0.97, 0.88, GLARE * a))
	else:
		material = _mix
		draw_rect(Rect2(Vector2.ZERO, screen), Color(0.0, 0.0, 0.0, DARK * a))
