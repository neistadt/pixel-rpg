class_name Drops
extends RefCounted
## Loot on the floor: what beaten enemies drop (see [Loot]), how the drops pop out and bounce,
## and the hero picking them up. The drops themselves live in [member GameWorld.pickups].

## Pickups fall back to the floor this fast (world px/s^2) and stop bouncing below
## [constant SETTLE] px/s. The hero collects one within [constant REACH] px.
const GRAVITY := 420.0
const SETTLE := 45.0
const REACH := 6.0
## Seconds before a fresh drop can be picked up, so it is seen popping out first.
const DELAY := 0.3


## Rolls what a beaten enemy drops and pops it out of the body at [param at]: each pickup
## flies off in its own direction, spread around, and bounces to a stop.
static func drop(w: GameWorld, def: EnemyDef, at: Vector2) -> void:
	var t := w.tuning()
	var rng := w.rng()
	var need := w.loot_need()
	var got := Loot.roll(def, need, w.pickup_defs, t.drop_rate_factor, t.drop_need_boost, rng)
	got.append_array(Loot.roll_mana(def, need, w.pickup_defs, t.mana_drops, t.drop_rate_factor, t.drop_need_boost, rng))
	var scroll := w.magic.scrolls.dropped_by(w, def)
	if scroll != "":
		got.append_array(w.pickup_defs.filter(func(p: PickupDef) -> bool: return p.scroll == scroll))
	var start := rng.randf() * TAU
	for i: int in got.size():
		var angle := start + TAU * i / got.size() + rng.randf_range(-0.4, 0.4)
		var speed := rng.randf_range(28.0, 46.0) + 6.0 * def.scale
		var height := def.radius * 0.8
		w.pickups.append(Actors.Pickup.new(got[i], at.x, at.y, Vector2.from_angle(angle) * speed, height, rng.randf_range(85.0, 110.0)))
		w.log_event("%s drops %s" % [def.id, got[i].id])
		w.note("drop", got[i].id)


## Moves the drops, fades old ones (TUNE) and lets the hero pick up what's in reach.
static func update(w: GameWorld, dt: float) -> void:
	var p := w.player
	var lifetime := w.tuning().pickup_lifetime
	var live: Array[Actors.Pickup] = []
	for k: Actors.Pickup in w.pickups:
		k.age += dt
		if not k.landed:
			_fly(w.map, k, dt)
		if lifetime > 0.0 and k.def.weapon == "" and k.def.scroll == "" and k.age >= lifetime:
			w.log_event("%s fades" % k.def.id)
			continue
		var close := Vector2(k.x - p.x, k.y - p.y).length() <= p.radius + REACH
		if close and k.age >= DELAY and k.z < 4.0 and _collect(w, k):
			continue
		live.append(k)
	w.pickups = live


static func _fly(map: DungeonMap, k: Actors.Pickup, dt: float) -> void:
	var r := GridPhysics.move(map, k.x, k.y, 2.0, 2.0, k.vx * dt, k.vy * dt)
	k.x = r.x
	k.y = r.y
	if r.hit_x:
		k.vx = -k.vx * 0.5
	if r.hit_y:
		k.vy = -k.vy * 0.5
	k.vz -= GRAVITY * dt
	k.z += k.vz * dt
	if k.z <= 0.0:
		k.z = 0.0
		if absf(k.vz) < SETTLE:
			k.landed = true
			k.vx = 0.0
			k.vy = 0.0
		else:
			# Bounce, lower each time, and slow down along the floor.
			k.vz = -k.vz * 0.4
			k.vx *= 0.55
			k.vy *= 0.55


## Takes a pickup if the hero has room for what it gives. False leaves it on the floor.
static func _collect(w: GameWorld, k: Actors.Pickup) -> bool:
	if k.def.weapon != "":
		return _take_weapon(w, k)
	if k.def.scroll != "":
		if not w.magic.scrolls.find(w, k.def.scroll):
			return false
		w.sound("pickup")
		w.log_event("hero picks up the %s" % k.def.display_name)
		w.note("pickup", k.def.id)
		return true
	var p := w.player
	var heal := mini(k.def.heal, p.max_hp - p.hp)
	var more := mini(k.def.arrows, w.quiver_size() - w.arrows_left)
	var mana := minf(k.def.mana, w.magic.most_mana - w.magic.mana) if w.uses_mana() else 0.0
	# A bottle isn't wasted on the last drop missing.
	if heal <= 0 and more <= 0 and mana < 1.0:
		return false
	p.hp += heal
	w.arrows_left += more
	w.sound("pickup")
	if heal > 0:
		w.log_event("hero picks up %s, hp %d->%d" % [k.def.id, p.hp - heal, p.hp])
		w.note("pickup", k.def.id, heal)
		w.gains.append(Actors.Gain.new(p.x, p.y + 10.0, "+%d" % heal, Actors.Gain.Kind.HEAL))
	if more > 0:
		w.log_event("hero picks up %s, arrows %d->%d" % [k.def.id, w.arrows_left - more, w.arrows_left])
		w.note("pickup", k.def.id, more)
		w.gains.append(Actors.Gain.new(p.x, p.y + 10.0, "+%d" % more, Actors.Gain.Kind.ARROWS))
	if mana > 0.0:
		w.magic.mana += mana
		w.log_event("hero picks up %s, mana %d" % [k.def.id, roundi(w.magic.mana)])
		w.note("pickup", k.def.id, roundi(mana))
		w.gains.append(Actors.Gain.new(p.x, p.y + 10.0, "+%d" % roundi(mana), Actors.Gain.Kind.MANA))
	return true


## Takes a weapon in an empty hand, or puts it in the bag.
static func _take_weapon(w: GameWorld, k: Actors.Pickup) -> bool:
	if w.gear == null or not w.gear.find(w, k.def.weapon):
		return false
	w.sound("pickup")
	w.log_event("hero picks up the %s" % k.def.display_name)
	w.note("pickup", k.def.id)
	if w.gear.is_worn(k.def.weapon):
		w.gains.append(Actors.Gain.new(w.player.x, w.player.y + 10.0, k.def.display_name.to_upper(), Actors.Gain.Kind.ARROWS))
	return true
