class_name Mission
extends RefCounted
## The first mission (David, Dec 23): a neighbor of the hero's own people knows
## something about the storm, but their pet is gone. The hero offers help, gets a shield (or, with one of their own, an offer to train) and learns to
## block with it, and has the ruins the pet ran to marked on the map ([Rescue]). With the pet back home
## they hear everything the neighbor knows. How it goes on and who answers what is data ([Quest],
## [QuestDef]), what is said is the story of this game ([MissionBook]); here is only what happens in the
## world: where the neighbor stands, and the lesson. Their child brings the hero there ([MissionChild]). While somebody talks the world stands still. Saved
## with the game.

## The stages in games saved before quests were data, by number; the third was the lesson.
const OLD_STAGES: Array[String] = ["new", "asked", "search", "search", "done"]
## How near the hero has to be (px) to talk, to read the signpost and to hear them mutter.
const TALK_REACH := 34.0
const READ_REACH := 28.0
const HEAR_REACH := 120.0
## Nobody chats with an enemy this near (px).
const DANGER := 88.0
const SHIELD := "old_shield"
## The neighbor and their child ([Acquaintances]).
const HOUSEHOLD := "first home"
## The lesson: how many throws to block, how long between them, how they fly, and how far away the
## hero may walk before it is over (px).
const THROWS := 3
const THROW_EVERY := 1.7
const FIRST_THROW := 1.4
const THROW_SPEED := 95.0
const LEAVE := 130.0
const BARK_EVERY := 11.0
const BARK_FOR := 3.6


var book: MissionBook = null:
	set(value):
		book = value
		quest.def = book.quest if book != null else null
		trip.def = book.trip.quest if book != null and book.trip != null else null
		errand.def = book.errand.quest if book != null and book.errand != null else null
var quest: Quest = Quest.new()
## Afterwards the neighbor tells them where the first big town is (David, Dec 24). No words: there is none in this world.
var trip: Quest = Quest.new()
## The carter asks the hero to get their ox back (David, Jan 2). No words: they haven't spoken of it, or there is none in this world.
var errand: Quest = Quest.new()
## They spoke of that town the last time.
var _spoke_of_trip: bool = false
## Empty: nobody lives here (an older world, or a dungeon by itself).
var story: Dictionary:
	get:
		return quest.words
var talk: Quest.Talk:
	get:
		return quest.talk if quest.talk != null else trip.talk if trip.talk != null else errand.talk
var rescue: Rescue = Rescue.new()
## The chest the hero has open, or null.
var chest: Chest:
	get:
		return rescue.box if rescue.box.is_open else null
var child: MissionChild = MissionChild.new()
var recovery: Recovery = Recovery.new()
var hunter: HunterCamp = HunterCamp.new()
var cart: CartStop = CartStop.new()
var ox: StrayOx = StrayOx.new()
var caller: TownCaller = TownCaller.new()
## The neighbor is throwing things to block.
var lesson: bool = false
## Throws blocked in this lesson, and in how long the next one comes.
var blocked: int = 0
var _throw_in: float = 0.0
## How often they were spoken to.
var _met: int = 0
## What they are muttering, and for how much longer (s).
var bark: String = ""
## Who does: "person", "child" or "pet" (from behind the gate).
var barker: String = "person"
var bark_left: float = 0.0
var _bark_in: float = 2.0
## They already spoke up by themselves this time around (TUNE).
var _spoke: bool = false


func _init() -> void:
	quest.happened = _has_happened
	quest.find = find
	quest.circle = HOUSEHOLD
	trip.circle = HOUSEHOLD
	trip.find = find_town
	errand.happened = ox.has_happened
	errand.find = find_ox
	errand.logs_as = "ox"


func reset() -> void:
	quest.reset()
	trip.reset()
	errand.reset()
	_spoke_of_trip = false
	rescue.reset()
	child.reset()
	recovery.reset()
	hunter.reset()
	cart.reset()
	ox.reset()
	caller.reset()
	lesson = false
	blocked = 0
	_met = 0
	bark = ""
	bark_left = 0.0
	_bark_in = 2.0
	_spoke = false


