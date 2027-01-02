class_name TipPlayer
extends RunPlayer
## Plays the little scene of a tip ([TipDef.Scene]) over and over in the real rules, with the
## player's own hero: a [GameView] shows it like a watched run ([TipView] holds that one).

const SIZE := Vector2i(13, 9)
## Rock around the sand, so that no edge is ever on screen.
const RIM := 8
## What a scene does differently from the player's own game.
const TUNING: Dictionary = {
	"viewTiles": 4.0, "cameraOffset": 0.0, "enemyCount": 0, "animalCount": 0, "fieldOfView": false, "bigText": false, "letterbox": false,
	"dropRateFactor": 0.0, "xpNumbers": false, "minimap": false, "oceanWaves": false, "eyeAdaptation": false, "screenShake": 0.0, "xpFactor": 0.0,
	"steerDoubleTapDash": false, "swipeDashAttack": true, "autoAim": true,
}

var def: TipDef
## Seconds into the scene, what is said beside the thumb, when (and where) it last swiped, and when it last tapped SWAP.
var age: float = 0.0
var saying: String = ""
var swiped_at: float = -1.0
## How long a tap on SWAP is seen.
const TAP_TIME := 0.3
var swapped_at: float = -1.0
var swipe_way: Vector2 = Vector2.ZERO
## When it last tapped twice to dash, and the spell it points at on the open wheel ("" = none).
var tapped_twice_at: float = -1.0
var pointing_at: String = ""
## The thumbs change places so long before the other one is needed.
const CHANGE_TIME := 0.5
var _gear: Dictionary
var _next: int = 0


## [param gear]: what the player has ([method Equipment.to_dict]).
func _init(gear: Dictionary, tuning: Tuning, look: Dictionary) -> void:
	var about := RunRecording.new()
	about.tuning = tuning.to_dict()
	about.tuning.merge(TUNING, true)
	about.step_rate = tuning.step_rate
	about.look = look
	about.world_seed = 1
	about.gear = gear
	super(about)
	_gear = gear.duplicate(true)
	_going_to = -1


func is_live() -> bool:
	return true


func done() -> bool:
	return false


## The sand all scenes are on, with deep mud across it from column [param mud].x up to .y.
static func beach(terrain: TerrainDef, mud: Vector2 = Vector2.ZERO) -> DungeonMap:
	var size := SIZE + Vector2i.ONE * RIM * 2
	var n := size.x * size.y
	var solid := PackedByteArray()
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	for i: int in n:
		var at := Vector2i(i % size.x, i / size.x) - Vector2i.ONE * RIM
		var open := Rect2i(Vector2i.ZERO, SIZE).has_point(at)
		var kind := terrain.ground_index("cliff_top" if not open else "deep_mud" if at.x >= mud.x and at.x < mud.y else "sand")
		ground.append(kind)
		solid.append(0 if terrain.grounds[kind].walkable else 1)
		tiers.append(0 if open else 1)
	var map := DungeonMap.new(size.x, size.y, solid, size.x / 2, size.y / 2)
	map.outdoor = true
	map.grounds = terrain.grounds
	map.terrain = terrain
	map.ground = ground
	map.tiers = tiers
	map.heights.resize(n)
	map.rise.resize(n)
	map.banks.resize(n)
	return map


static func spot(tiles: Vector2) -> Vector2:
	return (tiles + Vector2.ONE * RIM) * GridPhysics.TILE


## Another tip, from its start.
func show(w: GameWorld, tip: TipDef) -> void:
	def = tip
	_start(w)


