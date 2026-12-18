extends TestCase
## Touching an enemy: it always hurts and throws the hero back; the shield blocks it.

const DT := 1.0 / 60.0


func _def(id: String) -> EnemyDef:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == id:
			return d
	check(false, "no %s def" % id)
	return null


## An open 24x24 room, the hero at (190, 190) steering right (shield to the right).
func _arena(t: Tuning = null) -> GameWorld:
	var tuning := t if t != null else defaults()
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	tuning.enemy_count = 0
	tuning.auto_aim = false
	var no_defs: Array[EnemyDef] = []
	var world := GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), tuning, no_defs, 1)
	world.player.x = 190.0
	world.player.y = 190.0
	world.player.aim = Vector2.RIGHT
	return world


## A still (stunned) enemy just touching the hero at [param dx], [param dy].
func _touching(world: GameWorld, id: String, dx: float, dy: float) -> Actors.Enemy:
	var d := _def(id)
	var dir := Vector2(dx, dy).normalized()
	var at := dir * (world.player.radius + d.radius - 1.0)
	var e := Actors.Enemy.new(d, world.player.x + at.x, world.player.y + at.y)
	e.stun = 1.0
	world.enemies.append(e)
	return e


func test_slow_touch_from_behind_hurts_and_knocks_back() -> void:
	var world := _arena()
	_touching(world, "slime", -1.0, 0.0)
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp - 1, "a standing enemy still hurts")
	check(world.player.vx > 60.0, "thrown away from it (vx %.1f)" % world.player.vx)


func test_touch_knocks_back_even_while_invulnerable() -> void:
	var world := _arena()
	_touching(world, "slime", 0.0, 1.0)
	world.player.invulnerable = 0.5
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "no damage while invulnerable")
	check(world.player.vy < -60.0, "still knocked back (vy %.1f)" % world.player.vy)


func test_shield_blocks_touch_and_shoves_the_enemy() -> void:
	var world := _arena()
	var e := _touching(world, "slime", 1.0, 0.0)
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "blocked by the shield")
	check(e.vx > 60.0, "enemy bounced off the shield (vx %.1f)" % e.vx)
	check(world.player.vx < 0.0 and world.player.vx > -world._tuning.touch_knockback, "small push back")


func test_old_rule_when_toggled_off() -> void:
	var t := defaults()
	t.touch_always_hurts = false
	var world := _arena(t)
	_touching(world, "slime", -1.0, 0.0)
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "a still enemy is harmless with the toggle off")


func test_clingers_never_hurt_by_touch() -> void:
	var world := _arena()
	var pip := _touching(world, "pip", -1.0, 0.0)
	pip.stun = 1.0
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "pips only slow")


func test_dashing_through_does_not_hurt_or_knock_back() -> void:
	var world := _arena()
	_touching(world, "slime", -1.0, 0.0)
	world.player.dash_timer = 0.1
	var hp := world.player.hp
	world.update(DT)
	eq(world.player.hp, hp, "dash is safe")