## What the quest can ask for, but doesn't keep track of.
func _has_happened(fact: String) -> bool:
	match fact:
		"pack_down":
			return hunter.is_down
		"cart_free":
			return cart.ice.left <= 0.0
		"ruins_known":
			# In games from before there was a hunter they are marked already.
			return quest.marked.has("ruins") or rescue.step > Rescue.Step.GUARDED
	return rescue.has_happened(fact)


## The hero came to the land of [param w]: the first time somebody lives there and has a story.
func settle(w: GameWorld) -> void:
	if book == null or w.map.home == null or int(story.get("lines", 0)) >= MissionBook.LINES:
		return
	var race := str(w.look.get("race", "human"))
	var rolled := book.roll(race, w.map.home.kind, hash([w.world_seed(), int(w.look.get("seed", 0)), race, "first mission"]))
	if story.is_empty():
		w.note("mission", "pet " + str(rolled["pet"]))
	# A game from before the words changed keeps its people and gets the new words.
	elif story["npc"] != rolled["npc"] or story["pet"] != rolled["pet"] or story["name"] != rolled["name"]:
		rolled.merge(story, true)
		rolled["lines"] = MissionBook.LINES
	quest.words = rolled


# ------------------------------------------------------------------ where

func _home(w: GameWorld) -> Homestead:
	return w.map.home if w.map.windowed and w.below == null and not story.is_empty() else null


