class_name WorldSnapshot
extends RefCounted
## Everything the rules need to go on from a moment in play, as plain data: the hero, the enemies
## of the place they are in, what flies and lies about, and the random numbers. A recorded run
## has one every few seconds ([RunRecording]), so that it can be watched from anywhere, and so that
## the tiny differences between two machines' arithmetic never add up.
##
## Objects are stored by the names of their variables, and only what differs from a new one, so
## variables that are added later are fine.

## Parts of [GameWorld] that are plain values.
const WORLD: Array[String] = ["time", "hitstop", "shake", "slow_motion_left", "_slow_motion_length", "ledge_hop", "ducking",
	"_hop_from", "_hop_to", "_ledge_push", "_attack_buffer", "_shot_aim", "quiver_flash", "arrows_left", "camera",
	"_zone", "swap_requested"]
## Variables that aren't values, handled one by one.
const SKIP: Array[String] = ["def", "hits", "dash_hits", "splashes"]

## Script -> the names of its variables.
static var _names: Dictionary = {}


## [param second]: the second weapon is in hand (stored as "ranged", from when that was always the bow).
## [param asleep] (uid -> what was stored) is for taking many while somebody plays: enemies that were too far away to
## move then and now aren't looked at again. It is kept up to date here.
static func take(w: GameWorld, second: bool, asleep: Dictionary = {}) -> Dictionary:
	var s: Dictionary = {
		"origin": w.map.origin, "below": w.below != null, "ranged": second, "rng": w._rng.state, "uid": Actors.Enemy.next_uid,
		"door": w.map.door_locked, "met": w._boss_introduced.has(w.map),
		"fort": _storey(w), "food": _pack_food(w.provisions), "keys": w.keyring.to_data(),
		"player": _pack(w.player, Actors.Player.new(0.0, 0.0)), "dashHits": _uids(w.player.dash_hits),
		"magic": w.magic.to_snapshot(), "stamina": _pack(w.stamina, Stamina.new()), "leveling": _pack(w.leveling, Leveling.new()),
		"points": w.stats.placed.duplicate(), "skills": w.skills.to_snapshot(), "swim": _pack(w.swim, Swimming.new()), "mud": _pack(w.mud, Mud.new()),
		"gear": w.gear.to_dict() if w.gear != null else {}, "ashore": w.ashore.beaten.duplicate(), "mission": w.mission.to_snapshot(), "quests": w.quests.to_dict(),
		"beaten": w.beaten.duplicate(true), "fallen": w.fallen.to_data(), "waypoints": w.waypoints.to_dict(), "found": w.discoveries.to_dict(), "knownTo": w.acquaintances.to_data(), "pots": w.pots.to_data(), "entrances": w.respawn._entrances.duplicate(),
		"waiting": w._pending_spawns.duplicate(), "waitingZones": w._pending_zones.duplicate(),
		"enemies": _pack_enemies(w, w.enemies, asleep), "spawned": _pack_enemies(w, w.spawned, asleep),
		"arrows": _pack_hitters(w.arrows, _new_arrow()), "waves": _pack_hitters(w.waves, _new_wave()),
		"shots": _pack_all(w.shots, _new_shot()), "pickups": _pack_defs(w.pickups), "corpses": _pack_defs(w.corpses),
	}
	for key: String in WORLD:
		s[key] = w.get(key)
	if w.boss_fall != null:
		var fall := _pack(w.boss_fall, null)
		fall["id"] = w.boss_fall.def.id
		s["fall"] = fall
	return s


## Is [param w] in the place [param s] was taken in (so that [method put] can bring it back)?
static func fits(w: GameWorld, s: Dictionary) -> bool:
	if bool(s["below"]) != (w.below != null) or s.get("fort", Vector3i.ZERO) != _storey(w):
		return false
	# Not after they went far away.
	var moved := ((s["origin"] as Vector2i) - w.map.origin).abs()
	return maxi(moved.x, moved.y) < LandWindow.CELLS


## Which storey the hero is on above the ground: its site's plan cell and number (zero = none).
static func _storey(w: GameWorld) -> Vector3i:
	return Vector3i(w.map.fort.cell.x, w.map.fort.cell.y, w.map.storey) if w.map.fort != null else Vector3i.ZERO


## What the hero has or wears isn't the same (tweaks to it don't count: another build has others).
static func _is_other_gear(a: Dictionary, b: Dictionary) -> bool:
	if (a.has("hands") or a.has("melee")) and Equipment.hands_of(a) != Equipment.hands_of(b):
		return true
	return ["found", "shield", "arrows", "clothes"].any(func(key: String) -> bool: return a.has(key) and a[key] != b[key])


static func _pack_food(p: Provisions) -> Dictionary:
	return {"held": p.to_data(), "tipsy": p.tipsy, "bite": p._bite, "mending": p._mending, "every": p._every, "next": p._next, "time": p._time}


