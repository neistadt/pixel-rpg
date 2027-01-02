class_name StrayOx
extends RefCounted
## The carter's ox (David, Jan 2: a side quest to rescue it from slimes that terrorize it). It ran into a grove off the town road when
## the ice took the cart, and stands there with slimes in a ring around it until the hero has beaten them all. Then it follows the hero
## back to the cart. It is only there once the hero said they would help. What is said is in the quest carters_ox; here is what
## happens. Part of [Mission].

enum Step { BESET, FREE, HOME }
enum Mood { STANDING, SCARED, HAPPY, WALKING }

const FACTS: Dictionary[String, Step] = {"ox_free": Step.FREE, "ox_home": Step.HOME}
const RADIUS := 8.0
## The slimes turn on the hero when they come this near to the ox (px), and go back to it when the hero is so far off.
const ROUSES := 72.0
const CALMS := 250.0
## So many come at once, and whoever was hit: all four were too much for most bots at level 1.
const AT_ONCE := 2
## Their ring around the ox (px), how fast it turns (radians/s), how far they jump at it, and how often (s).
const RING := 31.0
const TURNS := 0.55
const JUMPS := 13.0
const JUMP_EVERY := 1.9
const RUSH := 62.0
## The bell rings so often (s), and is heard so far (px). Once it is free it only rings as it walks.
const CALLS := 5.0
const HEARD := 400.0
const RINGS := 2.4
const JOY := 2.0
const KEEP := 32.0
const LOST := 320.0
const CRUMB := 6.0
## So near the cart (px) it goes ahead to its place beside it (tiles from the cart's corner).
const KNOWS_CART := 120.0
const STANDS := Vector2(9.1, 1.0)
const WALKS := 46.0

var step: Step = Step.BESET
## Numbers of the slimes that were beaten ([member Homestead.ox_foes]).
var beaten: Array[int] = []
## Where it is (px of the world). ZERO: not put anywhere yet.
var at: Vector2 = Vector2.ZERO
var speed: Vector2 = Vector2.ZERO
var stride: float = 0.0
var faces_left: bool = false
var mood: Mood = Mood.STANDING
var mood_time: float = 0.0
## The slimes are after the hero.
var roused: bool = false
var _trail: PackedVector2Array = []
## It was in the water before it came to the bridge it is at.
var _from_water: bool = false
var _calls_in: float = 1.0


func reset() -> void:
	step = Step.BESET
	beaten.clear()
	at = Vector2.ZERO
	speed = Vector2.ZERO
	stride = 0.0
	faces_left = false
	mood = Mood.STANDING
	mood_time = 0.0
	roused = false
	_trail.clear()
	_calls_in = 1.0


## What happened of it, as facts of the quest.
func has_happened(fact: String) -> bool:
	return FACTS.has(fact) and step >= FACTS[fact]


func is_here(w: GameWorld) -> bool:
	return at != Vector2.ZERO and _is_about(w)


func _is_about(w: GameWorld) -> bool:
	return w.mission.errand.stage in ["going", "done"] and w.map.home != null and w.map.windowed and w.below == null and w.map.home.has_ox()


static func _off(w: GameWorld) -> Vector2:
	return Vector2(w.map.origin) * GridPhysics.TILE


## Where it is (px on the map), or INF.
func on_map(w: GameWorld) -> Vector2:
	return at - _off(w) if is_here(w) else Vector2.INF


static func _place(home: Homestead) -> Vector2:
	return (Vector2(home.ox) + Vector2(0.5, 0.5)) * GridPhysics.TILE


static func _beside_cart(home: Homestead) -> Vector2:
	return (Vector2(home.road_cart) + STANDS) * GridPhysics.TILE


func swims(w: GameWorld) -> bool:
	var c := Vector2i((on_map(w) / GridPhysics.TILE).floor()) if is_here(w) else Vector2i(-1, -1)
	return w.map.is_swim(c.x, c.y)


