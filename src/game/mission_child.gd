class_name MissionChild
extends RefCounted
## The neighbor's child (David, Dec 24): waits at the signpost, runs up to the hero, asks for help once
## it is spoken to, and leads them up the road to the first home. Whoever strays too far is called back, and turns around and
## walks to them. At home it waits for the pet, and plays with it once that is back. Nothing can hurt it.
## Part of [Mission].

enum Step { WAITING, LEADING, HOME }
## While leading: on the way, off to get the hero, and coming back to the road with them.
enum Errand { NONE, FETCHING, RETURNING }

const T := GridPhysics.TILE
## How near the hero has to be (px) to be seen, to be called, and for it to stop beside them.
const SEES := 136.0
const HAILS := 210.0
const TALKS := 26.0
## So near it can be answered, and so far off the hero is walking away from it.
const ANSWERS := 40.0
const WALKS_OFF := 68.0
## Something is in the way for this long (s).
const GIVES_UP := 0.7
## Its running speed, as a share of the hero's.
const FAST := 1.12
## How far ahead it keeps (px along the way): runs up to the first, waits from the second on.
const AHEAD := 44.0
const WAITS := 84.0
## The hero may be this far off the way ahead (px) without being called.
const OFF_WAY := 44.0
## Called back: a moment to turn around in, how near they walk, and for how long at most.
const TURNS := 0.45
const BACK := 52.0
const PULLS := 2.2
## So far away (px) the hero can't hear anybody: carried off, or dead.
const LOST := 420.0
const BARK_EVERY := 5.0
## Playing: how fast (px/s), how long they stop, how long they try to get somewhere, and how far from the neighbor.
const PET_RUNS := 74.0
const CHASES := 66.0
const RESTS := 2.6
const ROUND := 7.0
const BESIDE := 21.0
const YARD_LEAST := 2.0
const YARD_MOST := 6.0

var step: Step = Step.WAITING
## Where it is (px of the world, not of the map), and how it moves (px/s).
var at: Vector2 = Vector2.ZERO
var speed: Vector2 = Vector2.ZERO
var stride: float = 0.0
## Where it looks.
var face: Vector2 = Vector2(0.0, -1.0)
## The hero is being called back: steering is out of their hands.
var is_calling: bool = false
var _call_time: float = 0.0
var _errand: Errand = Errand.NONE
## The way from the signpost to its place at home (px of the world), and how far along it the child is.
var _way: PackedVector2Array = []
var _way_of: Homestead = null
var _along: float = 0.0
var _stuck: float = 0.0
## It ran up to the hero and waits for them to speak.
var _is_beside: bool = false
var _bark_in: float = 0.0
var _led_for: float = 0.0
## It spoke at home, and the neighbor has yet to.
var _brought: bool = false
## Where it plays with the pet now (tile), and since when.
var _round: int = 0
var _round_time: float = 0.0
var _rest: float = 0.0
var _toy: Vector2i = Vector2i.ZERO


func reset() -> void:
	step = Step.WAITING
	at = Vector2.ZERO
	speed = Vector2.ZERO
	stride = 0.0
	is_calling = false
	_call_time = 0.0
	_errand = Errand.NONE
	_way.clear()
	_way_of = null
	_along = 0.0
	_stuck = 0.0
	_is_beside = false
	_bark_in = 0.0
	_led_for = 0.0
	_brought = false
	_round = 0
	_round_time = 0.0
	_rest = 0.0
	_toy = Vector2i.ZERO


static func _middle(tile: Vector2i) -> Vector2:
	return (Vector2(tile) + Vector2(0.5, 0.5)) * T


## Where it stands at home (tile).
static func place(home: Homestead) -> Vector2i:
	return home.person + Vector2i(1, -1)


## On the map of [param w] (px).
func on_map(w: GameWorld) -> Vector2:
	return at - Vector2(w.map.origin * T)


## Which way the hero has to go right now (px on the map), while [member is_calling]; zero while turning.
func pull(w: GameWorld) -> Vector2:
	return (on_map(w) - Vector2(w.player.x, w.player.y)).normalized() if _call_time >= TURNS else Vector2.ZERO


