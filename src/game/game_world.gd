class_name GameWorld
extends RefCounted
## All game state and rules for the dungeon. No rendering or platform code, so it is
## deterministic for a given seed and can be tested or run headless. World y points up.

const PLAYER_RADIUS := 5.0
const REFERENCE_MASS := 3.0
const INVULN_TIME := 1.0
## Armor takes away this much of a hit as strong as the hero's defense, and more or less by [constant ARMOR_SLOPE]
## as the defense is higher or lower, but never more than [constant ARMOR_MOST].
const ARMOR_EVEN := 0.25
const ARMOR_SLOPE := 0.5
const ARMOR_MOST := 0.75
const ATTACK_BUFFER := 0.15
const CHARGE_TRIGGER := 90.0
const WINDUP_TIME := 0.45
const DASH_TIME := 0.45
const REST_TIME := 0.8
const RESPAWN_DELAY := 3.0
const MIN_SPAWN_DIST := 120.0
## Holding the attack button this long before slowing down, so quick taps don't stutter.
const CHARGE_SLOW_DELAY := 0.15
## A dash attack bends toward an enemy within this cone around the swipe (with auto-aim).
const DASH_ASSIST_DEGREES := 70.0
## Extra reach of a dash attack beyond touching.
const DASH_HIT_PAD := 4.0
## An elemental weapon's area attack when its top move isn't already a shockwave.
const ELEMENT_WAVE_DAMAGE := 1
const ELEMENT_WAVE_KNOCKBACK := 1.5
## Fire's damage on the hit, then again every [constant BURN_TICK] seconds while it burns.
## How long electric stuns, ice freezes and fire burns is tuning (TUNE "Elements").
const FIRE_DAMAGE := 1
const BURN_TICK := 1.0
## Piercing arrows make enemies bleed: this much damage every [constant BLEED_TICK] seconds,
## for TUNE "Bleed time".
const BLEED_DAMAGE := 1
const BLEED_TICK := 1.0
const POWER_SHOT_SPEED := 1.4
const POWER_SHOT_KNOCKBACK := 1.8
## Arrows move at most this far per collision check (world px).
const ARROW_STEP := 3.0
## A chasing enemy walks at the player once they are this close (world px).
const CHASE_SIGHT := 150.0
## Armor takes this share of a hit's knockback.
const ARMOR_PUSH := 0.5
## How hard a blast or a landing throws the player (world px/s).
const BLAST_PUSH := 220.0
const LANDING_PUSH := 160.0
## Share of the touch knockback the player still feels when the shield blocks a touch.
const SHIELD_BLOCK_PUSH := 0.35
## How fast burst minions fly out (world px/s).
const MINION_LAUNCH := 150.0
## Lines the debug event log keeps.
const MAX_EVENTS := 200
## Hopping down a ledge: how long the jump takes, how high it arcs, and how long you push
## against the ledge before jumping (so brushing it doesn't throw you off).
const LEDGE_HOP_TIME := 0.4
const LEDGE_HOP_HEIGHT := 10.0
const LEDGE_PUSH_TIME := 0.12
## The widest drop (cliff cells) a hop clears.
const LEDGE_MAX_SPAN := 2
## How wide a punch reaches, degrees.
const PUNCH_ARC := 90.0
## A third strike or a riposte pushes this much harder.
const STRONG_PUSH := 1.5
## An arrow that goes through everybody.
const PIERCES_ALL := 99
## An enemy that got loose can't be pinned again for so long (s).
const PIN_REST := 3.0
## The outdoors is made from the world seed plus this, so one seed reproduces both areas.
## Floor (cells) up in a fort that holds TUNE's "Enemy count".
const STOREY_CELLS := 1100.0
const OUTDOOR_SEED_OFFSET := 7919

var map: DungeonMap
## The dungeon as generated, and where its cell (0, 0) is on [member map] (one world map
## holds every zone, see [Overworld]). Until the outdoors is joined in (see [method join])
## [member map] is the dungeon alone (or a [method Overworld.placeholder]).
var dungeon: DungeonMap
var dungeon_at: Vector2i = Vector2i.ZERO
## Makes an outdoor area: func(seed: int, width: int, height: int) -> DungeonMap. The world
## only plays the map it gets, so any generator (today [Terrain], later a whole-world
## engine) can plug in here. Unset = no outdoors (the door does nothing).
var outdoor_maker: Callable = Callable()
## How big the outdoors is, in cells (zero = the dungeon's size).
var outdoor_size: Vector2i = Vector2i.ZERO
## The larger world the hero walks in, of which [member map] is the part around them
## (null: a world that is one map).
var land: LandStream = null
## The dungeon under the land the hero is in: [member map] is its floors (null = up on the
## land). The other places they have been to wait in [member _places]: the land under null, each
## dungeon under its [DungeonSite].
var below: DungeonSite = null
## Storeys of forts wait under (cell x, cell y, storey).
var _places: Dictionary = {}
## The fort the hero is in, yard and all (a new one cues its title).
var _in_fort: FortSite = null
## Dungeons under the land whose boss was beaten: [member DungeonSite.cell] -> [where it fell
## (px on the dungeon's map), whether it faced left].
var beaten: Dictionary = {}
## The hero's look ("sex", "race", "seed") and "name", kept with a saved game ([member SavedGame.look]).
var look: Dictionary = {}
## Something happened that must not be lost: the view should [method keep_game] now.
var save_wanted: bool = false
## The game to go on with once its land is there.
var _resuming: SavedGame = null
var player: Actors.Player
## What the hero sees (field of view) and has seen in this area.
var sight: Sight = Sight.new()
## What has been discovered of this world, for the minimap and the world map.
var chart: WorldChart = WorldChart.new()
var enemies: Array[Actors.Enemy] = []
var slashes: Array[Actors.Slash] = []
var waves: Array[Actors.Wave] = []
var arrows: Array[Actors.Arrow] = []
## Enemies bursting (explode on death), for drawing.
var blasts: Array[Actors.Blast] = []
## Balls enemies shot (shooter trait), and chunks of broken shells, for drawing.
var shots: Array[Actors.Shot] = []
var chunks: Array[Actors.Chunk] = []
## Swipes of claws and hooves, for drawing.
var claws: Array[Actors.Slash] = []
## Animals let out during a step (bees from their nest); they join the others in the next one.
var spawned: Array[Actors.Enemy] = []
## Which animals live where (see [Habitat]).
var habitat: Habitat = Habitat.new()
## Enemies dying (every one gets a death effect; none just vanishes), for drawing.
var deaths: Array[Actors.Death] = []
## A boss dying (the death ceremony), or null; and the corpses bosses left behind.
var boss_fall: Actors.BossFall = null
var corpses: Array[Actors.Corpse] = []
## What beaten enemies can drop (assets/content/pickups.json), and the drops on the floor.
var pickup_defs: Array[PickupDef] = []
var pickups: Array[Actors.Pickup] = []
var gains: Array[Actors.Gain] = []
## Arrows left in the quiver (it holds TUNE "Quiver size"). A bow can't shoot without one.
var arrows_left: int = 0
## Blinks the quiver count after trying to shoot with it empty.
var quiver_flash: float = 0.0
## Set when an empty quiver should swap to the other weapon (TUNE toggle); the view does the swap.
var swap_requested: bool = false
## What a ranged weapon fires (the quiver): element, burst size, pierce, damage.
var quiver: ArrowDef = ArrowDef.basic()
## The hero's weapon: its moves come from data (assets/content/weapons.json).
var weapon: WeaponDef = WeaponDef.basic()
## The shield in the hero's other hand: how wide it blocks and how bouncy a block is.
var shield: ShieldDef = ShieldDef.basic()
## False when the shield slot or the quiver's arrow slot is empty (see [Equipment]).
var shield_equipped: bool = true
## Everything the hero has, of which the above is in hand (null: only that). [member gear_changed]:
## the rules changed it, and the view should show and store it.
var gear: Equipment = null
var gear_changed: bool = false
## The start of a new game.
var ashore: WashedAshore = WashedAshore.new()
## The tutorial.
var tips: Tips = Tips.new()
## Who the hero can talk to, and what they are after ([Mission]).
var mission: Mission = Mission.new()
## The people of the town around the hero.
var townsfolk: Townsfolk = Townsfolk.new()
## The hero's spells.
var magic: Magic = Magic.new()
## The keys the hero has found.
var keyring: Keyring = Keyring.new()
## The food and drink the hero carries.
var provisions: Provisions = Provisions.new()
## All quests, and the one that is tracked.
var quests: QuestLog = QuestLog.new([mission.quest, mission.trip, mission.errand])
var arrows_equipped: bool = true
## Shield blocks, charging and dashes spend it; running dry makes the hero tired (see [Stamina]).
var stamina: Stamina = Stamina.new()
## The hero's level and XP (see [Leveling]).
var leveling: Leveling = Leveling.new()
## What the points from levels went into (see [HeroStats]).
var stats: HeroStats = HeroStats.new()
## The skill trees.
var skills: Skills = Skills.new()
var shake: float = 0.0
var hitstop: float = 0.0
var camera: Vector2 = Vector2.ZERO
var time: float = 0.0
## While a menu (TUNE, GEAR) is open the world stands still: [method update] does nothing.
var paused: bool = false
## Slow motion (boss deaths): real seconds left of it, and its full length.
var slow_motion_left: float = 0.0
var _slow_motion_length: float = 0.0
## Debug event log (damage, deaths, clinger grip), oldest first, as "<seconds> <text>".
## Shown by the debug overlay; see [method log_event].
var events: Array[String] = []
## What happens in play, as rows to count and search (see [method note]).
var play_log: PlayLog = PlayLog.new()
## Sounds the rules asked for since the view last played them (ids in
## assets/audio/sfx.json). The view empties it every frame.
var sounds: Array[String] = []
## The same for sounds with a place in the world: id -> how loud it is from here (0-1).
var far_sounds: Dictionary = {}
## Big moments for the view to stage (letterbox, large text, zoom): "area:dungeon",
## "area:outdoors", "boss:<enemy id>", "level:<new level>", "zoom:<seconds>"; what an area is called comes after a "|". The view empties it every frame.
var cues: Array[String] = []

## World position the movement thumb points at; only used while [member has_move_target].
var move_target: Vector2 = Vector2.ZERO
var has_move_target: bool = false
## A scene plays (see [Opening]): the hero stays put, and enemies wait.
var staged: bool = false

var _tuning: Tuning
var _defs: Array[EnemyDef]
var _rng := RandomNumberGenerator.new()
var _seed: int = 0
## Maps whose boss has been introduced (once per map).
var _boss_introduced: Array[DungeonMap] = []
## A hop down a ledge in progress: seconds into it (negative = none), from and to.
var ledge_hop: float = -1.0
## The hop is no hop but ducking under a bridge (see [method Swimming.duck_spot]).
var ducking: bool = false
var _hop_from: Vector2 = Vector2.ZERO
var _hop_to: Vector2 = Vector2.ZERO
var _ledge_push: float = 0.0
## Swimming in deep water, and going under (see [Swimming]).
var swim: Swimming = Swimming.new()
## Mud on the hero.
var mud: Mud = Mud.new()
## What the hero's gear weighs without the arrows, and each arrow in the quiver (kg, see
## [method Equipment.weight]). An inventory will add to it later.
var gear_weight: float = 0.0
var arrow_weight: float = 0.0
## Killed monsters, which stay dead while the hero is around.
var fallen: Fallen = Fallen.new()
## Countdowns to a new enemy, and the zone each one fills.
var _pending_spawns: Array[float] = []
var _pending_zones: Array[int] = []
## What happens after the hero dies (see [Respawn]).
var respawn: Respawn = Respawn.new()
## The waypoints the hero knows, and what they have found.
var waypoints: Waypoints = Waypoints.new()
var discoveries: Discoveries = Discoveries.new()
## Who knows the hero's name.
var acquaintances: Acquaintances = Acquaintances.new()
## Whether the hero is among trees.
var woods: Woods = Woods.new()
## Pots and whatever else breaks at a blow.
var pots: Pots = Pots.new()
## How far the stairs carried the hero since the view last looked (world px), so what the view
## itself keeps at world positions (trails) comes along. The view zeroes it.
var carried: Vector2 = Vector2.ZERO
## The zone the hero was last in (a new one cues its title).
var _zone: int = -1
var _attack_buffer: float = 0.0
## A swipe off the attack button while drawing a bow aims the shot that way.
var _shot_aim: Vector2 = Vector2.ZERO


func _init(start_map: DungeonMap, tuning: Tuning, defs: Array[EnemyDef], seed_value: int) -> void:
	Actors.Enemy.next_uid = 1
	map = start_map
	dungeon = start_map
	_tuning = tuning
	_defs = defs
	_rng.seed = seed_value
	_seed = seed_value
	player = Actors.Player.new(_cell_center(map.start_x), _cell_center(map.start_y))
	camera = Vector2(player.x, player.y)
	arrows_left = quiver_size()
	_populate()
	_zone = hero_zone()
	cue(zone_cue(_zone))


## The feel values in use (TUNE), for the rule pieces split out of this class.
func tuning() -> Tuning:
	return _tuning


## The world's random numbers (seeded), for the rule pieces split out of this class.
func rng() -> RandomNumberGenerator:
	return _rng


## Asks the view to play sound [param id] (assets/audio/sfx.json). Keeps the newest 32 only,
## so a world nobody listens to (tests) doesn't pile them up.
func sound(id: String) -> void:
	sounds.append(id)
	if sounds.size() > 32:
		sounds.pop_front()


## The same for something at (x, y): fainter the farther from the hero, and not at all far away.
func sound_at(id: String, x: float, y: float) -> void:
	var volume := Wildlife.loudness(Vector2(x - player.x, y - player.y).length())
	if id != "" and volume > 0.0:
		far_sounds[id] = maxf(volume, float(far_sounds.get(id, 0.0)))


## Every kind of enemy there is.
func enemy_defs() -> Array[EnemyDef]:
	return _defs


## How fast the game runs right now (1 = normal): slow motion holds its tuned speed, then
## eases back to normal over its last half.
func time_scale() -> float:
	var wheel := magic.time_scale(_tuning.wheel_slow_motion)
	if slow_motion_left <= 0.0 or _slow_motion_length <= 0.0:
		return wheel
	var k := clampf(slow_motion_left / (_slow_motion_length * 0.5), 0.0, 1.0)
	return minf(wheel, lerpf(1.0, _tuning.slow_motion_scale, smoothstep(0.0, 1.0, k)))


## Starts slow motion (TUNE "Boss death in slow motion").
func start_slow_motion() -> void:
	if not _tuning.boss_slow_motion:
		return
	_slow_motion_length = _tuning.slow_motion_time
	slow_motion_left = _slow_motion_length
	log_event("slow motion")


## Asks the view to stage a big moment (see [member cues]). Keeps the newest 8 only.
func cue(id: String) -> void:
	cues.append(id)
	if cues.size() > 8:
		cues.pop_front()


## Adds a line to the debug event log, stamped with the world time. Keeps the newest
## [constant MAX_EVENTS] lines.
func log_event(text: String) -> void:
	events.append("%.1f %s" % [time, text])
	while events.size() > MAX_EVENTS:
		events.pop_front()


## Keeps a row of what happened for [member play_log]: [param kind] of thing, to or by
## [param what], and how much. Costs nothing while nobody collects them.
func note(kind: String, what: String = "", amount: float = 0.0) -> void:
	if play_log.on:
		play_log.add(self, kind, what, amount)
	tips.saw(kind, what)


## Buffered briefly, so a press slightly before the cooldown ends still counts.
func queue_attack() -> void:
	if weapon.magic:
		magic.cast(self, magic.on_tap(weapon))
		return
	_attack_buffer = ATTACK_BUFFER


## The attack button went down: a melee weapon swings now and charges while it stays down;
## a bow starts drawing and shoots on release; a staff or wand opens the wheel of spells (see [method cast]).
func press_attack() -> void:
	if swim.active or mission.holds_still() or mission.child.is_calling or mission.recovery.in_bed or waypoints.step != Waypoints.Step.NONE or mission.start(self) or waypoints.touch(self):
		return
	player.charge_time = 0.0
	if weapon.magic:
		magic.press()
		return
	if weapon.ranged:
		if arrows_left <= 0 or not arrows_equipped:
			_out_of_arrows()
			return
		player.holding = true
		_shot_aim = Vector2.ZERO
		return
	queue_attack()
	# Too tired to charge: the swing still comes out.
	player.holding = charge_levels() > 0 and not stamina.tired


## The attack button came up: release the charged move for the level reached, if any, or
## loose the arrow.
func release_attack() -> void:
	if weapon.magic:
		magic.let_go()
		return
	var was_holding := player.holding
	var level := charge_level()
	cancel_charge()
	if weapon.ranged:
		if was_holding and player.cooldown <= 0.0:
			_shoot(level)
		return
	if level > 0:
		_charged_attack(weapon.charged[level - 1], level == charge_levels())


## Casts spell number [param spell] of [member Magic.book], picked while the attack button is down.
func cast(spell: int) -> void:
	if magic.open and spell >= 0 and spell < magic.book.size():
		magic.cast(self, magic.book[spell].id)


## A swipe while drawing: the shot goes that way (world, y up), still locking onto an enemy
## near that direction with auto-aim.
func aim_shot(dir: Vector2) -> void:
	if dir.length() > 0.01:
		_shot_aim = dir.normalized()