static func _put_food(w: GameWorld, d: Dictionary) -> void:
	var p := w.provisions
	if w.land != null:
		p.apply_data(d["held"], w.land.store.foods)
	p.tipsy = d["tipsy"]
	p._bite = d["bite"]
	p._mending = d["mending"]
	p._every = d["every"]
	p._next = d["next"]
	p._time = d["time"]


## Brings [param w] to [param s]. What is only for show (slashes, blasts) stays as it is.
static func put(w: GameWorld, s: Dictionary) -> void:
	for key: String in WORLD:
		w.set(key, s[key])
	w._rng.state = int(s["rng"])
	w.map.door_locked = bool(s["door"])
	if bool(s["met"]) and not w._boss_introduced.has(w.map):
		w._boss_introduced.append(w.map)
	_unpack(w.player, Actors.Player.new(0.0, 0.0), s["player"])
	_unpack(w.stamina, Stamina.new(), s["stamina"])
	_unpack(w.leveling, Leveling.new(), s["leveling"])
	if s.has("magic"):
		w.magic.apply_snapshot(s["magic"])
	w.stats.placed = (s["points"] as Dictionary).duplicate()
	if s.has("skills"):
		w.skills.apply_snapshot(s["skills"])
	w.skills.apply(w)
	_unpack(w.swim, Swimming.new(), s["swim"])
	_unpack(w.mud, Mud.new(), s.get("mud", {}))
	w.ashore.beaten = (s.get("ashore", {}) as Dictionary).duplicate()
	if s.has("mission"):
		w.mission.apply_snapshot(s["mission"])
	if s.has("quests"):
		w.quests.apply_dict(s["quests"])
	if s.has("food"):
		_put_food(w, s["food"])
	if s.has("keys"):
		w.keyring.apply_data(s["keys"])
	var gear: Dictionary = s.get("gear", {})
	if w.gear != null and not gear.is_empty() and _is_other_gear(gear, w.gear.to_dict()):
		# Something was picked up in between.
		w.gear.apply_dict(gear)
		w.gear.give_to(w)
		w.gear_changed = true
	w.beaten = (s["beaten"] as Dictionary).duplicate(true)
	w.fallen.apply_data(s.get("fallen", []))
	w.acquaintances.apply_data(s.get("knownTo", []))
	if s.has("waypoints") and w.waypoints.step == Waypoints.Step.NONE:
		w.waypoints.apply_dict(s["waypoints"])
		w.discoveries.apply_dict(s["found"])
	w.pots.apply_data(w, s.get("pots", {}))
	w.respawn._entrances = (s["entrances"] as Dictionary).duplicate()
	w._pending_spawns.assign(s["waiting"])
	w._pending_zones.assign(s["waitingZones"])
	var by_uid: Dictionary = {}
	w.enemies = _unpack_enemies(w, s["enemies"], by_uid)
	w.spawned = _unpack_enemies(w, s["spawned"], by_uid)
	w.player.dash_hits = _by_uids(s["dashHits"], by_uid)
	w.arrows.clear()
	for d: Dictionary in s["arrows"]:
		var a := _new_arrow()
		_unpack(a, _new_arrow(), d)
		a.hits = _by_uids(d["hits"], by_uid)
		w.arrows.append(a)
	w.waves.clear()
	for d: Dictionary in s["waves"]:
		var v := _new_wave()
		_unpack(v, _new_wave(), d)
		v.hits = _by_uids(d["hits"], by_uid)
		w.waves.append(v)
	w.shots.clear()
	for d: Dictionary in s["shots"]:
		var b := _new_shot()
		_unpack(b, b, d)
		w.shots.append(b)
	w.pickups.clear()
	for d: Dictionary in s["pickups"]:
		for def: PickupDef in w.pickup_defs:
			if def.id == str(d["id"]):
				var k := Actors.Pickup.new(def, 0.0, 0.0, Vector2.ZERO, 0.0, 0.0)
				_unpack(k, null, d)
				w.pickups.append(k)
	w.corpses.clear()
	for d: Dictionary in s["corpses"]:
		var def := w.def_by_id(str(d["id"]))
		if def != null:
			var c := Actors.Corpse.new(0.0, 0.0, def, false)
			_unpack(c, null, d)
			w.corpses.append(c)
	w.boss_fall = null
	if s.has("fall"):
		var def := w.def_by_id(str(s["fall"]["id"]))
		if def != null:
			w.boss_fall = Actors.BossFall.new(Actors.Enemy.new(def, 0.0, 0.0), 1.0)
			_unpack(w.boss_fall, null, s["fall"])
	Actors.Enemy.next_uid = int(s["uid"])
	w.stats.apply(w)
	_shift(w, Vector2(Vector2i(s["origin"]) - w.map.origin) * GridPhysics.TILE)


