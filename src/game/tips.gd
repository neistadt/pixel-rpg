class_name Tips
extends RefCounted
## The tutorial, as far as the rules go (David, Dec 23): notices when a move would help that the
## player hasn't made yet, and asks for its tip once ([member wanted]). Whoever shows it (the
## view pauses the game for it) says so with [method read]. What was seen and done is saved with
## the game.

## How often it looks around (s).
const LOOK_EVERY := 0.1
## Wandering off: this much farther from the sword than they have been (tiles). Some wake up far from it.
const OFF := 3.0
## In the log: a tip was tapped away before anyone could have looked at it.
const SKIPPED := "tip_skipped"
## The lesson about the inventory ([GearLesson]), the first time something could be swapped, whatever it is and wherever
## it is from (David, Dec 24), with no enemy within so many tiles.
const GEAR := "gear"
const GEAR_PEACE := 7.0
## The lesson about the skill trees ([method GearLesson.about_skills]): with a point to spend, once the hero has used all three
## kinds of weapons (David, Jan 1: the choice comes early), and it is quiet. At this level it comes anyway.
const SKILL := "skill"
## The lesson in the first chest the hero opens ([Chest], chest_lesson.json), where everything has to be taken (David, Jan 2).
const CHEST := "chest"
const SKILL_LATEST := 4

var book: TipDef.Book = null
var on: bool = false
## Tip id -> true: shown already, and moves the player has made.
var seen: Dictionary = {}
var done: Dictionary = {}
## The tip to show now, "" = none.
var wanted: String = ""
## What the lesson about the inventory is to be about, "" = the newest thing worth a look.
var about: String = ""
## World time from which there may be another one, and of the next look around.
var _quiet_until: float = 0.0
var _look_at: float = 0.0
## How near the hero has been to the sword (px).
var _nearest: float = INF


## From the beginning, as in a new game.
func restart(play: bool) -> void:
	on = play
	seen.clear()
	done.clear()
	wanted = ""
	about = ""
	_quiet_until = 0.0
	_look_at = 0.0
	_nearest = INF


## The one that was wanted is up (or was read).
func read(w: GameWorld) -> void:
	wanted = ""
	about = ""
	_quiet_until = w.time + (book.gap if book != null else 0.0)


## A row of the play log: did the player show that they know a move?
func saw(kind: String, what: String) -> void:
	if not on or book == null:
		return
	var row := (kind + " " + what).strip_edges()
	for t: TipDef in book.tips:
		if not done.has(t.id) and t.done_by.any(func(by: String) -> bool: return row.begins_with(by)):
			done[t.id] = true


func update(w: GameWorld) -> void:
	if not on or book == null or wanted != "" or w.time < _look_at:
		return
	_look_at = w.time + LOOK_EVERY
	# Not in the middle of a move.
	if w.time < _quiet_until or w.player.holding or w.is_dashing() or w.swim.active and not w.swim.in_mud or w.ledge_hop >= 0.0 or w.player.hp <= 0:
		return
	var wand := w.mission.bagged(w)
	if wand != "" and _foes(w, GEAR_PEACE * GridPhysics.TILE, false) == 0:
		# The way on needs it: once more on every visit, until they carry it.
		w.mission.reminded(w)
		seen[GEAR] = true
		wanted = GEAR
		about = wand
		w.note("tip", GEAR)
		return
	if waits_for_gear() and w.gear != null and w.gear.to_try() != "" and not w.swim.active and _foes(w, GEAR_PEACE * GridPhysics.TILE, false) == 0:
		seen[GEAR] = true
		wanted = GEAR
		w.note("tip", GEAR)
		return
	if _is_time_for_skills(w):
		seen[SKILL] = true
		wanted = SKILL
		w.note("tip", SKILL)
		return
	for t: TipDef in book.tips:
		if t.when == TipDef.ASKED or seen.has(t.id) or done.has(t.id) or t.after.any(func(id: String) -> bool: return not seen.has(id) and not done.has(id)):
			continue
		if w.swim.active != (t.when == "in_mud"):
			continue
		if _is_time(w, t):
			seen[t.id] = true
			wanted = t.id
			w.note("tip", t.id)
			return


