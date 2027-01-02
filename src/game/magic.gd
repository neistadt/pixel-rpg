class_name Magic
extends RefCounted
## The hero's spells (David, Dec 31): a staff casts from four slots and takes both hands, a wand from two and leaves
## one for a shield. Holding the attack button opens a wheel with the spells in the slots, a flick toward one
## casts it, and a quick tap casts the last one again ([Gestures.SpellFlick] tells them apart). Spells aim by themselves.

const SLOTS := 4
const MOST_MANA := 100.0
## The button is down this long before the wheel shows and the world slows down, so that a tap does neither.
const WHEEL_AFTER := 0.13
## The world is slow for so long while the wheel is open, then speeds up again in so long: no standing still forever.
const SLOW_FOR := 1.5
const SLOW_ENDS := 0.5
## A cast a little too early still counts (s).
const EARLY := 0.25
## How long a ward glints after a blow, its shards fly, and a button shakes that can't cast yet.
const GLINT := 0.2
const SHATTER := 0.5
const REFUSE := 0.3

## What a wave of wind (Gale) is made of: it harms nobody.
const WIND := "wind"
## And one of a Vortex, which drags them to its middle this much of the way (David, Jan 2).
const PULL := "pull"
const PULLED := 0.85
const PULL_STUN := 0.6
## The wind carries fire from a burning enemy to others so near (world px).
const FIRE_JUMPS := 44.0
const BLOWN_STUN := 0.4

## All there is to cast. Fire Bolt everybody can (David, Jan 1); the others have to be learned ([Skills], [Scrolls]).
var book: Array[SpellDef] = []
## The scrolls found, and what they taught.
var scrolls := Scrolls.new()
## Ids of the spells in the slots, "" = empty.
var slots: Array[String] = []
## What a tap casts.
var last: String = ""
## The attack button is down with a staff or wand in hand, for this long (real seconds).
var open: bool = false
var held: float = 0.0
## Spell id -> seconds until it can be cast again. Or what is left of the mana.
var cooling: Dictionary = {}
var mana: float = MOST_MANA
## With Deep Well.
var most_mana: float = MOST_MANA
## Blows the ward still takes (0 = none).
var ward: int = 0
# For drawing.
var bolts: Array[Actors.Bolt] = []
var glint: float = 0.0
## Seconds since the ward shattered (INF: long ago), and since a spell was cast.
var shattered: float = INF
var since_cast: float = INF
var refused: float = 0.0
## Cast as soon as the hero can, for so long.
var _wish: String = ""
var _wish_for: float = 0.0


func find(id: String) -> SpellDef:
	for d: SpellDef in book:
		if d.id == id:
			return d
	return null


## Can the hero cast it? A scroll or the trees teach it, or it is free.
func knows(skills: Skills, id: String) -> bool:
	var d := find(id)
	return scrolls.learned.has(id) if d != null and d.from_scroll else skills.knows_spell(id)


## The four slots, "" = empty. At first: all spells there are, of which [method forget] leaves those the hero knows.
func equipped() -> Array[String]:
	if book.is_empty() and slots.is_empty():
		return ["", "", "", ""]
	if slots.is_empty():
		for i: int in SLOTS:
			slots.append(book[i].id if i < book.size() else "")
	return slots


## The spells that [param weapon] can cast: what is in its slots, without the empty ones. If those are all empty, the
## first others, so that there is always something.
func usable(weapon: WeaponDef) -> Array[String]:
	var filled := func(id: String) -> bool: return id != ""
	var here := equipped().slice(0, weapon.spell_slots).filter(filled)
	return here if not here.is_empty() else equipped().filter(filled).slice(0, weapon.spell_slots)


## A new spell goes into the first empty slot, if there is one.
func take_up(id: String) -> void:
	var free := equipped().find("")
	if free >= 0 and not slots.has(id):
		slots[free] = id


## Empties the slots of spells that [param skills] don't have (any more), and ends a ward of theirs.
func forget(skills: Skills) -> void:
	if book.is_empty():
		return
	for i: int in equipped().size():
		if slots[i] != "" and not knows(skills, slots[i]):
			slots[i] = ""
	if slots.all(func(id: String) -> bool: return id == "") and not book.is_empty():
		slots[0] = book[0].id
	if last != "" and not knows(skills, last):
		last = ""
	if ward > 0 and not skills.knows_spell("ward"):
		ward = 0


## Puts a spell in slot [param i]; from another slot it changes places with what was here.
func equip(w: GameWorld, i: int, id: String) -> bool:
	if i < 0 or i >= equipped().size() or find(id) == null or slots[i] == id or not knows(w.skills, id):
		return false
	var from := slots.find(id)
	if from >= 0:
		slots[from] = slots[i]
	slots[i] = id
	w.note("spell", "slot %d %s" % [i + 1, id])
	w.save_wanted = true
	return true