## The same land can be cut out for play a little further on than it was then.
static func _shift(w: GameWorld, by: Vector2) -> void:
	if by == Vector2.ZERO:
		return
	w.player.x += by.x
	w.player.y += by.y
	w.camera += by
	w._hop_from += by
	w._hop_to += by
	w.swim.shift(by)
	w.respawn.shift(by)
	for list: Array in [w.enemies, w.spawned, w.waves, w.arrows, w.shots, w.pickups, w.corpses]:
		for thing: Object in list:
			thing.set("x", float(thing.get("x")) + by.x)
			thing.set("y", float(thing.get("y")) + by.y)
	for e: Actors.Enemy in w.enemies + w.spawned:
		e.home += by
		e.leap_from += by
		e.leap_to += by
		e.refuge += by


static func _new_arrow() -> Actors.Arrow:
	var a := Actors.Arrow.new(0.0, 0.0, Vector2.RIGHT, 0.0, 0.0)
	a.element = "none"
	return a


static func _new_wave() -> Actors.Wave:
	return Actors.Wave.new(0.0, 0.0, 0.0, 0, 0.0)


static func _new_shot() -> Actors.Shot:
	return Actors.Shot.new(0.0, 0.0, Vector2.RIGHT, 0.0, 0.0)


# ------------------------------------------------------------------ enemies

static func _pack_enemies(w: GameWorld, list: Array[Actors.Enemy], asleep: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var next := Actors.Enemy.next_uid
	var plain: Dictionary = {}
	for e: Actors.Enemy in list:
		var is_awake := w.awake(e)
		if not is_awake and asleep.has(e.uid):
			var before: Dictionary = asleep[e.uid]
			if before.get("x", 0.0) == e.x and before.get("y", 0.0) == e.y:
				out.append(before)
				continue
		if not plain.has(e.def):
			plain[e.def] = _values(Actors.Enemy.new(e.def, 0.0, 0.0))
		var d := _pack_against(e, plain[e.def])
		d["id"] = e.def.id
		d["uid"] = e.uid
		# A new one's goes by its number, so it is no yardstick.
		d["spin"] = e.spin
		out.append(d)
		if is_awake:
			asleep.erase(e.uid)
		else:
			asleep[e.uid] = d
	Actors.Enemy.next_uid = next
	return out


static func _unpack_enemies(w: GameWorld, list: Array, by_uid: Dictionary) -> Array[Actors.Enemy]:
	var out: Array[Actors.Enemy] = []
	for d: Dictionary in list:
		var def := w.def_by_id(str(d["id"]))
		if def == null:
			continue
		var e := Actors.Enemy.new(def, 0.0, 0.0)
		_unpack(e, null, d)
		by_uid[e.uid] = e
		out.append(e)
	return out


static func _uids(list: Array[Actors.Enemy]) -> PackedInt32Array:
	var out := PackedInt32Array()
	for e: Actors.Enemy in list:
		out.append(e.uid)
	return out


static func _by_uids(uids: PackedInt32Array, by_uid: Dictionary) -> Array[Actors.Enemy]:
	var out: Array[Actors.Enemy] = []
	for uid: int in uids:
		if by_uid.has(uid):
			out.append(by_uid[uid])
	return out


# ------------------------------------------------------------------ any object

static func names_of(thing: Object) -> Array[String]:
	var script: Script = thing.get_script()
	if not _names.has(script):
		var list: Array[String] = []
		for p: Dictionary in thing.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not SKIP.has(str(p["name"])):
				list.append(str(p["name"]))
		_names[script] = list
	return _names[script]


## The variables of [param thing] that differ from [param plain]'s (null: all).
static func _pack(thing: Object, plain: Object) -> Dictionary:
	var d: Dictionary = {}
	for key: String in names_of(thing):
		var value: Variant = thing.get(key)
		if plain == null or value != plain.get(key):
			d[key] = value
	return d


static func _values(thing: Object) -> Array:
	return names_of(thing).map(func(key: String) -> Variant: return thing.get(key))


## Like [method _pack], against the [method _values] of a new one.
static func _pack_against(thing: Object, plain: Array) -> Dictionary:
	var d: Dictionary = {}
	var names := names_of(thing)
	for i: int in names.size():
		var value: Variant = thing.get(names[i])
		if value != plain[i]:
			d[names[i]] = value
	return d


## The other way around. [param plain] (null: [param thing] is new itself) has what isn't stored.
static func _unpack(thing: Object, plain: Object, d: Dictionary) -> void:
	for key: String in names_of(thing):
		if d.has(key):
			thing.set(key, d[key])
		elif plain != null and plain != thing:
			thing.set(key, plain.get(key))


static func _pack_all(list: Array, plain: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for thing: Object in list:
		out.append(_pack(thing, plain))
	return out


static func _pack_hitters(list: Array, plain: Object) -> Array[Dictionary]:
	var out := _pack_all(list, plain)
	for i: int in list.size():
		var hits: Array[Actors.Enemy] = (list[i] as Object).get("hits")
		out[i]["hits"] = _uids(hits)
	return out


static func _pack_defs(list: Array) -> Array[Dictionary]:
	var out := _pack_all(list, null)
	for i: int in list.size():
		out[i]["id"] = str(((list[i] as Object).get("def") as Object).get("id"))
	return out