func _find_way(home: Homestead) -> void:
	_way_of = home
	_way.clear()
	var first := 0
	for i: int in home.road.size():
		if home.road[i].distance_squared_to(home.post) < home.road[first].distance_squared_to(home.post):
			first = i
	for t: Vector2i in home.road.slice(first) + home.path:
		# The road is two tiles wide.
		_way.append(Vector2(t + Vector2i.ONE) * T)
	_way.append(_middle(place(home)))
	if at == Vector2.ZERO:
		at = _way[-1] if step == Step.HOME else _point(_along)


func _length() -> float:
	var sum := 0.0
	for i: int in range(1, _way.size()):
		sum += _way[i - 1].distance_to(_way[i])
	return sum


## The place [param along] px down the way.
func _point(along: float) -> Vector2:
	for i: int in range(1, _way.size()):
		var part := _way[i - 1].distance_to(_way[i])
		if along <= part:
			return _way[i - 1].lerp(_way[i], along / maxf(part, 0.001))
		along -= part
	return _way[-1]


## x: how far down the way the nearest place to [param to] is; y: how far off that is.
func _nearest(to: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	var sum := 0.0
	for i: int in range(1, _way.size()):
		var on := Geometry2D.get_closest_point_to_segment(to, _way[i - 1], _way[i])
		if on.distance_to(to) < best.y:
			best = Vector2(sum + _way[i - 1].distance_to(on), on.distance_to(to))
		sum += _way[i - 1].distance_to(_way[i])
	return best


func update(w: GameWorld, home: Homestead, dt: float) -> void:
	if _way_of != home:
		_find_way(home)
	var hero := Vector2(w.player.x, w.player.y) + Vector2(w.map.origin * T)
	_bark_in -= dt
	if step != Step.HOME and w.mission.quest.stage != "new":
		# The hero found the way without it.
		_come_home(w)
	if step == Step.WAITING:
		_wait(w, hero, dt)
	elif step == Step.LEADING:
		_lead(w, hero, dt)
	elif w.mission.rescue.step == Rescue.Step.HOME:
		_play(w, home, hero, dt)
	else:
		_stand_at_home(w, home, hero, dt)


# ------------------------------------------------------------------ moving

func _move_to(to: Vector2, dt: float) -> void:
	var by := to - at
	speed = by / maxf(dt, 0.0001)
	stride += by.length()
	if by.length() > 0.05:
		face = by.normalized()
	at = to


func _stand(looks: Vector2) -> void:
	speed = Vector2.ZERO
	if looks.distance_to(at) > 1.0:
		face = (looks - at).normalized()


## Runs toward [param to] around nothing. False: something is in the way.
func _run(w: GameWorld, to: Vector2, fast: float, dt: float) -> bool:
	var by := (to - at).limit_length(fast * dt)
	var here := on_map(w)
	var r := GridPhysics.move(w.map, here.x, here.y, 4.0, 4.0, by.x, by.y, false, true)
	_move_to(Vector2(r.x, r.y) + Vector2(w.map.origin * T), dt)
	return not r.hit_x and not r.hit_y


func _say(w: GameWorld, key: String) -> void:
	_bark_in = BARK_EVERY
	w.mission.bark_by("child", w.mission.quest.next_line(w, key))
	w.sound("talk")


static func _can_listen(w: GameWorld) -> bool:
	return not w.swim.active and w.swim.drowning < 0.0 and w.ledge_hop < 0.0 and w.player.hp > 0 and not w.is_dashing() and w.player.stagger <= 0.0


# ------------------------------------------------------------------ at the signpost

## Runs up to the hero and waits to be spoken to, which only the action button does (David, Dec 24: so that
## everybody learns about it). Whoever walks off instead is called back.
func _wait(w: GameWorld, hero: Vector2, dt: float) -> void:
	if is_calling:
		_call_back(w, hero, dt)
		return
	var far := at.distance_to(hero)
	var danger := Mission._is_danger(w)
	if far > LOST:
		_is_beside = false
	if danger or not _can_listen(w) or not _is_beside and far > SEES:
		_stuck = 0.0
		var post := _point(0.0)
		if at.distance_to(post) > 2.0 and far > SEES:
			_run(w, post, w.tuning().move_speed * 0.6, dt)
		else:
			_stand(hero)
		if far < HAILS and _bark_in <= 0.0:
			_say(w, "child_careful" if danger else "child_hails")
	elif _is_beside:
		_stand(hero)
		if far > WALKS_OFF:
			_begin_call(w, far, "child_hails")
		elif _bark_in <= 0.0:
			_say(w, "child_asks")
	elif far < TALKS or _stuck > GIVES_UP and far < WALKS_OFF:
		_stand(hero)
		_is_beside = true
		_bark_in = minf(_bark_in, 1.0)
	elif not _run(w, hero, w.tuning().move_speed * FAST, dt) or speed.length() < 10.0:
		_stuck += dt


## Waits beside the hero to be spoken to.
func is_asking(w: GameWorld) -> bool:
	return step == Step.WAITING and _is_beside and not is_calling and on_map(w).distance_to(Vector2(w.player.x, w.player.y)) < ANSWERS


## The hero comes along.
func lead(_w: GameWorld) -> void:
	step = Step.LEADING
	_along = _nearest(at).x
	_errand = Errand.RETURNING
	_led_for = 0.0
	_bark_in = BARK_EVERY


# ------------------------------------------------------------------ on the way

func _lead(w: GameWorld, hero: Vector2, dt: float) -> void:
	_led_for += dt
	if is_calling:
		_call_back(w, hero, dt)
		return
	var fast := w.tuning().move_speed * FAST
	match _errand:
		Errand.FETCHING:
			_move_to(at.move_toward(hero, fast * dt), dt)
			if at.distance_to(hero) < TALKS:
				_say(w, "child_fetches")
				_along = _nearest(hero).x
				_errand = Errand.RETURNING
			return
		Errand.RETURNING:
			var road := _point(_along)
			_move_to(at.move_toward(road, fast * dt), dt)
			if at.distance_to(road) < 1.0:
				_errand = Errand.NONE
			return
	var far := at.distance_to(hero)
	if Mission._is_danger(w):
		_stand(hero)
		if _bark_in <= 0.0 and far < HAILS:
			_say(w, "child_careful")
		return
	var there := _nearest(hero)
	# Whoever runs ahead on the road isn't lost.
	var strays := far > w.tuning().child_leash * T and not (there.y < OFF_WAY and there.x > _along)
	if strays and far < LOST and _can_listen(w):
		_begin_call(w, far, "child_calls")
		return
	var end := _length()
	if _along >= end:
		_stand(hero)
		if far < TALKS * 2.5 and _can_listen(w):
			w.mission.face(w, on_map(w))
			_come_home(w)
			_brought = true
			w.note("child", "home", roundf(_led_for))
			w.mission.quest.open(w, "lead")
		elif _bark_in <= 0.0:
			_say(w, "child_waits")
		return
	var ahead := _along - there.x if there.y < OFF_WAY else far
	var share := clampf((WAITS - ahead) / (WAITS - AHEAD), 0.0, 1.0)
	if share < 0.05:
		_stand(hero)
		if _bark_in <= 0.0:
			_say(w, "child_waits")
		return
	_along = minf(end, _along + fast * share * dt)
	_move_to(_point(_along), dt)


func _begin_call(w: GameWorld, far: float, words: String) -> void:
	is_calling = true
	_call_time = 0.0
	w.cancel_charge()
	w.note("child", "called back", roundf(far / T))
	_say(w, words)


## It calls, and the hero turns around and walks back to it. If something is in the way it comes itself.
func _call_back(w: GameWorld, hero: Vector2, dt: float) -> void:
	_call_time += dt
	_stand(hero)
	var far := at.distance_to(hero)
	if Mission._is_danger(w) or not _can_listen(w) or far > LOST:
		is_calling = false
	elif far < (BACK if step == Step.LEADING else TALKS):
		is_calling = false
		w.player.vx = 0.0
		w.player.vy = 0.0
	elif _call_time > PULLS:
		is_calling = false
		if step == Step.LEADING:
			_errand = Errand.FETCHING
		_is_beside = false
		w.note("child", "fetched the hero")


# ------------------------------------------------------------------ at home

func _come_home(w: GameWorld) -> void:
	var was_near := step == Step.LEADING and on_map(w).distance_to(Vector2(w.player.x, w.player.y)) < LOST
	step = Step.HOME
	is_calling = false
	_errand = Errand.NONE
	if not was_near:
		at = _way[-1]


func _stand_at_home(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	if at.distance_to(_way[-1]) > 2.0:
		_run_or_be(w, _way[-1], CHASES, dt)
		return
	_stand(hero if at.distance_to(hero) < Mission.HEAR_REACH else _middle(home.person) - Vector2(0.0, 60.0))
	if _brought and w.mission.quest.stage == "new":
		_brought = false
		w.mission.meet(w)


## Like [method _run], but it gets there even if something is in the way.
func _run_or_be(w: GameWorld, to: Vector2, fast: float, dt: float) -> void:
	_stuck = 0.0 if _run(w, to, fast, dt) else _stuck + dt
	if _stuck > GIVES_UP:
		_stuck = 0.0
		at = to


## Where the pet runs to (px on the map).
func pet_goal(w: GameWorld, home: Homestead) -> Vector2:
	var rest := Mission._spot(w, home.person + Vector2i(-1, -1)) + Vector2(-6.0, 4.0)
	return rest if _toy == Vector2i.ZERO else _middle(_toy) - Vector2(w.map.origin * T)


## The pet runs somewhere, the child after it; they stop, and it starts over.
func _play(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	if hero.distance_to(_middle(home.person)) > LOST:
		_stand(hero)
		return
	var pet := Vector2(w.mission.rescue.x, w.mission.rescue.y) + Vector2(w.map.origin * T)
	_round_time += dt
	var beside := pet + Vector2(BESIDE if at.x > pet.x else -BESIDE, 1.0)
	if at.distance_to(beside) > 4.0:
		_run(w, beside, CHASES, dt)
	else:
		_stand(pet)
	if at.distance_to(pet) < BESIDE + 6.0 and Vector2(w.mission.rescue.vx, w.mission.rescue.vy).length() < 3.0:
		_rest += dt
	if _rest > RESTS or _round_time > ROUND:
		_round += 1
		_round_time = 0.0
		_rest = 0.0
		_toy = _next_toy(w, home, pet)


## Somewhere in the yard with a clear run to it; every fourth time back beside the neighbor (zero).
func _next_toy(w: GameWorld, home: Homestead, from: Vector2) -> Vector2i:
	if _round % 4 == 0:
		return Vector2i.ZERO
	for k: int in 40:
		var turn := absi(hash([_round, k, "play"])) % 360
		var far := lerpf(YARD_LEAST, YARD_MOST, absi(hash([k, _round, "far"])) % 100 / 100.0)
		var tile := home.person + Vector2i((Vector2.from_angle(deg_to_rad(turn)) * far).round())
		if home.yard_area().grow(-1).has_point(tile) and not home.house.area().grow(1).has_point(tile) and _middle(tile).distance_to(from) > T * 2.5 and _is_clear(w, home, from, _middle(tile)):
			return tile
	return Vector2i.ZERO


static func _is_clear(w: GameWorld, home: Homestead, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 5.0)
	for i: int in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		if p.distance_to(_middle(home.person)) < T * 1.2:
			return false
		for off: Vector2 in [Vector2(-9, 0), Vector2(9, 0), Vector2(0, -7), Vector2(0, 7)]:
			var c := Vector2i(((p + off) / T).floor()) - w.map.origin
			if w.map.is_solid(c.x, c.y) or w.map.is_swim(c.x, c.y):
				return false
	return true


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"step": step, "along": _along}


## [param met]: somebody already spoke to the neighbor (games from before there was a child).
func apply_dict(d: Dictionary, met: bool) -> void:
	reset()
	step = int(d.get("step", Step.HOME if met else Step.WAITING)) as Step
	_along = float(d.get("along", 0.0)) if step == Step.LEADING else 0.0


## Everything, also what is going on right now (recorded runs).
func to_snapshot() -> Array:
	return [step, _along, at, speed, stride, face, is_calling, _call_time, _errand, _stuck, _bark_in, _led_for, _brought, _round, _round_time, _rest, _toy, _is_beside]


func apply_snapshot(s: Array) -> void:
	step = int(s[0]) as Step
	_along = float(s[1])
	at = s[2]
	speed = s[3]
	stride = float(s[4])
	face = s[5]
	is_calling = bool(s[6])
	_call_time = float(s[7])
	_errand = int(s[8]) as Errand
	_stuck = float(s[9])
	_bark_in = float(s[10])
	_led_for = float(s[11])
	_brought = bool(s[12])
	_round = int(s[13])
	_round_time = float(s[14])
	_rest = float(s[15])
	_toy = s[16]
	_is_beside = bool(s[17])
