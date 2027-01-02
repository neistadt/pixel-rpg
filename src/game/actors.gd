class_name Actors
extends RefCounted
## The things that live in the world. Plain data; the rules are in [GameWorld].


class Player:
	extends Body
	const MAX_HP := 5
	var hp: int = MAX_HP
	## With the points put into health (see [HeroStats]).
	var max_hp: int = MAX_HP
	## Harm that armor took away and that hasn't added up to a whole hit point yet.
	var spared: float = 0.0
	var invulnerable: float = 0.0
	var facing_left: bool = false
	## Direction the player is steering; attacks (without auto-aim) and the shield use it.
	var aim: Vector2 = Vector2.RIGHT
	var cooldown: float = 0.0
	var moving: bool = false
	## Reduced control after being knocked back.
	var stagger: float = 0.0
	## Shield glints after a block.
	var shield_flash: float = 0.0
	## The attack button is held down: the attack charges up until it is released.
	var holding: bool = false
	var charge_time: float = 0.0
	## Seconds left in the current dash, and its direction.
	var dash_timer: float = 0.0
	var dash_dir: Vector2 = Vector2.RIGHT
	var dash_cooldown: float = 0.0
	## A dash attack hits what it passes through (each enemy once).
	var dash_strike: bool = false
	var dash_hits: Array[Actors.Enemy] = []
	## Character stat: how much grip a dash tears off each clinger (never damage). Leveling
	## will raise it later.
	var dash_power: int = 1

	func _init(px: float, py: float) -> void:
		x = px
		y = py
		inv_mass = 1.0 / 3.0
		radius = 5.0


