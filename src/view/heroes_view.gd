class_name HeroesView
extends PixelScreen
## All heroes, one card each (David, Dec 27): what they are called, their level, where they are and when they were played last,
## and whether their world is UP TO DATE or an OLDER WORLD that lacks something ([WorldAge]). A tap on a card goes on
## with that hero; DELETE asks first. Comes from HEROES on the title.

signal continue_requested(game: SavedGame)
signal back_requested

const HEADING := "HEROES"
const NO_NAME := "NO NAME YET"
## In font pixels: a card, what is between cards and around its text, a line, and the hero on it.
const WIDE := 165.0
const HIGH := 104.0
const GAP := 6.0
const PAD := 5.0
const LINE := 10.0
const HERO := 48.0

## Where the worlds are (tests).
var root: String = LandStore.FOLDER
var c_card := Color.html("#1a1c2c")
var c_fresh := Color.html("#a7f070")


class Card:
	extends RefCounted
	var game: SavedGame = null
	var picture: Texture2D = null
	## What its world lacks ("" = nothing).
	var lacks: String = ""


var _cards: Array[Card] = []
var _page: int = 0
var _per_page: int = 1
## The card whose hero DELETE asks about (-1 = none).
var _asking: int = -1


func _ready() -> void:
	super()
	_read()


func _read() -> void:
	_cards.clear()
	_asking = -1
	var def := WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	for g: SavedGame in SavedGame.all(root):
		var c := Card.new()
		c.game = g
		c.picture = HeroSprites.new(HeroSprites.roll(str(g.look.get("sex", "")), str(g.look.get("race", "")), int(g.look.get("seed", 0)))).texture("down", PaperDoll.walk_frame(false, 0.0))
		var missing := WorldAge.missing(g.folder, def)
		c.lacks = missing[0].text if not missing.is_empty() else ""
		_cards.append(c)


func _choose(key: String) -> void:
	var number := key.get_slice(":", 1).to_int()
	match key.get_slice(":", 0):
		"back":
			back_requested.emit()
		"more":
			_page += 1
			_asking = -1
		"go":
			continue_requested.emit(_cards[number].game)
		"delete":
			_asking = number
		"keep":
			_asking = -1
		"sure":
			LandStore.remove_world(_cards[number].game.folder)
			_read()
			if _cards.is_empty():
				back_requested.emit()


## "LEVEL 7 ELF".
static func about(game: SavedGame) -> String:
	return "LEVEL %d %s" % [game.level, str(game.look.get("race", "")).to_upper()]


## When that was, seen from [param now] (both unix seconds), [param bias] minutes from UTC.
static func played(at: int, now: int, bias: int) -> String:
	var days := floori((now + bias * 60) / 86400.0) - floori((at + bias * 60) / 86400.0)
	return "PLAYED TODAY" if days <= 0 else "PLAYED YESTERDAY" if days == 1 else "%d DAYS AGO" % days


