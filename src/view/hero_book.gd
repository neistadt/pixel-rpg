class_name HeroBook
extends MenuScreen
## The character screen, behind the button with the hero's face (David, Jan 1): inventory, skills, spells, stats and quests as
## tabs, at the bottom held upright and on the left held sideways. It opens where it was left. All tabs have the same
## size and the same art pixels, so that nothing jumps when they are turned.

const TABS: Array[String] = ["inventory", "skills", "spells", "stats", "quests"]
const NAMES: Array[String] = ["Items", "Skills", "Spells", "Stats", "Quests"]
const ICONS := "sprites/menu/%s.json"
## The room it takes, in art pixels, and how large the pages get where there is more.
const TALL := Vector2(176.0, 397.0)
const WIDE := Vector2(378.0, 168.0)
const PAGE_TALL := Vector2(190.0, 396.0)
const PAGE_WIDE := Vector2(398.0, 200.0)
## The tabs: how high they are upright, how wide sideways, and the gap to the page.
const BAR_H := 26.0
const BAR_W := 38.0
const GAP := 4.0

var tab: String = TABS[0]
## Tab id -> its page.
var _pages: Dictionary[String, MenuPage] = {}
## Picture by its path in the assets: func(path: String) -> Texture2D.
var icon: Callable = Callable()


func _init(font: PixelAssets.PixelFont, pages: Array[MenuPage], pictures: Callable) -> void:
	super(font)
	icon = pictures
	for i: int in TABS.size():
		_pages[TABS[i]] = pages[i]
		if not pages[i].icon.is_valid():
			pages[i].icon = pictures
		add_child(pages[i])


func page() -> MenuPage:
	return _pages[tab]


## Opens it at the tab [param at] ("" = the one it was left at).
func show_for(world: GameWorld, at: String = "") -> void:
	if open:
		page().close()
	for p: MenuPage in _pages.values():
		p.begin(world)
	tab = at if at != "" else tab
	if not page().is_there():
		tab = TABS[0]
	_open()
	_lay_out()
	page().show_page()


func turn_to(at: String) -> void:
	if at == tab:
		return
	page().close()
	tab = at
	_lay_out()
	page().show_page()


func close() -> void:
	if open:
		page().close()
	super.close()


## Android's back: first what lies over the page.
func back() -> void:
	if not page().back():
		close()


func refresh(screen: Vector2, safe: Rect2, unit: float) -> void:
	super.refresh(screen, safe, unit)
	_lay_out()


func needs() -> Vector2:
	return room_for(_screen.x > _screen.y)


static func room_for(wide: bool) -> Vector2:
	return WIDE if wide else TALL


## Where the page is in the room [param safe].
static func page_in(safe: Rect2, unit: float, wide: bool) -> Rect2:
	var room := safe.size / unit
	var bar := Vector2(BAR_W + GAP, 0.0) if wide else Vector2(0.0, BAR_H + GAP)
	var least := room_for(wide) - bar
	var size := (room - bar).clamp(least, PAGE_WIDE if wide else PAGE_TALL)
	var corner := safe.position + (safe.size - (size + bar) * unit) / 2.0
	return Rect2((corner + Vector2(bar.x, 0.0) * unit).round(), size * unit)


func _page_area() -> Rect2:
	return page_in(_safe, _unit, _screen.x > _screen.y)


func _lay_out() -> void:
	if not open:
		return
	page().refresh(_screen, _page_area(), _unit)


func handle(event: InputEvent) -> void:
	# A tap belongs to the page it began on; what lies over it takes them all.
	var at := page()
	var covered := at.is_covered()
	at.handle(event)
	if not covered and open:
		super.handle(event)


func _choose(id: String) -> void:
	if id == "close":
		close()
	elif id.begins_with("tab:"):
		turn_to(id.trim_prefix("tab:"))


## The tabs there are now.
func tabs() -> Array[String]:
	return TABS.filter(func(id: String) -> bool: return _pages[id].is_there())


## The number on a tab: points to spend, until they were looked at.
func badge(at: String) -> int:
	var p := _pages[at]
	return p.points() if at == tab or p.points() > p.points_seen() else 0


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_back, 0.985))
	var wide := _screen.x > _screen.y
	var area := _page_area()
	var size := area.size / _unit
	var x_size := Vector2(BAR_W, 22.0) if wide else Vector2(18.0, BAR_H)
	# The tabs share what the X leaves, with gaps of 2.
	var here := tabs()
	var gaps := 2.0 * here.size()
	var each := (size.y - x_size.y - gaps) / here.size() if wide else (size.x - x_size.x - gaps) / here.size()
	for i: int in here.size():
		var r := Rect2(-BAR_W - GAP, i * (each + 2.0), BAR_W, each) if wide else Rect2(i * (each + 2.0), size.y + GAP, each, BAR_H)
		_draw_tab(here[i], _placed(r, area.position))
	var x := Rect2(Vector2(-BAR_W - GAP, size.y - x_size.y) if wide else Vector2(size.x - x_size.x, size.y + GAP), x_size)
	var close_at := _placed(x, area.position)
	_frame("close", close_at, false)
	_pic("close", close_at.get_center(), 0.8)


func _placed(r: Rect2, corner: Vector2) -> Rect2:
	var from := (corner + r.position * _unit).round()
	return Rect2(from, (corner + r.end * _unit).round() - from)


func _frame(id: String, r: Rect2, on: bool) -> void:
	draw_rect(r, c_gold if on else c_outline)
	draw_rect(r.grow(-_unit), c_box if on else MenuPage.DARK)
	_rects[id] = r.grow(_unit)


func _pic(id: String, middle: Vector2, alpha: float) -> void:
	var tex: Texture2D = icon.call(ICONS % id)
	if tex != null:
		var size := tex.get_size() * _unit
		draw_texture_rect(tex, Rect2((middle - size / 2.0).round(), size), false, Color(1.0, 1.0, 1.0, alpha))


func _draw_tab(id: String, r: Rect2) -> void:
	var u := _unit
	var on := id == tab
	_frame("tab:" + id, r, on)
	var middle := r.get_center()
	_pic(id, middle - Vector2(0.0, 4.0 * u), 1.0 if on else 0.55)
	_centered(NAMES[TABS.find(id)], r.end.y - 7.5 * u, maxf(1.0, floorf(u * 0.7)), c_white if on else c_muted, middle.x)
	var n := badge(id)
	if n <= 0:
		return
	var w := (PixelText.width(_font, str(n)) + 5.0) * u
	var mark := Rect2(r.end.x + u - w, r.position.y - 2.0 * u, w, 11.0 * u)
	draw_rect(mark, c_outline)
	draw_rect(mark.grow(-u), c_gold)
	PixelText.draw(self, _font, str(n), (mark.position + Vector2(2.5, 2.0) * u).round(), u, c_outline)
