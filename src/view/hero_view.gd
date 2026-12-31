class_name HeroView
extends PixelScreen
## The step between NEW GAME (or REPLAY) on the title and the game: make the hero. Pick
## MALE/FEMALE and a race, REROLL the rolled features, type a name or take one that is suggested, with or without the tutorial, then START, or BACK to the title. The
## picks are saved as they are made, so the last hero made is the one offered next time. Says so if starting costs an older
## hero their world. With [member naming] it only asks a hero from before there were names what they are called.

signal start_requested
signal back_requested

const HEADING := "YOUR HERO"
const ASK_NAME := "YOUR NAME?"
## The box for the name: room for the longest one and the cursor.
const NAME_WIDE := (Acquaintances.MOST_LETTERS + 1) * 6.0 + 8.0
## With the tutorial's tips along the way, or without: the beginning is the same (David, Dec 25).
const TUTORIAL: Dictionary = {"tutorial:on": "TUTORIAL", "tutorial:off": "NO TUTORIAL"}
## The hero's and the heading's size, in button pixels.
const HERO_SCALE := 3.0
const HEADING_SCALE := 2.0
## Between the edge of the panel and what is on it, in button pixels.
const EDGE := 5.0
## The notice is this much smaller than the buttons.
const NOTICE := 0.67

## Button id ("sex:<id>", "race:<id>") -> label.
var _sexes: Dictionary = {}
var _races: Dictionary = {}
## The game to go on with, whose hero has no name yet; null: a new hero.
var naming: SavedGame = null
var _name: String = ""
## Takes what is typed, unseen: the name is drawn like everything else here.
var _typed: LineEdit
var _typing: bool = false
var _had_keyboard: bool = false
## Dev screenshots: typing, over a keyboard this high (px).
var keyboard_override: int = 0
## Whose world goes when this one begins ("" = nobody's).
var _notice: String = ""


func _ready() -> void:
	super()
	if _creation != null:
		_sexes = _labels("sex", _creation.sexes)
		_races = _labels("race", _creation.races)
	_typed = LineEdit.new()
	_typed.max_length = Acquaintances.MOST_LETTERS
	_typed.modulate.a = 0.0
	_typed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_typed.context_menu_enabled = false
	_typed.text_submitted.connect(func(_t: String) -> void: stop_typing())
	add_child(_typed)
	_name = _settings.hero_name
	if naming != null or _name == "" or (not _settings.same_world and _is_suggested(_name)):
		_suggest()
	if naming == null:
		_notice = notice()
	_show_hero()
	if keyboard_override > 0:
		_start_typing()