## The lesson about the inventory is still to come.
func waits_for_gear() -> bool:
	return on and not seen.has(GEAR)


## The lesson about chests is still to come.
func waits_for_chest() -> bool:
	return on and book != null and not seen.has(CHEST)


## The lesson about the skill trees is still to come: until then nothing else points at them.
func waits_for_skills(w: GameWorld) -> bool:
	return on and book != null and w.skills.book != null and not seen.has(SKILL) and w.skills.learned.is_empty()


func _is_time_for_skills(w: GameWorld) -> bool:
	if not waits_for_skills(w) or not w.skills.any_to_learn(w.leveling.level, w.tuning()) or w.swim.active:
		return false
	var m := w.mission
	if w.leveling.level < SKILL_LATEST and w.skills.missing() != "":
		return false
	# Not while the pet is being tamed: on the way home with it.
	if m.talk != null or m.recovery.in_bed or m.cart.ice.since_gone < CartStop.PAUSE or m.rescue.step == Rescue.Step.UNLOCKED:
		return false
	if w.map.home != null and w.map.windowed and w._in_fort == w.map.home.den:
		return false
	return _foes(w, GEAR_PEACE * GridPhysics.TILE, false) == 0


func _is_time(w: GameWorld, t: TipDef) -> bool:
	var reach := t.distance * GridPhysics.TILE
	match t.when:
		"left_sword":
			if not w.weapon.unarmed:
				return false
			for k: Actors.Pickup in w.pickups:
				if k.def.weapon != "":
					var far := Vector2(k.x - w.player.x, k.y - w.player.y).length()
					_nearest = minf(_nearest, far)
					return far >= maxf(reach, _nearest + OFF * GridPhysics.TILE)
			return false
		"fists_blocked":
			return w.weapon.unarmed and _foes(w, reach, true) > 0
		"in_mud":
			return w.swim.in_mud
		"has_shield":
			# The first one, from anywhere (David, Dec 24: tips come with actions, not with the story), once it is quiet.
			return w.has_shield() and _foes(w, reach, false) == 0
		"two_weapons":
			return w.gear != null and w.gear.has_two_weapons() and _foes(w, reach, false) == 0
		"bow_in_hand":
			return w.weapon.ranged and w.arrows_left > 0 and w.arrows_equipped and _foes(w, reach, false) == 0
		"magic_in_hand":
			return w.weapon.magic and not w.magic.book.is_empty() and _foes(w, reach, false) == 0
		"muddy":
			# Once they have the breath for it.
			return w.mud.coat > 0.3 and not w.weapon.unarmed and w.charge_levels() > 0 and not w.weapon.ranged and w.stamina.value > w.stamina.most * 0.7
		"foe_near", "crowd":
			return not w.weapon.unarmed and w.charge_levels() > 0 and not w.weapon.ranged and _foes(w, reach, false) >= t.foes
	return false


## How many are within [param reach] that a fight could be with.
func _foes(w: GameWorld, reach: float, only_blockers: bool) -> int:
	var n := 0
	for e: Actors.Enemy in w.enemies:
		if Vector2(e.x - w.player.x, e.y - w.player.y).length() > reach or Wildlife.is_hidden(e):
			continue
		var fights := e.def.fist_proof or not only_blockers and not Wildlife.harmless(e)
		if fights and w.in_sight(e.x, e.y):
			n += 1
	return n


func to_dict() -> Dictionary:
	return {"on": on, "seen": seen.keys(), "done": done.keys()}


## Games from before there was a tutorial go on without it.
func apply_dict(d: Dictionary) -> void:
	restart(bool(d.get("on", false)))
	for id: String in d.get("seen", []):
		seen[id] = true
	for id: String in d.get("done", []):
		done[id] = true