## The enemy a shot would lock onto now: the nearest one in range inside the weapon's aim
## cone around where you steer (or swiped). Null without auto-aim or when none is there.
func shot_target() -> Actors.Enemy:
	if not weapon.ranged or not _tuning.auto_aim:
		return null
	var base := _shot_base()
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var to := Vector2(e.x - player.x, e.y - player.y)
		var d := to.length()
		if d > shot_range() or not _better_target(e, d, best, best_d) or d < 0.01:
			continue
		if not Movement.in_arc(base, to, weapon.aim_cone):
			continue
		best_d = d
		best = e
	return best


## Which way a shot would fly now.
func shot_dir() -> Vector2:
	var target := shot_target()
	if target != null:
		return Vector2(target.x - player.x, target.y - player.y).normalized()
	var pack := mission.hunter.target(self) if _shot_aim == Vector2.ZERO and _tuning.auto_aim else Vector2.INF
	return (pack - Vector2(player.x, player.y + 4.0)).normalized() if pack != Vector2.INF else _shot_base()


func _shot_base() -> Vector2:
	return _shot_aim if _shot_aim != Vector2.ZERO else player.aim


## Looses an arrow. Level 1 flies faster and hits harder; level 2 bursts the arrows' element
## where it lands (plain arrows just hit harder still).
func _shoot(level: int) -> void:
	var p := player
	if arrows_left <= 0 or not arrows_equipped:
		_out_of_arrows()
		return
	arrows_left -= 1
	if skills.rolling > 0.0:
		# Right out of a dash: fully drawn.
		skills.rolling = 0.0
		if level < charge_levels():
			level = charge_levels()
			note("skill", "rolling_shot")
	note("attack", "shot %d" % level)
	skills.use(self, "bow")
	mission.hunter.shot(self)
	sound("shoot")
	var dir := shot_dir()
	var a := Actors.Arrow.new(p.x, p.y + 4.0, dir, weapon.arrow_speed * skills.more("long_eye"), shot_range())
	a.counts = true
	a.damage = quiver.damage
	a.knockback = weapon.momentum
	a.pierce = quiver.pierce
	a.element = quiver.element
	a.aoe_radius = quiver.aoe_radius
	a.bleeds = quiver.pierce > 0
	a.level = level
	if level >= 1:
		a.speed *= POWER_SHOT_SPEED
		a.damage += 1
		a.knockback *= POWER_SHOT_KNOCKBACK
	if level >= 2:
		if quiver.element != "none":
			a.burst = true
		else:
			a.damage += 1
			a.knockback *= POWER_SHOT_KNOCKBACK
		if skills.knows("piercing_shot"):
			a.pierce = maxi(a.pierce, PIERCES_ALL)
			a.bleeds = true
			note("skill", "piercing_shot")
	if _shot_aim != Vector2.ZERO and skills.knows("pinning_shot"):
		a.pins = true
	arrows.append(a)
	if level == 1 and skills.knows("split_shot"):
		note("skill", "split_shot")
		for side: float in [-1.0, 1.0]:
			arrows.append(_side_arrow(a, deg_to_rad(_tuning.split_degrees) * side))
	p.cooldown = _tuning.attack_cooldown
	_shot_aim = Vector2.ZERO
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0


## One of the two arrows that Split Shot adds to [param a]: as fast, but only as strong as a quick shot.
func _side_arrow(a: Actors.Arrow, turn: float) -> Actors.Arrow:
	var s := Actors.Arrow.new(a.x, a.y, a.dir.rotated(turn), a.speed, a.range_left)
	s.damage = quiver.damage
	s.knockback = weapon.momentum
	s.pierce = a.pierce
	s.element = a.element
	s.aoe_radius = a.aoe_radius
	s.bleeds = a.bleeds
	s.pins = a.pins
	s.level = a.level
	return s


## How many arrows the quiver holds.
func quiver_size() -> int:
	return maxi(0, _tuning.quiver_size + int(skills.worth("deep_quiver")))


## How far the bow in hand shoots (world px).
func shot_range() -> float:
	return weapon.shot_range * skills.more("long_eye")


## How many of its charged moves the weapon in hand reaches. A sword's third, the Shockwave, has to be learned, and then
## every sword has it.
func charge_levels() -> int:
	if skills.book == null or weapon.ranged or weapon.charged.size() < WeaponDef.MAX_LEVELS or weapon.unarmed:
		return weapon.levels()
	return WeaponDef.MAX_LEVELS if skills.knows("shockwave") else mini(weapon.levels(), WeaponDef.MAX_LEVELS - 1)


## Seconds of holding the attack button per charge level.
func charge_step() -> float:
	return weapon.charge_time * (1.0 - skills.worth("steady_hand" if weapon.ranged else "quick_charge") / 100.0)


## How wide the shield covers (degrees).
func shield_arc() -> float:
	return minf(360.0, shield.arc_degrees + skills.worth("wide_guard"))


## How hard the melee weapon in hand pushes, times its data's.
func _melee_push() -> float:
	return skills.more("heavy_hands")


func _out_of_arrows() -> void:
	player.holding = false
	if quiver_flash <= 0.0:
		log_event("quiver empty" if arrows_equipped else "no arrows equipped")
		sound("empty")
	quiver_flash = 0.6
	if _tuning.empty_quiver_swaps:
		swap_requested = true


## The hero switched to the other weapon (see [Equipment]): any charge is dropped and attacks wait
## out TUNE "Weapon swap time".
func start_swap() -> void:
	cancel_charge()
	_attack_buffer = 0.0
	player.cooldown = maxf(player.cooldown, _tuning.weapon_swap_time)
	note("swap", "%s %s" % ["bow" if weapon.ranged else "magic" if weapon.magic else "melee", weapon.id])
	swap_requested = false


## Moves arrows in small steps so fast ones can't skip past an enemy or through a wall.
func _update_arrows(dt: float) -> void:
	var live: Array[Actors.Arrow] = []
	var landed := false
	for a: Actors.Arrow in arrows:
		var travel := minf(a.speed * dt, a.range_left)
		while travel > 0.0 and not a.done:
			var step := minf(ARROW_STEP, travel)
			travel -= step
			a.range_left -= step
			var nx := a.x + a.dir.x * step
			var ny := a.y + a.dir.y * step
			if pots.smash(self, Vector2i(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)) + map.origin):
				_end_arrow(a)
				break
			if mission.ice_struck(self, Vector2(nx, ny), a.element):
				_end_arrow(a)
				break
			if map.blocks_flight(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)):
				_end_arrow(a)
				break
			if _tuning.trees_stop_shots and map.tree_stops(nx, ny):
				if map.branches_at(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)) and a.spell != "" and a.element == "fire":
					woods.burn(self, Vector2i(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)))
				elif map.branches_at(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)):
					woods.shrug_off(self, Vector2i(floori(nx / GridPhysics.TILE), floori(ny / GridPhysics.TILE)), "arrow")
				else:
					note("tree", "arrow")
				_end_arrow(a)
				break
			a.x = nx
			a.y = ny
			if mission.hunter.struck(self, Vector2(nx, ny)):
				_end_arrow(a)
				break
			for e: Actors.Enemy in enemies:
				if e.aloft() or a.hits.has(e) or Vector2(e.x - a.x, e.y - a.y).length() > e.radius + 1.5:
					continue
				a.hits.append(e)
				_hit(e, a.dir, a.damage, a.knockback, a.element, a.spell if a.spell != "" else "arrow", true, a.kind())
				if a.bleeds:
					apply_bleed(e)
				if a.pins:
					pin(e)
				if a.counts:
					a.counts = false
					_maybe_get_back(a)
				if a.burst and a.pierce >= PIERCES_ALL:
					# It goes on, so its element bursts at the first one.
					_burst_arrow(a)
				landed = true
				if a.pierce <= 0:
					_end_arrow(a)
					break
				a.pierce -= 1
			if a.range_left <= 0.0 and not a.done:
				_end_arrow(a)
		if not a.done:
			live.append(a)
	arrows = live
	if landed:
		_impact(0.6)


func _end_arrow(a: Actors.Arrow) -> void:
	a.done = true
	_burst_arrow(a)


func _burst_arrow(a: Actors.Arrow) -> void:
	if a.burst:
		a.burst = false
		var burst := Actors.Wave.new(a.x, a.y, a.aoe_radius, ELEMENT_WAVE_DAMAGE, ELEMENT_WAVE_KNOCKBACK, a.element)
		if a.spell != "":
			# Whom it hit had the whole of it already.
			burst.hits.assign(a.hits)
			sound("burst")
		burst.kind = a.kind()
		waves.append(burst)
		shake = maxf(shake, _tuning.screen_shake * 1.5)


## Scavenger: an arrow that hit may come back.
func _maybe_get_back(a: Actors.Arrow) -> void:
	var chance := skills.worth("scavenger") / 100.0
	if chance <= 0.0 or arrows_left >= quiver_size() or _rng.randf() >= chance:
		return
	arrows_left += 1
	note("skill", "scavenger")
	gains.append(Actors.Gain.new(a.x, a.y + 6.0, "+1", Actors.Gain.Kind.ARROWS))


## Nails an enemy to the ground: it can't walk or jump for a while (TUNE), nor be pinned again right after.
func pin(e: Actors.Enemy) -> void:
	if e.pinned > -PIN_REST or e.hp <= 0 or e.sitting() or e.aloft():
		return
	e.pinned = _tuning.pin_time
	log_event("%s is pinned" % e.tag())
	note("skill", "pinning_shot")


func cancel_charge() -> void:
	magic.let_go()
	player.holding = false
	player.charge_time = 0.0


## 0 until the first level is reached, then 1, 2, ... up to the weapon's charged moves.
func charge_level() -> int:
	if not player.holding or weapon.charge_time <= 0.0:
		return 0
	return mini(charge_levels(), int(player.charge_time / charge_step()))


## How far the charge is toward the next level (1 at the top level).
func charge_progress() -> float:
	var level := charge_level()
	if not player.holding or level >= charge_levels() or weapon.charge_time <= 0.0:
		return 1.0 if player.holding else 0.0
	return player.charge_time / charge_step() - level


func is_dashing() -> bool:
	return player.dash_timer > 0.0


## Out of breath the hero can't dash until they have recovered.
func too_tired_to_dash() -> bool:
	return stamina.tired and _tuning.stamina_enabled and _tuning.stamina_tired_no_dash


## Dashes along [param dir] (world, y up). A [param strike] hits what it passes through
## and, with auto-aim, bends toward an enemy near that direction. It costs stamina. False while on cooldown or too tired.
func dash(dir: Vector2, strike: bool) -> bool:
	var p := player
	if swim.active or mission.child.is_calling or mission.recovery.in_bed or p.dash_cooldown > 0.0 or dir.length() < 0.01:
		return false
	if too_tired_to_dash():
		return false
	var d := dir.normalized()
	if strike and _tuning.auto_aim:
		d = dash_aim(d)
	cancel_charge()
	p.dash_hits.clear()
	if _tuning.dash_shakes_clingers:
		Clingers.loosen(self, p.dash_power)
	p.dash_dir = d
	p.dash_timer = _tuning.dash_time
	p.dash_cooldown = _tuning.dash_time + _tuning.dash_cooldown
	p.dash_strike = strike
	note("attack" if strike else "dash", "dash strike" if strike else "")
	spend_stamina(_tuning.stamina_dash_cost, "dash")
	p.stagger = 0.0
	skills.dashed(self)
	sound("dash")
	if absf(d.x) > 0.1:
		p.facing_left = d.x < 0.0
	return true


## The swipe direction, or the direction to the nearest enemy within a dash's reach and
## near the swipe.
func dash_aim(dir: Vector2) -> Vector2:
	var reach := _tuning.dash_speed * _tuning.dash_time + _tuning.attack_range
	var best := dir
	var target: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var to := Vector2(e.x - player.x, e.y - player.y)
		var d := to.length() - e.radius
		if d > reach or not _better_target(e, d, target, best_d) or to.length() < 0.01:
			continue
		if not Movement.in_arc(dir, to, DASH_ASSIST_DEGREES):
			continue
		best_d = d
		target = e
		best = to.normalized()
	return best


## Recomputes what the hero sees, when they moved to another cell or TUNE changed.
func update_sight() -> void:
	var cell := Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	sight.cliff_levels = _tuning.sight_cliff_levels
	var eye := -1
	if ledge_hop >= 0.0 and not map.tiers.is_empty():
		# Mid-hop you still look out from the ledge you jumped off.
		var top := Vector2i(floori(_hop_from.x / GridPhysics.TILE), floori(_hop_from.y / GridPhysics.TILE))
		if top.x >= 0 and top.y >= 0 and top.x < map.width and top.y < map.height:
			eye = int(map.tiers[top.y * map.width + top.x])
	var outside := hero_zone() == DungeonMap.ZONE_OUTDOORS
	var reach := _tuning.sight_range_outdoors if outside else _tuning.sight_range
	sight.look(map, cell, reach, not _tuning.field_of_view or (outside and not _tuning.sight_outdoors), eye)
	chart.update(map, sight, reach, enemies)
	if land != null and map.windowed and map.fort == null:
		land.atlas.note(map, chart)
		var here := dungeon_here()
		if here != null:
			land.atlas.note_inside(here, map, chart)


## The dungeon of a larger world the hero is in, be it only the hall in its hill; else null.
func dungeon_here() -> DungeonSite:
	if below == null and map.fort != null:
		return map.fort
	if below != null or land == null or not map.windowed or hero_zone() == DungeonMap.ZONE_OUTDOORS:
		return below
	var tile := Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE)) + map.origin
	for s: Stairwell in map.stairs:
		if s.site.is_inside(tile):
			return s.site
	return null


## What the hero knows of the floors of [param site], or null if they weren't there since the
## game started.
func chart_of(site: DungeonSite) -> WorldChart:
	if site == below or (below == null and site == map.fort):
		return chart
	return (_places[site] as Place).chart if _places.has(site) else null


## The zone the hero stands in.
func hero_zone() -> int:
	return map.zone_at(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))


## What the hero is called ("" = they have no name).
func hero_name() -> String:
	return str(look.get("name", ""))


## What the dungeon or fort around the hero is called ("" = it has no name).
func place_name() -> String:
	var site := dungeon_here()
	return land.store.names.of(site.cell) if site != null and land != null else ""


## [param id] with the name of the place the hero is in, for its title: "area:dungeon/1|Mossroot Crypt".
func _named(id: String) -> String:
	var called := place_name() if not id.ends_with("outdoors") else ""
	return id if called == "" else "%s|%s" % [id, called]


## The big-moment cue for entering zone [param z] (its title names the zone on the map too).
## A dungeon's lower floors add how deep they are: "area:dungeon/2".
static func zone_cue(z: int) -> String:
	if z == DungeonMap.ZONE_OUTDOORS:
		return "area:outdoors"
	var depth := DungeonMap.zone_depth(z)
	return "area:dungeon" if depth == 0 else "area:dungeon/%d" % depth


## Walking into another zone cues its title (and the view's eyes adjust).
func _update_zone() -> void:
	var z := hero_zone()
	var fort := FortSite.around(self) if land != null else null
	if fort != _in_fort and (fort is HomeSite or (fort == null and _in_fort is HomeSite)):
		# Somebody's house is no place with a name of its own.
		_in_fort = fort
		_zone = z
		note("place", PlayLog.place_of(self))
	elif fort != _in_fort:
		if fort != null:
			cue(_named("area:fort"))
			note("place", "fort")
			_zone = z
		elif below != null:
			_zone = -1
		else:
			land.atlas.forget_place()
			_zone = z
		_in_fort = fort
	elif fort != null:
		# Yard, rooms and roofs are all one place.
		_zone = z
	if z != _zone:
		_zone = z
		note("place", PlayLog.place_of(self))
		if land != null and below == null:
			# Back in the open its zone is announced; a hall is no place of its own, but the
			# ground floor of a mountain is.
			land.atlas.forget_place()
			if not dungeon_here() is MountainSite:
				return
		log_event("hero went outdoors" if z == DungeonMap.ZONE_OUTDOORS else "hero went inside, level %d" % -DungeonMap.zone_depth(z))
		cue(_named(zone_cue(z)))


## The level the hero is on: 0 = ground, 1 = B1, ...
func hero_depth() -> int:
	return map.depth_at(floori(player.y / GridPhysics.TILE))


## True if the hero can see world point [param x], [param y] (with field of view off:
## anything on their level).
func in_sight(x: float, y: float) -> bool:
	return map.depth_at(floori(y / GridPhysics.TILE)) == hero_depth() and sight.sees(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))


## Starts a new world from [param seed_value] on [param start_map]: the dungeon made from
## that seed (or a placeholder holding it, see [method set_dungeon]); the outdoors joins
## in later. You start back in the dungeon.
func regenerate(start_map: DungeonMap, seed_value: int) -> void:
	_seed = seed_value
	_rng.seed = seed_value
	dungeon = start_map
	dungeon_at = Vector2i.ZERO
	land = null
	below = null
	_places.clear()
	fallen.clear()
	_boss_introduced.clear()
	respawn.reset()
	woods = Woods.new()
	pots = Pots.new()
	carried = Vector2.ZERO
	leveling.reset()
	stats.reset()
	stats.apply(self)
	skills.reset()
	_reset_area(start_map)
	# Not wherever the last world ended: respawning looks at the floor you are on.
	player.x = _cell_center(map.start_x)
	player.y = _cell_center(map.start_y)
	respawn.revive(self)
	_populate()
	_zone = hero_zone()
	cue(zone_cue(_zone))