class Enemy:
	extends Body
	enum State { IDLE, WINDUP, DASH, REST }
	enum LeapState { READY, CROUCH, AIR }
	enum FistState { READY, WINDUP, SWING }
	enum ClingState { READY, AIM, FLY, ATTACHED, HOP }
	## What an animal is up to (see [Wildlife]). GONE = got away: it is taken off the map.
	enum Mood { CALM, HIDDEN, WARN, FLEE, ANGRY, GONE, TUCKED }
	var def: EnemyDef
	var hp: int = 1
	## Punch damage that hasn't added up to a whole hit point yet.
	var chip: float = 0.0
	## Seconds it is still nailed to the ground; below zero: since it got loose (see [method GameWorld.pin]).
	var pinned: float = -10.0
	## It died of its own sting (a bee): the hero didn't beat it.
	var stung_out: bool = false
	var flash: float = 0.0
	## While stunned the AI stops steering and the enemy slides on its momentum.
	var stun: float = 0.0
	var timer: float = 0.0
	var wander_timer: float = 0.0
	var state: State = State.IDLE
	var dir: Vector2 = Vector2.ZERO
	var facing_left: bool = false
	## The last element that hit it (see [WeaponDef]) and how long its look lasts.
	var element: String = "none"
	var element_timer: float = 0.0
	## Where it faces (world, y up). Armor covers the front.
	var face: Vector2 = Vector2(0, -1)
	## Sparks off the armor after a blocked hit.
	var guard_flash: float = 0.0
	## Leap trait: crouching, then flying from [member leap_from] to [member leap_to].
	var leap_state: LeapState = LeapState.READY
	var leap_time: float = 0.0
	var leap_cooldown: float = 0.0
	var leap_from: Vector2 = Vector2.ZERO
	var leap_to: Vector2 = Vector2.ZERO
	## Explode trait: seconds left before it bursts; below 0 while it is still alive.
	var fuse: float = -1.0
	## Cling trait: tensing, flying along [member cling_dir], or stuck on the player at
	## [member cling_offset] from their center.
	var cling_state: ClingState = ClingState.READY
	var cling_time: float = 0.0
	var cling_cooldown: float = 0.0
	var cling_dir: Vector2 = Vector2.RIGHT
	var cling_offset: Vector2 = Vector2.ZERO
	## Where it is around the hero (radians; 0 = right, PI/2 = behind), how fast and which way
	## it crawls, and how high up the hero's body it hangs.
	var cling_angle: float = 0.0
	var cling_spin: float = 1.0
	var cling_height: float = 0.0
	## Grip left while stuck: hits and dashes wear it down before any damage gets through.
	## Refilled on every new stick.
	var grip: int = 0
	## Jumping off the hero once its grip is gone: seconds into the hop and how high it is.
	var hop_time: float = 0.0
	var hop_height: float = 0.0
	## Sits trait: the hero woke it, and how far it has risen (0 = sitting, 1 = up).
	var woken: bool = false
	var risen: float = 0.0
	## Guards its spot: stays at [member home] until the player comes into its area (a boss:
	## its room), and goes back once they leave.
	var guarding: bool = false
	var home: Vector2 = Vector2.ZERO
	## Waits on the first beach: its number there ([member Cove.foes]), else -1.
	var post: int = -1
	## Torments the carter's ox ([StrayOx]): its number there, else -1.
	var pest: int = -1
	## Shell trait: hp left in the shell (0 once it has broken off).
	var shell_hp: int = 0
	## Fist trait: pulling back, then punching out along [member fist_dir].
	var fist_state: FistState = FistState.READY
	var fist_time: float = 0.0
	var fist_cooldown: float = 0.0
	var fist_dir: Vector2 = Vector2.RIGHT
	var fist_landed: bool = false
	## Shooter trait: seconds until it can shoot again.
	var shot_cooldown: float = 0.0
	## Burst trait: seconds until the next burst, and seconds left shaking before it.
	var burst_cooldown: float = 0.0
	var shaking: float = 0.0
	## Seconds of burning left (fire), and until its next tick of damage.
	var burn: float = 0.0
	var burn_tick: float = 0.0
	## Seconds of bleeding left (piercing arrows), and until its next tick of damage.
	var bleed: float = 0.0
	var bleed_tick: float = 0.0
	## The [member uid] of the enemy that burst it out (burst trait), 0 if none.
	var summoner: int = 0
	## The place and zone it is one of the inhabitants of: [[method GameWorld.place_key], zone]. Empty
	## for bosses and whoever is let out by somebody or put there for a reason.
	var lives_in: Array = []
	## Frozen in place while a boss dies (see [GameWorld.boss_fall]): it neither moves nor
	## hurts. A boss's minions also collapse at [member collapse_at] seconds into its death.
	var held: bool = false
	var collapse_at: float = -1.0
	## Animals (see [Wildlife]): their mood and how long they have been in it.
	var mood: Mood = Mood.CALM
	var mood_time: float = 0.0
	## Seconds until it is out of the sand it was buried in (INF: nothing has called it).
	var emerge: float = INF
	## Seconds the hero has been too close while it warned them, where it stood when its mood last
	## changed, and how long it won't be calmed after a hit.
	var roused: float = 0.0
	var stood: Vector2 = Vector2.ZERO
	var provoked: float = 0.0
	## Head down between strolls.
	var grazing: bool = false
	## The [member uid] of the leader of its herd or pack (0 = alone), and how many they were.
	var pack: int = 0
	var pack_size: int = 1
	## The water or tall grass it runs for (Vector2.INF = just away).
	var refuge: Vector2 = Vector2.INF
	## Height above the ground (px) of one that flies.
	var altitude: float = 0.0
	## Seconds until it picks its way again, and which way round it goes (1 or -1).
	var steer_time: float = 0.0
	var spin: float = 1.0
	## Seconds until it may attack again, how many times it has, and how fast it is at it.
	var strike_cooldown: float = 0.0
	var strikes: int = 0
	var dash_speed: float = 0.0
	## Seconds until it is heard again (far below 0 = not decided yet).
	var call_in: float = -1000.0
	## Has let out what lived in it.
	var spilled: bool = false
	## Px walked, for drawing its legs.
	var stride: float = 0.0
	## A pounce clears whatever is below it.
	var leap_clears: bool = false
	## Serial number for the event log (see [method tag]); [GameWorld] restarts the count.
	var uid: int = 0
	static var next_uid: int = 1

	func _init(enemy_def: EnemyDef, px: float, py: float) -> void:
		def = enemy_def
		uid = next_uid
		next_uid += 1
		x = px
		y = py
		hp = enemy_def.hp
		inv_mass = enemy_def.inv_mass()
		radius = enemy_def.radius
		home = Vector2(px, py)
		if enemy_def.wild != null:
			spin = 1.0 if uid % 2 == 0 else -1.0
			altitude = enemy_def.wild.flies if not enemy_def.wild.perches else 0.0
		if enemy_def.shell != null:
			shell_hp = enemy_def.shell.hp
		if enemy_def.burst != null:
			burst_cooldown = enemy_def.burst.every

	## In the air: nothing touches it and (unless tuned otherwise) nothing hits it.
	func airborne() -> bool:
		return leap_state == LeapState.AIR

	## Not on its feet yet: a statue.
	func sitting() -> bool:
		return def.sits != null and risen < 1.0

	## Flying too high to touch.
	func aloft() -> bool:
		return altitude > Wildlife.OUT_OF_REACH

	## Clinging on the far side of the hero, so drawn behind them.
	func behind_player() -> bool:
		return attached() and sin(cling_angle) > 0.0

	## Stuck on the player (cling trait).
	## Names this enemy in the event log, e.g. "pip#7".
	func tag() -> String:
		return "%s#%d" % [def.id, uid]

	func attached() -> bool:
		return cling_state == ClingState.ATTACHED

	## Jumping off the hero (grip gone). Nothing touches or hits it until it lands.
	func hopping() -> bool:
		return cling_state == ClingState.HOP

	## Still inside its shell (shell trait).
	func shelled() -> bool:
		return shell_hp > 0

	## Whether a trait limited to [param phase] works now.
	func in_phase(phase: EnemyDef.Phase) -> bool:
		match phase:
			EnemyDef.Phase.SHELLED:
				return shelled()
			EnemyDef.Phase.BARE:
				return not shelled()
		return true

	## How far the fist reaches out from the body right now (world px past its edge).
	func fist_extent() -> float:
		if def.fist == null:
			return 0.0
		match fist_state:
			FistState.WINDUP:
				return -def.fist.size * 0.5
			FistState.SWING:
				var t := clampf(fist_time / def.fist.swing_time, 0.0, 1.0)
				return def.fist.reach * sin(t * PI)
		return 0.0

	## Where the punching fist is (world).
	func fist_pos() -> Vector2:
		return Vector2(x, y) + fist_dir * (radius + def.fist.size * 0.5 + fist_extent())

	## Dead and about to burst.
	func fusing() -> bool:
		return fuse >= 0.0

	## How far through the jump it is (0 to 1), for drawing its height.
	func air_progress() -> float:
		if not airborne() or def.leap == null:
			return 0.0
		return clampf(leap_time / def.leap.air_time, 0.0, 1.0)


