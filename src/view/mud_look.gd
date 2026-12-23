class_name MudLook
extends RefCounted
## The hero covered in mud: their pictures with clumps of it over them, fewer the more has come off.

const DARK := Color("#38251d")
const MIDDLE := Color("#5a3f2f")
const LIGHT := Color("#8a6a50")
## How many looks between clean and covered.
const STEPS := 6
## Even fully covered, this much of the hero shows.
const MOST := 0.82

## Picture -> how covered (step) -> the picture with mud.
var _made: Dictionary = {}


## [param tex] with mud over it, [param coat] 0-1.
func coated(tex: Texture2D, coat: float) -> Texture2D:
	var step := ceili(clampf(coat, 0.0, 1.0) * STEPS)
	if step == 0:
		return tex
	if not _made.has(tex):
		_made[tex] = {}
	var steps: Dictionary = _made[tex]
	if not steps.has(step):
		steps[step] = _cover(tex, MOST * step / STEPS)
	return steps[step]


func clear() -> void:
	_made.clear()


static func _cover(tex: Texture2D, share: float) -> Texture2D:
	var img := tex.get_image()
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c := img.get_pixel(x, y)
			# The outline stays, so the shape does.
			if c.a < 0.5 or c.get_luminance() < 0.12:
				continue
			# Clumps of 3 x 2 pixels with ragged edges; the head sheds it first.
			var roll := float(absi(hash(Vector2i((x + y % 2) / 3, y / 2))) % 100) / 100.0
			roll += 0.12 * (1.0 - float(y) / img.get_height()) + float((x * 7 + y * 5) % 5) * 0.02
			if roll >= share:
				continue
			img.set_pixel(x, y, LIGHT if c.get_luminance() > 0.62 else MIDDLE if c.get_luminance() > 0.3 else DARK)
	return ImageTexture.create_from_image(img)