## What a quick tap casts: the last spell, if the weapon still has it. A ward is never repeated by accident.
func on_tap(weapon: WeaponDef) -> String:
	var ids := usable(weapon)
	if last != "" and ids.has(last):
		return last
	for id: String in ids:
		var d := find(id)
		if d != null and d.kind != "ward":
			return id
	return ids[0] if not ids.is_empty() else ""


# ------------------------------------------------------------------ the button

func press() -> void:
	open = true
	held = 0.0


func let_go() -> void:
	open = false
	held = 0.0


func is_wheel_up() -> bool:
	return open and held >= WHEEL_AFTER


## How fast the world runs, with the wheel open at [param slow].
func time_scale(slow: float) -> float:
	if not is_wheel_up():
		return 1.0
	return lerpf(slow, 1.0, clampf((held - SLOW_FOR) / SLOW_ENDS, 0.0, 1.0))


# ------------------------------------------------------------------ casting

## 0 = can be cast, 1 = just cast.
func recharge(id: String, t: Tuning) -> float:
	var d := find(id)
	if d == null:
		return 0.0
	if d.kind == "ward" and ward > 0:
		return 1.0
	if t.magic_mana:
		return 1.0 - clampf(mana / d.mana, 0.0, 1.0) if d.mana > 0.0 else 0.0
	var whole := d.cooldown * t.spell_cooldown
	return clampf(float(cooling.get(id, 0.0)) / whole, 0.0, 1.0) if whole > 0.0 else 0.0


func is_ready(id: String, t: Tuning) -> bool:
	return find(id) != null and recharge(id, t) <= 0.0


## Casts a spell for the hero of [param w]. False if they can't now.
func cast(w: GameWorld, id: String) -> bool:
	var d := find(id)
	if d == null or not knows(w.skills, id) or not w.weapon.magic or w.swim.active or w.ledge_hop >= 0.0 or w.player.hp <= 0:
		return false
	var t := w.tuning()
	if not is_ready(id, t):
		if refused <= 0.0:
			w.sound("empty")
		refused = REFUSE
		return false
	if w.player.cooldown > 0.0:
		_wish = id
		_wish_for = EARLY
		return false
	_wish = ""
	if d.kind != "ward":
		last = id
	w.player.cooldown = t.attack_cooldown
	since_cast = 0.0
	w.note("attack", "spell " + id)
	w.skills.use(w, "magic")
	var far := w.skills.more("far_reach")
	match d.kind:
		"bolt":
			_bolt(w, d, far)
		"ring":
			_wave(w, d.radius * far, d.damage, d.knockback, d.element)
			w.sound("wave")
			w.shake = maxf(w.shake, t.screen_shake * 1.5)
		"wind":
			_wave(w, d.radius * far, 0, d.knockback * w.stats.power(HeroStats.MAGIC, t), WIND)
			w.sound("gale")
			w.shake = maxf(w.shake, t.screen_shake)
		"pull":
			if not _vortex(w, d, far):
				# Nobody to pull: it costs nothing.
				return true
		"ward":
			ward = w.stats.ward_hits(t)
			glint = GLINT
			shattered = INF
			w.sound("ward")
		"chain":
			if not _chain(w, d, far):
				# Nobody to strike: it costs nothing.
				return true
	if t.magic_mana:
		mana = maxf(0.0, mana - d.mana)
	elif d.kind != "ward":
		cooling[id] = d.cooldown * t.spell_cooldown
	return true


func _wave(w: GameWorld, reach: float, damage: int, push: float, element: String) -> void:
	var wave := Actors.Wave.new(w.player.x, w.player.y, reach, damage, push, element)
	wave.kind = HeroStats.MAGIC
	w.waves.append(wave)


func _bolt(w: GameWorld, d: SpellDef, far: float) -> void:
	var p := w.player
	var target := _nearest(w, Vector2(p.x, p.y), d.reach * far, [])
	var dir := Vector2(target.x - p.x, target.y - p.y - 4.0).normalized() if target != null else p.aim
	var ice := w.mission.ice_target(w) if target == null and d.element == "fire" and w.tuning().auto_aim else Vector2.INF
	if ice != Vector2.INF:
		dir = (ice - Vector2(p.x, p.y + 4.0)).normalized()
	_face(p, dir)
	var a := Actors.Arrow.new(p.x, p.y + 4.0, dir, d.speed, d.reach * far)
	a.damage = d.damage
	a.knockback = d.knockback
	a.element = d.element
	a.aoe_radius = d.radius
	a.burst = true
	a.spell = d.id
	w.arrows.append(a)
	w.sound("fireBolt")