## A sword swing or spin, for drawing; its hits are applied when it starts.
class Slash:
	extends RefCounted
	const DURATION := 0.15
	const SPIN_DURATION := 0.28
	var x: float
	var y: float
	var dir: Vector2
	var arc_degrees: float
	var attack_range: float
	var duration: float = DURATION
	var age: float = 0.0
	## Twice as hard as usual ([Skills]).
	var strong: bool = false

	func _init(px: float, py: float, direction: Vector2, arc: float, reach: float, seconds: float = DURATION) -> void:
		x = px
		y = py
		dir = direction
		arc_degrees = arc
		attack_range = reach
		duration = seconds


## An arrow in flight. It hits each enemy once, passes through [member pierce] of them, and
## stops at a wall or the end of its range. A [member burst] arrow sends out its element's
## area attack where it stops.
class Arrow:
	extends RefCounted
	var x: float
	var y: float
	var dir: Vector2
	var speed: float
	var range_left: float
	var damage: int
	var knockback: float
	var pierce: int
	var element: String
	var aoe_radius: float
	var burst: bool
	## Fired from a piercing quiver: every enemy it hits bleeds.
	var bleeds: bool = false
	## Nails whom it hits to the ground (Pinning Shot).
	var pins: bool = false
	## It came out of the quiver and hasn't hit anybody yet (Split Shot's side arrows don't).
	var counts: bool = false
	## The charge level it was fired at (for drawing).
	var level: int
	## The spell it is ([member SpellDef.id]), "" = an arrow.
	var spell: String = ""
	var done: bool = false
	var hits: Array[Actors.Enemy] = []

	func _init(px: float, py: float, direction: Vector2, fly_speed: float, fly_range: float) -> void:
		x = px
		y = py
		dir = direction
		speed = fly_speed
		range_left = fly_range

	## What its damage grows with: a spell flies like an arrow.
	func kind() -> String:
		return HeroStats.MAGIC if spell != "" else HeroStats.RANGED


## A ring that grows from where it was released and hits each enemy once as it passes.
class Wave:
	extends RefCounted
	const DURATION := 0.35
	var x: float
	var y: float
	var max_radius: float
	var damage: int
	var knockback: float
	var element: String
	## What it was made with, [constant HeroStats.MELEE] and so on.
	var kind: String = HeroStats.MELEE
	var age: float = 0.0
	var hits: Array[Actors.Enemy] = []
	## Set once the wave has frozen the game for its first hit; later hits don't freeze it again.
	var impacted: bool = false

	func _init(px: float, py: float, reach: float, hit_damage: int, push: float, charm: String = "none") -> void:
		x = px
		y = py
		max_radius = reach
		damage = hit_damage
		knockback = push
		element = charm

	## Fast at first, slowing as it reaches full size.
	func radius() -> float:
		var t := clampf(age / DURATION, 0.0, 1.0)
		return max_radius * (1.0 - (1.0 - t) * (1.0 - t))


## Lightning from one point to the next, for drawing; its hits are applied when it starts.
class Bolt:
	extends RefCounted
	const DURATION := 0.3
	var way: PackedVector2Array
	var age: float = 0.0

	func _init(points: PackedVector2Array) -> void:
		way = points


