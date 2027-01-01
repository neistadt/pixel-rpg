class_name HeroMenu
extends MenuScreen
## The player's own menu, behind the button with their face by the minimap (David, Dec 23): what
## there is to manage: points, skills, inventory, spells (for who has a staff or a wand), quests, settings and the tutorial.

signal points_wanted
signal skills_wanted
signal inventory_wanted
signal quests_wanted
signal spells_wanted
signal settings_wanted
## Watch the tip of a move again.
signal tip_wanted(id: String)

const WIDE := 176.0
## Held sideways, where the skills and the settings are beside the points and not under them.
const SIDEWAYS := 246.0
## Moves to watch side by side.
const IN_ROW := 3

var _world: GameWorld


func show_for(world: GameWorld) -> void:
	_world = world
	_open()


func _choose(id: String) -> void:
	if id == "done":
		close()
	elif id == "points":
		close()
		points_wanted.emit()
	elif id == "skills":
		close()
		skills_wanted.emit()
	elif id == "inventory":
		close()
		inventory_wanted.emit()
	elif id == "quests":
		close()
		quests_wanted.emit()
	elif id == "spells":
		close()
		spells_wanted.emit()
	elif id == "settings":
		close()
		settings_wanted.emit()
	elif id == "tutorial":
		# Switched on again it starts over.
		_world.tips.switch(not _world.tips.on)
		_world.note("tip", "on" if _world.tips.on else "off")
	elif id.begins_with("tip:"):
		tip_wanted.emit(id.trim_prefix("tip:"))


## The moves to watch again: those the player has seen or made.
func _moves() -> Array[TipDef]:
	var out: Array[TipDef] = []
	var tips := _world.tips
	for t: TipDef in tips.book.tips if tips.book != null else ([] as Array[TipDef]):
		if t.menu != "" and tips.knows(t.id):
			out.append(t)
	return out


func _draw() -> void:
	if not open:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), c_back)
	var u := _unit
	var wide := _screen.x > _screen.y
	var w := minf((SIDEWAYS if wide else WIDE) * u, _safe.size.x - 8.0 * u)
	var left := roundf(_safe.get_center().x - w / 2.0)
	var moves := _moves()
	var row := (BUTTON + 5.0) * u
	var rows := ceili(float(moves.size()) / IN_ROW)
	var total := 24.0 * u + row * (3.0 if wide else 4.0) + (12.0 * u + row * rows if rows > 0 else 0.0)
	var y := roundf(_safe.position.y + maxf(0.0, (_safe.size.y - total) / 2.0))
	_centered("Level %d" % _world.leveling.level, y, u * 2.0, c_gold)
	y += 24.0 * u
	var side := 58.0 * u
	var free := _world.stats.left(_world.leveling.level, _world.tuning())
	var fresh := _world.skills.left(_world.leveling.level, _world.tuning())
	var learn := _world.skills.any_to_learn(_world.leveling.level, _world.tuning())
	var skills := 74.0 * u
	if wide:
		_button("settings", "Settings", Rect2(left + w - side, y, side, BUTTON * u), true, c_box)
		_button("skills", "Skills: %d" % fresh if learn else "Skills", Rect2(left + w - side - 5.0 * u - skills, y, skills, BUTTON * u), true, c_gold if learn else c_box)
		side += skills + 5.0 * u
	else:
		_button("skills", "Learn a skill!" if learn else "Skills", Rect2(left, y + row, w - side - 5.0 * u, BUTTON * u), true, c_gold if learn else c_box)
		_button("settings", "Settings", Rect2(left + w - side, y + row, side, BUTTON * u), true, c_box)
		side = -5.0 * u
	_button("points", "Points" if free <= 0 else "Spend %d %s!" % [free, "point" if free == 1 else "points"], Rect2(left, y, w - side - 5.0 * u, BUTTON * u), true, c_gold if free > 0 else c_box)
	y += row if wide else row * 2.0
	var half := floorf((w - 5.0 * u) / 2.0)
	if _world.gear != null and _world.gear.has_magic():
		# The longest word gets the most room.
		var first := floorf((w - 10.0 * u) * 0.38)
		var rest := floorf((w - 10.0 * u - first) / 2.0)
		_button("inventory", "Inventory", Rect2(left, y, first, BUTTON * u), true, c_box)
		_button("spells", "Spells", Rect2(left + first + 5.0 * u, y, rest, BUTTON * u), true, c_box)
		_button("quests", "Quests", Rect2(left + w - rest, y, rest, BUTTON * u), true, c_box)
	else:
		_button("inventory", "Inventory", Rect2(left, y, half, BUTTON * u), true, c_box)
		_button("quests", "Quests", Rect2(left + w - half, y, half, BUTTON * u), true, c_box)
	y += row
	if not moves.is_empty():
		_centered("Watch a move again", y + 1.0 * u, u, c_muted)
		y += 12.0 * u
		var gap := 5.0 * u
		var each := floorf((w - gap * (IN_ROW - 1)) / IN_ROW)
		for i: int in moves.size():
			var at := Vector2(left + i % IN_ROW * (each + gap), y + i / IN_ROW * row)
			_button("tip:" + moves[i].id, moves[i].menu, Rect2(at.x, at.y, each, BUTTON * u), true, c_box)
		y += row * rows
	_button("tutorial", "Tutorial: " + ("on" if _world.tips.on else "off"), Rect2(left, y, half, BUTTON * u), true, c_box)
	_button("done", "DONE", Rect2(left + w - half, y, half, BUTTON * u), true, c_gold)
