class_name Townsfolk
extends RefCounted
## The people of the [TownSite] around the hero: whoever keeps a shop stands behind the counter, guests and
## families are at home, others stroll about the streets, and children run. Each of them has a
## name and something to say ([TownTales]) when the hero speaks to them. The first innkeeper also tells whose land is whose. Nothing can hurt them, and nobody has to be
## remembered: the same town always has the same people.

const T := GridPhysics.TILE
## How many are out in the streets, and how many of those are children.
const OUTSIDE := 11
const CHILDREN := 3
## How near the hero has to be to speak to them over a counter, and in the street (px).
const COUNTER := 40.0
const TALKS := 26.0
## They stop and look at the hero from this near (px).
const LOOKS := 30.0
## Walking speed (px/s), and how long they stop (s).
const WALKS := 26.0
const RUNS := 50.0
const RESTS := Vector2(1.5, 7.0)
## They don't go further than this at once (steps).
const FAR := 34
## The town is left behind so far from it (tiles).
const GONE := 12
## Everybody but those whose trade it is brings up what the town is known for this often.
const KNOWS := 0.55


class Person:
	extends RefCounted
	## "keeper", "guest", "family", "child" or "folk", and the role of the house they keep ("" = none).
	var who: String = "folk"
	var role: String = ""
	var name: String = ""
	var sex: String = ""
	var race: String = ""
	var look: int = 0
	## Where they are at home, and on which storey; null: outside.
	var home: HomeSite = null
	var level: int = 0
	## Px of the world, not of the map.
	var at: Vector2 = Vector2.ZERO
	var face: Vector2 = Vector2(0.0, -1.0)
	var moving: bool = false
	var stride: float = 0.0
	var way: Array[Vector2i] = []
	var rest: float = 0.0
	var lines: Array[String] = []
	var said: int = 0

	func is_child() -> bool:
		return who == "child"


var people: Array[Person] = []
## Who the hero speaks to, or spoke to last.
var speaker: Person = null
var _town: TownSite = null
var _is_in: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func reset() -> void:
	people.clear()
	speaker = null
	_town = null
	_is_in = false


## The town around the hero, or null.
func town() -> TownSite:
	return _town if _is_in else null


static func on_map(w: GameWorld, at: Vector2) -> Vector2:
	return at - Vector2(w.map.origin * T)


static func _middle(tile: Vector2i) -> Vector2:
	return (Vector2(tile) + Vector2(0.5, 0.5)) * T


## Is [param p] in the same place as the hero: the street, or the same storey of the same house?
func is_near(w: GameWorld, p: Person) -> bool:
	return w.below == null and p.home == w._in_fort and p.level == w.map.storey


# ------------------------------------------------------------------ who there is

func _settle(w: GameWorld, site: TownSite) -> void:
	_town = site
	people.clear()
	var tales := w.land.store.tales
	_rng.seed = hash([site.corner, site.people, "folk"])
	for h: HomeSite in site.houses:
		for d: FortPlan.Dweller in h.plan.people:
			var p := _someone(site, tales, d.who, h.role if d.who == "keeper" else "")
			p.home = h
			p.level = d.level
			p.at = _middle(h.corner + d.at)
			people.append(p)
	var spots := site.streets.keys()
	for i: int in OUTSIDE if not spots.is_empty() else 0:
		var p := _someone(site, tales, "child" if i < CHILDREN else "folk", "")
		p.at = _middle(spots[_rng.randi_range(0, spots.size() - 1)])
		p.rest = _rng.randf_range(0.0, RESTS.y)
		p.face = [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN][_rng.randi_range(0, 2)]
		people.append(p)


func _someone(site: TownSite, tales: TownTales, who: String, role: String) -> Person:
	var p := Person.new()
	p.who = who
	p.role = role
	p.race = site.people
	var known: Array = site.story.owners[role] if role != "" else tales.person(site.people, _rng)
	p.name = str(known[0])
	p.sex = str(known[1])
	p.look = _rng.randi() & 0xffffff
	p.lines = tales.lines(site.story, who, role, p.name, _rng.randi(), who != "child" and _rng.randf() < KNOWS)
	return p


# ------------------------------------------------------------------ all the time

func update(w: GameWorld, dt: float) -> void:
	if w.land == null or w.below != null or not w.map.windowed:
		return
	var tile := Vector2i(floori(w.player.x / T), floori(w.player.y / T)) + w.map.origin
	var here: TownSite = null
	for site: TownSite in w.map.towns:
		if site.area().grow(GONE).has_point(tile):
			here = site
	if here == null:
		_is_in = false
		return
	if _town == null or _town.corner != here.corner:
		_settle(w, here)
	if not _is_in and here.is_inside(tile):
		_is_in = true
		w.land.atlas.note_town(here.heart)
		w.cue("town:%s|%s" % [here.story.name, here.story.known])
		w.note("town", "%s: %s, %s, %s, %s" % [here.people, here.story.name, here.story.fact_id, here.look, here.layout])
	if w.map.storey > 0 or w._in_fort != null:
		# Nobody sees the street.
		return
	for p: Person in people:
		if p.home == null:
			_stroll(w, p, dt)


