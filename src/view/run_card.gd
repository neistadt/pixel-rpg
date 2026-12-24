class_name RunCard
extends Control
## One bot run on the list of [RunsView], or a kind of bot to watch live: the hero who plays, with a
## mark for how good the bot is, how the run ended, and on which build it was played. The picked
## card says more. It draws itself once, so that the list scrolls smoothly.

const LIVE := "live"
## How good a bot is: its color, how many of three pips, and what to expect.
const SKILLS: Dictionary = {"clumsy": ["#ef7d57", 1, "misses a lot"], "average": ["#73eff7", 2, "like most people"], "skilled": ["#ffcd75", 3, "quick and precise"]}
## In font pixels: around everything, between lines, the hero, and the text beside them (17 letters).
const PAD := 3
const GAP := 4
const HERO := 24
const TEXT := 101

## Looks and weapons drawn before, for all cards.
static var _pictures: Dictionary = {}

var info: Dictionary
var picked: bool = false:
	set(value):
		if picked != value:
			picked = value
			_measure()
var _font: PixelAssets.PixelFont
var _unit: float


func _init(of: Dictionary, font: PixelAssets.PixelFont) -> void:
	info = of
	_font = font
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## How wide a card is, in font pixels.
static func units() -> int:
	return PAD + HERO + PAD + TEXT + PAD


func fit(width: float, unit: float) -> void:
	_unit = unit
	custom_minimum_size.x = width
	_measure()


func _measure() -> void:
	var lines := texts(info, picked).size()
	# Room for the hero and the pips below, too.
	custom_minimum_size.y = maxf(lines * _font.height + (lines - 1) * GAP, HERO + 6) * _unit + 2.0 * PAD * _unit
	queue_redraw()


## What it says, line by line. The first is how it ended, with the time it took at the right; the second
## the kind of bot.
static func texts(of: Dictionary, more: bool) -> Array[String]:
	var out: Array[String] = []
	var kind := str(of.get("kind", ""))
	if kind == LIVE:
		var skill := str(of.get("skill", ""))
		out.assign([skill, SKILLS[skill][2] if SKILLS.has(skill) else ""])
		return out
	out.assign([str(of.get("result", "")), str(of.get("skill", ""))])
	var strength := "LV %d, " % int(of.get("level", 1))
	if kind == BotRun.JOURNEY:
		var deaths := int(of.get("deaths", 0))
		out.append(strength + "%d death%s" % [deaths, "" if deaths == 1 else "s"])
		if more:
			var found := float(of.get("dungeon_at", -1.0))
			out.append("no dungeon found" if found < 0.0 else "dungeon at " + ReplayBar.clock(found))
	else:
		var foes := str(of.get("foes", ""))
		if foes != "":
			out.append_array(PixelText.wrap(foes.replace(" ", " + ").replace("_", " "), 17))
		if more or foes == "":
			out.append(strength + "HP %d/%d" % [int(of.get("hp", 0)), int(of.get("hp_max", 0))])
	var when := ReplayBar.made(of).split(", ")
	var time := when[-1] if when[-1].ends_with("M") else ""
	var day := " ".join(Array(when).filter(func(part: String) -> bool: return part != time))
	if day != "":
		out.append(day)
	if more and time != "":
		out.append("at " + time)
	return out


func _draw() -> void:
	var u := _unit
	var skill: Array = SKILLS.get(str(info.get("skill", "")), ["#f4f4f4", 0, ""])
	var color := Color.html(str(skill[0]))
	draw_rect(Rect2(Vector2.ZERO, size), Color.html("#ffcd75") if picked else Color.html("#1a1c2c"))
	if picked:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-u), Color.html("#333c57"))
	# The hero, with the pips below.
	var at := Vector2(PAD, PAD) * u
	draw_rect(Rect2(at, Vector2(HERO, HERO) * u), Color(color, 0.25))
	var hero := _hero_of(info)
	if hero != null:
		draw_texture_rect(hero, Rect2(at, Vector2(HERO, HERO) * u), false)
	for i: int in 3:
		var pip := Rect2(at + Vector2(i * 8.0 + 1.0, HERO + 2.0) * u, Vector2(6.0, 3.0) * u)
		draw_rect(pip, color if i < int(skill[1]) else Color.html("#566c86"))
	var x := (PAD + HERO + PAD) * u
	var y := PAD * u
	var live := str(info.get("kind", "")) == LIVE
	var lines := texts(info, picked)
	for i: int in lines.size():
		var shade := Color.html("#f4f4f4")
		if i == (0 if live else 1):
			shade = color
			var after := x + (PixelText.width(_font, lines[i]) + 5.0) * u
			for picture: Texture2D in _weapons_of(str(info.get("style", ""))):
				var box := Vector2(picture.get_size()) * u * (10.0 / picture.get_height())
				draw_texture_rect(picture, Rect2(Vector2(after, y - 1.5 * u).round(), box), false)
				after += box.x + 3.0 * u
		elif i == 0:
			shade = _color_of(str(info.get("result", "")))
			var time := ReplayBar.clock(float(info.get("seconds", 0.0)))
			PixelText.draw(self, _font, time, Vector2(size.x - (PAD + PixelText.width(_font, time)) * u, y), u, Color.html("#f4f4f4"))
		elif lines[i].begins_with("build") or i == lines.size() - 1 and not live:
			shade = Color.html("#94b0c2")
		PixelText.draw(self, _font, lines[i], Vector2(x, y), u, shade)
		y += (_font.height + GAP) * u


static func _color_of(result: String) -> Color:
	match result:
		"boss beaten", "won":
			return Color.html("#a7f070")
		"died":
			return Color.html("#ef7d57")
	return Color.html("#f4f4f4")


## The hero of this run, as [BotRun] rolled them.
static func _hero_of(of: Dictionary) -> Texture2D:
	var look_seed := int(of.get("seed", 1))
	var key := "hero %d" % look_seed
	if not _pictures.has(key):
		var who := BotRun.look_for(look_seed)
		var look := HeroSprites.roll(str(who["sex"]), str(who["race"]), look_seed)
		var parts := PaperDoll.parse_parts(PixelAssets.read_text(HeroSprites.PARTS_PATH))
		var ramps := PaperDoll.parse_ramps(PixelAssets.read_text(HeroSprites.RAMPS_PATH))
		var sprite := PaperDoll.compose(parts, ramps, look, "down", 0) if parts != null and look != null else null
		_pictures[key] = PixelAssets.make_texture(sprite) if sprite != null else null
	return _pictures[key]


static func _weapons_of(style: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var files: Array[String] = []
	if style == "":
		return out
	if style != "bow":
		files.append("sword_diag")
	if style != "sword":
		files.append("bow_icon")
	for file: String in files:
		if not _pictures.has(file):
			_pictures[file] = PixelAssets.make_texture(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/%s.json" % file)))
		out.append(_pictures[file])
	return out