## [member map] holds [param generated] with its cell (0, 0) at [param at] (a
## [method Overworld.placeholder]).
func set_dungeon(generated: DungeonMap, at: Vector2i) -> void:
	dungeon = generated
	dungeon_at = at


## True once the outdoors is part of the map.
func joined() -> bool:
	return map.has_zones()


## Switches to the whole world [param world] (see [method Overworld.merge]), whose dungeon
## sits at [param at]. Everything already in the dungeon stays where it is (moved along if
## the dungeon moved), and the outdoors gets its own enemies.
func join(world: DungeonMap, at: Vector2i) -> void:
	var before := dungeon_at
	var shift := Vector2(at - before) * GridPhysics.TILE
	dungeon_at = at
	if shift != Vector2.ZERO:
		for e: Actors.Enemy in enemies:
			e.x += shift.x
			e.y += shift.y
			e.home += shift
		respawn.shift(shift)
		fallen.shift(at - before)
		for c: Actors.Corpse in corpses:
			c.x += shift.x
			c.y += shift.y
		for k: Actors.Pickup in pickups:
			k.x += shift.x
			k.y += shift.y
		player.x += shift.x
		player.y += shift.y
		camera += shift
		arrows.clear()
		shots.clear()
		slashes.clear()
		waves.clear()
		blasts.clear()
		ledge_hop = -1.0
	world.door_locked = map.door_locked
	map = world
	sight.switch_map(world)
	for _i: int in _tuning.enemy_count:
		_spawn_enemy(DungeonMap.ZONE_OUTDOORS)
	_zone = hero_zone()


## Goes to a larger world: the hero stands on its tile [param tile] once the land there is
## ready ([member LandStream.loading] until then).
func enter_land(stream: LandStream, seed_value: int, tile: Vector2i) -> void:
	_seed = seed_value
	_rng.seed = seed_value
	_boss_introduced.clear()
	respawn.reset()
	below = null
	_places.clear()
	beaten.clear()
	fallen.clear()
	leveling.reset()
	stats.reset()
	stats.apply(self)
	_resuming = null
	ashore.reset()
	mud.crossed = false
	tips.restart(false)
	mission.reset()
	townsfolk.reset()
	quests.reset()
	keyring.keys.clear()
	provisions.reset()
	skills.reset()
	magic.reset()
	skills.apply(self)
	waypoints.reset()
	discoveries.reset()
	acquaintances.reset()
	land = stream
	land.go_to(tile)


## Goes on with [param game] in the larger world it was saved in.
func resume(stream: LandStream, game: SavedGame) -> void:
	enter_land(stream, game.world_seed, game.tile())
	beaten = game.beaten.duplicate(true)
	fallen.apply_data(game.fallen)
	acquaintances.apply_data(game.known_to)
	ashore.beaten = game.ashore.duplicate()
	tips.apply_dict(game.tips)
	mission.apply_dict(game.mission)
	quests.apply_dict(game.quests)
	keyring.apply_data(game.keys)
	provisions.apply_data(game.food, stream.store.foods)
	if not game.magic.is_empty():
		magic.apply_dict(game.magic)
	waypoints.apply_dict(game.waypoints)
	if game.found.is_empty():
		discoveries.from_atlas(stream.atlas)
	else:
		discoveries.apply_dict(game.found)
	_resuming = game


## Straight into the dungeon [param site] in the land around the hero, at [param at] on its map
## (see [method SavedGame.put]).
func resume_below(site: DungeonSite, at: Vector2, floors_from: Dictionary) -> void:
	var fresh := _swap_place(site)
	respawn.reset()
	for depth: int in floors_from:
		respawn.arrived(depth, floors_from[depth])
	player.x = at.x
	player.y = at.y
	camera = at
	_settle_in(fresh)
	# None yet, so that its name comes up.
	_zone = -1


## Keeps the land around the hero coming. True while there is none yet: the world waits.
func _follow_land() -> bool:
	if land == null or ((below != null or map.fort != null) and not land.loading):
		return false
	if below != null or map.fort != null:
		# Going far away from in here.
		_swap_place(null)
	var arriving := land.loading
	var cell := Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	var next := land.update(map, cell, chart.state if map.windowed else PackedByteArray())
	if next == null:
		return land.loading
	if arriving:
		_arrive(next)
	else:
		_move_window(next)
	return false


## A whole new place in the larger world: nothing of the old one comes along.
func _arrive(next: DungeonMap) -> void:
	_reset_area(next)
	for key: Variant in _places.keys():
		if key is Vector3i:
			_places.erase(key)
	sight.move_window(next, Vector2i.ZERO)
	chart.move_window(next, Vector2i(LandWindow.CELLS, 0))
	var at := LandStream.standing_spot(next, land.target)
	player.x = _cell_center(at.x)
	player.y = _cell_center(at.y)
	player.vx = 0.0
	player.vy = 0.0
	camera = Vector2(player.x, player.y)
	fallen.update(self)
	_populate()
	_zone = hero_zone()
	land.atlas.forget_place()
	ashore.settle(self)
	mission.settle(self)
	if _resuming != null:
		var game := _resuming
		_resuming = null
		game.put(self)


## The same land a little further on: everything stays where it is in the world, which is
## somewhere else on the new map. Enemies left behind make room for new ones ahead.
func _move_window(next: DungeonMap) -> void:
	var cells := next.origin - map.origin
	var by := Vector2(-cells) * GridPhysics.TILE
	map = next
	sight.move_window(next, cells)
	chart.move_window(next, cells)
	carry_hero(by)
	_hop_from += by
	_hop_to += by
	swim.shift(by)
	woods.shift(by)
	respawn.shift(by)
	mission.rescue.shift(by)
	for list: Array in [enemies, slashes, waves, arrows, shots, blasts, chunks, claws, deaths, pickups, gains, corpses]:
		for thing: Object in list:
			thing.set("x", float(thing.get("x")) + by.x)
			thing.set("y", float(thing.get("y")) + by.y)
	if boss_fall != null:
		boss_fall.x += by.x
		boss_fall.y += by.y
	# The storeys of forts move along with their land.
	for key: Variant in _places.keys():
		if key is Vector3i:
			var up: Array = next.storeys.get(Vector2i(key.x, key.y), [])
			if up.is_empty():
				_places.erase(key)
			else:
				(_places[key] as Place).move_window(up[key.z - 1], cells)
	var room := Rect2(Vector2.ZERO, Vector2.ONE * LandWindow.CELLS * GridPhysics.TILE).grow(-2.0 * GridPhysics.TILE)
	var near: Array[Actors.Enemy] = []
	for e: Actors.Enemy in enemies:
		e.home += by
		e.leap_from += by
		e.leap_to += by
		e.refuge += by
		if room.has_point(Vector2(e.x, e.y)):
			near.append(e)
	enemies = near
	corpses.assign(corpses.filter(func(c: Actors.Corpse) -> bool: return room.has_point(Vector2(c.x, c.y))))
	pickups.assign(pickups.filter(func(k: Actors.Pickup) -> bool: return room.has_point(Vector2(k.x, k.y))))
	_pending_spawns.clear()
	_pending_zones.clear()
	var alive := _count_enemies()
	for z: int in map.zones():
		_fill(z, _missing(z, alive), LandWindow.shared(cells))
	ashore.settle(self)


## Halfway down the stairs [param s] from the land: the hero goes on in the dungeon they lead
## to, with whatever is on the stairs.
func go_below(s: Stairwell) -> void:
	_take_stairs(s.inside(false), s.site.way_down(map), func() -> bool: return _swap_place(s.site))
	respawn.reset()
	respawn.arrived(1, map.stairs[0].outside(true))


## Halfway up the stairs [param s] to the land.
func go_above(s: Stairwell) -> void:
	_take_stairs(s.inside(true), -s.site.way_down((_places[null] as Place).map), func() -> bool: return _swap_place(null))


## Halfway up or down the flight [param f] of [param site]: the hero goes on on its storey
## [param storey] (0 = the ground), on the same spot.
func climb(site: FortSite, f: FortFlight, storey: int) -> void:
	var ground := map if map.fort == null else (_places[null] as Place).map
	if storey > 0 and (ground.storeys.get(site.cell, []) as Array).size() < storey:
		return
	var area := Rect2(Vector2(site.corner + f.rect.position - map.origin) * GridPhysics.TILE, Vector2(f.rect.size) * GridPhysics.TILE)
	_take_stairs(area, Vector2.ZERO, func() -> bool: return _change_storey(site, storey))


func _change_storey(site: FortSite, storey: int) -> bool:
	if storey == 0:
		return _change_place(null, null, null)
	var ground := map if map.fort == null else (_places[null] as Place).map
	return _change_place(Vector3i(site.cell.x, site.cell.y, storey), (ground.storeys[site.cell] as Array)[storey - 1], null)


## Straight onto storey [param storey] of [param site], at [param at] on the land's map (see
## [method SavedGame.put]).
func resume_storey(site: FortSite, storey: int, at: Vector2) -> void:
	if storey < 1 or storey > (map.storeys.get(site.cell, []) as Array).size():
		return
	var there: DungeonMap = (map.storeys[site.cell] as Array)[storey - 1]
	if GridPhysics.overlaps(there, at.x, at.y, player.radius, player.radius):
		return
	var fresh := _change_storey(site, storey)
	player.x = at.x
	player.y = at.y
	camera = at
	_settle_in(fresh)


## The hero leaves [param area] (world px) for another place by [param swap], which says if it is
## new; what is in the area comes along, moved [param by].
func _take_stairs(area: Rect2, by: Vector2, swap: Callable) -> void:
	var along: Array[Actors.Enemy] = []
	var stay: Array[Actors.Enemy] = []
	for e: Actors.Enemy in enemies:
		if e.attached() or area.grow(-e.radius).has_point(Vector2(e.x, e.y)):
			along.append(e)
		else:
			stay.append(e)
	enemies = stay
	var fresh: bool = swap.call()
	for list: Array in [slashes, waves, arrows, shots, blasts, chunks, claws, deaths, gains]:
		# Whatever is still in the other place is gone.
		for k: int in range(list.size() - 1, -1, -1):
			var thing: Object = list[k]
			var at := Vector2(thing.get("x"), thing.get("y"))
			if area.has_point(at):
				thing.set("x", at.x + by.x)
				thing.set("y", at.y + by.y)
			else:
				list.remove_at(k)
	carry_hero(by)
	_settle_in(fresh)
	for e: Actors.Enemy in along:
		e.x += by.x
		e.y += by.y
		e.home += by
		e.leap_from += by
		e.leap_to += by
		enemies.append(e)
	update_sight()


## Makes the dungeon [param to] the current place (null: the land), everything here staying as
## it is until the hero comes back. True if nobody has been there yet.
func _swap_place(to: DungeonSite) -> bool:
	return _change_place(to, to.map if to != null else null, to)


## The same for whatever is kept in [member _places] under [param key], on [param there] if it is
## new.
func _change_place(key: Variant, there: DungeonMap, to: DungeonSite) -> bool:
	if below != null:
		land.explored(below, chart.state)
	var here: Variant = below if below != null else place_key()
	_places[here] = Place.of(self)
	below = to
	boss_fall = null
	ledge_hop = -1.0
	var next: Place = _places.get(key)
	_places.erase(key)
	if next == null:
		next = Place.entered(there, sight)
	next.enter(self)
	return next.fresh


## Stores a larger world as the hero has it now (the app may be about to close).
func save_land() -> void:
	if land == null:
		return
	if land.loading:
		land.finish()
		return
	var above := map
	var seen := chart.state
	if below != null or map.fort != null:
		if below != null:
			land.explored(below, chart.state)
		above = (_places[null] as Place).map
		seen = (_places[null] as Place).chart.state
	land.save(above, seen, SavedGame.of(self))


## Stores where the hero is now, without holding up the game.
func keep_game() -> void:
	save_wanted = false
	var game := SavedGame.of(self)
	if game != null:
		land.keep(game)


## The seed the outdoors is made from, and its size in cells.
func outdoor_seed() -> int:
	return _seed + OUTDOOR_SEED_OFFSET


func outdoor_dims() -> Vector2i:
	return outdoor_size if outdoor_size.x > 0 else Vector2i(dungeon.width, dungeon.ground_rows())


## Where the dungeon and the outdoors go in this world (see [Overworld]).
func world_layout() -> Overworld.Layout:
	return Overworld.layout(Vector2i(dungeon.width, dungeon.height), outdoor_dims())


## The seed the current world (dungeon and outdoors) was made from.
func world_seed() -> int:
	return _seed


## Dev shortcut (and the old dungeon's door): joins the outdoors in now if it isn't yet
## (made by [member outdoor_maker]), then puts the hero just through the doorway, outdoors
## from inside or inside from outdoors.
func travel() -> void:
	if land != null:
		return
	if not joined():
		if not outdoor_maker.is_valid():
			return
		var size := outdoor_dims()
		var l := world_layout()
		join(Overworld.merge(dungeon, outdoor_maker.call(outdoor_seed(), size.x, size.y), l), l.dungeon_at)
	cancel_charge()
	swim.reset()
	var p := player
	var to := map.inside_arrival if hero_zone() == DungeonMap.ZONE_OUTDOORS else map.arrival
	p.x = to.x
	p.y = to.y
	p.vx = 0.0
	p.vy = 0.0
	p.dash_timer = 0.0
	camera = Vector2(p.x, p.y)
	sound("door")


## Puts the hero next to the door to the other area (dev shortcut).
func go_to_exit() -> void:
	var outside := hero_zone() == DungeonMap.ZONE_OUTDOORS
	var to := Vector2.INF
	if joined():
		# Two cells this side of the doorway.
		to = map.arrival if outside else map.inside_arrival
	elif not map.exit_cells.is_empty():
		var door: int = map.exit_cells[map.exit_cells.size() - 1]
		to = Vector2(float(door % map.width * GridPhysics.TILE), _cell_center(door / map.width + 2))
	elif not outside and dungeon_at != Vector2i.ZERO:
		# Placeholder: the top of the way out.
		to = dungeon.arrival + Vector2(dungeon_at) * GridPhysics.TILE
	if to == Vector2.INF:
		return
	player.x = to.x
	player.y = to.y
	player.vx = 0.0
	player.vy = 0.0
	camera = Vector2(player.x, player.y)


## Leaves everything of the old area behind and makes [param area] current.
func _reset_area(area: DungeonMap) -> void:
	map = area
	sight.reset()
	chart.reset()
	ledge_hop = -1.0
	swim.reset()
	enemies.clear()
	_pending_spawns.clear()
	_pending_zones.clear()
	slashes.clear()
	waves.clear()
	arrows.clear()
	blasts.clear()
	shots.clear()
	chunks.clear()
	claws.clear()
	spawned.clear()
	deaths.clear()
	boss_fall = null
	corpses.clear()
	pickups.clear()
	gains.clear()
	cancel_charge()
	player.dash_timer = 0.0


func _populate() -> void:
	for z: int in map.zones():
		_fill(z, enemy_quota(z) - fallen.count(self, z))
	_spawn_boss()


## The hero comes to another place, [param fresh] = for the first time since the game started: who
## lives there is there. Else it is as they left it, with new ones for those they left far behind.
func _settle_in(fresh: bool) -> void:
	if fresh:
		_populate()
	elif _tuning.stay_dead and place_key() != null:
		var alive := _count_enemies()
		for z: int in map.zones():
			_fill(z, _missing(z, alive))


## Which place the current map is, in plain values: the land (null), the dungeon of a plan cell, or
## a storey of the fort of one.
func place_key() -> Variant:
	if below != null:
		return below.cell
	if map.fort != null:
		return Vector3i(map.fort.cell.x, map.fort.cell.y, map.storey)
	return null


## How many enemies zone [param z] could take: the dead keep their places.
func _missing(z: int, alive: Dictionary) -> int:
	return enemy_quota(z) - int(alive.get(z, 0)) - fallen.count(self, z)


## Puts [param count] enemies in zone [param z], outside [param known] cells.
func _fill(z: int, count: int, known: Rect2i = Rect2i()) -> void:
	var wild := Habitat.is_wild(self, z)
	var full := enemies.size() + count
	var misses := 0
	if wild:
		Habitat.line_the_way(self, z, known)
		count = full - enemies.size()
	for _i: int in count:
		var before := enemies.size()
		_spawn_enemy(z, known)
		# Animals come in herds, and some land has room for only a few.
		misses = misses + 1 if enemies.size() == before else 0
		if wild and (enemies.size() >= full or misses >= 5):
			return


## How many enemies zone [param z] holds: TUNE "Enemy count", by floor in a dungeon that
## has several.
func enemy_quota(z: int) -> int:
	if map.fort != null:
		# A storey of a fort: by how much room there is.
		return roundi(_tuning.enemy_count * map.zone_floor(z).size() / STOREY_CELLS)
	if Habitat.is_wild(self, z):
		return habitat.quota(self)
	var f := _floor_of(z)
	return _tuning.enemy_count if f == null else roundi(_tuning.enemy_count * f.enemies)


## The dungeon floor zone [param z] is, or null.
func _floor_of(z: int) -> DungeonMap.Floor:
	var depth := DungeonMap.zone_depth(z)
	return map.floors[depth] if z != DungeonMap.ZONE_OUTDOORS and depth < map.floors.size() else null


