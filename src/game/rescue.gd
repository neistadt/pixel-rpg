class_name Rescue
extends RefCounted
## What waits in the ruins of the first mission (David, Dec 23): a slow guardian of stone, the chest it
## leaves behind with the key to the den, and in there the neighbor's pet, scared out of its mind. It
## charges, bounces off the shield, comes back slowly to smell the hero, and makes a friend. Then it
## follows them home. None of it needs the neighbor to be met first. Part of [Mission].

enum Step { GUARDED, BEATEN, OPENED, UNLOCKED, FRIEND, HOME }
## The pet: hiding, telling that it will charge, charging, walking back, dazed, coming closer, smelling
## the hero, happy, on the way with them.
enum Mood { HIDING, WARNING, CHARGING, BACK, DAZED, CLOSER, SNIFFING, HAPPY, WITH_HERO }

const FACTS: Dictionary[String, Step] = {"guardian_beaten": Step.BEATEN, "chest_opened": Step.OPENED, "den_open": Step.UNLOCKED, "pet_friend": Step.FRIEND, "pet_home": Step.HOME}

const GUARDIAN := "stone_guardian"
const TUNIC := "padded_tunic"
const KEY := "den_key"
## The chest holds it for whoever has no magic weapon yet (David, Jan 1).
const WAND := "willow_wand"
## How near the hero has to be (px): to open the chest, the door with the key, and to scare the pet.
const CHEST_REACH := 26.0
const DOOR_REACH := 30.0
const SCARED := 120.0
const WARNS := 0.8
const CHARGE_SPEED := 190.0
const CHARGE_TIME := 0.9
const PUSH := 210.0
const DAZE := 2.4
## After running the hero over this often it is too tired to be afraid.
const TRIES := 3
const CREEP := 17.0
## Moving faster than this (px/s) makes it stop and wait.
const STARTLES := 45.0
const SMELLS := 1.5
const JOY := 2.6
const RADIUS := 6.0
## How far behind the hero it keeps (px along their way), and when it has lost them.
const KEEP := 26.0
const LOST := 320.0
const CRUMB := 6.0
## So near its home (px) it runs ahead.
const KNOWS_HOME := 130.0
## The chest is thrown out of the rubble: how long it flies (s), how high (px), and how far clear of it it lands (tiles).
const POP := 0.75
const POP_HEIGHT := 34.0
const CLEAR := Vector2i(3, 4)
## With the guardian beaten the pet calls from the den until somebody opens it (David, Dec 24): so often (s), more
## often once the hero is that far from the gate, and heard so far (px).
const CALLS := 5.0
const CALLS_FAR := 3.0
const LEAVING := 180.0
const HEARD := 400.0
const RATTLES := 0.5


var step: Step = Step.GUARDED
## Where the chest stands (tile of the world), once there is one.
var chest: Vector2i = Vector2i.ZERO
## The pet (px on the map).
var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
var stride: float = 0.0
var faces_left: bool = false
var mood: Mood = Mood.HIDING
var mood_time: float = 0.0
var _dir: Vector2 = Vector2.ZERO
var _runs: int = 0
## Where the hero went, for it to follow (px).
var _trail: PackedVector2Array = []
var _map: DungeonMap = null
var _placed: bool = false
var _met_boss: bool = false
## Where the guardian fell (px), and how long the chest has been flying from there.
var _fell: Vector2 = Vector2.ZERO
var _flown: float = POP
var _swims: bool = false
## It was in the water before it came to the bridge it is at.
var _from_water: bool = false
## What keeps the gate shut besides its lock, and whether the wand was in the chest.
var ice := DenIce.new()
var gave_wand: bool = false
## Until the pet calls again, and since it last did (s).
var _calls_in: float = 1.0
var called: float = INF


