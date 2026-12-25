class_name HeroView
extends PixelScreen
## The step between NEW GAME (or REPLAY) on the title and the game: make the hero. Pick
## MALE/FEMALE and a race, REROLL the rolled features, with or without the tutorial, then START, or BACK to the title. The
## picks are saved as they are made, so the last hero made is the one offered next time.

signal start_requested
signal back_requested

const HEADING := "YOUR HERO"
## With the tutorial's tips along the way, or without: the beginning is the same (David, Dec 25).
const TUTORIAL: Dictionary = {"tutorial:on": "TUTORIAL", "tutorial:off": "NO TUTORIAL"}
## The hero's and the heading's size, in button pixels.
const HERO_SCALE := 3.0
const HEADING_SCALE := 2.0

## Button id ("sex:<id>", "race:<id>") -> label.
var _sexes: Dictionary = {}
var _races: Dictionary = {}


func _ready() -> void:
	super()
	if _creation != null:
		_sexes = _labels("sex", _creation.sexes)
		_races = _labels("race", _creation.races)
	_show_hero()


func _labels(kind: String, choices: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in choices.keys():
		var choice: PaperDoll.Choice = choices[id]
		out["%s:%s" % [kind, id]] = choice.label
	return out


func _show_hero() -> void:
	_roll_hero(_settings.sex, _settings.race, _settings.look_seed)


func _choose(key: String) -> void:
	if key == "start":
		start_requested.emit()
		return
	if key == "back":
		back_requested.emit()
		return
	if key == "reroll":
		_settings.look_seed = randi()
	elif key.begins_with("sex:"):
		_settings.sex = key.trim_prefix("sex:")
	elif key.begins_with("race:"):
		_settings.race = key.trim_prefix("race:")
	elif key.begins_with("tutorial:"):
		_settings.tutorial = key == "tutorial:on"
	_settings.save()
	_show_hero()


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), c_background)
	if _font == null:
		return
	_choice_rects.clear()
	var glyph_h := float(_font.height)
	var gap := 4.0
	var hero_h := (glyph_h + 6.0) * HEADING_SCALE + (_hero_size.y + 2.0) * HERO_SCALE
	var rows_h := 5.0 * (glyph_h + 8.0) + 4.0 * gap
	var units_w := maxf(maxf(_row_units(_races), _row_units(TUTORIAL)), PixelText.width(_font, HEADING) * HEADING_SCALE)
	# The buttons under the hero, or beside it on a wide screen, so they are big enough for thumbs.
	var wide := size.x > size.y
	var units_h := maxf(hero_h, rows_h) if wide else hero_h + rows_h
	var column_w := size.x * 0.4 if wide else size.x
	var unit := maxf(1.0, floorf(minf(column_w * 0.8 / units_w, size.y * 0.92 / units_h)))
	var hero_x := size.x * 0.3 if wide else size.x / 2.0
	var rows_x := size.x * 0.7 if wide else size.x / 2.0
	var y := floorf((size.y - (hero_h if wide else units_h) * unit) / 2.0)

	var heading := HEADING_SCALE * unit
	var at := Vector2(floorf(hero_x - PixelText.width(_font, HEADING) * heading / 2.0), y)
	PixelText.draw(self, _font, HEADING, at + Vector2.ONE * heading, heading, c_shadow)
	PixelText.draw(self, _font, HEADING, at, heading, c_gold)
	y += (glyph_h + 6.0) * heading
	_draw_hero_preview(y, HERO_SCALE * unit, hero_x)

	y = floorf((size.y - rows_h * unit) / 2.0) if wide else y + (_hero_size.y + 2.0) * HERO_SCALE * unit
	y = _draw_button_row(y, unit, _sexes, "sex:" + _settings.sex, rows_x) + gap * unit
	y = _draw_button_row(y, unit, _races, "race:" + _settings.race, rows_x) + gap * unit
	y = _draw_button_row(y, unit, {"reroll": "REROLL"}, "", rows_x) + gap * unit
	y = _draw_button_row(y, unit, TUTORIAL, "tutorial:on" if _settings.tutorial else "tutorial:off", rows_x) + gap * unit
	_draw_button_row(y, unit, {"back": "BACK", "start": "START"}, "start", rows_x)
