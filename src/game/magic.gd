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

## All there is to cast (every hero knows all of it, for now).
var book: Array[SpellDef] = []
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


## The four slots. Until somebody changes them: the first spells there are.
func equipped() -> Array[String]:
	if book.is_empty() and slots.is_empty():
		return ["", "", "", ""]
	if slots.is_empty():
		for i: int in SLOTS:
			slots.append(book[i].id if i < book.size() else "")
	return slots


## The spells that [param weapon] can cast.
func usable(weapon: WeaponDef) -> Array[String]:
	return equipped().slice(0, weapon.spell_slots)


## Puts a spell in slot [param i]; from another slot it changes places with what was here.
func equip(w: GameWorld, i: int, id: String) -> bool:
	if i < 0 or i >= equipped().size() or find(id) == null or slots[i] == id:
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
	if d == null or not w.weapon.magic or w.swim.active or w.ledge_hop >= 0.0 or w.player.hp <= 0:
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
	match d.kind:
		"bolt":
			_bolt(w, d)
		"ring":
			w.waves.append(Actors.Wave.new(w.player.x, w.player.y, d.radius, d.damage, d.knockback, d.element))
			w.sound("wave")
			w.shake = maxf(w.shake, t.screen_shake * 1.5)
		"ward":
			ward = maxi(1, t.ward_hits)
			glint = GLINT
			shattered = INF
			w.sound("ward")
		"chain":
			if not _chain(w, d):
				# Nobody to strike: it costs nothing.
				return true
	if t.magic_mana:
		mana = maxf(0.0, mana - d.mana)
	elif d.kind != "ward":
		cooling[id] = d.cooldown * t.spell_cooldown
	return true


func _bolt(w: GameWorld, d: SpellDef) -> void:
	var p := w.player
	var target := _nearest(w, Vector2(p.x, p.y), d.reach, [])
	var dir := Vector2(target.x - p.x, target.y - p.y - 4.0).normalized() if target != null else p.aim
	_face(p, dir)
	var a := Actors.Arrow.new(p.x, p.y + 4.0, dir, d.speed, d.reach)
	a.damage = d.damage
	a.knockback = d.knockback
	a.element = d.element
	a.aoe_radius = d.radius
	a.burst = true
	a.spell = d.id
	w.arrows.append(a)
	w.sound("fireBolt")


## Strikes the nearest enemy and jumps on from there. False if there is nobody: then it crackles into the air.
func _chain(w: GameWorld, d: SpellDef) -> bool:
	var p := w.player
	var at := Vector2(p.x, p.y + 4.0)
	var way := PackedVector2Array([at])
	var struck: Array[Actors.Enemy] = []
	var target := _nearest(w, at, d.reach, struck)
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
		target = _nearest(w, to, d.jump_reach, struck)
	# Found first, struck then: a blow must not move who comes next.
	for i: int in struck.size():
		var push := way[i + 1] - way[i]
		w._hit(struck[i], push.normalized() if push.length() > 0.01 else p.aim, d.damage, d.knockback, d.element, d.id)
	bolts.append(Actors.Bolt.new(way))
	w.note("chain", d.id, struck.size())
	w._impact(1.2)
	return true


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
	mana = minf(MOST_MANA, mana + w.tuning().mana_refill * dt)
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
	mana = MOST_MANA
	ward = 0
	_wish = ""


## A new game.
func reset() -> void:
	rest()
	slots.clear()
	last = ""


func to_dict() -> Dictionary:
	return {"slots": equipped().duplicate(), "last": last, "cooling": cooling.duplicate(), "mana": mana, "ward": ward}


## Unknown spells are left out, so games saved before or after a change keep working.
func apply_dict(d: Dictionary) -> void:
	reset()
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