func reset() -> void:
	step = Step.GUARDED
	chest = Vector2i.ZERO
	mood = Mood.HIDING
	mood_time = 0.0
	_runs = 0
	_trail.clear()
	_map = null
	_placed = false
	_met_boss = false
	_flown = POP
	_swims = false
	_calls_in = 1.0
	called = INF
	ice.reset()
	gave_wand = false


## The land moved under everybody by [param by] px.
func shift(by: Vector2) -> void:
	x += by.x
	y += by.y
	_fell += by
	for i: int in _trail.size():
		_trail[i] += by


func is_friend() -> bool:
	return step >= Step.FRIEND


## What happened of it, as facts of the [Quest].
func has_happened(fact: String) -> bool:
	return gave_wand if fact == "wand_found" else FACTS.has(fact) and step >= FACTS[fact]


## The pet is somewhere on this map.
func is_here() -> bool:
	return _placed


## The den is still shut.
func is_locked() -> bool:
	return step < Step.UNLOCKED


func can_open_chest(w: GameWorld) -> bool:
	return step == Step.BEATEN and w.boss_fall == null and _flown >= POP and Mission._spot(w, chest).distance_to(Vector2(w.player.x, w.player.y)) < CHEST_REACH


## The chest is there to be seen (open or not).
func has_chest(w: GameWorld) -> bool:
	return step >= Step.BEATEN and w.boss_fall == null


## Where the chest is right now (px on the map), and how high above the ground.
func chest_at(w: GameWorld) -> Vector3:
	var there := Mission._spot(w, chest)
	var k := clampf(_flown / POP, 0.0, 1.0)
	# One big bow, and a little hop where it lands.
	var up := sin(PI * k / 0.75) * POP_HEIGHT if k < 0.75 else sin(PI * (k - 0.75) / 0.25) * 5.0
	var at := _fell.lerp(there, minf(1.0, k / 0.75)) if k < 1.0 else there
	return Vector3(at.x, at.y, up if k < 1.0 else 0.0)


func _throw_chest(w: GameWorld, dt: float) -> void:
	if step != Step.BEATEN or w.boss_fall != null or _flown >= POP:
		return
	if _flown == 0.0:
		w.sound("pop")
	var before := _flown
	_flown += dt
	if before < POP * 0.75 and _flown >= POP * 0.75:
		w.sound("thud")
		w.shake = maxf(w.shake, 2.0)


func update(w: GameWorld, home: Homestead, dt: float) -> void:
	if _map != w.map:
		_map = w.map
		_shut_den(w, home, is_locked())
		if step >= Step.OPENED:
			w.keyring.make_up(KEY, _key_words(w), not is_locked())
	mood_time += dt
	_throw_chest(w, dt)
	ice.update(w, dt)
	if step == Step.GUARDED:
		_guard(w, home)
	elif step == Step.OPENED and not ice.is_there(w):
		_try_key(w, home)
	if step == Step.BEATEN or step == Step.OPENED:
		_call_for_help(w, home, dt)
	_update_pet(w, home, dt)


## The middle of the den's gate (px on the map).
func gate_at(w: GameWorld, home: Homestead) -> Vector2:
	return Vector2(home.den.corner + Vector2i(home.den.plan.gate + 1, 0) - w.map.origin) * GridPhysics.TILE


func _call_for_help(w: GameWorld, home: Homestead, dt: float) -> void:
	called += dt
	var far := gate_at(w, home).distance_to(Vector2(w.player.x, w.player.y))
	if w.boss_fall != null or _flown < POP or far > HEARD:
		return
	_calls_in -= dt
	if _calls_in > (CALLS - CALLS_FAR if far > LEAVING else 0.0):
		return
	_calls_in = CALLS
	called = 0.0
	_call(w, "yelp")
	var lines: Array = w.mission.book.pet(str(w.mission.story["pet"])).get("calls", []) if w.mission.book != null else []
	if not lines.is_empty():
		w.mission.bark_by("pet", str(lines[int(w.time) % lines.size()]))
	w.note("pet", "calls", roundi(far / GridPhysics.TILE))


