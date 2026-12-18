class_name Actors
extends RefCounted
## The things that live in the world. Plain data; the rules are in [GameWorld].


class Player:
	extends Body
	const MAX_HP := 5
	var hp: int = MAX_HP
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

	func _init(px: float, py: float) -> void:
		x = px
		y = py
		inv_mass = 1.0 / 3.0
		radius = 5.0


class Enemy:
	extends Body
	enum State { IDLE, WINDUP, DASH, REST }
	var def: EnemyDef
	var hp: int = 1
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
	## Seconds of burning left (fire), and until its next tick of damage.
	var burn: float = 0.0
	var burn_tick: float = 0.0
	## Seconds of bleeding left (piercing arrows), and until its next tick of damage.
	var bleed: float = 0.0
	var bleed_tick: float = 0.0

	func _init(enemy_def: EnemyDef, px: float, py: float) -> void:
		def = enemy_def
		x = px
		y = py
		hp = enemy_def.hp
		inv_mass = enemy_def.inv_mass()
		radius = enemy_def.radius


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
	## The charge level it was fired at (for drawing).
	var level: int
	var done: bool = false
	var hits: Array[Actors.Enemy] = []

	func _init(px: float, py: float, direction: Vector2, fly_speed: float, fly_range: float) -> void:
		x = px
		y = py
		dir = direction
		speed = fly_speed
		range_left = fly_range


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
	var age: float = 0.0
	var hits: Array[Actors.Enemy] = []

	func _init(px: float, py: float, reach: float, hit_damage: int, push: float, kind: String = "none") -> void:
		x = px
		y = py
		max_radius = reach
		damage = hit_damage
		knockback = push
		element = kind

	## Fast at first, slowing as it reaches full size.
	func radius() -> float:
		var t := clampf(age / DURATION, 0.0, 1.0)
		return max_radius * (1.0 - (1.0 - t) * (1.0 - t))