func _stroll(w: GameWorld, p: Person, dt: float) -> void:
	p.moving = false
	var to_hero := Vector2(w.player.x, w.player.y) - on_map(w, p.at)
	if to_hero.length() < LOOKS and to_hero.length() > 1.0:
		p.face = to_hero.normalized()
		return
	if p.rest > 0.0:
		p.rest -= dt
		return
	if p.way.is_empty():
		p.way = _way_from(Vector2i((p.at / T).floor()))
		if p.way.is_empty():
			p.rest = RESTS.y
			return
	var next := _middle(p.way[0]) - p.at
	var step := (RUNS if p.is_child() else WALKS) * dt
	if next.length() <= step:
		p.at = _middle(p.way.pop_front())
		if p.way.is_empty():
			p.rest = _rng.randf_range(RESTS.x, RESTS.y) * (0.4 if p.is_child() else 1.0)
			return
	else:
		p.at += next.normalized() * step
		p.face = next.normalized()
	p.stride += step
	p.moving = true


## The way to some place in the streets not too far off, tile by tile.
func _way_from(from: Vector2i) -> Array[Vector2i]:
	var came: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var steps: Dictionary[Vector2i, int] = {from: 0}
	var k := 0
	while k < queue.size():
		var c := queue[k]
		k += 1
		if steps[c] >= FAR:
			break
		for d: Vector2i in Terrain.N4:
			if _town.streets.has(c + d) and not came.has(c + d):
				came[c + d] = c
				steps[c + d] = steps[c] + 1
				queue.append(c + d)
	var out: Array[Vector2i] = []
	var to := queue[_rng.randi_range(queue.size() / 3, queue.size() - 1)]
	while to != from:
		out.push_front(to)
		to = came[to]
	return out


# ------------------------------------------------------------------ talking

## Who the hero could speak to right now, or null.
func near(w: GameWorld) -> Person:
	if _town == null or w.map.towns.is_empty():
		return null
	var best: Person = null
	var least := INF
	for p: Person in people:
		if not is_near(w, p):
			continue
		var d := on_map(w, p.at).distance_to(Vector2(w.player.x, w.player.y))
		if d < minf(least, COUNTER if p.who == "keeper" else TALKS):
			least = d
			best = p
	return best


## What they say now, each time something else.
func speak(w: GameWorld, p: Person) -> Quest.Talk:
	speaker = p
	p.face = (Vector2(w.player.x, w.player.y) - on_map(w, p.at)).normalized()
	var talk := Quest.Talk.new()
	talk.who = "folk"
	talk.title = p.name
	if p.role != "":
		talk.title += ", " + _town.story.shops[p.role]
	talk.pages = [Acquaintances.fill(p.lines[p.said % p.lines.size()], w.acquaintances.name_for(w, _key(p)))]
	p.said += 1
	if p.role == "inn" and w.land.atlas.plan.has_owners() and not w.land.atlas.knows_owners:
		# The hero is a stranger here (David, Dec 24): from now on the map can show it.
		talk.pages.append_array(w.land.store.tales.lands(p.race))
		w.land.atlas.knows_owners = true
		w.note("lands", p.race)
	_hand_out(w, p, talk)
	# Shopkeepers are worth knowing; whoever passes by in the street stays a stranger.
	if p.role != "" and w.acquaintances.can_meet(w, _key(p)):
		var tales := w.land.store.tales
		talk.ids = ["name", "bye"]
		for id: String in talk.ids:
			talk.answers.append(Acquaintances.fill(tales.greeting("hero_" + id, p.name), w.hero_name()))
	w.note("folk", p.role if p.role != "" else p.who, p.said)
	w.sound("talk")
	return talk


## Who that is in [Acquaintances].
func _key(p: Person) -> String:
	return "%s, %d %d" % [p.name, _town.corner.x, _town.corner.y]


## What they say when the hero gave answer number [param index] in [param talk], or null: that was it.
func answered(w: GameWorld, talk: Quest.Talk, index: int) -> Quest.Talk:
	if not talk.is_last() or index < 0 or index >= talk.ids.size():
		return talk
	var id := talk.ids[index]
	w.note("talk", id)
	if id != "name" or speaker == null or _town == null:
		w.sound("talkEnd")
		return null
	w.acquaintances.meet(w, _key(speaker), speaker.role)
	var reply := Quest.Talk.new()
	reply.who = talk.who
	reply.title = talk.title
	reply.pages = [Acquaintances.fill(w.land.store.tales.greeting("met", speaker.name), w.hero_name())]
	w.sound("talk")
	return reply


## Shopkeepers give the hero something to eat or drink, as long as there is no gold to pay with.
func _hand_out(w: GameWorld, p: Person, talk: Quest.Talk) -> void:
	for food: FoodDef in w.land.store.foods:
		if p.role == "" or not food.by.has(p.role):
			continue
		var called := w.land.store.tales.food_name(_town.story, food)
		if not w.provisions.has_room_for(food, called):
			continue
		var line := food.give[p.said % food.give.size()].replace("{food}", called)
		talk.pages.append(line.left(1).to_upper() + line.substr(1))
		w.provisions.add(w, food, called)
