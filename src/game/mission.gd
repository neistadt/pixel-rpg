class_name Mission
extends RefCounted
## The first mission (David, Dec 23): a neighbor of the hero's own people knows
## something about the storm, but their pet is gone. The hero offers help, gets a shield and learns to
## block with it, and has the ruins the pet ran to marked on the map ([Rescue]). With the pet back home
## they hear everything the neighbor knows. What is said is the story of
## this game ([MissionBook]); while somebody talks the world stands still. Saved with the game.

enum Stage { NONE, ASKED, PRACTICE, SEARCH, DONE }
const STAGE_NAMES: Array[String] = ["none", "asked", "practice", "search", "done"]
## How near the hero has to be (px) to talk, to read the signpost and to hear them mutter.
const TALK_REACH := 34.0
const READ_REACH := 28.0
const HEAR_REACH := 120.0
## Nobody chats with an enemy this near (px).
const DANGER := 88.0
const SHIELD := "old_shield"
## Experience for bringing the pet home.
const REWARD := 40
## The lesson: how many throws to block, how long between them, how they fly, and how far away the
## hero may walk before it is over (px).
const THROWS := 3
const THROW_EVERY := 1.7
const FIRST_THROW := 1.4
const THROW_SPEED := 95.0
const LEAVE := 130.0
const BARK_EVERY := 11.0
const BARK_FOR := 3.6


## What is being said, page by page, and what the hero can answer after the last one.
class Talk:
	extends RefCounted
	## Whose words: "person" or "sign".
	var who: String = "person"
	var pages: Array[String] = []
	var page: int = 0
	## Answers: what each does ([method Mission.choose]) and its words.
	var ids: Array[String] = []
	var answers: Array[String] = []
	## What happens when it closes.
	var then: String = ""

	func is_last() -> bool:
		return page >= pages.size() - 1

	func text() -> String:
		return pages[page] if page < pages.size() else ""


var book: MissionBook = null
## Empty: nobody lives here (an older world, or a dungeon by itself).
var story: Dictionary = {}
var stage: Stage = Stage.NONE
var talk: Talk = null
var rescue: Rescue = Rescue.new()
## Throws blocked in this lesson, and in how long the next one comes.
var blocked: int = 0
var _throw_in: float = 0.0
var _missed: int = 0
## How often they were asked about the storm since, and spoken to.
var _told: int = 0
var _met: int = 0
## The marks on the hero's map: "home", "ruins".
var marked: Array[String] = []
var _found: bool = false
## What they are muttering, and for how much longer (s).
var bark: String = ""
var bark_left: float = 0.0
var _bark_in: float = 2.0
var _barks: int = 0
## They already spoke up by themselves this time around (TUNE).
var _spoke: bool = false
## It is all over; another lesson doesn't change that.
var _was_done: bool = false


func reset() -> void:
	story = {}
	stage = Stage.NONE
	talk = null
	rescue.reset()
	blocked = 0
	_missed = 0
	_told = 0
	_met = 0
	marked.clear()
	_found = false
	bark = ""
	bark_left = 0.0
	_bark_in = 2.0
	_barks = 0
	_spoke = false
	_was_done = false


## The hero came to the land of [param w]: the first time somebody lives there and has a story.
func settle(w: GameWorld) -> void:
	if book == null or w.map.home == null or int(story.get("lines", 0)) >= MissionBook.LINES:
		return
	var race := str(w.look.get("race", "human"))
	var rolled := book.roll(race, w.map.home.kind, hash([w.world_seed(), int(w.look.get("seed", 0)), race, "first mission"]))
	# A game from before the words changed keeps its people and gets the new words.
	if story.is_empty() or (story["npc"] == rolled["npc"] and story["pet"] == rolled["pet"] and story["name"] == rolled["name"]):
		story = rolled
	else:
		rolled.merge(story, true)
		rolled["lines"] = MissionBook.LINES
		story = rolled


# ------------------------------------------------------------------ where

func _home(w: GameWorld) -> Homestead:
	return w.map.home if w.map.windowed and w.below == null and not story.is_empty() else null