## True if an attack from direction [param from] (relative to the player) hits the shield.
func shield_blocks(from: Vector2) -> bool:
	return has_shield() and not shield_lowered() and Movement.in_arc(player.aim, from, shield_arc())


## A two-handed weapon leaves no hand for the shield.
func has_shield() -> bool:
	return _tuning.shield_enabled and shield_equipped and not weapon.two_handed and not weapon.ranged


## While charging an attack or swimming the shield blocks nothing.
func shield_lowered() -> bool:
	return swim.active or stamina.tired or (player.holding and player.charge_time > CHARGE_SLOW_DELAY)


## Everything the hero carries, in kg: the gear and the arrows left.
func carried_weight() -> float:
	return gear_weight + arrow_weight * arrows_left


## Spends stamina and logs it when the hero runs dry. True if this made them tired.
func spend_stamina(amount: float, why: String) -> bool:
	if stamina.spend(amount, _tuning):
		log_event("hero out of stamina (%s): tired" % why)
		note("tired", why)
		return true
	return false


## The shield stopped something: it glints and the block costs stamina (once per glint, so
## an enemy pressing on the shield for a few frames is one block, not one per frame).
func shield_hit(what: String) -> void:
	var fresh := player.shield_flash <= 0.0
	player.shield_flash = 0.15
	log_event("shield blocks %s" % what)
	if fresh:
		sound("block")
		note("block", _kind_of(what))
		skills.blocked(self)
		spend_stamina(_tuning.stamina_block_cost, "block")


func update(dt: float) -> void:
	if paused or _follow_land() or mission.holds_still() or waypoints.is_away(self, dt):
		return
	if magic.open:
		magic.held += dt
	var scale := time_scale()
	slow_motion_left = maxf(0.0, slow_motion_left - dt)
	dt *= scale
	time += dt
	_attack_buffer -= dt
	_update_zone()
	if land != null and below == null and _in_fort == null and hero_zone() == DungeonMap.ZONE_OUTDOORS:
		var came_to := land.atlas.walk(Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE)) + map.origin, dt)
		if came_to != WorldPlan.NO_ZONE:
			log_event("hero came to " + land.atlas.plan.zones[came_to].name)
			var worth := discoveries.came_to(self, came_to)
			cue("zone:" + land.atlas.plan.zones[came_to].name + ("/%d" % worth if worth > 0 else ""))
			note("zone", land.atlas.plan.zones[came_to].name, land.atlas.plan.zones[came_to].difficulty)
			note("owner", land.atlas.plan.zones[came_to].people if land.atlas.plan.zones[came_to].people != "" else "nobody")
			note("land", land.store.world.lands[land.atlas.plan.zones[came_to].land].id, land.atlas.plan.zones[came_to].difficulty)
	if land != null:
		woods.update(self, dt)
		pots.update(self)
	update_sight()
	var live_slashes: Array[Actors.Slash] = []
	for s: Actors.Slash in slashes:
		s.age += dt
		if s.age < s.duration:
			live_slashes.append(s)
	slashes = live_slashes
	var live_blasts: Array[Actors.Blast] = []
	for b: Actors.Blast in blasts:
		b.age += dt
		if b.age < Actors.Blast.DURATION:
			live_blasts.append(b)
	blasts = live_blasts
	var live_deaths: Array[Actors.Death] = []
	for d: Actors.Death in deaths:
		d.age += dt
		if d.age < Actors.Death.DURATION:
			live_deaths.append(d)
	deaths = live_deaths
	var live_gains: Array[Actors.Gain] = []
	for g: Actors.Gain in gains:
		g.age += dt
		if g.age < g.lasts:
			live_gains.append(g)
	gains = live_gains
	var live_claws: Array[Actors.Slash] = []
	for c: Actors.Slash in claws:
		c.age += dt
		if c.age < c.duration:
			live_claws.append(c)
	claws = live_claws
	swim.update_splashes(dt)
	mud.update(self, dt)
	shake = maxf(0.0, shake - dt * 25.0)
	quiver_flash -= dt
	player.shield_flash -= dt
	if hitstop > 0.0:
		hitstop -= dt
		return
	_update_boss_fall(dt)
	_update_player(dt)
	Stairwell.update(self)
	FortSite.update(self)
	skills.update(dt)
	magic.update(self, dt)
	_update_arrows(dt)
	_update_shots(dt)
	_update_chunks(dt)
	Drops.update(self, dt)
	ashore.update(self)
	mission.update(self, dt)
	skills.watch(self)
	waypoints.update(self, dt)
	discoveries.update(self, dt)
	townsfolk.update(self, dt)
	provisions.update(self, dt)
	quests.update(self)
	leveling.update(self, dt)
	stats.apply(self)
	_update_boss_door()
	_introduce_boss()
	_update_waves(dt)
	if staged:
		return
	if mission.holds_still():
		return
	tips.update(self)
	_update_enemies(dt)
	if _tuning.enemy_collisions:
		_handle_enemy_contacts()
	_handle_contacts()
	_handle_spawns(dt)
	respawn.settle(self)
	var follow := minf(1.0, dt * 10.0)
	camera += (Vector2(player.x, player.y) - camera) * follow


func _update_player(dt: float) -> void:
	var p := player
	if mission.recovery.in_bed:
		p.vx = 0.0
		p.vy = 0.0
		p.moving = false
		return
	if ledge_hop >= 0.0:
		_update_ledge_hop(dt)
		return
	if swim.drowning >= 0.0:
		swim.drown(self, dt)
		return
	p.inv_mass = 1.0 / maxf(_tuning.player_mass, 0.1)
	var desired := Vector2.ZERO
	if mission.child.is_calling:
		# Somebody calls the hero back.
		desired = mission.child.pull(self) * _tuning.move_speed
		p.aim = (mission.child.on_map(self) - Vector2(p.x, p.y)).normalized()
		p.facing_left = p.aim.x < 0.0
	elif has_move_target:
		desired = provisions.stray(Movement.desired_velocity(move_target - Vector2(p.x, p.y), _tuning), _tuning.drunk_sway)
	if swim.active:
		if swim.tire(self, dt):
			return
	elif stamina.update(dt, _tuning):
		log_event("hero got their breath back")
	# A tired hero can't charge (a bow still shoots, undrawn). Charging costs stamina for as
	# long as it is held, past the quick-tap grace.
	if p.holding and not stamina.tired:
		p.charge_time += dt
		if p.charge_time > CHARGE_SLOW_DELAY and spend_stamina(_tuning.stamina_charge_drain * dt, "charge"):
			if _tuning.stamina_release_when_empty:
				release_attack()
			else:
				cancel_charge()
	# Charging slows you down; the shield still follows your steering.
	var speed_factor := _tuning.charge_move_factor if p.holding and p.charge_time > CHARGE_SLOW_DELAY else 1.0
	speed_factor *= Clingers.slow_factor(self) * stats.speed(_tuning)
	if stamina.tired:
		speed_factor *= _tuning.stamina_tired_speed
	speed_factor *= ground_speed(p.x, p.y, desired)
	if is_under_bridge():
		speed_factor *= swim.speed_under(map)
	if not swim.active:
		speed_factor *= mud.slows(_tuning)
	var current := Vector2(p.vx, p.vy)
	var accel := _tuning.acceleration
	var v: Vector2
	p.dash_cooldown -= dt
	if p.dash_timer > 0.0:
		p.dash_timer -= dt
		v = p.dash_dir * _tuning.dash_speed
		if p.dash_timer <= 0.0:
			# Come out of the dash at running speed instead of stopping dead.
			v = p.dash_dir * minf(_tuning.dash_speed, _tuning.move_speed)
	# Knockback momentum carries the player for a moment before control comes back.
	elif p.stagger > 0.0:
		v = Movement.approach(current, desired, (2000.0 if accel <= 0.0 else accel) * 0.25 * dt)
	elif accel <= 0.0:
		v = desired * speed_factor
	else:
		v = Movement.approach(current, desired * speed_factor, accel * dt)
	p.stagger -= dt
	p.vx = v.x
	p.vy = v.y
	var drift := slope_drift(p.x, p.y) if p.dash_timer <= 0.0 else Vector2.ZERO
	drift += ashore.current(self)
	var r := GridPhysics.move(map, p.x, p.y, p.radius, p.radius, (p.vx + drift.x) * dt, (p.vy + drift.y) * dt, swim.active, p.dash_timer <= 0.0, swim.active)
	var kept := FortSite.fence(map, Vector2(p.x, p.y), Vector2(r.x, r.y)) if map.windowed else Vector2(r.x, r.y)
	p.x = kept.x
	p.y = kept.y
	if r.hit_x:
		p.vx = 0.0
	if r.hit_y:
		p.vy = 0.0
	if map.is_exit(floori(p.x / GridPhysics.TILE), floori(p.y / GridPhysics.TILE)):
		travel()
	swim.check(self, dt, desired, r)
	if not swim.active and ledge_hop < 0.0:
		_check_ledge(dt, desired, r)
	p.moving = Vector2(p.vx, p.vy).length() > 5.0
	if swim.active:
		swim.paddle(self, dt)
	if p.dash_timer > 0.0 and p.dash_strike:
		_dash_hits()
	# Shield and aim follow where you are steering, not where momentum is carrying you.
	var want := desired.length()
	if want > 1.0:
		p.aim = desired / want
		if absf(desired.x) > 1.0:
			p.facing_left = desired.x < 0.0
	p.invulnerable -= dt
	p.cooldown -= dt
	if _attack_buffer > 0.0 and p.cooldown <= 0.0 and not swim.active and ledge_hop < 0.0:
		_attack()


func _attack() -> void:
	var p := player
	_attack_buffer = 0.0
	if weapon.ranged:
		_shoot(0)
		return
	p.cooldown = _tuning.attack_cooldown
	if weapon.unarmed:
		note("attack", "punch")
		_punch()
		return
	note("attack", "swing")
	skills.use(self, "sword")
	var dir := _attack_dir()
	var range_px := _tuning.attack_range * weapon.reach
	var times := skills.swing(self)
	var slash := Actors.Slash.new(p.x, p.y, dir, _tuning.attack_arc_degrees, range_px)
	slash.strong = times > 1
	slashes.append(slash)
	sound("swingBig" if times > 1 else "swing")
	var move := weapon.swing
	if _strike(dir, _tuning.attack_arc_degrees, range_px * move.reach, move.damage * times, move.knockback * (STRONG_PUSH if times > 1 else 1.0)):
		_impact(1.0 if times == 1 else 1.5)


## [param top]: released at the weapon's highest level, so an elemental weapon also sends
## out its area attack.
func _charged_attack(move: WeaponDef.Move, top: bool) -> void:
	var p := player
	p.cooldown = _tuning.attack_cooldown
	var dir := _attack_dir()
	var reach := _tuning.attack_range * weapon.reach * move.reach
	sound("swingBig")
	note("attack", "charged %d" % (weapon.charged.find(move) + 1))
	if move.kind != WeaponDef.Kind.SWING:
		mud.fling(self)
	if top:
		cue("zoom:0.35")
	if move.kind == WeaponDef.Kind.SHOCKWAVE or (top and weapon.element != "none"):
		var damage := move.damage if move.kind == WeaponDef.Kind.SHOCKWAVE else ELEMENT_WAVE_DAMAGE
		var push := move.knockback if move.kind == WeaponDef.Kind.SHOCKWAVE else ELEMENT_WAVE_KNOCKBACK
		waves.append(Actors.Wave.new(p.x, p.y, weapon.aoe_radius, damage, push * _melee_push(), weapon.element))
		sound("wave")
		shake = maxf(shake, _tuning.screen_shake * 2.0)
		if move.kind == WeaponDef.Kind.SHOCKWAVE:
			return
	var spin := move.kind == WeaponDef.Kind.SPIN
	var arc := 360.0 if spin else move.arc_degrees
	slashes.append(Actors.Slash.new(p.x, p.y, dir, arc, reach, Actors.Slash.SPIN_DURATION if spin else Actors.Slash.DURATION))
	if _strike(dir, arc, reach, move.damage, move.knockback, _tuning.charged_hits_clingers):
		_impact(1.5)


## Where an attack goes: at the nearest enemy in reach with auto-aim, else where you steer.
func _attack_dir() -> Vector2:
	var p := player
	var dir := p.aim
	if _tuning.auto_aim:
		var target := _nearest_enemy(_tuning.attack_range * weapon.reach * 2.5)
		if target != null:
			var to := Vector2(target.x - p.x, target.y - p.y)
			if to.length() > 0.01:
				dir = to.normalized()
	if absf(dir.x) > 0.1:
		p.facing_left = dir.x < 0.0
	return dir


## Hits every enemy within [param reach] and the arc around [param dir]. True if any was hit.
## Clingers on the hero share the damage one point each, unless [param every_clinger] (a
## charged swing, when tuned so) gives each of them all of it.
func _strike(dir: Vector2, arc: float, reach: float, damage: int, knock: float, every_clinger: bool = false) -> bool:
	var p := player
	var landed := false
	for e: Actors.Enemy in enemies:
		# Clingers on the hero take a swing's damage one point each (below).
		if e.attached():
			continue
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if d > reach + e.radius:
			continue
		if arc < 360.0 and d > 4.0 and not Movement.in_arc(dir, to, arc):
			continue
		_hit(e, to / d if d > 0.01 else dir, damage, knock * _melee_push(), "none", "swing")
		landed = true
	if Clingers.hit(self, floori(damage * stats.power(HeroStats.MELEE, _tuning) + 0.0001), every_clinger):
		landed = true
	if woods.strike(self, dir, arc, reach, damage):
		landed = true
	if pots.strike(self, dir, arc, reach):
		landed = true
	if mission.ice_swung(self, dir, arc, reach):
		landed = true
	return landed


## Damages an enemy and knocks it [param away]. Knockback is set for a mass of 3; heavier
## enemies fly less far, immovable ones not at all.
## [param source] names the attack in the event log. The hero's own hits ([param by_hero]) grow
## with their points in [param kind] (melee, ranged or magic) and can be critical.
func _hit(e: Actors.Enemy, away: Vector2, damage: int, knock: float, element: String = "none", source: String = "hit", by_hero: bool = true, kind: String = HeroStats.MELEE) -> void:
	if e.sitting():
		# As hard as the statue it looks like, but it feels that.
		sound("clank")
		_wake(e)
		return
	if not _hittable(e):
		return
	if _armor_blocks(e, away):
		_guard(e, away, knock)
		sound("clank")
		log_event("%s %s blocked by armor" % [source, e.tag()])
		note("armor", e.def.id)
		return
	if Wildlife.is_guarded(e):
		_glance_off(e, source)
		return
	if by_hero:
		damage = _hero_damage(e, damage, kind)
	if e.shelled():
		var shell_before := e.shell_hp
		_hit_shell(e, damage)
		sound("clank")
		log_event("%s %s shell -%d, %d->%d" % [source, e.tag(), damage, shell_before, maxi(e.shell_hp, 0)])
		note("hit", e.def.id, damage)
		return
	# A clinger on the hero: its grip takes the hit first (an area attack).
	if e.attached():
		Clingers.wear_grip(self, e, damage, away)
		return
	if e.cling_state == Actors.Enemy.ClingState.FLY:
		Clingers.unstick(self, e)
	# A hit interrupts a jump: a crouch is cancelled, and a jumper hit mid-air drops.
	if e.leap_state != Actors.Enemy.LeapState.READY:
		e.leap_state = Actors.Enemy.LeapState.READY
		e.leap_cooldown = e.def.leap.cooldown if e.def.leap != null else 0.0
	var hp_before := e.hp
	e.hp -= damage
	e.flash = 0.12
	log_event("%s %s -%d, hp %d->%d" % [source, e.tag(), damage, hp_before, maxi(e.hp, 0)])
	note("hit", e.def.id, damage)
	sound("hit")
	var stubborn := e.def.wild != null and e.def.wild.stubborn
	if not e.def.immovable and not (stubborn and e.state == Actors.Enemy.State.DASH):
		var push := _tuning.knockback * knock * (REFERENCE_MASS / e.def.mass)
		# Frozen enemies barely slide.
		if element == "ice":
			push *= 0.4
		e.vx = away.x * push
		e.vy = away.y * push
		e.stun = 0.12 if stubborn else 0.25
		if not stubborn:
			e.state = Actors.Enemy.State.REST
			e.timer = 0.5
	if e.def.wild != null:
		Wildlife.hurt(self, e)
	apply_element(e, element)


## Puts an element's status on an enemy: electric stuns, ice freezes (and puts out fire),
## fire burns.
func apply_element(e: Actors.Enemy, element: String) -> void:
	var lasts := skills.more("lingering_magic")
	match element:
		"electric":
			e.stun = maxf(e.stun, _tuning.shock_time * lasts)
			e.element_timer = _tuning.shock_time * lasts
		"ice":
			# Ice puts out a fire.
			e.burn = 0.0
			e.stun = maxf(e.stun, _tuning.freeze_time * lasts)
			e.element_timer = _tuning.freeze_time * lasts
		"fire":
			_tick_damage(e, FIRE_DAMAGE, "fire")
			if e.burn <= 0.0:
				e.burn_tick = BURN_TICK
			e.burn = _tuning.burn_time * lasts
			e.element_timer = _tuning.burn_time * lasts
		_:
			return
	e.element = element


