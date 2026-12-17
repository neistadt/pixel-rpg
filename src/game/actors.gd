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

	func _init(enemy_def: EnemyDef, px: float, py: float) -> void:
		def = enemy_def
		x = px
		y = py
		hp = enemy_def.hp
		inv_mass = enemy_def.inv_mass()
		radius = enemy_def.radius


class Slash:
	extends RefCounted
	const DURATION := 0.15
	var x: float
	var y: float
	var dir: Vector2
	var arc_degrees: float
	var attack_range: float
	var age: float = 0.0

	func _init(px: float, py: float, direction: Vector2, arc: float, reach: float) -> void:
		x = px
		y = py
		dir = direction
		arc_degrees = arc
		attack_range = reach