static func _spot(w: GameWorld, tile: Vector2i) -> Vector2:
	return (Vector2(tile - w.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE


## Where the neighbor stands (px on the map), or INF.
func person_at(w: GameWorld) -> Vector2:
	var home := _home(w)
	return _spot(w, home.person) if home != null else Vector2.INF


## Who the hero could talk to right now, instead of swinging: "person", "sign" or "" for nobody.
func near(w: GameWorld) -> String:
	var home := _home(w)
	if home == null or talk != null or stage == Stage.PRACTICE or w.swim.active or w.ledge_hop >= 0.0 or w.player.hp <= 0 or w.is_dashing():
		return ""
	var at := Vector2(w.player.x, w.player.y)
	var what := "person" if at.distance_to(_spot(w, home.person)) < TALK_REACH else "sign" if at.distance_to(_spot(w, home.post)) < READ_REACH else ""
	if rescue.can_open_chest(w):
		what = "chest"
	return what if what != "" and not _is_danger(w) else ""


## The neighbor has something new to say.
func has_news() -> bool:
	return stage <= Stage.ASKED or (rescue.step == Rescue.Step.HOME and stage != Stage.DONE)


static func _is_danger(w: GameWorld) -> bool:
	for e: Actors.Enemy in w.enemies:
		if Vector2(e.x - w.player.x, e.y - w.player.y).length() < DANGER and not Wildlife.harmless(e) and not Wildlife.is_hidden(e):
			return true
	return false


## The places marked on the hero's map: id -> tile in the world.
func marks(w: GameWorld) -> Dictionary[String, Vector2i]:
	var out: Dictionary[String, Vector2i] = {}
	var home := w.land.store.start_home() if w.land != null and not story.is_empty() else null
	if home != null:
		for id: String in marked:
			out[id] = home.person if id == "home" else home.arena()
	return out


## The mark to go to now ("" = none).
func goal() -> String:
	var to := "home" if rescue.is_friend() else "ruins"
	return to if stage == Stage.SEARCH and marked.has(to) else ""


## The hero has been to the ruins.
func reached() -> bool:
	return _found


func label(mark: String) -> String:
	return "%s's %s" % [story["npc"], story["place"]] if mark == "home" else str(story["ruins"]).trim_prefix("the ")


func _mark(w: GameWorld, id: String) -> void:
	if not marked.has(id):
		marked.append(id)
		w.note("mission", "marked " + id)


# ------------------------------------------------------------------ talking

## Speaks to whoever is near, or reads the sign. False: nobody there.
func start(w: GameWorld) -> bool:
	var who := near(w)
	if who == "":
		return false
	w.cancel_charge()
	w.has_move_target = false
	w.player.vx = 0.0
	w.player.vy = 0.0
	var there := _spot(w, w.map.home.person if who == "person" else rescue.chest if who == "chest" else w.map.home.post) - Vector2(w.player.x, w.player.y)
	if there.length() > 1.0:
		w.player.aim = there.normalized()
		w.player.facing_left = there.x < 0.0
	bark_left = 0.0
	if who == "sign":
		_say(_list("sign"), [])
		talk.who = "sign"
		w.note("sign", str(story["place"]))
		_go_on(w)
		return true
	if who == "chest":
		rescue.open_chest(w)
		_say(_list("chest"), [])
		talk.who = "chest"
		_go_on(w)
		return true
	_met += 1
	w.note("talk", "met " + STAGE_NAMES[stage], _met)
	_mark(w, "home")
	if rescue.step == Rescue.Step.HOME and stage != Stage.DONE:
		_say(_list("reunion"), ["truth"])
		_go_on(w)
		return true
	match stage:
		Stage.DONE:
			_say([_nth("after", _met)], ["practice", "bye"])
		Stage.NONE:
			_say([str(story["hello"])], ["storm", "all_right"])
		Stage.ASKED:
			_say([_nth("again", _met)], ["offer", "ruins", "not_now"])
		_:
			_ask_again([_nth("again", _met)])
	_go_on(w)
	return true


func _list(key: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(story[key] as Array)
	return out


func _nth(key: String, n: int) -> String:
	var list: Array = story[key]
	return str(list[n % list.size()])


func _say(pages: Array[String], answers: Array[String], then: String = "") -> void:
	talk = Talk.new()
	talk.pages = pages
	talk.then = then
	talk.ids = answers
	for id: String in answers:
		talk.answers.append(str(story["hero_" + id]))


## Out looking for the pet: what else there is to talk about.
func _ask_again(pages: Array[String]) -> void:
	var answers: Array[String] = ["where"]
	if _told < (story["more"] as Array).size():
		answers.append("more")
	answers.append("practice")
	answers.append("bye")
	_say(pages, answers)


## The next page, or the end of the talk if there is nothing to answer.
func next(w: GameWorld) -> void:
	if talk == null:
		return
	if not talk.is_last():
		talk.page += 1
		_go_on(w)
	elif talk.ids.is_empty():
		var then := talk.then
		talk = null
		w.sound("talkEnd")
		_after(w, then)


func _go_on(w: GameWorld) -> void:
	w.sound("talk")


## The hero gives answer number [param index].
func choose(w: GameWorld, index: int) -> void:
	if talk == null or not talk.is_last() or index < 0 or index >= talk.ids.size():
		return
	var id := talk.ids[index]
	w.note("talk", id)
	match id:
		"all_right":
			_say([str(story["fine"])], ["storm"])
		"storm":
			_say(_list("storm"), ["what_happened"])
		"what_happened":
			stage = Stage.ASKED
			_say(_list("loss"), ["offer", "ruins", "not_now"])
		"ruins":
			_say([str(story["lore"])], ["offer", "not_now"])
		"not_now":
			_say([str(story["no"])], [])
		"offer":
			_say([str(story["thanks"]), str(story["shield"]), str(story["mark"]), str(story["jumpy"]), str(story["teach"])], [], "lesson")
		"truth":
			_say(_list("truth"), [], "done")
		"where":
			_ask_again([str(story["where"])])
		"more":
			_told += 1
			_ask_again([_nth("more", _told - 1)])
		"practice":
			_say([str(story["teach"])], [], "practice")
		"bye":
			_say([_nth("farewell", _met) if stage == Stage.DONE else str(story["bye"])], [])
	_go_on(w)


func _after(w: GameWorld, then: String) -> void:
	match then:
		"lesson":
			_give_shield(w)
			_mark(w, "ruins")
			_start_lesson(w)
		"practice":
			_start_lesson(w)
		"done":
			_finish(w)
		"search":
			if stage == Stage.DONE or _was_done:
				stage = Stage.DONE
				return
			stage = Stage.SEARCH
			w.note("mission", "search " + str(story["pet"]))
	# There is something to lose now.
	w.save_wanted = true


## The pet is home and everything is said.
func _finish(w: GameWorld) -> void:
	stage = Stage.DONE
	_was_done = true
	# Whoever went to the ruins by themselves gets it now.
	if w.gear != null and not w.gear.has_any("Shield"):
		_give_shield(w)
	w.player.hp = w.player.max_hp
	w.leveling.add(w, REWARD)
	w.note("mission", "done", REWARD)


func _give_shield(w: GameWorld) -> void:
	if w.gear == null:
		return
	# Whoever found something better on the way keeps it.
	if not w.gear.has_any("Shield") and w.gear.take_shield(SHIELD):
		w.gear.give_to(w)
		w.gear_changed = true
	w.sound("pickup")
	w.note("mission", "shield " + (w.shield.id if w.shield_equipped else "none"))


# ------------------------------------------------------------------ the lesson

func _start_lesson(w: GameWorld) -> void:
	blocked = 0
	_missed = 0
	_throw_in = FIRST_THROW
	# Nothing to learn with both hands on something else, or with shields switched off.
	if not w.has_shield():
		_after(w, "search")
		return
	stage = Stage.PRACTICE


func _update_lesson(w: GameWorld, dt: float) -> void:
	var from := person_at(w)
	var to := Vector2(w.player.x, w.player.y) - from
	if to.length() > LEAVE:
		_bark(_nth("farewell", _met) if _was_done else str(story["leaves"]))
		w.note("lesson", "left", blocked)
		_after(w, "search")
		return
	if _is_danger(w) or w.shots.any(func(s: Actors.Shot) -> bool: return s.harmless):
		return
	_throw_in -= dt
	if _throw_in > 0.0:
		return
	_throw_in = THROW_EVERY
	w.shots.append(thrown(from, to))
	w.sound("throw")


## Something soft, on its way from [param from] over [param to] (px).
static func thrown(from: Vector2, to: Vector2) -> Actors.Shot:
	var dir := to.normalized() if to.length() > 0.01 else Vector2(0.0, -1.0)
	var shot := Actors.Shot.new(from.x + dir.x * 8.0, from.y + dir.y * 8.0, dir, THROW_SPEED, to.length() + 40.0)
	shot.damage = 0
	shot.size = 3.0
	shot.source = "a throw"
	shot.harmless = true
	return shot


## A throw came down on the shield, or on the hero.
func caught(w: GameWorld, by_shield: bool) -> void:
	w.note("lesson", "blocked" if by_shield else "missed")
	if stage != Stage.PRACTICE:
		return
	if not by_shield:
		_missed += 1
		_bark(_nth("missed", _missed))
		return
	blocked += 1
	if blocked < THROWS:
		_bark(_nth("blocked", blocked))
		return
	stage = Stage.SEARCH
	if _was_done:
		_say([str(story["praise"])], [], "search")
	else:
		_say([str(story["praise"]), str(story["promise"]), str(story["bye"])], [], "search")
	_go_on(w)
	w.cancel_charge()


# ------------------------------------------------------------------ all the time

func _bark(line: String) -> void:
	bark = line
	bark_left = BARK_FOR


func update(w: GameWorld, dt: float) -> void:
	bark_left -= dt
	var from := person_at(w)
	if from == Vector2.INF:
		return
	rescue.update(w, w.map.home, dt)
	var far := from.distance_to(Vector2(w.player.x, w.player.y))
	if stage == Stage.PRACTICE:
		_update_lesson(w, dt)
		return
	if stage == Stage.SEARCH and not _found and w.map.home.ruins_area().has_point(Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin):
		_found = true
		w.note("mission", "reached ruins")
	if far > HEAR_REACH:
		_spoke = false
		return
	if w.tuning().talk_by_itself and stage == Stage.NONE and not _spoke and near(w) == "person":
		_spoke = true
		start(w)
		return
	_bark_in -= dt
	if _bark_in <= 0.0 and bark_left <= 0.0:
		_bark_in = BARK_EVERY
		_bark(_nth("glad" if rescue.step == Rescue.Step.HOME else "barks", _barks))
		_barks += 1


func to_dict() -> Dictionary:
	return {"story": story, "stage": Stage.DONE if _was_done else stage, "told": _told, "met": _met, "marked": marked, "found": _found, "rescue": rescue.to_dict()}


## Games from before there was a mission have none.
func apply_dict(d: Dictionary) -> void:
	reset()
	story = (d.get("story", {}) as Dictionary).duplicate(true)
	stage = int(d.get("stage", Stage.NONE)) as Stage
	# The lesson doesn't go on by itself; they can ask for another one.
	if stage == Stage.PRACTICE:
		stage = Stage.SEARCH
	_told = int(d.get("told", 0))
	_met = int(d.get("met", 0))
	marked.assign(d.get("marked", []))
	_found = bool(d.get("found", false))
	_was_done = stage == Stage.DONE
	rescue.apply_dict(d.get("rescue", {}))


## Everything, also what is going on right now (recorded runs).
func to_snapshot() -> Dictionary:
	var s := to_dict().duplicate(true)
	s["wasDone"] = _was_done
	s["lesson"] = [blocked, _missed, _throw_in, stage]
	s["pet"] = rescue.to_snapshot()
	s["bark"] = [bark, bark_left, _bark_in, _barks, _spoke]
	if talk != null:
		s["talk"] = [talk.who, talk.pages, talk.page, talk.ids, talk.answers, talk.then]
	return s


func apply_snapshot(s: Dictionary) -> void:
	apply_dict(s)
	var lesson: Array = s["lesson"]
	blocked = int(lesson[0])
	_missed = int(lesson[1])
	_throw_in = float(lesson[2])
	stage = int(lesson[3]) as Stage
	_was_done = _was_done or bool(s.get("wasDone", false))
	if s.has("pet"):
		rescue.apply_snapshot(s["pet"])
	var mutters: Array = s["bark"]
	bark = str(mutters[0])
	bark_left = float(mutters[1])
	_bark_in = float(mutters[2])
	_barks = int(mutters[3])
	_spoke = bool(mutters[4])
	if s.has("talk"):
		var said: Array = s["talk"]
		talk = Talk.new()
		talk.who = str(said[0])
		talk.pages.assign(said[1])
		talk.page = int(said[2])
		talk.ids.assign(said[3])
		talk.answers.assign(said[4])
		talk.then = str(said[5])
