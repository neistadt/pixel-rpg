class_name MenuPage
extends MenuScreen
## One tab of the character screen ([HeroBook]), which says where it is and how large an art pixel is there. Pages are
## drawn in art pixels from their own top left corner.

## A video of a move is wanted ([member TipDef.id]).
signal video_wanted(tip_id: String)

const DARK := Color("#232840")
const EDGE := Color("#4a5675")
const PLAY := "sprites/menu/play.json"

## Picture by its path in the assets: func(path: String) -> Texture2D.
var icon: Callable = Callable()
var _world: GameWorld
## Its size in art pixels.
var _size: Vector2 = Vector2.ONE
## Screen pixels per letter pixel of what is there to be read, smaller than the titles.
var _read: float = 1.0


## The character screen was opened: nothing is left of the last time.
func begin(world: GameWorld) -> void:
	_world = world


func show_page() -> void:
	_open()


## Android's back: true if there was something of its own to close.
func back() -> bool:
	return false


## Does it have a tab? One without anything on it yet has none.
func is_there() -> bool:
	return true


## Something lies over the page, and over the tabs too.
func is_covered() -> bool:
	return false


## How many points wait to be spent on it.
func points() -> int:
	return 0


## How many of those the player has seen already.
func points_seen() -> int:
	return 0


func refresh(screen: Vector2, area: Rect2, unit: float) -> void:
	super.refresh(screen, area, unit)
	_size = area.size / unit
	_read = maxf(1.0, floorf(unit * 0.7))


## Held sideways, there is a column on the right for what is picked.
func _is_wide() -> bool:
	return _screen.x > _screen.y


func _sound(id: String) -> void:
	if play.is_valid():
		play.call(id)


# ------------------------------------------------------------------ drawing in art pixels

## From art pixels on this page to where that is.
func _at(x: float, y: float) -> Vector2:
	return (_safe.position + Vector2(x, y) * _unit).round()


func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
	var from := _at(x, y)
	draw_rect(Rect2(from, _at(x + w, y + h) - from), c)


func _framed(r: Rect2, edge: Color, fill: Color) -> void:
	_box(r.position.x, r.position.y, r.size.x, r.size.y, edge)
	_box(r.position.x + 1.0, r.position.y + 1.0, r.size.x - 2.0, r.size.y - 2.0, fill)


## A button from art pixels.
func _push(id: String, label: String, r: Rect2, enabled: bool, fill: Color) -> void:
	_button(id, label, Rect2(_at(r.position.x, r.position.y), r.size * _unit), enabled, fill)


## A button with a picture on it.
func _push_icon(id: String, path: String, r: Rect2) -> void:
	_push(id, "", r, true, c_box)
	_pic(path, r.get_center().x, r.get_center().y)


## A picture around a middle.
func _pic(path: String, x: float, y: float, alpha: float = 1.0) -> void:
	var tex: Texture2D = icon.call(path) if icon.is_valid() else null
	if tex != null:
		var size := tex.get_size()
		draw_texture_rect(tex, Rect2(_at(x - size.x / 2.0, y - size.y / 2.0), size * _unit), false, Color(1.0, 1.0, 1.0, alpha))


## Small lines; returns where the next one goes.
func _lines(text: String, x: float, y: float, w: float, c: Color, scale: float = 0.0) -> float:
	var k := scale if scale > 0.0 else _read
	for line: String in PixelText.wrap(text, int((w * _unit / k + 1.0) / (_font.width + 1))):
		_text(line, _at(x, y), k, c)
		y += (_font.height + 3.0) * k / _unit
	return y


## The tip that shows [param what] has its own button: is there one?
func _video_of(what: String) -> TipDef:
	var book := _world.tips.book
	return book.showing(what) if book != null else null


func _choose(id: String) -> void:
	if id.begins_with("video:"):
		video_wanted.emit(id.trim_prefix("video:"))