## Followed the hero under a bridge, not onto it.
func is_under_bridge(w: GameWorld) -> bool:
	var c := Vector2i(((at - _off(w)) / GridPhysics.TILE).floor())
	return _from_water and w.map.is_deck(c.x, c.y)


func _go(next: Mood) -> void:
	if next != mood:
		mood = next
		mood_time = 0.0


func _sound(w: GameWorld, id: String) -> void:
	var here := at - _off(w)
	w.sound_at(id, here.x, here.y)


func update(w: GameWorld, dt: float) -> void:
	if not _is_about(w) or w.mission.talk != null:
		return
	var home := w.map.home
	var hero := Vector2(w.player.x, w.player.y) + _off(w)
	mood_time += dt
	match step:
		Step.BESET:
			_be_beset(w, home, hero, dt)
		Step.FREE:
			_follow(w, home, hero, dt)
		Step.HOME:
			_stay(w, home, dt)
	var c := Vector2i(((at - _off(w)) / GridPhysics.TILE).floor())
	if not w.map.is_deck(c.x, c.y):
		_from_water = Rescue.is_in_river(w.map, c)


# ------------------------------------------------------------------ in the grove

func _be_beset(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	at = _place(home)
	_go(Mood.SCARED)
	_gather(w, home)
	var far := hero.distance_to(at)
	if far > CALMS:
		roused = false
	elif far < ROUSES and not roused:
		_rouse(w)
	if beaten.size() >= home.ox_foes.size():
		step = Step.FREE
		_trail.clear()
		_go(Mood.HAPPY)
		_sound(w, "oxMoo")
		w.note("ox", "free")
		w.save_wanted = true
		return
	_calls_in -= dt
	if _calls_in <= 0.0 and far < HEARD:
		_calls_in = CALLS
		_sound(w, "oxMoo" if far < ROUSES else "oxBell")
		w.mission.bark_by("ox", w.mission.errand.next_line(w, "ox_calls"))


func _rouse(w: GameWorld) -> void:
	if not roused:
		roused = true
		w.note("ox", "slimes turn", beaten.size())


## Those not beaten yet are there, whenever that land is around the hero.
func _gather(w: GameWorld, home: Homestead) -> void:
	var room := Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * GridPhysics.TILE).grow(-6.0 * GridPhysics.TILE)
	if not room.has_point(at - _off(w)):
		return
	var there := beaten.duplicate()
	for e: Actors.Enemy in w.enemies:
		if e.pest >= 0:
			there.append(e.pest)
	for i: int in home.ox_foes.size():
		if there.has(i):
			continue
		var foe := home.ox_foes[i]
		var def := w.def_by_id(foe.enemy)
		if def == null:
			beaten.append(i)
			continue
		var spot := (Vector2(home.ox_grove) + foe.at) * GridPhysics.TILE - _off(w)
		var e := Actors.Enemy.new(def, spot.x, spot.y)
		e.pest = i
		w.enemies.append(e)


## Is it among those that are after the hero now?
func _is_next(e: Actors.Enemy) -> bool:
	return e.hp < e.def.hp or range(e.pest).filter(func(i: int) -> bool: return not beaten.has(i)).size() < AT_ONCE


## One of the slimes moves: around the ox, jumping at it, or after the hero. False: it does what its kind does.
func pester(w: GameWorld, e: Actors.Enemy, dt: float) -> bool:
	# Hit from farther off.
	if e.flash > 0.0 and on_map(w).distance_to(Vector2(w.player.x, w.player.y)) < CALMS:
		_rouse(w)
	if step != Step.BESET or not is_here(w) or (roused and _is_next(e)):
		if e.def.behavior != EnemyDef.Behavior.WANDER:
			return false
		w._chase(e, dt)
		return true
	var beat := fposmod(w.time / JUMP_EVERY + e.pest * 0.37, 1.0)
	var jump := sin(beat / 0.25 * PI) * JUMPS if beat < 0.25 else 0.0
	var angle := TAU * e.pest / maxf(1.0, w.map.home.ox_foes.size()) + w.time * TURNS
	# A little flatter than round: the ox is longer than it is tall.
	var to := on_map(w) + Vector2(cos(angle) * (RING + 5.0 - jump), sin(angle) * (RING - jump)) - Vector2(e.x, e.y)
	var go := (to * 6.0).limit_length(RUSH)
	e.vx = go.x
	e.vy = go.y
	return true