# ------------------------------------------------------------------ the ruins

## Its guardian stands there as long as nobody beat it, whenever that land is around the hero.
func _guard(w: GameWorld, home: Homestead) -> void:
	var at := Mission._spot(w, home.arena())
	var room := Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * GridPhysics.TILE).grow(-3.0 * GridPhysics.TILE)
	if not room.has_point(at) or w.boss_fall != null:
		return
	var there := false
	var stirs := false
	for e: Actors.Enemy in w.enemies:
		if e.def.id == GUARDIAN:
			there = true
			stirs = e.woken
	if not there:
		var def := w.def_by_id(GUARDIAN)
		if def == null:
			return
		var e := Actors.Enemy.new(def, at.x, at.y)
		e.face = Vector2(0, -1)
		e.guarding = true
		e.home = at
		w.enemies.append(e)
	# Its name comes up as it rises, right in front of the hero.
	if not _met_boss and stirs:
		_met_boss = true
		w.note("boss met", GUARDIAN)
		w.cue("boss:" + GUARDIAN)


## The boss [param e] was beaten: if it was the guardian, it leaves a chest where it falls.
func beaten(w: GameWorld, e: Actors.Enemy) -> void:
	if step != Step.GUARDED or e.def.id != GUARDIAN or w.map.home == null:
		return
	step = Step.BEATEN
	_fell = Vector2(e.x, e.y)
	_flown = 0.0
	chest = _free_spot(w, w.map.home, _tile(w, _fell))
	w.note("mission", "guardian beaten")
	w.save_wanted = true


## The nearest tile in the ruins with room all around it that is clear of the rubble at [param from], and of the hero.
static func _free_spot(w: GameWorld, home: Homestead, from: Vector2i) -> Vector2i:
	var best := home.arena()
	var least := INF
	var area := home.ruins_area().grow(-1)
	var hero := _tile(w, Vector2(w.player.x, w.player.y))
	for ty: int in range(area.position.y, area.end.y):
		for tx: int in range(area.position.x, area.end.x):
			var t := Vector2i(tx, ty)
			var off := (t - from).abs()
			if off.x < CLEAR.x and off.y < CLEAR.y:
				continue
			var far := Vector2(t).distance_to(from) + (6.0 if Vector2(t).distance_to(hero) < 2.5 else 0.0)
			if far >= least or home.den.area().grow(1).has_point(t):
				continue
			var free := true
			for d: Vector2i in Terrain.N8 + [Vector2i.ZERO]:
				var c := t + d - w.map.origin
				free = free and not w.map.is_solid(c.x, c.y)
			if free:
				least = far
				best = t
	return best


## The chest is opened: something to wear, the key, and a wand.
func open_chest(w: GameWorld) -> void:
	step = Step.OPENED
	var before := w.gains.size()
	if w.gear != null:
		w.gear.find(w, TUNIC)
		gave_wand = not w.gear.has_magic() and w.gear.find(w, WAND)
	w.keyring.find(w, KEY, _key_words(w))
	w.sound("pickup")
	w.note("mission", "chest " + (TUNIC if w.gear != null and w.gear.items().has(TUNIC) else "nothing"))
	# What is new, one line above the other.
	for i: int in range(before, w.gains.size()):
		w.gains[i].y += (i - before) * 9.0
	if gave_wand:
		w.note("gift", WAND)
	elif w.gear != null:
		w.note("gift", "kept own magic")
	w.save_wanted = true


func _key_words(w: GameWorld) -> Dictionary:
	return {"ruins": str(w.mission.story.get("ruins", "the ruins"))}