static func _spot(w: GameWorld, tile: Vector2i) -> Vector2:
	return (Vector2(tile - w.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE


## Where the neighbor stands (px on the map), or INF.
func person_at(w: GameWorld) -> Vector2:
	var home := _home(w)
	return _spot(w, _person_tile(home)) if home != null else Vector2.INF


## In the yard, or by the bed of a hero they brought home.
func _person_tile(home: Homestead) -> Vector2i:
	return Recovery.nurse_at(home) if recovery.nursing else home.person


## Where their child is (px on the map), or INF.
func child_at(w: GameWorld) -> Vector2:
	return child.on_map(w) if _home(w) != null and child.at != Vector2.ZERO else Vector2.INF


## The world waits: somebody talks, or a chest is open.
func holds_still() -> bool:
	return talk != null or chest != null


## Who the hero could talk to right now, instead of swinging: "person", "child", "sign", "chest", "folk" (of a town,
## see [Townsfolk]), "hunter", "carter" or "" for nobody.
func near(w: GameWorld) -> String:
	if holds_still() or lesson or recovery.in_bed or w.swim.active or w.ledge_hop >= 0.0 or w.player.hp <= 0 or w.is_dashing():
		return ""
	var what := _near_home(w)
	if what == "" and w.townsfolk.near(w) != null:
		what = "folk"
	return what if what != "" and not _is_danger(w) else ""


func _near_home(w: GameWorld) -> String:
	var home := _home(w)
	if home == null:
		return ""
	var at := Vector2(w.player.x, w.player.y)
	var what := "person" if at.distance_to(person_at(w)) < TALK_REACH else "sign" if at.distance_to(_spot(w, home.post)) < READ_REACH else ""
	if what == "" and child.step == MissionChild.Step.HOME and quest.stage != "new" and at.distance_to(child_at(w)) < READ_REACH:
		what = "child"
	if child.is_asking(w):
		what = "child"
	if rescue.can_open_chest(w):
		what = "chest"
	if what == "" and not hunter.waits and hunter.since == INF and at.distance_to(hunter.at(w)) < TALK_REACH:
		what = "hunter"
	# Who is about to cast at the ice doesn't want another talk.
	if what == "" and at.distance_to(cart.at(w)) < TALK_REACH and not (w.weapon.magic and cart.is_asked(w) and cart.ice.is_there(w)):
		what = "carter"
	return caller.who if caller.is_near(w) else "" if what == caller.who else what


## The neighbor has something new to say.
func has_news(w: GameWorld) -> bool:
	var e := quest.entry(w, "person")


	if e != null and e.news:
		return true
	var t := _trip_entry(w)
	return t != null and t.news


## The hunter or the carter ([param who]) has.
func has_news_from(w: GameWorld, who: String) -> bool:
	if caller.is_it(who):
		return not caller.is_done
	var asks := _errand_entry(w) if who == "carter" else null
	if asks != null:
		return asks.news
	var e := quest.entry(w, who) if who != "hunter" or not hunter.waits else null
	return e != null and e.news


## The carter has a quest to give ("?").
func carter_offers(w: GameWorld) -> bool:
	var e := _errand_entry(w) if not caller.is_it("carter") else null
	return e != null and e.offers


## What the carter would say about their ox now, or null if there is nothing to say.
func _errand_entry(w: GameWorld) -> QuestDef.Entry:
	if errand.def == null or book == null or not cart.is_done or not cart.is_here(w) or not w.map.home.has_ox():
		return null
	if errand.words.is_empty():
		errand.words = book.errand.roll({"carter": story["carter"]}, hash([w.world_seed(), int(w.look.get("seed", 0)), "carter's ox"]))
	return errand.entry(w, "carter")


## The ice there is: on the den, and on the cart by the road.
func ices() -> Array[DenIce]:
	return [rescue.ice, cart.ice]


## Something that flies is at [param spot] (px on the map). True if ice stopped it.
func ice_struck(w: GameWorld, spot: Vector2, element: String) -> bool:
	return ices().any(func(i: DenIce) -> bool: return i.struck(w, spot, element))


## A swing. True if it reached ice.
func ice_swung(w: GameWorld, dir: Vector2, arc: float, reach: float) -> bool:
	return ices().any(func(i: DenIce) -> bool: return i.swung(w, dir, arc, reach))


## The ice a bolt goes for without an enemy around (px on the map), or INF.
func ice_target(w: GameWorld) -> Vector2:
	for i: DenIce in ices():
		if i.target(w) != Vector2.INF:
			return i.target(w)
	return Vector2.INF


## What the hero just got, or needs right here, and has in the bag, or "": each once per visit, see [method reminded].
func bagged(w: GameWorld) -> String:
	for i: DenIce in ices():
		if not i.reminded and i.bagged(w) != "":
			return i.bagged(w)
	return caller.bagged(w)


func reminded(w: GameWorld) -> void:
	for i: DenIce in ices():
		i.reminded = i.reminded or i.bagged(w) != ""
	caller.reminded = caller.is_done


## The neighbor has a quest to give ("?").
func offers(w: GameWorld) -> bool:
	var t := _trip_entry(w)
	return t != null and t.offers


## What they have to say ends the errand: the hero can turn it in.
func can_turn_in(w: GameWorld) -> bool:
	var g := quest.aim(w)
	return has_news(w) and g != null and g.mark == "turn_in"


static func _is_danger(w: GameWorld) -> bool:
	for e: Actors.Enemy in w.enemies:
		if Vector2(e.x - w.player.x, e.y - w.player.y).length() < DANGER and not Wildlife.harmless(e) and not Wildlife.is_hidden(e):
			return true
	return false


## The places of its quest: the neighbor's home and the ruins.
func find(w: GameWorld, id: String) -> Quest.Site:
	var home := w.land.store.start_home() if w.land != null and not story.is_empty() else null
	if home == null:
		return null
	if id == "home":
		return Quest.Site.new(_person_tile(home), "%s's %s" % [story["npc"], story["place"]])
	if id == "hunter":
		return Quest.Site.new(hunter.tile(home), "%s's camp" % story["hunter"]) if hunter.tile(home) != Vector2i.MAX else null
	return Quest.Site.new(home.arena(), str(story["ruins"]).trim_prefix("the "))


## The places of the carter's: the grove the ox is in, and the cart.
func find_ox(w: GameWorld, id: String) -> Quest.Site:
	var home := w.land.store.start_home() if w.land != null and not story.is_empty() else null
	if home == null or not home.has_ox():
		return null
	return Quest.Site.new(home.ox, "%s's ox" % story["carter"]) if id == "ox" else Quest.Site.new(home.carter, "%s's cart" % story["carter"])


## The first big town: the middle of its square, where its waypoint is.
func find_town(w: GameWorld, _id: String) -> Quest.Site:
	var town := _town(w)
	return Quest.Site.new(w.land.atlas.plan.site_of(town).position + Vector2i(TownSite.SQUARE.floor()), town.name) if town != null else null


static func _town(w: GameWorld) -> WorldPlan.Placed:
	return w.land.atlas.plan.first_town(w.land.atlas.plan.people) if w.land != null else null


## The cart, while the carter has a quest to give that the hero turned down before. Or null.
func known_cart(w: GameWorld) -> Quest.Site:
	return find_ox(w, "cart") if cart.is_done and errand.stage == "new" and not errand.words.is_empty() else null


## The neighbor's home, once the hero knows them: it stays on the map whatever they are after. Or null.
func known_home(w: GameWorld) -> Quest.Site:
	return find(w, "home") if quest.marked.has("home") else null


## The mark to go to now ("" = none).
func goal(w: GameWorld) -> String:
	return quest.goal(w) if not lesson else ""


# ------------------------------------------------------------------ talking

## Speaks to whoever is near, or reads the sign. False: nobody there.
func start(w: GameWorld) -> bool:
	var who := near(w)
	if who == "":
		return false
	if who == "person":
		meet(w)
		return true
	if who == "folk":
		var one := w.townsfolk.near(w)
		face(w, Townsfolk.on_map(w, one.at))
		quest.talk = w.townsfolk.speak(w, one)
		return true
	face(w, child_at(w) if who == "child" else hunter.at(w) if who == "hunter" else cart.at(w) if who == "carter" else _spot(w, rescue.chest if who == "chest" else w.map.home.post))
	if who == "sign":
		w.note("sign", str(story["place"]))
	elif who == "chest":
		rescue.open_chest(w)
		return true
	elif who == "hunter":
		w.note("hunter", "met " + quest.stage)
	elif who == "carter":
		w.note("cart", "met " + quest.stage)
	elif child.step == MissionChild.Step.WAITING:
		w.note("child", "met")
	if who == "carter" and not caller.is_it(who) and _errand_entry(w) != null:
		errand.open(w, who)
		return true
	quest.open(w, who + "_town" if caller.is_it(who) else who)
	return true


## The neighbor and the hero talk.
func meet(w: GameWorld) -> void:
	face(w, person_at(w))
	_met += 1
	w.note("talk", "met " + quest.stage, _met)
	quest.mark(w, "home")
	# They take turns: about the town, and about everything else.
	var about := _trip_entry(w)
	_spoke_of_trip = about != null and (about.offers or about.news or not _spoke_of_trip)
	(trip if _spoke_of_trip else quest).open(w, "person")


## The hero stops and turns to somebody at [param at] (px on the map).
func face(w: GameWorld, at: Vector2) -> void:
	w.cancel_charge()
	w.has_move_target = false
	w.player.vx = 0.0
	w.player.vy = 0.0
	var there := at - Vector2(w.player.x, w.player.y)
	if there.length() > 1.0:
		w.player.aim = there.normalized()
		w.player.facing_left = there.x < 0.0
	bark_left = 0.0


## The next page, or the end of the talk if there is nothing to answer.
func next(w: GameWorld) -> void:
	if quest.talk == null:
		(trip if trip.talk != null else errand).next(w)
		return
	var was_over := quest.is_over()
	var id := quest.talk.id
	quest.next(w)
	if quest.talk == null and id.ends_with("_town"):
		caller.heard(w)
	_do_as_told(w)
	if quest.is_over() and not was_over and _trip_entry(w) != null:
		# In the same breath.
		_spoke_of_trip = true
		trip.open(w, "person")
	if quest.talk == null and id == "thawed" and carter_offers(w):
		errand.open(w, "carter")


## The hero gives answer number [param index].
func choose(w: GameWorld, index: int) -> void:
	if quest.talk == null:
		(trip if trip.talk != null else errand).choose(w, index)
		return
	if quest.talk.id == "":
		quest.talk = w.townsfolk.answered(w, quest.talk, index)
		return
	quest.choose(w, index)
	_do_as_told(w)


func _do_as_told(w: GameWorld) -> void:
	if quest.to_start == "lesson":
		_start_lesson(w)
	elif quest.to_start == "lead":
		child.lead(w)
	elif quest.to_start == "shooting":
		hunter.ask(w)
	# There is always somewhere to go, also where there was no room for the hunter at all.
	if quest.marked.has("hunter") and hunter.tile(w.map.home) == Vector2i.MAX:
		quest.mark(w, "ruins")
	quest.to_start = ""


# ------------------------------------------------------------------ the way to town

## What the neighbor would say about the town now, or null if there is nothing to say (any more).
func _trip_entry(w: GameWorld) -> QuestDef.Entry:
	if trip.def == null or not quest.is_over():
		return null
	if trip.words.is_empty():
		_plan_trip(w)
	if trip.words.is_empty() or (trip.is_over() and not trip._is_so(w, "left", "been")):
		return null
	return trip.entry(w, "person")


## Settles what they say about it, if there is a town.
func _plan_trip(w: GameWorld) -> void:
	var home := _home(w)
	var town := _town(w)
	if home == null or town == null or book == null:
		return
	var site := w.land.atlas.plan.site_of(town)
	var built := w.land.towns_in(site)
	if built.is_empty():
		return
	var names := {"town": town.name, "known": built[0].story.known, "way": way_to(home.person, site.get_center()), "npc": story["npc"], "child": story["child"], "place": story["place"]}
	trip.words = book.trip.roll(names, hash([w.world_seed(), int(w.look.get("seed", 0)), "first town"]))


## "north", "south-east"... from [param from] to [param to] (tiles, y up).
static func way_to(from: Vector2i, to: Vector2i) -> String:
	const WAYS: Array[String] = ["east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east"]
	return WAYS[posmod(roundi(Vector2(to - from).angle() / (PI / 4.0)), 8)]


# ------------------------------------------------------------------ the lesson

func _start_lesson(w: GameWorld) -> void:
	blocked = 0
	_throw_in = FIRST_THROW
	# Nothing to learn with both hands on something else, or with shields switched off.
	lesson = w.has_shield()
	if not lesson:
		_bark(quest.next_line(w, "put_on"))


func _update_lesson(w: GameWorld, dt: float) -> void:
	var from := person_at(w)
	var to := Vector2(w.player.x, w.player.y) - from
	if to.length() > LEAVE:
		lesson = false
		_bark(quest.next_line(w, "farewell" if quest.is_over() else "leaves"))
		w.note("lesson", "left", blocked)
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
	if not lesson:
		return
	if not by_shield:
		_bark(quest.next_line(w, "missed"))
		return
	blocked += 1
	if blocked < THROWS:
		_bark(quest.next_line(w, "blocked"))
		return
	lesson = false
	quest.open(w, "lesson")
	w.cancel_charge()


# ------------------------------------------------------------------ all the time

func _bark(line: String) -> void:
	bark_by("person", line)


func bark_by(who: String, line: String) -> void:
	barker = who
	bark = line
	bark_left = BARK_FOR


## Where the one who mutters is (px on the map), or INF.
func barker_at(w: GameWorld) -> Vector2:
	if barker == "pet":
		return rescue.gate_at(w, w.map.home) if _home(w) != null else Vector2.INF
	if barker == "hero":
		return Vector2(w.player.x, w.player.y)
	if barker == "hunter":
		return hunter.at(w)
	if barker == "carter":
		return cart.at(w)
	if barker == "ox":
		return ox.on_map(w)
	return child_at(w) if barker == "child" else person_at(w)


func update(w: GameWorld, dt: float) -> void:
	bark_left -= dt
	if not trip.words.is_empty() and not trip.is_over() and not trip.has_fact("town_found"):
		var town := _town(w)
		if town != null and w.discoveries.places.has(town.cell):
			trip.learn(w, "town_found")
	var from := person_at(w)
	if from == Vector2.INF:
		recovery.reset()
		return
	recovery.update(w, w.map.home, dt)
	if recovery.in_bed:
		return
	rescue.update(w, w.map.home, dt)
	hunter.update(w, dt)
	cart.update(w, dt)
	ox.update(w, dt)
	caller.update(w, dt)
	var far := from.distance_to(Vector2(w.player.x, w.player.y))
	if lesson:
		_update_lesson(w, dt)
		return
	child.update(w, w.map.home, dt)
	if talk != null:
		return
	if quest.stage == "search" and not quest.has_fact("reached_ruins") and w.map.home.ruins_area().has_point(Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin):
		quest.learn(w, "reached_ruins")
		quest.mark(w, "ruins")
	if far > HEAR_REACH:
		_spoke = false
		return
	if w.tuning().talk_by_itself and quest.stage == "new" and not _spoke and near(w) == "person":
		_spoke = true
		start(w)
		return
	_bark_in -= dt
	if _bark_in <= 0.0 and bark_left <= 0.0:
		_bark_in = BARK_EVERY
		var home_again := quest.has_fact("pet_home")
		# They take turns.
		if barker == "person" and child.step == MissionChild.Step.HOME:
			bark_by("child", quest.next_line(w, "child_plays" if home_again else "child_barks"))
		else:
			_bark(quest.next_line(w, "glad" if home_again else "barks"))


func to_dict() -> Dictionary:
	var d := quest.to_dict()
	d["met"] = _met
	d["trip"] = trip.to_dict()
	d["spokeOfTrip"] = _spoke_of_trip
	d["rescue"] = rescue.to_dict()
	d["child"] = child.to_dict()
	d["hunter"] = hunter.to_dict()
	d["cart"] = cart.to_dict()
	d["errand"] = errand.to_dict()
	d["ox"] = ox.to_dict()
	d["nursing"] = recovery.nursing
	return d


## Games from before there was a mission have none.
func apply_dict(d: Dictionary) -> void:
	reset()
	quest.apply_dict(_now(d))
	_met = int(d.get("met", 0))
	trip.apply_dict(d.get("trip", {}))
	_spoke_of_trip = bool(d.get("spokeOfTrip", false))
	rescue.apply_dict(d.get("rescue", {}))
	child.apply_dict(d.get("child", {}), quest.stage not in ["", "new"])
	hunter.apply_dict(d.get("hunter", {}))
	cart.apply_dict(d.get("cart", {}))
	errand.apply_dict(d.get("errand", {}))
	ox.apply_dict(d.get("ox", {}))
	recovery.nursing = bool(d.get("nursing", false))


## [param d] as it is saved now, also if it is from before quests were data.
static func _now(d: Dictionary) -> Dictionary:
	if not d.has("stage") or d["stage"] is String:
		return d
	var out := d.duplicate()
	out["stage"] = OLD_STAGES[int(d["stage"])]
	out["told"] = {"more": int(d.get("told", 0))}
	out["facts"] = ["reached_ruins"] if bool(d.get("found", false)) else []
	return out


## Everything, also what is going on right now (recorded runs).
func to_snapshot() -> Dictionary:
	var s := to_dict().duplicate(true)
	s["lesson"] = [blocked, _throw_in, lesson]
	s["pet"] = rescue.to_snapshot()
	s["chest"] = [rescue.box.is_open, rescue.box.words, rescue.box.must_empty]
	s["kid"] = child.to_snapshot()
	s["camp"] = hunter.to_snapshot()
	s["carter"] = cart.to_snapshot()
	s["stray"] = ox.to_snapshot()
	s["caller"] = caller.to_snapshot()
	s["recovery"] = recovery.to_data()
	s["barker"] = barker
	s["bark"] = [bark, bark_left, _bark_in, _spoke]
	s["talk"] = quest.talk_to_data()
	s["tripTalk"] = trip.talk_to_data()
	s["errandTalk"] = errand.talk_to_data()
	return s


func apply_snapshot(s: Dictionary) -> void:
	apply_dict(s)
	var now: Array = s["lesson"]
	blocked = int(now[0])
	_throw_in = float(now[-2])
	# Before quests were data this was the stage, and the lesson one of them.
	lesson = now[-1] if now[-1] is bool else int(now[-1]) == OLD_STAGES.find("search")
	if s.has("pet"):
		rescue.apply_snapshot(s["pet"])
	if s.has("chest"):
		rescue.box.is_open = bool(s["chest"][0])
		rescue.box.words = s["chest"][1]
		rescue.box.must_empty = bool(s["chest"][2])
	if s.has("kid"):
		child.apply_snapshot(s["kid"])
	hunter.apply_snapshot(s.get("camp", []))
	cart.apply_snapshot(s.get("carter", []))
	ox.apply_snapshot(s.get("stray", []))
	caller.apply_snapshot(s.get("caller", []))
	recovery.apply_data(s.get("recovery", []))
	barker = str(s.get("barker", "person"))
	var mutters: Array = s["bark"]
	bark = str(mutters[0])
	bark_left = float(mutters[1])
	_bark_in = float(mutters[2])
	_spoke = bool(mutters[-1])
	quest.talk_from_data(s.get("talk", []))
	trip.talk_from_data(s.get("tripTalk", []))
	errand.talk_from_data(s.get("errandTalk", []))