## Opens a vortex on the enemy within range who has the most others around them. False if there is nobody: it swirls in the air.
func _vortex(w: GameWorld, d: SpellDef, far: float) -> bool:
	var p := w.player
	var at := Vector2(p.x, p.y) + p.aim * 48.0
	var most := 0
	for e: Actors.Enemy in w.enemies:
		var here := Vector2(e.x, e.y)
		if not w._targetable(e) or here.distance_to(Vector2(p.x, p.y)) > d.reach * far or not _is_clear(w, Vector2(p.x, p.y), here):
			continue
		var many := 0
		for other: Actors.Enemy in w.enemies:
			many += int(w._targetable(other) and here.distance_to(Vector2(other.x, other.y)) <= d.radius * far)
		if many > most or many == most and here.distance_to(Vector2(p.x, p.y)) < at.distance_to(Vector2(p.x, p.y)):
			most = many
			at = here
	var wave := Actors.Wave.new(at.x, at.y, d.radius * far, 0, 0.0, PULL)
	wave.kind = HeroStats.MAGIC
	w.waves.append(wave)
	w.sound("gale")
	if most == 0:
		return false
	_face(p, at - Vector2(p.x, p.y))
	w.note("pull", d.id, most)
	return true


## Drags [param e] toward the middle of a vortex, [param to] away. Heavy ones come less far.
static func pull(w: GameWorld, e: Actors.Enemy, to: Vector2) -> void:
	if e.sitting() or e.hopping() or e.attached() or e.def.immovable or e.airborne():
		return
	# A stunned enemy glides an eighth of its speed (the friction in GameWorld).
	var v := to * 8.0 * PULLED * minf(1.0, GameWorld.REFERENCE_MASS / e.def.mass)
	e.vx = v.x
	e.vy = v.y
	e.stun = maxf(e.stun, PULL_STUN)
	if e.state == Actors.Enemy.State.WINDUP or e.state == Actors.Enemy.State.DASH:
		e.state = Actors.Enemy.State.REST
		e.timer = 0.5


## Strikes the nearest enemy and jumps on from there. False if there is nobody: then it crackles into the air.
func _chain(w: GameWorld, d: SpellDef, far: float) -> bool:
	var p := w.player
	var at := Vector2(p.x, p.y + 4.0)
	var way := PackedVector2Array([at])
	var struck: Array[Actors.Enemy] = []
	var target := _nearest(w, at, d.reach * far, struck)
	w.sound("zap")
	if target == null:
		way.append(at + p.aim * 36.0)
		bolts.append(Actors.Bolt.new(way))
		return false
	_face(p, Vector2(target.x - p.x, target.y - p.y))
	while target != null:
		var to := Vector2(target.x, target.y)
		struck.append(target)
		way.append(to)
		if struck.size() > d.jumps:
			break
		target = _nearest(w, to, d.jump_reach * far, struck)
	# Found first, struck then: a blow must not move who comes next.
	for i: int in struck.size():
		var push := way[i + 1] - way[i]
		w._hit(struck[i], push.normalized() if push.length() > 0.01 else p.aim, d.damage, d.knockback, d.element, d.id, true, HeroStats.MAGIC)
	bolts.append(Actors.Bolt.new(way))
	w.note("chain", d.id, struck.size())
	w._impact(1.2)
	return true


## The wind reaches [param e]: it is blown along [param away], and if it burns, the fire goes over to those around it.
static func blow(w: GameWorld, e: Actors.Enemy, away: Vector2, push: float) -> void:
	if e.sitting() or e.hopping():
		return
	if e.burn > 0.0:
		var caught := 0
		for other: Actors.Enemy in w.enemies:
			if other != e and other.burn <= 0.0 and w._hittable(other) and not other.attached() and Vector2(other.x - e.x, other.y - e.y).length() - other.radius <= FIRE_JUMPS:
				w.apply_element(other, "fire")
				caught += 1
		if caught > 0:
			w.note("spread", "fire", caught)
	if e.attached():
		Clingers.jump_off(w, e, away)
		return
	if e.def.immovable or e.airborne():
		return
	var force := w.tuning().knockback * push * (GameWorld.REFERENCE_MASS / e.def.mass)
	e.vx = away.x * force
	e.vy = away.y * force
	e.stun = maxf(e.stun, BLOWN_STUN)
	if e.state == Actors.Enemy.State.WINDUP or e.state == Actors.Enemy.State.DASH:
		e.state = Actors.Enemy.State.REST
		e.timer = 0.5


## What enemies threw turns around in the wind.
static func blow_shots(w: GameWorld, wind: Actors.Wave) -> void:
	for b: Actors.Shot in w.shots:
		var out := Vector2(b.x - wind.x, b.y - wind.y)
		if out.length() <= wind.radius() and b.dir.dot(out) < 0.0:
			b.dir = out.normalized() if out.length() > 0.01 else -b.dir
			w.note("skill", "gale")