func _try_key(w: GameWorld, home: Homestead) -> void:
	var door := (Vector2(home.den.doorstep().position - w.map.origin) + Vector2(1.0, 2.0)) * GridPhysics.TILE
	if door.distance_to(Vector2(w.player.x, w.player.y)) > DOOR_REACH:
		return
	step = Step.UNLOCKED
	_shut_den(w, home, false)
	w.sound("door")
	w.shake = maxf(w.shake, 2.0)
	w.keyring.use(w, KEY)
	w.note("mission", "den open")
	w.save_wanted = true


func _shut_den(w: GameWorld, home: Homestead, shut: bool) -> void:
	for i: int in 2:
		var c := home.den.corner + Vector2i(home.den.plan.gate + i, 0) - w.map.origin
		if c.x >= 0 and c.y >= 0 and c.x < w.map.width and c.y < w.map.height:
			w.map._solid[c.y * w.map.width + c.x] = 1 if shut else 0


# ------------------------------------------------------------------ the pet

func _go(next: Mood) -> void:
	mood = next
	mood_time = 0.0


func _call(w: GameWorld, what: String) -> void:
	var sounds: Dictionary = w.mission.book.pet(str(w.mission.story["pet"])).get("sounds", {}) if w.mission.book != null else {}
	if sounds.has(what):
		w.sound(str(sounds[what]))


static func _tile(w: GameWorld, at: Vector2) -> Vector2i:
	return Vector2i((at / GridPhysics.TILE).floor()) + w.map.origin


func _update_pet(w: GameWorld, home: Homestead, dt: float) -> void:
	var hero := Vector2(w.player.x, w.player.y)
	if step < Step.FRIEND:
		_placed = true
		if mood == Mood.HIDING:
			_put(Mission._spot(w, home.den.far_end()))
		_be_scared(w, home, hero, dt)
	elif step == Step.HOME:
		_placed = true
		_stay_home(w, home, dt)
	else:
		_follow(w, home, hero, dt)
	var c := Vector2i(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))
	if not w.map.is_deck(c.x, c.y):
		_from_water = is_in_river(w.map, c)
	if swims(w) != _swims:
		_swims = not _swims
		w.swim.splashes.append(Vector3(x, y, 0.0))
		w.sound("splash" if _swims else "waterOut")


## In deep water or deep mud, with only head and back above it.
func swims(w: GameWorld) -> bool:
	return is_under_bridge(w) or w.map.is_swim(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))


## In water that leads under a bridge, not in the ford where one has fallen in.
static func is_in_river(map: DungeonMap, c: Vector2i) -> bool:
	var g := map.ground_at(c.x, c.y)
	return g != null and (g.wade or g.swim) and map.deck_at(c.x, c.y) == 0


## Followed the hero under a bridge, not onto it.
func is_under_bridge(w: GameWorld) -> bool:
	return _from_water and w.map.is_deck(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))


func _put(at: Vector2) -> void:
	x = at.x
	y = at.y
	vx = 0.0
	vy = 0.0