func _draw() -> void:
	var size := get_viewport_rect().size
	_draw_background()
	if _font == null:
		return
	_choice_rects.clear()
	var area := _area()
	var u := maxf(1.0, floorf(minf(minf(size.x, size.y) / 180.0, size.x * 0.96 / WIDE)))
	var row := float(_font.height) + 6.0
	var top := 14.0 + _font.height * 2.0 + GAP
	var columns := clampi(floori((size.x / u - GAP) / (WIDE + GAP)), 1, 2)
	var rows := maxi(1, floori((area.size.y / u - top - row - 14.0) / (HIGH + GAP)))
	_per_page = columns * rows
	var pages := maxi(1, ceili(float(_cards.size()) / _per_page))
	_page = _page % pages
	var from := _page * _per_page
	var shown := mini(_per_page, _cards.size() - from)
	# Heading, cards and buttons together in the middle.
	var used_rows := ceili(float(shown) / columns)
	var high := top - 14.0 + used_rows * (HIGH + GAP) + row
	var y := floorf(area.position.y + (area.size.y - high * u) / 2.0)
	var across := mini(columns, shown) * (WIDE + GAP) - GAP
	_draw_panel(Rect2((size.x - across * u) / 2.0, y, across * u, high * u).grow(GAP * u), u)
	var x := floorf((size.x - PixelText.width(_font, HEADING) * 2.0 * u) / 2.0)
	PixelText.draw(self, _font, HEADING, Vector2(x, y) + Vector2.ONE * 2.0 * u, 2.0 * u, c_shadow)
	PixelText.draw(self, _font, HEADING, Vector2(x, y), 2.0 * u, c_gold)
	y += (top - 14.0) * u
	var in_row := mini(columns, shown)
	var left := floorf((size.x - (in_row * (WIDE + GAP) - GAP) * u) / 2.0)
	for k: int in shown:
		_draw_card(from + k, Rect2(left + k % columns * (WIDE + GAP) * u, y + k / columns * (HIGH + GAP) * u, WIDE * u, HIGH * u), u)
	y += used_rows * (HIGH + GAP) * u
	var buttons := {"back": "BACK"}
	if pages > 1:
		buttons["more"] = "MORE %d/%d" % [_page + 1, pages]
	_draw_button_row(y, u, buttons, "")


func _draw_card(number: int, area: Rect2, u: float) -> void:
	var c := _cards[number]
	var g := c.game
	var called := g.hero_name() if g.hero_name() != "" else NO_NAME
	draw_rect(area, c_gold if number == 0 else c_muted)
	draw_rect(area.grow(-u), c_card)
	var at := area.position + Vector2.ONE * PAD * u
	PixelText.draw(self, _font, called, at, 2.0 * u, c_gold)
	at.y += (_font.height * 2.0 + 5.0) * u
	var bottom := area.end.y - (PAD + _font.height + 6.0) * u
	if number == _asking:
		for line: String in PixelText.wrap("Delete this hero and their world for good?", int((WIDE - PAD * 2.0) / (_font.width + 1))):
			PixelText.draw(self, _font, line, at, u, c_white)
			at.y += LINE * u
		_draw_buttons(area, bottom, u, {"keep:%d" % number: "KEEP", "sure:%d" % number: "DELETE"}, "keep:%d" % number)
		return
	if c.picture != null:
		draw_texture_rect(c.picture, Rect2(at, Vector2.ONE * HERO * u), false)
	at.x += (HERO + PAD) * u
	var chars := int((WIDE - PAD * 3.0 - HERO) / (_font.width + 1))
	var lines: Array[Array] = [[about(g), c_white]]
	if g.place != "":
		for part: String in PixelText.wrap(g.place, chars).slice(0, 2):
			lines.append([part, c_white])
	lines.append([played(g.saved_at, int(Time.get_unix_time_from_system()), int(Time.get_time_zone_from_system().get("bias", 0))), c_muted.lightened(0.3)])
	lines.append(["UP TO DATE" if c.lacks == "" else "OLDER WORLD", c_fresh if c.lacks == "" else c_gold])
	for line: Array in lines:
		PixelText.draw(self, _font, str(line[0]), at, u, line[1])
		at.y += LINE * u
	if c.lacks != "":
		# Under the hero, over the whole card.
		PixelText.draw(self, _font, "Lacks " + c.lacks, Vector2(area.position.x + PAD * u, bottom - (_font.height + 4.0) * u), u, c_gold)
	_draw_buttons(area, bottom, u, {"continue": "CONTINUE", "delete:%d" % number: "DELETE"}, "continue")
	# All of the card goes on; its other button is found first.
	_choice_rects.erase("continue")
	_choice_rects["go:%d" % number] = area


func _draw_buttons(area: Rect2, top: float, u: float, labels: Dictionary, picked: String) -> void:
	_draw_button_row(top, u, labels, picked, area.get_center().x)
