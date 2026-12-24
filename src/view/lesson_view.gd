class_name LessonView
extends MenuScreen
## Leads the player through the real screens ([GearLesson]): darkens all but the thing to look at or tap, and says what it
## is. Nothing else can be tapped meanwhile, except SKIP.

## The thing pointed at was tapped: do what it does.
signal tapped(at: String)
## [param finished]: to its end, not skipped.
signal closed(finished: bool)

const WIDE := 164.0
const PAD := 7.0
## Taps meant for what was there before don't count.
const WAIT := 0.35

## Where a thing is on the screen: func(at: String) -> Rect2 (no area = not there yet).
var area_of_thing: Callable = Callable()

var lesson: GearLesson = null
var _since: float = 0.0


func start(what: GearLesson) -> void:
	lesson = what
	_since = 0.0
	_open()


## Skips the rest.
func close() -> void:
	_leave(false)


func _leave(finished: bool) -> void:
	if not open:
		return
	super.close()
	closed.emit(finished)
	lesson = null


func _process(delta: float) -> void:
	if open:
		_since += delta


func _choose(id: String) -> void:
	if _since < WAIT:
		return
	if id == "skip":
		_leave(false)
		return
	var at := lesson.step().at
	if id == "thing":
		tapped.emit(at)
	# A tap can't end it, but whoever listens may have.
	if lesson == null:
		return
	lesson.go_on()
	_since = 0.0
	_rects.clear()
	if lesson.step() == null:
		_leave(true)


func _draw() -> void:
	if not open or lesson == null:
		return
	_rects.clear()
	var u := _unit
	var step := lesson.step()
	var dark := Color(c_outline, 0.72)
	var thing: Rect2 = area_of_thing.call(step.at)
	if not thing.has_area():
		# The screen under it isn't drawn yet.
		draw_rect(Rect2(Vector2.ZERO, _screen), dark)
		return
	var hole := thing.grow(2.0 * u)
	draw_rect(Rect2(0.0, 0.0, _screen.x, hole.position.y), dark)
	draw_rect(Rect2(0.0, hole.end.y, _screen.x, _screen.y - hole.end.y), dark)
	draw_rect(Rect2(0.0, hole.position.y, hole.position.x, hole.size.y), dark)
	draw_rect(Rect2(hole.end.x, hole.position.y, _screen.x - hole.end.x, hole.size.y), dark)
	# Something to tap beats.
	var beat := roundf((0.5 + 0.5 * sin(_since * 7.0)) * 2.0) * u if step.tap else 0.0
	draw_rect(hole.grow(beat + u * 0.5), c_gold, false, u)
	var w := minf(WIDE * u, _safe.size.x - 4.0 * u)
	var clear := hole.grow(5.0 * u)
	var lines := _wrapped(step.say, w)
	var size := Vector2(w, _height(lines))
	if maxf(_safe.end.y - clear.end.y, clear.position.y - _safe.position.y) < size.y:
		# Neither under nor over it: narrower, if that is what it takes to fit on a side.
		size.x = minf(w, maxf(_safe.end.x - clear.end.x, clear.position.x - _safe.position.x))
		w = size.x
		lines = _wrapped(step.say, w)
		size.y = _height(lines)
	var at := box_beside(clear, size, _safe)
	draw_rect(Rect2(at, size), c_outline)
	draw_rect(Rect2(at, size).grow(-u), c_gold)
	draw_rect(Rect2(at, size).grow(-2.0 * u), Color(c_back, 1.0))
	var y := at.y + PAD * u
	for line: String in lines:
		_text(line, Vector2(at.x + PAD * u, y), u, c_white)
		y += 10.0 * u
	y += 4.0 * u
	var each := minf(50.0 * u, floorf((w - (PAD * 2.0 + 3.0) * u) / 2.0))
	if not lesson.is_last():
		_button("skip", "SKIP", Rect2(at.x + PAD * u, y, each, BUTTON * u), true, c_box)
	if step.tap:
		_rects["thing"] = hole
	else:
		_button("next", "GOT IT" if lesson.is_last() else "NEXT", Rect2(at.x + w - PAD * u - each, y, each, BUTTON * u), true, c_gold)


func _wrapped(say: String, w: float) -> PackedStringArray:
	return PixelText.wrap(say, int((w / _unit - PAD * 2.0 + 1.0) / (_font.width + 1)))


func _height(lines: PackedStringArray) -> float:
	return (PAD * 2.0 + lines.size() * 10.0 + 4.0 + BUTTON) * _unit


## Where the words go: under the thing, over it, or else on the side with more room; on the screen in any case.
static func box_beside(thing: Rect2, size: Vector2, safe: Rect2) -> Vector2:
	var at := Vector2(thing.get_center().x - size.x / 2.0, thing.end.y)
	if at.y + size.y > safe.end.y:
		at.y = thing.position.y - size.y
		if at.y < safe.position.y:
			at.y = thing.get_center().y - size.y / 2.0
			at.x = thing.end.x if safe.end.x - thing.end.x > thing.position.x - safe.position.x else thing.position.x - size.x
	return at.clamp(safe.position, safe.end - size).round()