## Starts (or restarts) an enemy bleeding. The first drop of damage comes a tick later.
func apply_bleed(e: Actors.Enemy) -> void:
	if e.bleed <= 0.0:
		e.bleed_tick = BLEED_TICK
	e.bleed = _tuning.bleed_time


## A bleeding enemy takes [constant BLEED_DAMAGE] every [constant BLEED_TICK] seconds.
func _update_bleed(e: Actors.Enemy, dt: float) -> void:
	if e.bleed <= 0.0:
		return
	e.bleed -= dt
	e.bleed_tick -= dt
	if e.bleed_tick <= 0.001:
		e.bleed_tick += BLEED_TICK
		_tick_damage(e, BLEED_DAMAGE, "bleed")
		e.flash = 0.08
	if e.bleed <= 0.001:
		e.bleed = 0.0


## Damage from a status (fire, burn, bleed), logged.
func _tick_damage(e: Actors.Enemy, damage: int, why: String) -> void:
	var hp_before := e.hp
	e.hp -= damage
	log_event("%s %s -%d, hp %d->%d" % [why, e.tag(), damage, hp_before, maxi(e.hp, 0)])
	note("hit", e.def.id, damage)


## A burning enemy takes [constant FIRE_DAMAGE] every [constant BURN_TICK] seconds.
func _update_burn(e: Actors.Enemy, dt: float) -> void:
	if e.burn <= 0.0:
		return
	e.burn -= dt
	e.burn_tick -= dt
	# A small margin so a 3 s burn reliably ticks at 1, 2 and 3 s.
	if e.burn_tick <= 0.001:
		e.burn_tick += BURN_TICK
		_tick_damage(e, _more_damage(e, FIRE_DAMAGE, HeroStats.MAGIC), "burn")
		e.flash = 0.08
	if e.burn <= 0.001:
		e.burn = 0.0


func _impact(strength: float) -> void:
	hitstop = maxf(hitstop, _tuning.hitstop * strength)
	shake = maxf(shake, _tuning.screen_shake * strength)


## A dash attack hits each enemy it touches once, knocking it forward and aside.
func _dash_hits() -> void:
	var p := player
	var landed := false
	var move := weapon.dash_strike
	for e: Actors.Enemy in enemies:
		# A dash never damages clingers, even the ones it just tore loose.
		if p.dash_hits.has(e) or e.attached() or e.hopping():
			continue
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if d > p.radius + e.radius + DASH_HIT_PAD:
			continue
		p.dash_hits.append(e)
		var away := (to / d if d > 0.01 else p.dash_dir) + p.dash_dir
		var dir := away.normalized() if away.length() > 0.01 else p.dash_dir
		if weapon.unarmed:
			_punch_hit(e, dir, move.knockback * _melee_push(), "dash punch")
		else:
			var stood := e.hp > 0
			_hit(e, dir, move.damage, move.knockback * _melee_push(), "none", "dash")
			if stood and e.hp <= 0 and p.dash_cooldown > 0.0 and skills.knows("blade_rush"):
				# On to the next one.
				p.dash_cooldown = 0.0
				note("skill", "blade_rush")
				sound("charge")
				gains.append(Actors.Gain.new(p.x, p.y + 14.0, "RUSH!", Actors.Gain.Kind.CRIT))
		landed = true
	if woods.dash(self, move.damage) and not weapon.unarmed:
		landed = true
	if pots.dash(self):
		landed = true
	if landed:
		_impact(1.0)


## A wave freezes the game only on its first hit: enemies at different distances meet it on
## different frames, and a fresh hitstop for each made the game stutter.
func _update_waves(dt: float) -> void:
	var live: Array[Actors.Wave] = []
	var landed := false
	for w: Actors.Wave in waves:
		w.age += dt
		var r := w.radius()
		for e: Actors.Enemy in enemies:
			if w.hits.has(e) or e.aloft() or (e.attached() and not _tuning.aoe_hits_clingers):
				continue
			var to := Vector2(e.x - w.x, e.y - w.y)
			var d := to.length()
			if d - e.radius > r:
				continue
			w.hits.append(e)
			if w.element == Magic.WIND:
				Magic.blow(self, e, to / d if d > 0.01 else Vector2.RIGHT, w.knockback)
				continue
			if w.element == Magic.PULL:
				Magic.pull(self, e, -to)
				continue
			_hit(e, to / d if d > 0.01 else Vector2.RIGHT, w.damage, w.knockback, w.element, "wave", true, w.kind)
			if not w.impacted:
				w.impacted = true
				landed = true
		if w.element == Magic.WIND:
			Magic.blow_shots(self, w)
		if w.age < Actors.Wave.DURATION:
			live.append(w)
	waves = live
	if landed:
		_impact(1.5)


func _nearest_enemy(max_dist: float) -> Actors.Enemy:
	var best: Actors.Enemy = null
	var best_d := INF
	for e: Actors.Enemy in enemies:
		if not _targetable(e):
			continue
		var d := Vector2(e.x - player.x, e.y - player.y).length() - e.radius
		if d <= max_dist and _better_target(e, d, best, best_d):
			best_d = d
			best = e
	return best


## Enemies farther than this from the hero (px) wait where they are: on one big world map
## only the ones near you need to move (and the dungeon's don't stir while you're out).
## Neither do the ones on another floor.
const WAKE_DIST := 40.0 * GridPhysics.TILE


func awake(e: Actors.Enemy) -> bool:
	# Far away is the quick check, and most enemies are.
	if Vector2(e.x - player.x, e.y - player.y).length_squared() >= WAKE_DIST * WAKE_DIST:
		return false
	return map.floors.is_empty() or map.depth_at(floori(e.y / GridPhysics.TILE)) == hero_depth()


func _update_enemies(dt: float) -> void:
	enemies.append_array(spawned)
	spawned.clear()
	for e: Actors.Enemy in enemies:
		if not awake(e):
			e.vx = 0.0
			e.vy = 0.0
			continue
		e.flash -= dt
		e.element_timer -= dt
		e.guard_flash -= dt
		if e.held and not e.attached():
			e.vx = 0.0
			e.vy = 0.0
			continue
		_update_burn(e, dt)
		_update_bleed(e, dt)
		if e.attached():
			Clingers.stick(self, e, dt)
			continue
		if e.hopping():
			Clingers.hop(self, e, dt)
			continue
		if e.fusing():
			e.fuse = maxf(0.0, e.fuse - dt)
			e.stun = 0.0
			var slide := maxf(0.0, 1.0 - dt * 5.0)
			e.vx *= slide
			e.vy *= slide
		elif e.airborne():
			_leap_air(e, dt)
		elif e.stun > 0.0:
			e.stun -= dt
			var friction := maxf(0.0, 1.0 - dt * 8.0)
			e.vx *= friction
			e.vy *= friction
		elif e.pest >= 0 and mission.ox.pester(self, e, dt):
			pass
		elif e.def.wild != null:
			Wildlife.update(self, e, dt)
		elif e.def.leap != null and e.pinned <= 0.0 and _leap_ground(e, dt):
			pass
		elif e.def.cling != null and e.pinned <= 0.0 and Clingers.ground(self, e, dt):
			pass
		elif e.def.sits != null and _sit(e, dt):
			pass
		elif e.guarding and not _aggro(e):
			_return_home(e)
		elif _update_burst(e, dt) or _update_fist(e, dt):
			pass
		elif e.def.behavior == EnemyDef.Behavior.CHARGE:
			_charge(e, dt)
		elif e.def.behavior == EnemyDef.Behavior.CHASE:
			_chase(e, dt)
		else:
			_wander(e, dt, _move_speed(e))
		if e.def.shooter != null and e.stun <= 0.0 and not e.fusing() and not e.airborne() and (not e.guarding or _aggro(e)):
			_update_shooter(e, dt)
		if e.def.armor != null and e.stun <= 0.0 and not e.fusing():
			_turn_toward_player(e, dt)
		if e.pinned > -PIN_REST:
			e.pinned -= dt
		if e.pinned > 0.0 and not e.airborne():
			e.vx = 0.0
			e.vy = 0.0
		# Ground and hills change how far it walks, not its velocity (so knockback doesn't
		# shrink frame after frame); in the air nothing does.
		var step := Vector2(e.vx, e.vy) * dt
		if e.altitude > 0.0 or (e.airborne() and e.leap_clears):
			# Over everything.
			e.x += step.x
			e.y += step.y
			if e.airborne() and e.leap_time >= e.def.leap.air_time:
				_land(e)
			if absf(e.vx) > 1.0:
				e.facing_left = e.vx < 0.0
			continue
		if not e.airborne() and not e.attached():
			step = step * ground_speed(e.x, e.y, step) + slope_drift(e.x, e.y) * dt
		var r := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, step.x, step.y, false, e.state != Actors.Enemy.State.DASH and not e.airborne())
		e.x = r.x
		e.y = r.y
		if e.airborne() and e.leap_time >= e.def.leap.air_time:
			_land(e)
		if (r.hit_x or r.hit_y) and e.cling_state == Actors.Enemy.ClingState.FLY:
			Clingers.unstick(self, e)
		if r.hit_x or r.hit_y:
			if e.state == Actors.Enemy.State.DASH:
				e.state = Actors.Enemy.State.REST
				e.timer = REST_TIME
				e.vx = 0.0
				e.vy = 0.0
				if e.def.wild != null:
					Wildlife.ran_into(self, e)
			else:
				e.wander_timer = 0.0
				e.steer_time = 0.0
		if e.def.armor != null:
			if absf(e.face.x) > 0.1:
				e.facing_left = e.face.x < 0.0
		elif absf(e.vx) > 1.0:
			e.facing_left = e.vx < 0.0
	var alive: Array[Actors.Enemy] = []
	var bursting: Array[Actors.Enemy] = []
	var fallen_bosses: Array[int] = []
	for e: Actors.Enemy in enemies:
		if e.mood == Actors.Enemy.Mood.GONE:
			log_event("%s got away" % e.tag())
		elif e.hp > 0 or e.hopping():
			alive.append(e)
		elif e.attached():
			# Killed while stuck (burning, bleeding): it still jumps off, and dies on landing.
			Clingers.jump_off(self, e, e.cling_offset)
			alive.append(e)
		elif e.def.boss and _tuning.boss_death_ceremony:
			_boss_beaten(e)
			_start_boss_fall(e)
		elif e.def.boss:
			_boss_beaten(e)
			# A boss falls apart into a shower of chunks.
			_scatter_chunks(e, 24, 1.4)
			start_slow_motion()
			cue("zoom:%.2f" % _tuning.slow_motion_time)
			shake = maxf(shake, _tuning.screen_shake * 4.0)
			log_event("%s dies" % e.tag())
			drop_loot(e.def, Vector2(e.x, e.y))
			fallen_bosses.append(e.uid)
		elif e.def.explode != null:
			# Dying lights the fuse; it bursts once the fuse runs out.
			if not e.fusing():
				e.fuse = e.def.explode.fuse
				e.leap_state = Actors.Enemy.LeapState.READY
				sound("fuse")
				alive.append(e)
			elif e.fuse > 0.0:
				alive.append(e)
			else:
				bursting.append(e)
		else:
			deaths.append(Actors.Death.new(e.x, e.y, e.def, e.facing_left))
			sound("death")
			leveling.reward(self, e)
			ashore.fell(e)
			mission.ox.fell(self, e)
			fallen.add(self, e)
			log_event("%s dies" % e.tag())
			drop_loot(e.def, Vector2(e.x, e.y))
	enemies = alive
	for e: Actors.Enemy in bursting:
		_burst(e)
	for uid: int in fallen_bosses:
		_kill_minions(uid)


func _wander(e: Actors.Enemy, dt: float, speed: float) -> void:
	e.wander_timer -= dt
	if e.wander_timer <= 0.0:
		e.wander_timer = 1.0 + _rng.randf() * 1.5
		if _rng.randf() < 0.3:
			e.dir = Vector2.ZERO
		else:
			e.dir = Vector2.RIGHT.rotated(_rng.randf() * TAU)
	e.vx = e.dir.x * speed
	e.vy = e.dir.y * speed


## Wander until the player is close, telegraph with a windup, dash, then rest.
func _charge(e: Actors.Enemy, dt: float) -> void:
	e.timer -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	match e.state:
		Actors.Enemy.State.IDLE:
			_wander(e, dt, e.def.speed)
			if d - e.radius < CHARGE_TRIGGER:
				e.state = Actors.Enemy.State.WINDUP
				e.timer = WINDUP_TIME
		Actors.Enemy.State.WINDUP:
			e.vx = 0.0
			e.vy = 0.0
			if d > 0.01:
				e.dir = to / d
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.DASH
				e.timer = DASH_TIME
		Actors.Enemy.State.DASH:
			e.vx = e.dir.x * e.def.charge_speed
			e.vy = e.dir.y * e.def.charge_speed
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.REST
				e.timer = REST_TIME
		Actors.Enemy.State.REST:
			e.vx = 0.0
			e.vy = 0.0
			if e.timer <= 0.0:
				e.state = Actors.Enemy.State.IDLE


## Player vs enemy bumps. Momentum is traded by mass (see [Collisions]). Touching an enemy
## hurts and throws the player back (TUNE: "Touching enemies always hurts"; off = only above
## aggression speed). The shield turns that into a block: no damage, a small push for the
## player and a shove for the enemy. Clingers and fusing exploders never hurt by touch.
func _handle_contacts() -> void:
	var p := player
	# Whoever is on the bridge overhead can't touch them.
	if is_under_bridge():
		return
	for e: Actors.Enemy in enemies:
		if e.held or e.sitting() or e.airborne() or e.aloft() or Wildlife.is_hidden(e) or e.attached() or e.hopping() or e.cling_state == Actors.Enemy.ClingState.FLY:
			continue
		var delta := Vector2(p.x - e.x, p.y - e.y)
		var d := delta.length()
		var min_dist := p.radius + e.radius
		if d >= min_dist:
			continue
		# Clingers stick on any touch, unless just thrown off (stunned) or the hero is dashing.
		if e.def.cling != null and e.stun <= 0.0 and p.dash_timer <= 0.0 and not e.fusing():
			Clingers.attach(self, e)
			continue
		if d < 0.01:
			delta = Vector2.RIGHT
			d = 1.0
		var n := delta / d

		# How fast the enemy is driving into the player, before the bump changes anything.
		var enemy_approach := e.vx * n.x + e.vy * n.y
		var harmless := e.fusing() or e.def.cling != null or Wildlife.harmless(e)
		var attacking := not harmless and (_tuning.touch_always_hurts or enemy_approach > _tuning.aggression_speed)
		var blocked := shield_blocks(-n)
		var restitution := shield.bounce if blocked else _tuning.bump_restitution

		# A charging animal throws the hero harder. (The bump ends its charge.)
		var charging := Wildlife.is_charging(e)
		var push_back := maxf(_tuning.touch_knockback, e.def.wild.strike.knockback) if charging else _tuning.touch_knockback
		var p_v_before := Vector2(p.vx, p.vy)
		var impulse := Collisions.resolve(p, e, n, restitution)

		# Push apart so they don't overlap, the lighter one moving more.
		var shares := Collisions.separation_shares(p, e)
		var overlap := min_dist - d
		if shares.x > 0.0:
			var rp := GridPhysics.move(map, p.x, p.y, p.radius, p.radius, n.x * overlap * shares.x, n.y * overlap * shares.x)
			p.x = rp.x
			p.y = rp.y
		if shares.y > 0.0:
			var re := GridPhysics.move(map, e.x, e.y, e.radius, e.radius, -n.x * overlap * shares.y, -n.y * overlap * shares.y)
			e.x = re.x
			e.y = re.y

		if impulse > 0.0:
			_take_bump(e, impulse)
			var kick := (Vector2(p.vx, p.vy) - p_v_before).length()
			if kick > 40.0:
				p.stagger = maxf(p.stagger, _tuning.stagger_time)

		var hp_before := p.hp
		if attacking and p.dash_timer <= 0.0:
			if blocked:
				shield_hit(e.tag() + " bump")
				shake = maxf(shake, 1.0)
				_shove_off_shield(e, -n)
				_knock_player(n, push_back * SHIELD_BLOCK_PUSH)
			else:
				if _hurt_player(e.def.wild.strike.damage if charging else 1, e.tag() + " bump", e.def.attack):
					return
				_knock_player(n, push_back)
		if e.def.wild != null and p.dash_timer <= 0.0:
			Wildlife.touched(self, e, n, charging, p.hp < hp_before)