## An enemy dying (one without a burst or a boss shatter), for drawing: it flashes white,
## squashes flat and pops into droplets instead of just vanishing.
class Death:
	extends RefCounted
	const DURATION := 0.45
	var x: float
	var y: float
	var def: EnemyDef
	var facing_left: bool
	var age: float = 0.0

	func _init(px: float, py: float, enemy_def: EnemyDef, left: bool) -> void:
		x = px
		y = py
		def = enemy_def
		facing_left = left


## A boss dying: explosions ripple across its body, then it melts and collapses into a
## [Corpse]. Everything in its room stands frozen meanwhile and its minions collapse too.
class BossFall:
	extends RefCounted
	## Share of the fall spent exploding; it melts from [constant MELT_FROM] to the end.
	const POPS_UNTIL := 0.65
	const MELT_FROM := 0.55
	var x: float
	var y: float
	var def: EnemyDef
	var facing_left: bool
	var duration: float
	var age: float = 0.0
	## Seconds until the next explosion, and how long its body still flashes from the last.
	var next_pop: float = 0.0
	var flash: float = 0.0
	var tag: String
	## Who it was, just as they stood when they were hit.
	var body: Enemy

	func _init(e: Enemy, seconds: float) -> void:
		body = e
		x = e.x
		y = e.y
		def = e.def
		facing_left = e.facing_left
		duration = maxf(seconds, 0.1)
		tag = e.tag()

	## 0 at the start, 1 when it has collapsed.
	func progress() -> float:
		return clampf(age / duration, 0.0, 1.0)

	## How far it has melted: 0 standing, 1 a flat puddle.
	func melt() -> float:
		return smoothstep(MELT_FROM, 1.0, progress())


## What a dead boss leaves on the floor, for drawing.
class Corpse:
	extends RefCounted
	var x: float
	var y: float
	var def: EnemyDef
	var facing_left: bool

	func _init(px: float, py: float, enemy_def: EnemyDef, left: bool) -> void:
		x = px
		y = py
		def = enemy_def
		facing_left = left


## An enemy bursting (explode on death), for drawing; its damage is applied when it starts.
class Blast:
	extends RefCounted
	const DURATION := 0.3
	var x: float
	var y: float
	var radius: float
	var age: float = 0.0
	## How brightly it lights its surroundings (the boss's death pops glow less, as they
	## overlap).
	var light: float = 1.0

	func _init(px: float, py: float, blast_radius: float) -> void:
		x = px
		y = py
		radius = blast_radius


## A ball an enemy shot (shooter trait). Stops at walls, at the end of its range, or on the
## player (the shield blocks it).
class Shot:
	extends RefCounted
	var x: float
	var y: float
	var dir: Vector2
	var speed: float
	var range_left: float
	var damage: int
	## How strong it is against armor (see [member EnemyDef.attack]).
	var attack: float = INF
	var size: float
	var done: bool = false
	var age: float = 0.0
	## Who shot it, for the event log.
	var source: String = ""
	## Thrown to practice with ([Mission]): it flies over everything and hurts nobody.
	var harmless: bool = false

	func _init(px: float, py: float, direction: Vector2, fly_speed: float, fly_range: float) -> void:
		x = px
		y = py
		dir = direction
		speed = fly_speed
		range_left = fly_range


## A chunk of a broken shell flying off, for drawing.
class Chunk:
	extends RefCounted
	const DURATION := 0.7
	var x: float
	var y: float
	var vx: float
	var vy: float
	## Height above the ground, and how fast it rises (it arcs and falls back).
	var z: float = 0.0
	var vz: float
	var size: int
	var age: float = 0.0

	func _init(px: float, py: float, velocity: Vector2, up: float, chunk_size: int) -> void:
		x = px
		y = py
		vx = velocity.x
		vy = velocity.y
		vz = up
		size = chunk_size


## A heart or arrow bundle a beaten enemy dropped: it pops out of the body in an arc, bounces
## to a stop and waits on the floor to be walked over, blinking before it fades.
class Pickup:
	extends RefCounted
	var def: PickupDef
	var x: float
	var y: float
	var vx: float
	var vy: float
	## Height above the floor, and how fast it rises.
	var z: float
	var vz: float
	var landed: bool = false
	var age: float = 0.0

	func _init(pickup_def: PickupDef, px: float, py: float, velocity: Vector2, height: float, up: float) -> void:
		def = pickup_def
		x = px
		y = py
		vx = velocity.x
		vy = velocity.y
		z = height
		vz = up


## A "+1" floating up where a pickup was collected, for drawing.
class Gain:
	extends RefCounted
	enum Kind { ARROWS, HEAL, XP, CRIT, GOOD, MANA }
	const DURATION := 0.8
	var x: float
	var y: float
	var text: String
	var kind: Kind
	var age: float = 0.0
	## Seconds it shows.
	var lasts: float = DURATION

	func _init(px: float, py: float, label: String, what: Kind) -> void:
		x = px
		y = py
		text = label
		kind = what