## Everything back to how the scene begins.
func _start(w: GameWorld) -> void:
	age = 0.0
	saying = ""
	swiped_at = -1.0
	swapped_at = -1.0
	tapped_twice_at = -1.0
	pointing_at = ""
	pressing = false
	controls = HeroControls.new()
	_next = 0
	var s := def.scene
	w.rng().seed = 1
	for list: Array in [w.shots, w.enemies, w.pickups, w.slashes, w.waves, w.blasts, w.deaths, w.chunks, w.claws, w.gains, w.spawned]:
		list.clear()
	var p := w.player
	var at := spot(s.hero)
	p.x = at.x
	p.y = at.y
	p.vx = 0.0
	p.vy = 0.0
	p.aim = Vector2.RIGHT
	p.facing_left = false
	p.cooldown = 0.0
	p.dash_cooldown = 0.0
	p.dash_timer = 0.0
	p.stagger = 0.0
	p.hp = p.max_hp
	w.hitstop = 0.0
	w.stamina.value = w.stamina.most
	w.stamina.tired = false
	w.camera = at
	w.swim.reset()
	w.mud.reset()
	w.magic.reset()
	w.magic.scrolls.learned.assign(s.spells)
	w.mud.coat = 1.0 if s.muddy else 0.0
	w.skills.learned.clear()
	w.skills.rest()
	for id: String in s.learned:
		w.skills.learned[id] = 1
	w.skills.apply(w)
	var had := w.weapon.id
	w.gear.apply_dict(Equipment.NOTHING if s.bare else _gear)
	if s.pair:
		if w.gear.has_two_weapons():
			w.gear.second_active = false
		else:
			w.gear.carry("short_sword", "bow")
	elif s.bow:
		w.gear.take("bow")
	elif s.magic:
		var own := w.gear.magic_weapon()
		w.gear.take("oak_staff" if s.staff else own.id if own != null else Rescue.WAND)
		w.magic.let_go()
		w.magic.mana = w.magic.most_mana
		w.magic.cooling.clear()
		w.magic.ward = 0
		w.magic.slots.assign([s.spells[0], "", "", ""])
		for i: int in range(1, s.spells.size()):
			w.magic.slots[i] = s.spells[i]
	elif not s.bare:
		# The moves are a sword's.
		if not _take_sword(w.gear):
			w.gear.take("short_sword")
	if (s.pair or s.bow) and not w.gear.arrows_equipped():
		w.gear.arrow_index = 0
	if s.shield and not w.gear.shield_equipped():
		w.gear.take_shield(Mission.SHIELD)
	w.gear.give_to(w)
	w.arrows_left = w.quiver_size()
	w.gear_changed = w.gear_changed or w.weapon.id != had
	for f: TipDef.Thing in s.foes:
		var foe := w.def_by_id(f.id)
		if foe != null:
			var e := Actors.Enemy.new(foe, spot(f.at).x, spot(f.at).y)
			w.enemies.append(e)
	if s.loot != null:
		for k: PickupDef in w.pickup_defs:
			if k.id == s.loot.id:
				var there := Actors.Pickup.new(k, spot(s.loot.at).x, spot(s.loot.at).y, Vector2.ZERO, 0.0, 0.0)
				there.landed = true
				w.pickups.append(there)


## Their own sword in hand, if they carry one.
static func _take_sword(gear: Equipment) -> bool:
	for at: int in 2:
		var w := gear.weapon_at(at)
		if w != null and Equipment.fights_as(w) == "melee":
			return gear.take(w.id)
	return false


func before_step(w: GameWorld, _second_now: bool, swap: Callable) -> void:
	if def == null:
		return
	if age >= def.scene.length:
		_start(w)
	# They leave the hero in peace.
	for e: Actors.Enemy in w.enemies:
		e.strike_cooldown = 1.0
	controls.acts = 0
	while _next < def.scene.acts.size() and def.scene.acts[_next].at <= age and w.charge_level() >= def.scene.acts[_next].level:
		_do(w, def.scene.acts[_next], w.tuning().full_speed_distance)
		_next += 1
	controls.apply(w, swap)


func _do(w: GameWorld, a: TipDef.Act, full: float) -> void:
	if a.say != null:
		saying = str(a.say)
	match a.what:
		"press":
			controls.acts |= HeroControls.PRESS
			pressing = true
		"release":
			controls.acts |= HeroControls.RELEASE
			pressing = false
		"flick":
			pointing_at = a.spell
			swiped_at = age
		"cast":
			# Lifting the thumb casts what it points at, a tap the last one.
			var id := pointing_at if pointing_at != "" else w.magic.on_tap(w.weapon)
			controls.acts |= HeroControls.CAST | HeroControls.RELEASE
			controls.stat = w.magic.book.find(w.magic.find(id))
			pointing_at = ""
			pressing = false
		"double_tap":
			controls.acts |= HeroControls.DOUBLE_TAP
			tapped_twice_at = age
		"swipe":
			controls.swipe(a.way)
			swiped_at = age
			swipe_way = a.way
		"swap":
			controls.acts |= HeroControls.SWAP
			swapped_at = age
		"walk":
			controls.thumb = Vector2i((a.way * full).round())
		"stop":
			controls.thumb = Vector2i.ZERO
		"throw":
			var at := Vector2(w.player.x, w.player.y)
			w.shots.append(Mission.thrown(at + a.way * GridPhysics.TILE, -a.way * GridPhysics.TILE))


## The thumb belongs on SWAP now: it was just tapped, or is tapped next.
func at_swap() -> bool:
	return taps_swap() or not pressing and _next < def.scene.acts.size() and def.scene.acts[_next].what == "swap"


## Is it the steering thumb that is at work now, or next?
func steers() -> bool:
	var acts := def.scene.acts
	var now: TipDef.Act = null
	for i: int in acts.size():
		if acts[i].what == "throw":
			continue
		if now == null or i < _next or (acts[i].at - age < CHANGE_TIME and not pressing and controls.thumb == Vector2i.ZERO):
			now = acts[i]
		if i >= _next:
			break
	return TipDef.STEERING.has(now.what)


func taps_swap() -> bool:
	return swapped_at >= 0.0 and age - swapped_at < TAP_TIME


func after_step(w: GameWorld) -> void:
	step += 1
	age += 1.0 / run.step_rate
	w.cues.erase("level:2")


func jump(_w: GameWorld, _to: int) -> void:
	pass


func jump_to_next_mark(_w: GameWorld) -> void:
	pass


func progress() -> String:
	return ""
