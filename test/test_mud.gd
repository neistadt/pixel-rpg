extends TestCase
## Deep mud: walked into and swum through, what it leaves on the hero, and how that comes off.

const DT := 1.0 / 60.0
const T := 16.0

var _terrain: TerrainDef = null


## Grass, deep mud from column 8 to 11, and water to wade in from column 16 on.
func _bog() -> GameWorld:
	_terrain = TerrainDef.parse(asset("content/terrain.json"))
	var n := 24
	var solid := PackedByteArray()
	var ground := PackedByteArray()
	var tiers := PackedByteArray()
	for y: int in n:
		for x: int in n:
			var id := "grass"
			if x == 0 or y == 0 or x == n - 1 or y == n - 1:
				id = "cliff_top"
			elif x >= 8 and x <= 11:
				id = "deep_mud"
			elif x >= 16:
				id = "shallow_water"
			var i := _terrain.ground_index(id)
			ground.append(i)
			solid.append(0 if _terrain.grounds[i].walkable else 1)
			tiers.append(0)
	var map := DungeonMap.new(n, n, solid, 6, 10)
	map.outdoor = true
	map.grounds = _terrain.grounds
	map.ground = ground
	map.tiers = tiers
	map.terrain = _terrain
	var t := defaults()
	t.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	var w := GameWorld.new(map, t, no_defs, 1)
	w.play_log.on = true
	var gear := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")))
	gear.apply_dict(Equipment.NOTHING)
	gear.take("short_sword")
	gear.give_to(w)
	return w


func _steer(w: GameWorld, dir: Vector2, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.has_move_target = dir != Vector2.ZERO
		w.move_target = Vector2(w.player.x, w.player.y) + dir * 200.0
		w.update(DT)


func _until(w: GameWorld, dir: Vector2, done: Callable) -> float:
	var s := 0.0
	while not done.call() and s < 30.0:
		_steer(w, dir, DT)
		s += DT
	return s


func _cross(w: GameWorld) -> void:
	_until(w, Vector2.RIGHT, func() -> bool: return w.swim.in_mud)
	_until(w, Vector2.RIGHT, func() -> bool: return not w.swim.active)


func _noted(w: GameWorld, what: String) -> bool:
	return w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "mud" and r.what == what)


func test_the_hero_walks_in_and_swims() -> void:
	var w := _bog()
	_until(w, Vector2.RIGHT, func() -> bool: return w.swim.in_mud)
	check(w.swim.active and w.swim.in_mud, "in it")
	check(w.player.x < 8.0 * T + 4.0, "without a hop")
	var before := w.stamina.value
	_steer(w, Vector2.RIGHT, 1.0)
	check(w.stamina.value < before - 5.0, "it tires: %.1f" % w.stamina.value)
	eq(w.mud.coat, 1.0, "covered")
	w.dash(Vector2.RIGHT, true)
	check(not w.is_dashing(), "no dash")
	_until(w, Vector2.RIGHT, func() -> bool: return not w.swim.active)
	check(w.player.x > 12.0 * T - 1.0, "out on the other side")
	check(w.mud.crossed and _noted(w, "in") and _noted(w, "out"), "noted")


func test_nobody_goes_under_the_first_time() -> void:
	var w := _bog()
	_until(w, Vector2.RIGHT, func() -> bool: return w.swim.in_mud)
	_steer(w, Vector2.ZERO, 40.0)
	check(w.swim.active and w.swim.drowning < 0.0 and w.stamina.value > 0.0, "tired, but there")
	_until(w, Vector2.RIGHT, func() -> bool: return not w.swim.active)
	w.stamina.refill()
	_until(w, Vector2.LEFT, func() -> bool: return w.swim.in_mud)
	_until(w, Vector2.ZERO, func() -> bool: return w.swim.drowning >= 0.0)
	check(w.swim.drowning >= 0.0, "later they do")
	_steer(w, Vector2.ZERO, Swimming.DROWN_TIME + 0.2)
	check(not w.swim.active and not w.map.is_mire(floori(w.player.x / T), floori(w.player.y / T)), "back on firm ground")
	check(w.player.hp > 0, "alive")


func test_mud_slows_until_it_has_worn_off() -> void:
	var w := _bog()
	_cross(w)
	_steer(w, Vector2.UP, 0.6)
	var slow := Vector2(w.player.vx, w.player.vy).length()
	_steer(w, Vector2.ZERO, w.tuning().mud_lasts)
	eq(w.mud.coat, 0.0, "off")
	check(_noted(w, "dried"), "by itself")
	_steer(w, Vector2.DOWN, 0.6)
	near(slow / Vector2(w.player.vx, w.player.vy).length(), w.tuning().mud_slow, 0.05, "slower with it")


func test_a_spin_flings_it_off() -> void:
	var w := _bog()
	_cross(w)
	_steer(w, Vector2.ZERO, 3.0)
	w.press_attack()
	_steer(w, Vector2.ZERO, 1.6)
	check(w.mud.coat > 0.0, "still on while holding")
	w.release_attack()
	_steer(w, Vector2.ZERO, 0.1)
	eq(w.mud.coat, 0.0, "gone")
	check(_noted(w, "spun"), "spun off")


func test_water_washes_it_off() -> void:
	var w := _bog()
	_cross(w)
	_until(w, Vector2.RIGHT, func() -> bool: return w.player.x > 16.5 * T)
	check(w.mud.coat > 0.2, "still muddy at the water")
	_steer(w, Vector2.RIGHT, Mud.WADING + 0.1)
	check(w.mud.coat == 0.0 and _noted(w, "washed"), "clean")


func test_it_is_saved() -> void:
	var m := Mud.new()
	m.coat = 0.5
	m.crossed = true
	var n := Mud.new()
	n.apply_dict(m.to_dict())
	check(n.coat == 0.5 and n.crossed, "as it was")
	n.apply_dict({})
	check(n.coat == 0.0 and not n.crossed, "older games start clean")


func test_out_of_breath_nobody_sinks_again_and_again() -> void:
	var w := _bog()
	w.mud.crossed = true
	_until(w, Vector2.RIGHT, func() -> bool: return w.swim.in_mud)
	w.stamina.value = 1.0
	var sunk := 0
	for _i: int in 60 * 12:
		_steer(w, Vector2.RIGHT, DT)
		if w.swim.active and w.swim.drowning == 0.0:
			sunk += 1
	eq(sunk, 1, "went under once")
	check(w.player.x > 12.0 * T, "and got across once they had their breath back (%.1f)" % (w.player.x / T))


func test_dipping_a_toe_in_is_not_having_been_through_it() -> void:
	var w := _bog()
	_until(w, Vector2.RIGHT, func() -> bool: return w.swim.in_mud)
	_until(w, Vector2.LEFT, func() -> bool: return not w.swim.active)
	check(not w.mud.crossed, "it still can't pull them under")
	_cross(w)
	check(w.mud.crossed, "now it can")