## Enemy vs enemy bumps: the same momentum trade as with the player, so a heavy charger
## bowls light enemies aside and a knocked-back enemy can knock into others. No damage.
func _handle_enemy_contacts() -> void:
	# Only the ones near the hero: other zones and floors hold many more, all standing still.
	var near: Array[Actors.Enemy] = []
	for e: Actors.Enemy in enemies:
		if awake(e):
			near.append(e)
	var count := near.size()
	for i: int in count:
		var a := near[i]
		if a.held or a.airborne() or a.altitude > 0.0 or a.attached() or a.hopping():
			continue
		for k: int in range(i + 1, count):
			var b := near[k]
			if b.held or b.airborne() or b.altitude > 0.0 or b.attached() or b.hopping():
				continue
			var delta := Vector2(a.x - b.x, a.y - b.y)
			var min_dist := a.radius + b.radius
			var d2 := delta.length_squared()
			if d2 >= min_dist * min_dist:
				continue
			var d := sqrt(d2)
			if d < 0.01:
				delta = Vector2.RIGHT
				d = 1.0
			var n := delta / d
			# A herd jostles without knocking each other over.
			var herd := a.def.wild != null and b.def.wild != null
			var impulse := 0.0 if herd else Collisions.resolve(a, b, n, _tuning.bump_restitution)
			var shares := Collisions.separation_shares(a, b)
			var overlap := min_dist - d
			if shares.x > 0.0:
				var ra := GridPhysics.move(map, a.x, a.y, a.radius, a.radius, n.x * overlap * shares.x, n.y * overlap * shares.x)
				a.x = ra.x
				a.y = ra.y
			if shares.y > 0.0:
				var rb := GridPhysics.move(map, b.x, b.y, b.radius, b.radius, -n.x * overlap * shares.y, -n.y * overlap * shares.y)
				b.x = rb.x
				b.y = rb.y
			if impulse > 0.0:
				_take_bump(a, impulse)
				_take_bump(b, impulse)


## A hard enough bump stuns an enemy so it keeps the momentum it was given instead of
## steering it away, and ends a charge.
func _take_bump(e: Actors.Enemy, impulse: float) -> void:
	if e.inv_mass > 0.0 and impulse * e.inv_mass > 15.0:
		e.stun = maxf(e.stun, 0.2)
		if e.state == Actors.Enemy.State.DASH:
			e.state = Actors.Enemy.State.REST
			e.timer = REST_TIME


## Zones that hold fewer than they should get new ones after a while, never where the hero sees them
## come. Killed ones aren't missing (see [Fallen]); with TUNE "Stay dead" off they are, and new ones
## come as close as [constant MIN_SPAWN_DIST].
func _handle_spawns(dt: float) -> void:
	fallen.update(self)
	var waiting: Array[float] = []
	var zones: Array[int] = []
	var ready: Array[int] = []
	for k: int in _pending_spawns.size():
		var left := _pending_spawns[k] - dt
		if left <= 0.0:
			ready.append(_pending_zones[k])
		else:
			waiting.append(left)
			zones.append(_pending_zones[k])
	_pending_spawns = waiting
	_pending_zones = zones
	# Each zone keeps its own enemy count.
	var alive := _count_enemies()
	for z: int in ready:
		if _missing(z, alive) > 0:
			var before := enemies.size()
			_spawn_enemy(z, Rect2i(), true)
			if enemies.size() > before:
				note("newcomer", enemies[before].def.id, Vector2(enemies[before].x - player.x, enemies[before].y - player.y).length() / GridPhysics.TILE)
			alive[z] = int(alive.get(z, 0)) + 1
	for z: int in map.zones():
		var deficit := _missing(z, alive) - _pending_zones.count(z)
		for _i: int in maxi(0, deficit):
			_pending_spawns.append(RESPAWN_DELAY)
			_pending_zones.append(z)


## Zone -> how many enemies are in it, or, as long as the dead stay dead, how many of those that
## live there: one that came up the stairs after the hero still has its place below.
func _count_enemies() -> Dictionary:
	var alive: Dictionary = {}
	var key: Variant = place_key()
	for e: Actors.Enemy in enemies:
		if _tuning.stay_dead:
			if not e.lives_in.is_empty() and is_same(e.lives_in[0], key):
				alive[e.lives_in[1]] = int(alive.get(e.lives_in[1], 0)) + 1
			continue
		var z := map.zone_at(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE))
		alive[z] = int(alive.get(z, 0)) + 1
	return alive


## Spawns one enemy on zone [param z]'s floor (-1: anywhere), outside [param known] cells.
## [param later]: the hero is there already, so it mustn't pop up in view.
func _spawn_enemy(z: int = -1, known: Rect2i = Rect2i(), later: bool = false) -> void:
	if _defs.is_empty():
		return
	var cells := map.floor_cells() if z < 0 else map.zone_floor(z)
	if cells.is_empty():
		return
	var level := _floor_of(z)
	# Animals live only where they like it, so the spot decides who it is.
	var wild := Habitat.is_wild(self, z)
	var def: EnemyDef = null if wild else _pick_def(level.tough if level != null else 0.0)
	var hidden := later and _tuning.stay_dead
	var least := Habitat.OUT_OF_VIEW if wild or hidden else MIN_SPAWN_DIST
	for _attempt: int in 12 if wild else 60:
		var idx: int = cells[_rng.randi_range(0, cells.size() - 1)]
		var quiet := false
		# The boss room is kept for the boss.
		if map.in_boss_room(idx % map.width, idx / map.width) or map.stairwell_at(idx % map.width, idx / map.width).has_area():
			continue
		if known.has_point(Vector2i(idx % map.width, idx / map.width)):
			continue
		# The road to the first neighbor is an easy walk.
		if _tuning.quiet_road and map.home != null and map.home.is_quiet(Vector2i(idx % map.width, idx / map.width) + map.origin):
			quiet = true
		quiet = quiet or Waypoints.is_quiet(map, Vector2i(idx % map.width, idx / map.width) + map.origin)
		# A town is no place for them, and those outside keep their distance.
		var here := Vector2i(idx % map.width, idx / map.width) + map.origin
		if map.towns.any(func(t: TownSite) -> bool: return t.is_inside(here)):
			continue
		if map.towns.any(func(t: TownSite) -> bool: return t.is_quiet(here)):
			quiet = true
		# The first beach is for who belongs there.
		if map.cove != null and map.cove.is_inside(Vector2i(idx % map.width, idx / map.width) + map.origin):
			continue
		if wild:
			def = Habitat.pick(self, Vector2i(idx % map.width, idx / map.width))
			if def == null or quiet and (def.wild == null or def.wild.temper == WildDef.Temper.FIERCE):
				continue
		var x := _cell_center(idx % map.width)
		var y := _cell_center(idx / map.width)
		if hidden and _tuning.field_of_view and in_sight(x, y):
			continue
		# A dungeon the hero comes to has its other inhabitants, but later on it stays as it is.
		if (hidden or place_key() == null) and fallen.cleared(Fallen.tile_of(self, x, y)):
			continue
		if Vector2(x - player.x, y - player.y).length() > least and not GridPhysics.overlaps(map, x, y, def.radius, def.radius):
			var e := Actors.Enemy.new(def, x, y)
			var first := enemies.size()
			enemies.append(e)
			if def.wild != null:
				Habitat.settle(self, e)
			if def.swarm != null and _rng.randf() < def.swarm.chance * _tuning.swarm_chance_factor:
				_spawn_swarm(def, Vector2(x, y), _rng.randi_range(def.swarm.min_count, def.swarm.max_count) - 1)
			# On open land everybody takes up a place (see [method _fill]), elsewhere a swarm only one.
			for k: int in range(first, enemies.size() if wild else first + 1):
				enemies[k].lives_in = [place_key(), z if z >= 0 else map.zone_at(idx % map.width, idx / map.width)]
			return


## A random enemy type by spawn weight. [param tough] above 0 favors the ones with more hit
## points (deeper floors).
func _pick_def(tough: float = 0.0) -> EnemyDef:
	var only := def_by_id(_tuning.spawn_only)
	if only != null:
		return only
	if tough > 0.0:
		var weights := PackedFloat32Array()
		for def: EnemyDef in _defs:
			weights.append(def.weight * pow(def.hp, tough))
		return _defs[_rng.rand_weighted(weights)]
	var total := 0
	for def: EnemyDef in _defs:
		total += def.weight
	var roll := _rng.randi_range(0, total - 1)
	for def: EnemyDef in _defs:
		roll -= def.weight
		if roll < 0:
			return def
	return _defs[_defs.size() - 1]


## Down in the water with a bridge overhead, or on the way there.
func is_under_bridge() -> bool:
	return ducking or swim.is_under_bridge(self)


## How high the hero is in a ledge hop (world px; 0 on the ground).
func hop_height() -> float:
	if ledge_hop < 0.0 or ducking:
		return 0.0
	return sin(PI * clampf(ledge_hop / LEDGE_HOP_TIME, 0.0, 1.0)) * LEDGE_HOP_HEIGHT


## Pushing against a small cliff from the high side (TUNE "Hop down small cliffs") jumps
## you down to the lower ground past it. You can never climb back up that way: only stairs
## go up, so the hop shows which side is high. Pushing against a gap one tile wide jumps you
## over it (TUNE "Hop over one-tile gaps").
func _check_ledge(dt: float, desired: Vector2, r: GridPhysics.MoveResult) -> void:
	var d := gap_landing(player.x, player.y, desired)
	var over_gap := d != Vector2.INF
	if not over_gap and _tuning.ledge_hop:
		d = ledge_drop(player.x, player.y, desired)
	if player.dash_timer > 0.0 or _hop_blocked() or (not r.hit_x and not r.hit_y) or d == Vector2.INF:
		_ledge_push = 0.0
		return
	_ledge_push += dt
	if _ledge_push < LEDGE_PUSH_TIME:
		return
	_ledge_push = 0.0
	var on := Vector2i(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	hop_to(d, "hopped over a gap" if over_gap else "hopped off a bridge" if map.is_deck(on.x, on.y) else "hopped down a ledge")


## Starts a hop to [param land] (world px): down a ledge, into the water or out of it.
## [param what] the hero did, for the event log.
func hop_to(land: Vector2, what: String = "hopped down a ledge") -> void:
	ledge_hop = 0.0
	ducking = false
	_hop_from = Vector2(player.x, player.y)
	_hop_to = land
	cancel_charge()
	log_event("hero " + what)
	note("hop", what)


## From wading to [param under] (world px) a bridge.
func duck_to(under: Vector2) -> void:
	hop_to(under, "ducked under a bridge")
	ducking = true


## Busy with something that rules out a hop (charging, staggered).
func _hop_blocked() -> bool:
	return player.holding or player.stagger > 0.0


## Where a hop from (x, y) steering [param desired] would land, or Vector2.INF if there is
## no small drop that way: up to [constant LEDGE_MAX_SPAN] cliff cells, then open ground one
## level below where you stand.
func ledge_drop(x: float, y: float, desired: Vector2) -> Vector2:
	if map.tiers.is_empty() or desired.length() < 1.0 or map.zone_at(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE)) != DungeonMap.ZONE_OUTDOORS:
		return Vector2.INF
	var d := Vector2i(signi(roundi(desired.x)), 0) if absf(desired.x) > absf(desired.y) else Vector2i(0, signi(roundi(desired.y)))
	var cell := Vector2i(floori(x / GridPhysics.TILE), floori(y / GridPhysics.TILE))
	var here: int = map.tiers[cell.y * map.width + cell.x]
	for k: int in range(1, LEDGE_MAX_SPAN + 2):
		var at := cell + d * k
		var g := map.ground_at(at.x, at.y)
		# Never over the outdoors' edge into another zone (through the mountain's foot into
		# the dungeon behind it).
		if g == null or map.zone_at(at.x, at.y) != DungeonMap.ZONE_OUTDOORS:
			return Vector2.INF
		if g.walkable:
			var drop := here - int(map.tiers[at.y * map.width + at.x])
			if k == 1 and map.is_deck(cell.x, cell.y) and map.has_rail(cell, at):
				# Off the side of a bridge, onto land or into a ford.
				if drop < 0 or drop > 1:
					return Vector2.INF
			# Small cliffs only: one level down.
			elif k == 1 or drop != 1 or map.is_exit(at.x, at.y) or map.has_rail(at - d, at):
				return Vector2.INF
			var land := Vector2(x, y)
			if d.x != 0:
				land.x = (at.x + 0.5) * GridPhysics.TILE
			else:
				land.y = (at.y + 0.5) * GridPhysics.TILE
			if GridPhysics.overlaps(map, land.x, land.y, player.radius, player.radius):
				return Vector2.INF
			return land
		# Only rock you can jump over (not water).
		if not g.blocks_shots:
			return Vector2.INF
	return Vector2.INF


## Where a hop from (x, y) steering [param desired] over a gap one tile wide would land, or
## Vector2.INF if there is none that way: deep water, or a cleft in the rock lower than where
## you stand, with open ground on your own level right behind it. Being level, it can always
## be hopped back, so it never traps anyone.
func gap_landing(x: float, y: float, desired: Vector2) -> Vector2:
	var t := float(GridPhysics.TILE)
	var cell := Vector2i(floori(x / t), floori(y / t))
	if not _tuning.gap_hop or map.tiers.is_empty() or desired.length() < 1.0 or map.is_solid(cell.x, cell.y):
		return Vector2.INF
	var d := Vector2i(signi(roundi(desired.x)), 0) if absf(desired.x) > absf(desired.y) else Vector2i(0, signi(roundi(desired.y)))
	var gap := cell + d
	var far := gap + d
	for c: Vector2i in [cell, gap, far]:
		if map.ground_at(c.x, c.y) == null or map.zone_at(c.x, c.y) != DungeonMap.ZONE_OUTDOORS:
			return Vector2.INF
	var here := int(map.tiers[cell.y * map.width + cell.x])
	var over := map.ground_at(gap.x, gap.y)
	# Rock as high as you is a wall, not a gap.
	if over.walkable or not (over.swim or int(map.tiers[gap.y * map.width + gap.x]) < here):
		return Vector2.INF
	# Nobody gets onto a bridge over its side.
	if map.has_rail(gap, far) or map.is_solid(far.x, far.y) or map.is_exit(far.x, far.y) or int(map.tiers[far.y * map.width + far.x]) != here:
		return Vector2.INF
	var middle := (Vector2(far) + Vector2(0.5, 0.5)) * t
	var straight := Vector2(middle.x, y) if d.x != 0 else Vector2(x, middle.y)
	return middle if GridPhysics.overlaps(map, straight.x, straight.y, player.radius, player.radius) else straight


func _update_ledge_hop(dt: float) -> void:
	var p := player
	ledge_hop += dt
	var t := clampf(ledge_hop / LEDGE_HOP_TIME, 0.0, 1.0)
	var at := _hop_from.lerp(_hop_to, t)
	p.x = at.x
	p.y = at.y
	p.vx = 0.0
	p.vy = 0.0
	p.invulnerable -= dt
	p.cooldown -= dt
	p.dash_cooldown -= dt
	if t >= 1.0:
		ledge_hop = -1.0
		swim.landed(self)
		ducking = false


## Walking speed multiplier at (x, y) going [param dir]: the ground type's speed (TUNE
## "Ground types change speed") times the hill (slower uphill, faster downhill).
func ground_speed(x: float, y: float, dir: Vector2) -> float:
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	var f := 1.0
	var g := map.ground_at(tx, ty)
	if g != null and _tuning.ground_speeds:
		f *= g.speed
	if _tuning.slope_speed > 0.0:
		f *= Terrain.slope_speed(dir, hill_slope(tx, ty), _tuning.slope_speed)
	return f


## Which way the ground rises at a cell (tiers per tile, x right, y up): only on bank
## pieces with TUNE "Hills: half-step pieces", else the smooth hills.
func hill_slope(tx: int, ty: int) -> Vector2:
	return map.bank_slope(tx, ty) if _tuning.hill_pieces else map.slope_at(tx, ty)


## Slippery ground (its "slide" attribute, e.g. mud) pulls bodies downhill by TUNE "Hills
## pull downhill"; most ground gives sure footing. World px/s.
func slope_drift(x: float, y: float) -> Vector2:
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	var g := map.ground_at(tx, ty)
	if g == null or g.slide <= 0.0 or _tuning.slope_pull <= 0.0:
		return Vector2.ZERO
	return -hill_slope(tx, ty) * _tuning.slope_pull * g.slide


func _cell_center(cell: int) -> float:
	return cell * GridPhysics.TILE + GridPhysics.TILE / 2.0



func def_by_id(id: String) -> EnemyDef:
	for def: EnemyDef in _defs:
		if def.id == id:
			return def
	return null


## Test spawner: puts an enemy a short way in front of the hero (or wherever there's room),
## held still for a moment so it doesn't strike at once. Null if there's no room.
func spawn_near_player(def: EnemyDef) -> Actors.Enemy:
	var p := player
	var ahead := p.aim if p.aim.length() > 0.01 else Vector2.RIGHT
	for dist: float in [48.0, 36.0, 64.0, 28.0]:
		for step: int in 8:
			# Straight ahead first, then fanning out to either side.
			var angle := floorf((step + 1) / 2.0) * (PI / 4.0) * (1.0 if step % 2 == 1 else -1.0)
			var spot := Vector2(p.x, p.y) + ahead.rotated(angle) * (dist + def.radius)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
			var e := Actors.Enemy.new(def, spot.x, spot.y)
			e.stun = 0.6
			e.face = (Vector2(p.x, p.y) - spot).normalized()
			enemies.append(e)
			# Animals too: their herd comes along.
			if def.wild != null:
				Habitat.settle(self, e)
			# Swarm types come as a group, so you can test the swarm.
			if def.swarm != null:
				_spawn_swarm(def, spot, def.swarm.max_count - 1)
			return e
	return null


func clear_enemies() -> void:
	enemies.clear()
	spawned.clear()
	chart.forget_living_bosses()
	_pending_spawns.clear()
	_pending_zones.clear()