static func _face(p: Actors.Player, dir: Vector2) -> void:
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0


## The enemy nearest to [param from] with nothing solid in between, or null. Without auto-aim only who is ahead counts.
func _nearest(w: GameWorld, from: Vector2, reach: float, but: Array[Actors.Enemy]) -> Actors.Enemy:
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in w.enemies:
		if but.has(e) or not w._targetable(e):
			continue
		var to := Vector2(e.x, e.y) - from
		var d := maxf(0.0, to.length() - e.radius)
		if d > reach or not w._better_target(e, d, best, best_d):
			continue
		if not w.tuning().auto_aim and but.is_empty() and not Movement.in_arc(w.player.aim, to, 60.0):
			continue
		if not _is_clear(w, from, Vector2(e.x, e.y)):
			continue
		best = e
		best_d = d
	return best


static func _is_clear(w: GameWorld, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 6.0)
	for i: int in range(1, steps):
		var at := from.lerp(to, float(i) / steps)
		if w.map.blocks_flight(floori(at.x / GridPhysics.TILE), floori(at.y / GridPhysics.TILE)):
			return false
		if w.tuning().trees_stop_shots and w.map.tree_stops(at.x, at.y):
			return false
	return true


# ------------------------------------------------------------------ the ward

## A blow lands: the ward takes it, if there is one, and shatters with the last.
func absorb(w: GameWorld, source: String) -> bool:
	if ward <= 0:
		return false
	ward -= 1
	glint = GLINT
	w.log_event("%s ward takes it, %d left" % [source, ward])
	w.note("ward", source)
	if ward > 0:
		w.sound("block")
		return true
	w.sound("shatter")
	w.note("ward", "shattered")
	w.shake = maxf(w.shake, w.tuning().screen_shake * 2.0)
	shattered = 0.0
	for d: SpellDef in book:
		if d.kind == "ward":
			cooling[d.id] = d.cooldown * w.tuning().spell_cooldown
	return true


# ------------------------------------------------------------------ time, storage

func update(w: GameWorld, dt: float) -> void:
	for id: String in cooling.keys():
		cooling[id] = float(cooling[id]) - dt
		if float(cooling[id]) <= 0.0:
			cooling.erase(id)
	mana = minf(most_mana, mana + w.tuning().mana_refill * w.skills.more("wellspring") * dt)
	glint = maxf(0.0, glint - dt)
	refused = maxf(0.0, refused - dt)
	shattered += dt
	since_cast += dt
	var live: Array[Actors.Bolt] = []
	for b: Actors.Bolt in bolts:
		b.age += dt
		if b.age < Actors.Bolt.DURATION:
			live.append(b)
	bolts = live
	if _wish != "":
		_wish_for -= dt
		if _wish_for <= 0.0:
			_wish = ""
		elif w.player.cooldown <= 0.0:
			cast(w, _wish)


## As good as new: back on their feet, everything can be cast again.
func rest() -> void:
	let_go()
	cooling.clear()
	mana = most_mana
	ward = 0
	_wish = ""


## A new game.
func reset() -> void:
	rest()
	slots.clear()
	last = ""
	scrolls = Scrolls.new()


func to_dict() -> Dictionary:
	return {"slots": equipped().duplicate(), "last": last, "cooling": cooling.duplicate(), "mana": mana, "ward": ward, "scrolls": scrolls.to_dict()}


## Unknown spells are left out, so games saved before or after a change keep working.
func apply_dict(d: Dictionary) -> void:
	reset()
	scrolls.apply_dict(d.get("scrolls", {}), self)
	equipped()
	var stored: Array = d.get("slots", [])
	if stored.size() == SLOTS and not book.is_empty():
		for i: int in SLOTS:
			slots[i] = str(stored[i]) if find(str(stored[i])) != null else ""
	last = str(d.get("last", "")) if find(str(d.get("last", ""))) != null else ""
	cooling = (d.get("cooling", {}) as Dictionary).duplicate()
	mana = float(d.get("mana", MOST_MANA))
	ward = int(d.get("ward", 0))


## For [WorldSnapshot]: also what the button is doing just now.
func to_snapshot() -> Dictionary:
	var d := to_dict()
	d.merge({"open": open, "held": held, "wish": _wish, "wishFor": _wish_for})
	return d


func apply_snapshot(d: Dictionary) -> void:
	apply_dict(d)
	open = bool(d.get("open", false))
	held = float(d.get("held", 0.0))
	_wish = str(d.get("wish", ""))
	_wish_for = float(d.get("wishFor", 0.0))