func _labels(kind: String, choices: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in choices.keys():
		var choice: PaperDoll.Choice = choices[id]
		out["%s:%s" % [kind, id]] = choice.label
	return out


func _show_hero() -> void:
	_roll_hero(_sex(), _race(), _settings.look_seed if naming == null else int(naming.look.get("seed", 0)))


func _sex() -> String:
	return _settings.sex if naming == null else str(naming.look.get("sex", ""))


func _race() -> String:
	return _settings.race if naming == null else str(naming.look.get("race", ""))


# ------------------------------------------------------------------ the name

func _suggest() -> void:
	if _creation != null:
		_name_them(_creation.suggest_name(_sex(), _race(), _name))


func _is_suggested(called: String) -> bool:
	return _creation != null and _creation.names.values().any(func(by_sex: Dictionary) -> bool: return by_sex.values().any(func(list: Array) -> bool: return list.has(called)))


func _name_them(called: String) -> void:
	_name = called
	if naming == null:
		_settings.hero_name = called
		_settings.save()


func _start_typing() -> void:
	_typing = true
	_had_keyboard = false
	_typed.text = ""
	_typed.edit()


## True if there was something to stop. Nothing typed: they keep the name they had.
func stop_typing() -> bool:
	if not _typing:
		return false
	_typing = false
	_typed.unedit()
	_typed.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	var called := Acquaintances.clean(_typed.text)
	if called != "":
		_name_them(called)
	return true


func _keyboard() -> int:
	if keyboard_override > 0:
		return keyboard_override
	return DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0


func _process(delta: float) -> void:
	super(delta)
	if not _typing:
		return
	# Put away with the phone's own button.
	if _keyboard() > 0:
		_had_keyboard = true
	elif _had_keyboard:
		stop_typing()


## What starting this game costs an older hero: only so many worlds are kept, and REPLAY takes over the world it is in.
func notice(root: String = LandStore.FOLDER) -> String:
	var lines: Array[String] = []
	var current := _settings.world_folder if _settings.same_world else ""
	var there := SavedGame.read(current) if current != "" else null
	if there != null:
		lines.append("%s lives in this world and will be replaced." % _called(there))
	var keep := Stores.TuningStore.new(PixelAssets.read_text("res://assets/tuning/defaults.json")).current.worlds_kept
	var gone: Array[String] = []
	for folder: String in LandStore.too_many(keep, current, root):
		var game := SavedGame.read(folder)
		if game != null:
			gone.append(_called(game))
	if not gone.is_empty():
		lines.append("Only %d heroes are kept. Starting deletes %s." % [keep, " and ".join(gone)])
	return " ".join(lines)


static func _called(game: SavedGame) -> String:
	return game.hero_name() if game.hero_name() != "" else "an old hero without a name"


# ------------------------------------------------------------------ buttons


func _choose(key: String) -> void:
	if key == "done":
		stop_typing()
		return
	if key == "start":
		if naming != null:
			naming.look["name"] = _name
		start_requested.emit()
		return
	if key == "name":
		_start_typing()
		return
	if key == "suggest":
		_suggest()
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
	if (key.begins_with("sex:") or key.begins_with("race:")) and _is_suggested(_name):
		_name = ""
		_suggest()
	_settings.save()
	_show_hero()


## What is typed, over the keyboard.
func _draw_typing(size: Vector2) -> void:
	var top := _area().position.y
	var room := size.y - _keyboard() - top
	var row := float(_font.height) + 8.0
	var unit := maxf(1.0, floorf(minf(size.x * 0.8 / NAME_WIDE, room * 0.8 / (row * 3.0 + 8.0))))
	var y := floorf(top + (room - (row * 3.0 + 8.0) * unit) / 2.0)
	var x := size.x / 2.0
	_draw_panel(Rect2(x - NAME_WIDE * unit / 2.0, y, NAME_WIDE * unit, (row * 3.0 + 2.0) * unit).grow(8.0 * unit), unit)
	PixelText.draw(self, _font, ASK_NAME, Vector2(floorf(x - PixelText.width(_font, ASK_NAME) * unit / 2.0), y), unit, c_gold)
	y = _draw_name(y + row * unit, unit, Acquaintances.clean(_typed.text), x - NAME_WIDE * unit / 2.0) + 4.0 * unit
	_draw_button_row(y, unit, {"done": "DONE"}, "done", x)


## The box with the name in it. Returns the next row's top.
func _draw_name(top: float, unit: float, called: String, left: float) -> float:
	var box := Rect2(floorf(left), top, NAME_WIDE * unit, (_font.height + 6.0) * unit)
	draw_rect(box, c_gold)
	draw_rect(box.grow(-unit), c_outline)
	var at := box.position + Vector2(4.0, 3.0) * unit
	PixelText.draw(self, _font, called, at, unit, c_white)
	if _typing and int(Time.get_ticks_msec() / 400) % 2 == 0:
		draw_rect(Rect2(at + Vector2(PixelText.width(_font, called) + (1.0 if called != "" else 0.0), 0.0) * unit, Vector2(1.0, _font.height) * unit), c_gold)
	if not _typing:
		_choice_rects["name"] = box
	return top + box.size.y + 2.0 * unit


func _draw() -> void:
	var size := get_viewport_rect().size
	_draw_background()
	if _font == null:
		return
	_choice_rects.clear()
	if _typing:
		_draw_typing(size)
		return
	var glyph_h := float(_font.height)
	var gap := 4.0
	var heading_text := HEADING if naming == null else ASK_NAME
	var row_count := 6.0 if naming == null else 2.0
	var suggest := {"suggest": "OTHER"}
	var name_w := NAME_WIDE + 4.0 + _row_units(suggest)
	var hero_h := (glyph_h + 6.0) * HEADING_SCALE + (_hero_size.y + 2.0) * HERO_SCALE
	var rows_h := row_count * (glyph_h + 8.0) + (row_count - 1.0) * gap
	var units_w := maxf(maxf(maxf(_row_units(_races), _row_units(TUTORIAL)), name_w), PixelText.width(_font, heading_text) * HEADING_SCALE)
	# The buttons under the hero, or beside it on a wide screen, so they are big enough for thumbs.
	var area := _area()
	var wide := size.x > size.y
	var units_h := maxf(hero_h, rows_h) if wide else hero_h + rows_h
	var column_w := size.x * 0.44 if wide else size.x
	# The notice is a little smaller than the rest, over the panel's whole width, below everything.
	var notice_w := units_w * (2.0 if wide else 1.0) / NOTICE
	var lines := PixelText.wrap(_notice, int(notice_w / (_font.width + 1))) if _notice != "" else PackedStringArray()
	var notice_h := (lines.size() * (glyph_h + 3.0) * NOTICE + 4.0) if not lines.is_empty() else 0.0
	var unit := maxf(1.0, floorf(minf(column_w * 0.9 / units_w, area.size.y * 0.94 / (units_h + notice_h + 2.0 * EDGE))))
	var hero_x := size.x * 0.3 if wide else size.x / 2.0
	var rows_x := size.x * 0.7 if wide else size.x / 2.0
	var top := floorf(area.position.y + (area.size.y - (units_h + notice_h) * unit) / 2.0)
	var y := top + floorf((units_h - hero_h) * unit / 2.0) if wide else top
	var panel_w := (rows_x - hero_x) + units_w * unit
	_draw_panel(Rect2((hero_x + rows_x - panel_w) / 2.0, top, panel_w, (units_h + notice_h) * unit).grow(EDGE * unit), unit)

	var heading := HEADING_SCALE * unit
	var at := Vector2(floorf(hero_x - PixelText.width(_font, heading_text) * heading / 2.0), y)
	PixelText.draw(self, _font, heading_text, at + Vector2.ONE * heading, heading, c_shadow)
	PixelText.draw(self, _font, heading_text, at, heading, c_gold)
	y += (glyph_h + 6.0) * heading
	_draw_hero_preview(y, HERO_SCALE * unit, hero_x)

	y = top + floorf((units_h - rows_h) * unit / 2.0) if wide else y + (_hero_size.y + 2.0) * HERO_SCALE * unit
	if naming == null:
		y = _draw_button_row(y, unit, _sexes, "sex:" + _settings.sex, rows_x) + gap * unit
		y = _draw_button_row(y, unit, _races, "race:" + _settings.race, rows_x) + gap * unit
		y = _draw_button_row(y, unit, {"reroll": "REROLL"}, "", rows_x) + gap * unit
	var name_x := rows_x - name_w * unit / 2.0
	_draw_button_row(y, unit, suggest, "", name_x + (NAME_WIDE + 4.0 + _row_units(suggest) / 2.0) * unit)
	y = _draw_name(y, unit, _name, name_x) + gap * unit
	if naming == null:
		y = _draw_button_row(y, unit, TUTORIAL, "tutorial:on" if _settings.tutorial else "tutorial:off", rows_x) + gap * unit
	y = _draw_button_row(y, unit, {"back": "BACK", "start": "START" if naming == null else "CONTINUE"}, "start", rows_x)
	var tiny := maxf(1.0, floorf(unit * NOTICE))
	y = top + units_h * unit + 2.0 * unit
	for line: String in lines:
		PixelText.draw(self, _font, line, Vector2(floorf((size.x - PixelText.width(_font, line) * tiny) / 2.0), y), tiny, c_gold)
		y += (glyph_h + 3.0) * tiny
