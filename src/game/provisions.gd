class_name Provisions
extends RefCounted
## Food and drink the hero carries, and what it does to them (David, Dec 24: hogmead gives back a few hearts, and too
## much of it sways the screen). What there is to eat is data ([FoodDef]).

## Portions of the same thing, and of everything together, that fit in the pouch.
const SAME := 2
const MOST := 8
## Seconds between two bites, so that a fight isn't won by eating.
const BITE := 1.5
## Seconds that what a bite did shows over the hero.
const SHOWS := 1.6
## Seconds until a drink has worn off.
const WEARS_OFF := 45.0
## Nobody gets drunker than this many drinks.
const DRUNKEST := 4.0
## How far drunk feet stray from where they are steered (radians), and how fast they change their mind.
const STRAYS := 0.55
const REELS := 1.9


class Held:
	extends RefCounted
	var def: FoodDef = null
	## What the town it is from calls it.
	var name: String = ""
	var count: int = 0


var held: Array[Held] = []
## Drinks still in the hero.
var tipsy: float = 0.0
## Seconds since the last bite, for the look of it, and what it was.
var ate: float = INF
var last: FoodDef = null
var _bite: float = 0.0
## Hit points still to come, and the seconds between two.
var _mending: int = 0
var _every: float = 0.0
var _next: float = 0.0
var _time: float = 0.0


func reset() -> void:
	held.clear()
	tipsy = 0.0
	ate = INF
	_bite = 0.0
	_mending = 0


func portions() -> int:
	var all := 0
	for h: Held in held:
		all += h.count
	return all


func count_of(def: FoodDef, name: String) -> int:
	for h: Held in held:
		if h.def.id == def.id and h.name == name:
			return h.count
	return 0


func has_room_for(def: FoodDef, name: String) -> bool:
	return portions() < MOST and count_of(def, name) < SAME


func add(w: GameWorld, def: FoodDef, name: String) -> void:
	_put(def, name, 1)
	w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, "+1 " + name.to_upper(), Actors.Gain.Kind.ARROWS))
	w.note("food", "given " + def.id, portions())
	w.save_wanted = true


func _put(def: FoodDef, name: String, count: int) -> void:
	for h: Held in held:
		if h.def.id == def.id and h.name == name:
			h.count += count
			return
	var one := Held.new()
	one.def = def
	one.name = name
	one.count = count
	held.append(one)


func can_eat(w: GameWorld) -> bool:
	return _bite <= 0.0 and w.player.hp > 0 and not w.swim.active and w.ledge_hop < 0.0 and w.mission.talk == null and not held.is_empty()


## The hero eats or drinks one of [param what].
func eat(w: GameWorld, what: Held) -> void:
	if not can_eat(w) or not held.has(what):
		return
	var def := what.def
	what.count -= 1
	if what.count <= 0:
		held.erase(what)
	_bite = BITE
	ate = 0.0
	last = def
	w.note("food", "had " + def.id, mini(def.heal, w.player.max_hp - w.player.hp))
	if def.heal > 0:
		_every = def.over / def.heal
		_mending = def.heal
		_next = 0.0
		if w.player.hp >= w.player.max_hp:
			_tell(w, "HEALTH IS FULL", Actors.Gain.Kind.GOOD, 0)
	if def.stamina > 0.0:
		w.stamina.value = minf(w.stamina.most, w.stamina.value + w.stamina.most * def.stamina)
		_tell(w, "+ STAMINA", Actors.Gain.Kind.GOOD, 1)
	var was := drunk()
	tipsy = 0.0 if def.sobers else minf(DRUNKEST, tipsy + def.tipsy)
	if was <= 0.0 and drunk() > 0.0:
		_tell(w, "HIC!", Actors.Gain.Kind.XP, 2)
		w.note("food", "drunk")
	elif def.tipsy > 0.0:
		_tell(w, "+ TIPSY", Actors.Gain.Kind.XP, 2)
	elif was > 0.0 and def.sobers:
		_tell(w, "- TIPSY", Actors.Gain.Kind.GOOD, 2)
		w.note("food", "sobered up")
	w.sound("pickup")
	w.save_wanted = true


## How drunk the hero is, from 0 (one drink does nothing) to 1.
func drunk() -> float:
	return clampf((tipsy - 1.0) / 2.0, 0.0, 1.0)


func update(w: GameWorld, dt: float) -> void:
	_time += dt
	_bite -= dt
	ate += dt
	tipsy = maxf(0.0, tipsy - dt / WEARS_OFF)
	if w.player.hp <= 0:
		_mending = 0
		tipsy = 0.0
	_next -= dt
	if _mending > 0 and _next <= 0.0:
		var many := _mending if _every <= 0.0 else 1
		_mending -= many
		_next = _every
		many = mini(many, w.player.max_hp - w.player.hp)
		if many > 0:
			w.player.hp += many
			_tell(w, "+%d HEALTH" % many, Actors.Gain.Kind.GOOD, 0)


## Says over the hero what a bite did, in line [param line] from the bottom.
func _tell(w: GameWorld, what: String, kind: Actors.Gain.Kind, line: int) -> void:
	var gain := Actors.Gain.new(w.player.x, w.player.y + 20.0 + 9.0 * line, what, kind)
	gain.lasts = SHOWS
	w.gains.append(gain)


## Where drunk feet go when steered to [param desired].
func stray(desired: Vector2, strength: float) -> Vector2:
	return desired.rotated(sin(_time * REELS) * STRAYS * drunk() * strength) if drunk() > 0.0 else desired


## How far the view sways (px of the world).
func sway(strength: float) -> Vector2:
	return Vector2(sin(_time * 1.7) * 16.0, sin(_time * 2.3 + 1.0) * 8.0) * drunk() * strength


func to_data() -> Array:
	return held.map(func(h: Held) -> Array: return [h.def.id, h.name, h.count])


func apply_data(data: Array, defs: Array[FoodDef]) -> void:
	reset()
	for d: Array in data:
		for def: FoodDef in defs:
			if def.id == str(d[0]):
				_put(def, str(d[1]), int(d[2]))