func fell(w: GameWorld, e: Actors.Enemy) -> void:
	if e.pest >= 0 and not beaten.has(e.pest):
		beaten.append(e.pest)
		w.note("ox", "slime beaten", beaten.size())


# ------------------------------------------------------------------ on the way

func _step_to(to: Vector2, dt: float) -> void:
	speed = (to - at) / maxf(dt, 0.0001)
	stride += at.distance_to(to)
	if absf(speed.x) > 3.0:
		faces_left = speed.x < 0.0
	at = to


func _follow(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	if at == Vector2.ZERO or at.distance_to(hero) > LOST:
		at = hero
		_trail = PackedVector2Array([hero])
	if _trail.is_empty() or _trail[-1].distance_to(hero) >= CRUMB:
		_trail.append(hero)
	if mood == Mood.HAPPY and mood_time < JOY:
		speed = Vector2.ZERO
		return
	_go(Mood.WALKING)
	var there := _beside_cart(home)
	if at.distance_to(there) < KNOWS_CART and hero.distance_to(there) < KNOWS_CART * 1.5:
		step = Step.HOME
		mood_time = 0.0
		_sound(w, "oxMoo")
		w.note("ox", "home")
		w.save_wanted = true
		return
	var went := Rescue.along(_trail, at, KEEP, dt)
	_trail = went[1]
	_step_to(went[0], dt)
	_calls_in -= dt
	if _calls_in <= 0.0 and speed.length() > 10.0:
		_calls_in = RINGS
		_sound(w, "oxBell")


## To its place beside the cart, where it stays.
func _stay(w: GameWorld, home: Homestead, dt: float) -> void:
	var there := _beside_cart(home)
	if at == Vector2.ZERO or at.distance_to(there) > LOST or (mood == Mood.WALKING and mood_time > 6.0):
		at = there
	var to := there - at
	if to.length() < 2.0:
		speed = Vector2.ZERO
		if mood == Mood.WALKING:
			_go(Mood.HAPPY)
		elif mood == Mood.SCARED or mood == Mood.HAPPY and mood_time > JOY:
			_go(Mood.STANDING)
		faces_left = true
		return
	_go(Mood.WALKING)
	var by := to.normalized() * minf(WALKS * dt, to.length())
	var here := at - _off(w)
	var r := GridPhysics.move(w.map, here.x, here.y, RADIUS - 2.0, RADIUS - 2.0, by.x, by.y, true, true)
	_step_to(Vector2(r.x, r.y) + _off(w), dt)


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"step": step, "beaten": beaten.duplicate()}


func apply_dict(d: Dictionary) -> void:
	reset()
	step = int(d.get("step", Step.BESET)) as Step
	beaten.assign((d.get("beaten", []) as Array).map(func(i: Variant) -> int: return int(i)))


## What is going on right now (recorded runs).
func to_snapshot() -> Array:
	return [at, speed, stride, faces_left, mood, mood_time, roused, _trail, _calls_in]


func apply_snapshot(s: Array) -> void:
	if s.size() != 9:
		return
	at = s[0]
	speed = s[1]
	stride = float(s[2])
	faces_left = bool(s[3])
	mood = int(s[4]) as Mood
	mood_time = float(s[5])
	roused = bool(s[6])
	_trail = s[7]
	_calls_in = float(s[8])