## Hurts the player unless they are dashing or still invulnerable. True if that killed them
## (they come back, see [Respawn]).
## [param source] names the attacker in the event log. [param attack]: how strong it is
## against the hero's defense (INF: armor is no help).
func _hurt_player(damage: int, source: String = "hit", attack: float = INF) -> bool:
	var p := player
	# Nothing hurts the hero while a boss dies, or while they go under.
	if p.invulnerable > 0.0 or p.dash_timer > 0.0 or boss_fall != null or swim.drowning >= 0.0 or is_under_bridge():
		return false
	if magic.absorb(self, _kind_of(source)):
		p.invulnerable = INVULN_TIME
		return false
	damage -= _spared(damage, source, attack)
	if damage <= 0:
		p.invulnerable = INVULN_TIME
		return false
	var hp_before := p.hp
	p.hp -= damage
	log_event("%s hero -%d, hp %d->%d" % [source, damage, hp_before, maxi(p.hp, 0)])
	sound("hurt")
	note("hurt", _kind_of(source), damage)
	p.invulnerable = INVULN_TIME
	shake = maxf(shake, 3.0)
	if p.hp <= 0:
		log_event("hero dies, respawns")
		note("died", _kind_of(source))
		respawn.died(self)
		return true
	return false


## The hero's defense: nothing by themselves, and what they wear adds to it.
func defense() -> float:
	return gear.defense() * _tuning.armor_strength if gear != null else 0.0


## The share of the harm that [param defense_value] takes away from an attack [param attack] strong. An attack twice as strong
## as the defense goes right through, so stronger enemies need better armor (David, Dec 24).
static func softened(defense_value: float, attack: float) -> float:
	return clampf(ARMOR_EVEN + ARMOR_SLOPE * (defense_value / attack - 1.0), 0.0, ARMOR_MOST)


## How many hit points of [param damage] the hero's armor takes away. Fractions add up from hit to hit: at 25%,
## every fourth hit of 1 does nothing.
func _spared(damage: int, source: String, attack: float) -> int:
	var p := player
	p.spared += damage * softened(defense(), attack)
	var points := mini(floori(p.spared + 0.0001), damage)
	if points <= 0:
		return 0
	p.spared = maxf(0.0, p.spared - points)
	log_event("%s armor takes %d" % [source, points])
	note("spared", _kind_of(source), points)
	gains.append(Actors.Gain.new(p.x, p.y + 10.0, "ARMOR", Actors.Gain.Kind.ARROWS))
	sound("thud")
	return points


## "red_slime#12 bump" -> "red_slime bump": what did it, for counting.
static func _kind_of(source: String) -> String:
	var from := source.find("#")
	return source if from < 0 else source.left(from) + source.substr(from).trim_prefix("#").lstrip("0123456789")


## Throws the player away from [param from] (world point).
func _throw_player(from: Vector2, push: float) -> void:
	var p := player
	var away := Vector2(p.x, p.y) - from
	away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
	p.vx = away.x * push
	p.vy = away.y * push
	p.stagger = maxf(p.stagger, _tuning.stagger_time)


## Pushes the player along [param away] at no less than [param push] (keeps a faster bump).
func _knock_player(away: Vector2, push: float) -> void:
	if push <= 0.0:
		return
	var p := player
	var along := p.vx * away.x + p.vy * away.y
	if along < push:
		p.vx += away.x * (push - along)
		p.vy += away.y * (push - along)
	p.stagger = maxf(p.stagger, _tuning.stagger_time)


## An enemy that ran into the raised shield bounces off it, lighter ones further.
func _shove_off_shield(e: Actors.Enemy, away: Vector2) -> void:
	if e.def.immovable or _tuning.touch_knockback <= 0.0:
		return
	var push := _tuning.touch_knockback * (REFERENCE_MASS / e.def.mass)
	e.vx = away.x * push
	e.vy = away.y * push
	e.stun = maxf(e.stun, 0.2)
	if e.state == Actors.Enemy.State.DASH:
		e.state = Actors.Enemy.State.REST
		e.timer = REST_TIME


## Jumping enemies can't be hit in the air (unless tuned so).
func _hittable(e: Actors.Enemy) -> bool:
	return not e.sitting() and not e.hopping() and not e.aloft() and (not e.airborne() or _tuning.hit_jumpers_midair)


## True if armor takes a hit pushing the enemy along [param away] (the hit comes from the
## opposite way), because it lands inside the armored front.
func _armor_blocks(e: Actors.Enemy, away: Vector2) -> bool:
	return e.def.armor != null and not e.fusing() and Movement.in_arc(e.face, -away, e.def.armor.arc_degrees)


## A blocked hit: sparks and a shove, no damage and no element.
func _guard(e: Actors.Enemy, away: Vector2, knock: float) -> void:
	e.guard_flash = 0.15
	if not e.def.immovable:
		var push := _tuning.knockback * knock * ARMOR_PUSH * (REFERENCE_MASS / e.def.mass)
		e.vx = away.x * push
		e.vy = away.y * push
		e.stun = maxf(e.stun, 0.15)
	shake = maxf(shake, 1.0)


## A blow on an animal in its shell.
func _glance_off(e: Actors.Enemy, source: String) -> void:
	e.guard_flash = 0.15
	sound("clank")
	log_event("%s %s is in its shell" % [source, e.tag()])
	note("tucked", e.def.id)


func _turn_toward_player(e: Actors.Enemy, dt: float) -> void:
	var to := Vector2(player.x - e.x, player.y - e.y)
	if to.length() < 0.01:
		return
	var step := deg_to_rad(e.def.armor.turn_speed * _tuning.armor_turn_factor) * dt
	e.face = e.face.rotated(clampf(e.face.angle_to(to), -step, step)).normalized()


## Walks at the player once they're in sight, otherwise wanders.
func _chase(e: Actors.Enemy, dt: float) -> void:
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	var speed := _move_speed(e)
	# Bosses always know where you are.
	if (d > CHASE_SIGHT and not e.def.boss) or d < 0.01:
		_wander(e, dt, speed)
		return
	e.vx = to.x / d * speed
	e.vy = to.y / d * speed


## The leap on the ground: waits for its cooldown and for the player to come in range, then
## crouches and takes off at where the player stands. True while it controls the enemy.
func _leap_ground(e: Actors.Enemy, dt: float) -> bool:
	var lp := e.def.leap
	e.leap_cooldown -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	match e.leap_state:
		Actors.Enemy.LeapState.READY:
			if e.leap_cooldown > 0.0 or to.length() > lp.jump_range:
				return false
			e.leap_state = Actors.Enemy.LeapState.CROUCH
			e.leap_time = 0.0
		Actors.Enemy.LeapState.CROUCH:
			e.leap_time += dt
			if e.leap_time >= lp.windup:
				e.leap_state = Actors.Enemy.LeapState.AIR
				e.leap_time = 0.0
				sound("leap")
				e.leap_from = Vector2(e.x, e.y)
				# Locks onto where the player is now, so moving or dashing away dodges it.
				e.leap_to = e.leap_from + to.limit_length(lp.jump_range * 1.25)
				if e.def.wild != null:
					var spot := Wildlife.pounce_landing(self, e, e.leap_to)
					e.leap_clears = spot != Vector2.INF
					if e.leap_clears:
						e.leap_to = spot
	e.vx = 0.0
	e.vy = 0.0
	if to.length() > 0.01:
		e.dir = to.normalized()
		e.facing_left = to.x < 0.0
	return true


func _leap_air(e: Actors.Enemy, dt: float) -> void:
	e.leap_time += dt
	var v := (e.leap_to - e.leap_from) / e.def.leap.air_time
	e.vx = v.x
	e.vy = v.y


## Comes down: whoever is under it gets hurt and thrown, shield or not.
func _land(e: Actors.Enemy) -> void:
	var lp := e.def.leap
	e.leap_state = Actors.Enemy.LeapState.READY
	e.leap_cooldown = lp.cooldown
	sound("land")
	e.vx = 0.0
	e.vy = 0.0
	shake = maxf(shake, _tuning.screen_shake)
	# Its last step may have gone a hair past the spot it jumped for, into a wall.
	if GridPhysics.overlaps(map, e.x, e.y, e.radius, e.radius) and not GridPhysics.overlaps(map, e.leap_to.x, e.leap_to.y, e.radius, e.radius):
		e.x = e.leap_to.x
		e.y = e.leap_to.y
	var spot := Vector2(e.x, e.y)
	if (Vector2(player.x, player.y) - spot).length() > e.radius + player.radius + lp.land_radius:
		return
	if player.invulnerable <= 0.0 and player.dash_timer <= 0.0 and not _hurt_player(lp.damage, e.tag() + " landing", e.def.attack):
		_throw_player(spot, LANDING_PUSH)


## The fuse ran out: hurts the player (a raised shield stops it only if tuned so) and every
## other enemy in the blast, which can set off more of them.
func _burst(e: Actors.Enemy) -> void:
	var ex := e.def.explode
	var at := Vector2(e.x, e.y)
	blasts.append(Actors.Blast.new(at.x, at.y, ex.blast_radius))
	log_event("%s bursts" % e.tag())
	sound("boom")
	leveling.reward(self, e)
	fallen.add(self, e)
	drop_loot(e.def, at)
	shake = maxf(shake, _tuning.screen_shake * 2.5)
	hitstop = maxf(hitstop, _tuning.hitstop)
	var to_player := Vector2(player.x, player.y) - at
	if to_player.length() <= ex.blast_radius + player.radius:
		var blocked := _tuning.shield_blocks_explosions and shield_blocks(-to_player)
		if blocked:
			shield_hit(e.tag() + " blast")
			_throw_player(at, BLAST_PUSH * 0.5)
		elif player.invulnerable <= 0.0 and player.dash_timer <= 0.0:
			if not _hurt_player(ex.damage, e.tag() + " blast"):
				_throw_player(at, BLAST_PUSH)
	for other: Actors.Enemy in enemies:
		var to := Vector2(other.x, other.y) - at
		var d := to.length()
		if other == e or d > ex.blast_radius + other.radius:
			continue
		_hit(other, to / d if d > 0.01 else Vector2.RIGHT, ex.damage, 2.0, "none", e.tag() + " blast", false)



func boss_def() -> EnemyDef:
	for def: EnemyDef in _defs:
		if def.boss:
			return def
	return null


## Still fighting or still dying (the door stays shut until its death ceremony ends).
func boss_alive() -> bool:
	if boss_fall != null:
		return true
	# A boss stays in the list until the end of the frame it dies in.
	for e: Actors.Enemy in enemies:
		if e.def.boss:
			return true
	return false


## The boss waits in the upper part of the boss room, facing the door.
func _spawn_boss() -> void:
	var def := boss_def()
	if def == null or not map.has_boss_room():
		return
	if below != null and beaten.has(below.cell):
		var fell: Vector2 = beaten[below.cell][0]
		if def.corpse_path != "":
			corpses.append(Actors.Corpse.new(fell.x, fell.y, def, bool(beaten[below.cell][1])))
		chart.recall_beaten(Vector2i((fell / GridPhysics.TILE).floor()))
		return
	var room := map.boss_room
	var x := _cell_center(room.position.x + room.size.x / 2) - GridPhysics.TILE / 2.0
	var y := _cell_center(room.position.y + room.size.y * 2 / 3)
	var e := Actors.Enemy.new(def, x, y)
	e.face = Vector2(0, -1)
	e.guarding = true
	e.home = Vector2(x, y)
	enemies.append(e)


## Once you step into the boss room the door locks behind you (tuning), until the boss is
## beaten or you end up outside it again (respawning after a death, or a TUNE jump).
func _update_boss_door() -> void:
	if not map.has_boss_room():
		return
	var alive := boss_alive()
	var tx := floori(player.x / GridPhysics.TILE)
	var ty := floori(player.y / GridPhysics.TILE)
	if map.door_locked:
		if not alive or not _tuning.boss_door_locks or not map.in_boss_room(tx, ty):
			map.door_locked = false
		return
	if not alive or not _tuning.boss_door_locks:
		return
	# Fully inside: past the door row, so the closing door can't trap the hero in the wall.
	if map.in_boss_room(tx, floori((player.y - player.radius) / GridPhysics.TILE)) and map.in_boss_room(tx, ty):
		map.door_locked = true
		shake = maxf(shake, _tuning.screen_shake * 1.5)


## The first time the hero steps into a boss room with the boss alive, the view introduces
## the boss (letterbox and its name).
func _introduce_boss() -> void:
	if not map.has_boss_room() or _boss_introduced.has(map) or not boss_alive():
		return
	if not map.in_boss_room(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE)):
		return
	_boss_introduced.append(map)
	var def := boss_def()
	log_event("boss intro: " + def.id)
	note("boss met", def.id)
	cue("boss:" + def.id)


## A guarding enemy wakes up only while the player is in its area: a boss's room.
func _aggro(e: Actors.Enemy) -> bool:
	if e.def.boss and map.has_boss_room():
		return map.in_boss_room(floori(player.x / GridPhysics.TILE), floori(player.y / GridPhysics.TILE))
	return Vector2(player.x - e.home.x, player.y - e.home.y).length() < CHASE_SIGHT


## Sitting, getting up or sitting down again. False once it is on its feet.
func _sit(e: Actors.Enemy, dt: float) -> bool:
	if not e.sitting():
		return false
	e.vx = 0.0
	e.vy = 0.0
	if not e.woken:
		e.risen = maxf(0.0, e.risen - dt / e.def.sits.time)
		if Vector2(player.x - e.x, player.y - e.y).length() < e.def.sits.wakes and in_sight(e.x, e.y):
			_wake(e)
		return true
	e.risen = minf(1.0, e.risen + dt / e.def.sits.time)
	shake = maxf(shake, 1.0)
	if e.risen >= 1.0:
		sound("thud")
		shake = maxf(shake, 3.0)
	return true


func _wake(e: Actors.Enemy) -> void:
	if e.woken:
		return
	e.woken = true
	sound("rumble")
	note("rises", e.def.id)


## Walks back to its spot and waits there, facing the way the player would come in.
func _return_home(e: Actors.Enemy) -> void:
	var to := e.home - Vector2(e.x, e.y)
	e.fist_state = Actors.Enemy.FistState.READY
	e.shaking = 0.0
	if to.length() < 2.0:
		e.vx = 0.0
		e.vy = 0.0
		# Down again, until somebody comes.
		e.woken = false
		if e.def.sits != null:
			e.risen = minf(e.risen, 0.999)
		return
	var speed := _move_speed(e)
	e.vx = to.x / to.length() * speed
	e.vy = to.y / to.length() * speed


func _move_speed(e: Actors.Enemy) -> float:
	if e.shelled():
		return e.def.speed * e.def.shell.speed_factor
	return e.def.speed


## The shell takes the hit: it flashes and cracks, and breaks off once its hp runs out.
func _hit_shell(e: Actors.Enemy, damage: int) -> void:
	e.shell_hp -= damage
	e.flash = 0.1
	e.guard_flash = 0.12
	shake = maxf(shake, 1.0)
	if e.shell_hp > 0:
		return
	e.shell_hp = 0
	_scatter_chunks(e, 18, 1.0)
	e.fist_state = Actors.Enemy.FistState.READY
	e.stun = 0.8
	e.vx = 0.0
	e.vy = 0.0
	if e.def.burst != null:
		e.burst_cooldown = e.def.burst.every * 0.5
	shake = maxf(shake, _tuning.screen_shake * 3.0)
	hitstop = maxf(hitstop, _tuning.hitstop * 2.0)


func _scatter_chunks(e: Actors.Enemy, count: int, power: float) -> void:
	for i: int in count:
		var a := TAU * i / count + _rng.randf_range(-0.3, 0.3)
		var speed := _rng.randf_range(40.0, 120.0) * power
		var at := Vector2(e.x, e.y) + Vector2(cos(a), sin(a)) * e.radius * 0.6
		chunks.append(Actors.Chunk.new(at.x, at.y, Vector2(cos(a), sin(a)) * speed,
			_rng.randf_range(40.0, 110.0) * power, _rng.randi_range(2, 4)))


func _update_chunks(dt: float) -> void:
	var live: Array[Actors.Chunk] = []
	for c: Actors.Chunk in chunks:
		c.age += dt
		c.x += c.vx * dt
		c.y += c.vy * dt
		c.vz -= 400.0 * dt
		c.z = maxf(0.0, c.z + c.vz * dt)
		if c.z <= 0.0:
			# Rolls to a stop once it has landed.
			c.vx *= maxf(0.0, 1.0 - dt * 6.0)
			c.vy *= maxf(0.0, 1.0 - dt * 6.0)
		if c.age < Actors.Chunk.DURATION:
			live.append(c)
	chunks = live


## The fist: winds up while tracking the player, then punches out along that line. True
## while it holds the enemy still.
func _update_fist(e: Actors.Enemy, dt: float) -> bool:
	var f := e.def.fist
	if f == null or not e.in_phase(f.phase):
		e.fist_state = Actors.Enemy.FistState.READY
		return false
	var to := Vector2(player.x - e.x, player.y - e.y)
	match e.fist_state:
		Actors.Enemy.FistState.READY:
			e.fist_cooldown -= dt
			if e.fist_cooldown > 0.0 or to.length() - e.radius - player.radius > f.reach + f.size:
				return false
			e.fist_state = Actors.Enemy.FistState.WINDUP
			e.fist_time = 0.0
			e.fist_landed = false
			if to.length() > 0.01:
				e.fist_dir = to.normalized()
		Actors.Enemy.FistState.WINDUP:
			e.fist_time += dt
			if to.length() > 0.01:
				e.fist_dir = to.normalized()
			if e.fist_time >= f.windup:
				e.fist_state = Actors.Enemy.FistState.SWING
				e.fist_time = 0.0
		Actors.Enemy.FistState.SWING:
			e.fist_time += dt
			if not e.fist_landed:
				var fp := e.fist_pos()
				if (Vector2(player.x, player.y) - fp).length() <= f.size * 0.5 + player.radius + 1.0:
					e.fist_landed = true
					_fist_hits_player(e)
			if e.fist_time >= f.swing_time:
				e.fist_state = Actors.Enemy.FistState.READY
				e.fist_cooldown = f.cooldown
	e.vx = 0.0
	e.vy = 0.0
	if absf(e.fist_dir.x) > 0.1:
		e.facing_left = e.fist_dir.x < 0.0
	return true