func _be_scared(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	var to := hero - Vector2(x, y)
	var in_den := home.den.holds(_tile(w, hero))
	if mood != Mood.CHARGING and absf(to.x) > 2.0:
		faces_left = to.x < 0.0
	match mood:
		Mood.HIDING:
			if in_den and not is_locked() and to.length() < SCARED and mood_time > 0.6:
				_call(w, "warn")
				_go(Mood.WARNING)
			elif not in_den:
				mood_time = 0.0
		Mood.WARNING:
			vx = 0.0
			vy = 0.0
			if not in_den:
				_go(Mood.HIDING)
			elif mood_time >= WARNS:
				_dir = to.normalized() if to.length() > 0.01 else Vector2(0.0, -1.0)
				faces_left = _dir.x < 0.0
				_call(w, "charge")
				_go(Mood.CHARGING)
		Mood.CHARGING:
			if to.length() < RADIUS + w.player.radius + 3.0:
				_bump(w, to)
			elif not _walk(w, _dir * CHARGE_SPEED, dt) or mood_time > CHARGE_TIME:
				_go(Mood.BACK)
		Mood.BACK:
			var back := Mission._spot(w, home.den.far_end()) - Vector2(x, y)
			if back.length() < 4.0 or mood_time > 3.0:
				_go(Mood.HIDING)
			else:
				_walk(w, back.normalized() * 70.0, dt)
		Mood.DAZED:
			# It slides back from the bump, then sits there.
			_walk(w, Vector2(vx, vy) * maxf(0.0, 1.0 - dt * 7.0), dt)
			if mood_time >= DAZE:
				_call(w, "happy")
				_go(Mood.CLOSER)
		Mood.CLOSER:
			var calm := Vector2(w.player.vx, w.player.vy).length() < STARTLES and w.player.dash_timer <= 0.0
			if to.length() < RADIUS + w.player.radius + 6.0:
				vx = 0.0
				vy = 0.0
				_go(Mood.SNIFFING)
			elif to.length() > SCARED * 1.6:
				# The hero left; it is brave enough to come along.
				_befriend(w)
			elif calm and fmod(mood_time, 1.3) < 0.85:
				_walk(w, to.normalized() * CREEP, dt)
			else:
				vx = 0.0
				vy = 0.0
		Mood.SNIFFING:
			vx = 0.0
			vy = 0.0
			if to.length() > 40.0:
				_go(Mood.CLOSER)
			elif mood_time >= SMELLS:
				_befriend(w)


## It ran into the hero: into the shield, or over them.
func _bump(w: GameWorld, to: Vector2) -> void:
	var p := w.player
	if w.shield_blocks(-_dir):
		w.shield_hit("pet")
		w.shake = maxf(w.shake, 3.0)
		_call(w, "yelp")
		w.note("pet", "bonked", _runs)
		vx = -_dir.x * 130.0
		vy = -_dir.y * 130.0
		_go(Mood.DAZED)
		return
	if p.dash_timer > 0.0:
		_go(Mood.BACK)
		return
	_runs += 1
	# It only wants them gone: nobody is hurt.
	w._throw_player(Vector2(p.x, p.y) - to.normalized(), PUSH)
	w.shake = maxf(w.shake, 3.0)
	w.sound("thud")
	w.note("pet", "ran over", _runs)
	_go(Mood.DAZED if _runs >= TRIES else Mood.BACK)
	vx = 0.0
	vy = 0.0


func _befriend(w: GameWorld) -> void:
	step = Step.FRIEND
	_trail.clear()
	_go(Mood.HAPPY)
	_call(w, "happy")
	w.note("pet", "friend", _runs)
	w.save_wanted = true


## Moves it at [param speed] (px/s). False: something is in the way.
func _walk(w: GameWorld, speed: Vector2, dt: float) -> bool:
	var r := GridPhysics.move(w.map, x, y, RADIUS - 1.0, RADIUS - 1.0, speed.x * dt, speed.y * dt, true, true)
	_step_to(Vector2(r.x, r.y), dt)
	return not r.hit_x and not r.hit_y


func _step_to(to: Vector2, dt: float) -> void:
	var by := to - Vector2(x, y)
	vx = by.x / maxf(dt, 0.0001)
	vy = by.y / maxf(dt, 0.0001)
	stride += by.length()
	if absf(vx) > 3.0 and mood == Mood.WITH_HERO:
		faces_left = vx < 0.0
	x = to.x
	y = to.y


## How far along [param trail] somebody at [param from] gets in [param dt], keeping [param keep] px behind its end. What lies behind
## them is taken off it.
static func along(trail: PackedVector2Array, from: Vector2, keep: float, dt: float) -> Array:
	var left := 0.0
	var before := from
	for at: Vector2 in trail:
		left += before.distance_to(at)
		before = at
	var go := minf(left - keep, maxf(40.0, (left - keep) * 3.2) * dt)
	var at := from
	while go > 0.0 and not trail.is_empty():
		var by := trail[0] - at
		if by.length() <= go:
			go -= by.length()
			at = trail[0]
			trail.remove_at(0)
		else:
			at += by.normalized() * go
			go = 0.0
	return [at, trail]


## Where the hero went, a little behind them.
func _follow(w: GameWorld, home: Homestead, hero: Vector2, dt: float) -> void:
	if not _placed or Vector2(x, y).distance_to(hero) > LOST:
		_placed = true
		_put(hero)
		_trail = PackedVector2Array([hero])
	if mood == Mood.HAPPY:
		vx = 0.0
		vy = 0.0
		if mood_time < JOY:
			return
	if mood != Mood.WITH_HERO:
		_go(Mood.WITH_HERO)
	if _trail.is_empty() or _trail[-1].distance_to(hero) >= CRUMB:
		_trail.append(hero)
	var there := Mission._spot(w, home.person + Vector2i(-1, -1))
	if Vector2(x, y).distance_to(there) < KNOWS_HOME and hero.distance_to(there) < KNOWS_HOME * 1.5:
		step = Step.HOME
		_go(Mood.WITH_HERO)
		_call(w, "happy")
		w.note("mission", "pet home")
		w.save_wanted = true
		return
	var went := along(_trail, Vector2(x, y), KEEP, dt)
	_trail = went[1]
	_step_to(went[0], dt)


## With whoever missed it: it plays with their child.
func _stay_home(w: GameWorld, home: Homestead, dt: float) -> void:
	var there := w.mission.child.pet_goal(w, home)
	var to := there - Vector2(x, y)
	if to.length() > LOST or mood_time > 5.0 and mood == Mood.WITH_HERO:
		_put(there)
		to = Vector2.ZERO
	if to.length() < 3.0:
		faces_left = w.mission.child.on_map(w).x < x
		if mood == Mood.WITH_HERO:
			_go(Mood.HAPPY)
		vx = 0.0
		vy = 0.0
		return
	if mood == Mood.HAPPY:
		_go(Mood.WITH_HERO)
	_walk(w, to.normalized() * minf(MissionChild.PET_RUNS, to.length() / maxf(dt, 0.0001)), dt)
	if absf(to.x) > 2.0:
		faces_left = to.x < 0.0


func to_dict() -> Dictionary:
	return {"step": step, "chest": [chest.x, chest.y], "ice": ice.to_dict(), "wand": gave_wand}


func apply_dict(d: Dictionary) -> void:
	reset()
	step = int(d.get("step", Step.GUARDED)) as Step
	var at: Array = d.get("chest", [0, 0])
	chest = Vector2i(int(at[0]), int(at[1]))
	ice.apply_dict(d.get("ice", {}), step >= Step.OPENED)
	gave_wand = bool(d.get("wand", false))
	if step == Step.FRIEND:
		mood = Mood.WITH_HERO


## Everything, also what is going on right now (recorded runs).
func to_snapshot() -> Array:
	return [x, y, vx, vy, stride, faces_left, mood, mood_time, _dir, _runs, _trail, _placed, _met_boss, _fell, _flown, _swims, _calls_in, called, ice.to_snapshot()]


func apply_snapshot(s: Array) -> void:
	x = float(s[0])
	y = float(s[1])
	vx = float(s[2])
	vy = float(s[3])
	stride = float(s[4])
	faces_left = bool(s[5])
	mood = int(s[6]) as Mood
	mood_time = float(s[7])
	_dir = s[8]
	_runs = int(s[9])
	_trail = s[10]
	_placed = bool(s[11])
	_met_boss = bool(s[12])
	if s.size() > 15:
		_fell = s[13]
		_flown = float(s[14])
		_swims = bool(s[15])
	if s.size() > 17:
		_calls_in = float(s[16])
		called = float(s[17])
	if s.size() > 18:
		ice.apply_snapshot(s[18])