func _fist_hits_player(e: Actors.Enemy) -> void:
	var f := e.def.fist
	var from := Vector2(e.x - player.x, e.y - player.y)
	shake = maxf(shake, _tuning.screen_shake * 1.5)
	if _tuning.shield_blocks_fist and shield_blocks(from):
		shield_hit(e.tag() + " fist")
		_throw_player(Vector2(e.x, e.y), f.knockback * 0.6)
		return
	if player.invulnerable > 0.0 or player.dash_timer > 0.0:
		return
	if not _hurt_player(f.damage, e.tag() + " fist", e.def.attack):
		_throw_player(Vector2(e.x, e.y), f.knockback)


func _update_shooter(e: Actors.Enemy, dt: float) -> void:
	var sh := e.def.shooter
	if not e.in_phase(sh.phase) or e.shaking > 0.0 or e.fist_state != Actors.Enemy.FistState.READY:
		return
	e.shot_cooldown -= dt
	var to := Vector2(player.x - e.x, player.y - e.y)
	var d := to.length()
	if e.shot_cooldown > 0.0 or d > sh.shot_range or d < 0.01:
		return
	var dir := to / d
	var shot := Actors.Shot.new(e.x + dir.x * e.radius, e.y + dir.y * e.radius, dir, sh.speed, sh.shot_range * 1.3)
	shot.attack = e.def.attack
	shot.damage = sh.damage
	shot.source = e.tag() + " ball"
	shot.size = sh.size
	shots.append(shot)
	e.shot_cooldown = sh.cooldown


## Moves shots in small steps. The shield stops one coming from in front.
func _update_shots(dt: float) -> void:
	var live: Array[Actors.Shot] = []
	for b: Actors.Shot in shots:
		b.age += dt
		var travel := minf(b.speed * dt, b.range_left)
		while travel > 0.0 and not b.done:
			var step := minf(ARROW_STEP, travel)
			travel -= step
			b.range_left -= step
			b.x += b.dir.x * step
			b.y += b.dir.y * step
			if not b.harmless and map.blocks_flight(floori(b.x / GridPhysics.TILE), floori(b.y / GridPhysics.TILE)):
				b.done = true
				break
			if not b.harmless and _tuning.trees_stop_shots and map.tree_stops(b.x, b.y):
				if map.branches_at(floori(b.x / GridPhysics.TILE), floori(b.y / GridPhysics.TILE)):
					woods.shrug_off(self, Vector2i(floori(b.x / GridPhysics.TILE), floori(b.y / GridPhysics.TILE)), "shot")
				else:
					note("tree", "shot")
				b.done = true
				break
			if Vector2(player.x - b.x, player.y - b.y).length() <= b.size + player.radius:
				b.done = true
				if b.harmless:
					mission.caught(self, shield_blocks(-b.dir))
				if shield_blocks(-b.dir):
					shield_hit(b.source)
				elif b.harmless:
					sound("thud")
				elif player.invulnerable <= 0.0 and player.dash_timer <= 0.0:
					_hurt_player(b.damage, b.source, b.attack)
			if b.range_left <= 0.0:
				b.done = true
		if not b.done:
			live.append(b)
	shots = live


## Every so often it stops, shakes (the tell), then bursts out a handful of minions. True
## while it is shaking.
func _update_burst(e: Actors.Enemy, dt: float) -> bool:
	var b := e.def.burst
	if b == null or not e.in_phase(b.phase):
		return false
	if e.shaking > 0.0:
		e.shaking -= dt
		e.vx = 0.0
		e.vy = 0.0
		if e.shaking <= 0.0:
			_burst_minions(e)
		return true
	e.burst_cooldown -= dt
	if e.burst_cooldown > 0.0 or e.fist_state != Actors.Enemy.FistState.READY:
		return false
	if minion_count(e) >= _minion_cap(e):
		# Full house: check again in a moment instead of bursting out nothing.
		e.burst_cooldown = minf(b.every, 1.0)
		return false
	e.shaking = b.shake
	e.burst_cooldown = b.every
	return true


func _burst_minions(e: Actors.Enemy) -> void:
	var b := e.def.burst
	var count := mini(_rng.randi_range(b.min_count, b.max_count), _minion_cap(e) - minion_count(e))
	if count <= 0:
		return
	var start := _rng.randf() * TAU
	for i: int in count:
		var def := def_by_id(b.minions[_rng.randi_range(0, b.minions.size() - 1)])
		if def == null:
			continue
		var dir := Vector2.RIGHT.rotated(start + TAU * i / count)
		var spot := Vector2(e.x, e.y) + dir * (e.radius + def.radius + 1.0)
		if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
			spot = Vector2(e.x, e.y) + dir * (e.radius * 0.5)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
		var m := Actors.Enemy.new(def, spot.x, spot.y)
		m.vx = dir.x * MINION_LAUNCH
		m.vy = dir.y * MINION_LAUNCH
		m.stun = 0.35
		m.summoner = e.uid
		enemies.append(m)
	shake = maxf(shake, _tuning.screen_shake * 2.0)


## How many minions [param e] burst out are still around.
func minion_count(e: Actors.Enemy) -> int:
	var n := 0
	for m: Actors.Enemy in enemies:
		if m.summoner == e.uid:
			n += 1
	return n


## A boss keeps at most this many minions alive (TUNE); other enemies have no cap.
func _minion_cap(e: Actors.Enemy) -> int:
	return _tuning.boss_max_minions if e.def.boss else 1000


## A boss fell. The one a dungeon is built around stays beaten (test ones from TUNE don't count).
func _boss_beaten(e: Actors.Enemy) -> void:
	chart.boss_beaten(e)
	mission.rescue.beaten(self, e)
	leveling.reward(self, e)
	if below != null and e.guarding:
		beaten[below.cell] = [Vector2(e.x, e.y), e.facing_left]
		save_wanted = true


## The boss died: the room freezes and its death ceremony starts (see [Actors.BossFall]).
func _start_boss_fall(e: Actors.Enemy) -> void:
	boss_fall = Actors.BossFall.new(e, _tuning.boss_death_time)
	start_slow_motion()
	cue("zoom:%.2f" % _tuning.slow_motion_time)
	sound("bossFall")
	log_event("%s falls" % e.tag())
	shots.clear()
	hitstop = maxf(hitstop, 0.25)
	shake = maxf(shake, _tuning.screen_shake * 4.0)
	var d := boss_fall.duration
	for other: Actors.Enemy in enemies:
		if other == e:
			continue
		if other.summoner == e.uid:
			other.held = true
			# They collapse one after another while it melts.
			other.collapse_at = _rng.randf_range(0.4, 0.85) * d
		elif map.in_boss_room(floori(other.x / GridPhysics.TILE), floori(other.y / GridPhysics.TILE)):
			other.held = true


## Explosions ripple across the dying boss, faster and faster, then it melts while its
## minions collapse. At the end it leaves its corpse and the room comes back to life.
func _update_boss_fall(dt: float) -> void:
	var bf := boss_fall
	if bf == null:
		return
	bf.age += dt
	bf.flash -= dt
	var t := bf.progress()
	if t < Actors.BossFall.POPS_UNTIL:
		bf.next_pop -= dt
		if bf.next_pop <= 0.0:
			bf.next_pop = lerpf(0.28, 0.07, t / Actors.BossFall.POPS_UNTIL) * bf.duration / 3.5
			# A second one at once as the ripple builds up.
			for _k: int in 1 + int(t > 0.25) + int(t > 0.45):
				_boss_pop(bf)
	var collapsing: Array[Actors.Enemy] = []
	for m: Actors.Enemy in enemies:
		if m.collapse_at >= 0.0 and (bf.age >= m.collapse_at or t >= 1.0):
			collapsing.append(m)
	for m: Actors.Enemy in collapsing:
		_collapse(m)
	if t < 1.0:
		return
	if bf.def.corpse_path != "":
		corpses.append(Actors.Corpse.new(bf.x, bf.y, bf.def, bf.facing_left))
	drop_loot(bf.def, Vector2(bf.x, bf.y))
	for m: Actors.Enemy in enemies:
		m.held = false
	log_event("%s collapses" % bf.tag)
	shake = maxf(shake, _tuning.screen_shake * 2.0)
	boss_fall = null


## One explosion somewhere on the dying boss's body (only for show: it hurts nobody).
func _boss_pop(bf: Actors.BossFall) -> void:
	var r := bf.def.radius
	var at := Vector2(bf.x + _rng.randf_range(-r, r) * 0.85, bf.y + _rng.randf_range(-r * 0.8, r * 0.5))
	var pop := Actors.Blast.new(at.x, at.y, _rng.randf_range(r * 0.3, r * 0.55))
	pop.light = 0.35
	sound("pop")
	blasts.append(pop)
	bf.flash = 0.04
	shake = maxf(shake, _tuning.screen_shake * 2.0)


## A minion of a dead boss dies on the spot with the usual death effect.
func _collapse(m: Actors.Enemy) -> void:
	enemies.erase(m)
	deaths.append(Actors.Death.new(m.x, m.y, m.def, m.facing_left))
	log_event("%s collapses" % m.tag())


## Without the ceremony a dead boss's minions still die with it.
func _kill_minions(uid: int) -> void:
	var minions: Array[Actors.Enemy] = []
	for m: Actors.Enemy in enemies:
		if m.summoner == uid:
			minions.append(m)
	for m: Actors.Enemy in minions:
		_collapse(m)


## The stairs carried the hero to another floor: the same spot, [param by] away on the map.
func carry_hero(by: Vector2) -> void:
	player.x += by.x
	player.y += by.y
	camera += by
	carried += by


## Moves everything on one copy of the stairs [param s] by [param by], to the copy the
## hero is on. Enemies halfway out of the stairs stay on their floor.
func carry_things(s: Stairwell, from_lower: bool, by: Vector2) -> void:
	for e: Actors.Enemy in enemies:
		if s.inside(from_lower, e.radius).has_point(Vector2(e.x, e.y)):
			e.x += by.x
			e.y += by.y
			e.leap_from += by
			e.leap_to += by
	var area := s.inside(from_lower)
	for list: Array in [slashes, waves, arrows, shots, blasts, chunks, claws, deaths, pickups, gains]:
		for thing: Object in list:
			var at := Vector2(thing.get("x"), thing.get("y"))
			if area.has_point(at):
				thing.set("x", at.x + by.x)
				thing.set("y", at.y + by.y)


## Puts the hero by the next stairs down from their floor (dev shortcut); from the deepest
## floor, back by the first ones.
func go_to_stairs() -> void:
	if map.stairs.is_empty():
		return
	var to := map.stairs[0]
	for s: Stairwell in map.stairs:
		if s.depth == hero_depth() and hero_zone() != DungeonMap.ZONE_OUTDOORS:
			to = s
			break
	var at := to.outside(below != null and to.site != null)
	player.x = at.x
	player.y = at.y
	player.vx = 0.0
	player.vy = 0.0
	player.aim = Vector2(0, -1)
	camera = at


## Puts the hero in the corridor just outside the boss room's door (dev shortcut).
func go_to_boss_door() -> void:
	if not map.has_boss_room() or map.door_cells.is_empty():
		return
	var door: int = map.door_cells[map.door_cells.size() - 1]
	player.x = float((door % map.width) * GridPhysics.TILE)
	player.y = _cell_center(door / map.width - 2)
	player.vx = 0.0
	player.vy = 0.0
	player.aim = Vector2(0, 1)
	camera = Vector2(player.x, player.y)



## Targets for auto-aim: not mid-jump (unless tuned) and not stuck on the hero.
func _targetable(e: Actors.Enemy) -> bool:
	return _hittable(e) and not e.attached() and not Wildlife.is_hidden(e)


## Auto-aim: is [param e] at [param d] a better target than [param best] at [param best_d]?
## The nearest one, but whoever means no harm (a deer) only when nobody else is in reach.
func _better_target(e: Actors.Enemy, d: float, best: Actors.Enemy, best_d: float) -> bool:
	if best == null or Wildlife.harmless(e) == Wildlife.harmless(best):
		return d < best_d
	return not Wildlife.harmless(e)


## Packs [param count] more of a swarm around [param at], each on open floor.
func _spawn_swarm(def: EnemyDef, at: Vector2, count: int) -> void:
	for _i: int in count:
		for _attempt: int in 8:
			var spot := at + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(def.radius * 2.0, 28.0)
			if GridPhysics.overlaps(map, spot.x, spot.y, def.radius, def.radius):
				continue
			var m := Actors.Enemy.new(def, spot.x, spot.y)
			m.stun = 0.3
			enemies.append(m)
			break


# ------------------------------------------------------------------ drops

## What the hero has and has room for, as [Loot] sees it.
func loot_need() -> Loot.Need:
	var bow := gear == null or gear.has_bow()
	return Loot.Need.new(player.hp, player.max_hp, arrows_left, quiver_size() if bow else 0, magic.mana, magic.most_mana if uses_mana() else 0.0)


## Whether the hero fights with a staff or a wand, in hand or a swap away, and its spells cost mana.
func uses_mana() -> bool:
	return tuning().magic_mana and (weapon.magic or gear != null and gear.magic_weapon() != null)


## Rolls what a beaten enemy drops and pops it out of the body at [param at] (see [Drops]).
func drop_loot(def: EnemyDef, at: Vector2) -> void:
	Drops.drop(self, def, at)


## Fills the quiver (gear screen and respawn).
func refill_quiver() -> void:
	arrows_left = quiver_size()


# ------------------------------------------------------------------ fists

## Nothing in hand: a short jab at whatever is in reach in front, clingers included. It can't
## charge (Fists have no charge levels).
func _punch() -> void:
	var p := player
	var dir := _attack_dir()
	var reach := _tuning.attack_range * weapon.reach
	slashes.append(Actors.Slash.new(p.x, p.y, dir, PUNCH_ARC, reach))
	sound("swing")
	var landed := false
	for e: Actors.Enemy in enemies:
		var to := Vector2(e.x - p.x, e.y - p.y)
		var d := to.length()
		if not e.attached():
			if d > reach + e.radius or (d > 4.0 and not Movement.in_arc(dir, to, PUNCH_ARC)):
				continue
		_punch_hit(e, to / d if d > 0.01 else dir, weapon.swing.knockback * _melee_push(), "punch")
		landed = true
	woods.strike(self, dir, PUNCH_ARC, reach, 0)
	if pots.strike(self, dir, PUNCH_ARC, reach):
		landed = true
	if mission.ice_swung(self, dir, PUNCH_ARC, reach):
		landed = true
	if landed:
		_impact(0.5)


## [param base] damage by the hero on [param e] with their points in [param kind]: harder, and now and then a
## critical hit. Fractions add up on each enemy ([member Actors.Enemy.chip]).
func _hero_damage(e: Actors.Enemy, base: float, kind: String) -> int:
	var chance := stats.crit_chance(_tuning)
	if base > 0.0 and chance > 0.0 and _rng.randf() < chance:
		base *= _tuning.crit_damage
		gains.append(Actors.Gain.new(e.x, e.y + e.radius, "CRIT!", Actors.Gain.Kind.CRIT))
		sound("crit")
		log_event("critical hit on %s" % e.tag())
	return _more_damage(e, base, kind)


## [param base] damage with the points in [param kind], in whole hit points; the rest waits for the next one.
func _more_damage(e: Actors.Enemy, base: float, kind: String) -> int:
	e.chip += base * stats.power(kind, _tuning)
	var damage := floori(e.chip + 0.0001)
	e.chip -= damage
	return damage


## A punch does only TUNE "Punch damage" (a fraction of a hit). Fractions add up on each
## enemy, so every few punches take off a whole hit point.
func _punch_hit(e: Actors.Enemy, away: Vector2, knock: float, source: String) -> void:
	if e.def.fist_proof:
		e.guard_flash = 0.15
		sound("clank")
		log_event("%s %s does nothing" % [source, e.tag()])
		note("armor", e.def.id)
		return
	if Wildlife.is_guarded(e):
		_glance_off(e, source)
		return
	var damage := _hero_damage(e, _tuning.punch_damage, HeroStats.MELEE) if _hittable(e) else 0
	if damage > 0:
		_hit(e, away, damage, knock, "none", source, false)
		return
	if not _hittable(e) or e.attached():
		return
	if e.def.wild != null:
		Wildlife.hurt(self, e, true)
	# Too weak to hurt yet: it still flinches.
	e.flash = 0.06
	log_event("%s %s (%d%% of a hit)" % [source, e.tag(), roundi(e.chip * 100.0)])
	if not e.def.immovable:
		var push := _tuning.knockback * knock * 0.5 * (REFERENCE_MASS / e.def.mass)
		e.vx = away.x * push
		e.vy = away.y * push
