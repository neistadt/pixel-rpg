extends TestCase
## The stone arms of bosses that punch ([ArmLook]).


func _puncher(id: String) -> Actors.Enemy:
	for def: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if def.id == id:
			return Actors.Enemy.new(def, 0.0, 0.0)
	return null


func test_the_drawn_fist_lands_where_the_punch_hits() -> void:
	for id: String in ["stone_boss", "stone_guardian"]:
		for turn: int in 16:
			var e := _puncher(id)
			e.fist_dir = Vector2.from_angle(turn * TAU / 16.0)
			e.fist_state = Actors.Enemy.FistState.SWING
			e.fist_time = e.def.fist.swing_time * 0.5
			var nearest := INF
			for a: ArmLook.Arm in ArmLook.arms(e, 0.0):
				nearest = minf(nearest, a.fist.distance_to(e.fist_pos()))
			check(nearest <= ArmLook.KNUCKLES + 0.5, "%s, turn %d: %.1f px off" % [id, turn, nearest])


func test_arms_move_without_jumps() -> void:
	for id: String in ["stone_boss", "stone_guardian"]:
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2(0.3, 1.0).normalized(), Vector2(0.3, -1.0).normalized()]:
			var e := _puncher(id)
			var f := e.def.fist
			e.fist_dir = dir
			var last: Array[ArmLook.Arm] = []
			var most := 0.0
			const STEP := 0.01
			for i: int in int((f.windup + f.swing_time + 0.5) / STEP):
				var t := i * STEP
				e.fist_state = Actors.Enemy.FistState.WINDUP if t < f.windup else Actors.Enemy.FistState.SWING if t < f.windup + f.swing_time else Actors.Enemy.FistState.READY
				e.fist_time = t if t < f.windup else t - f.windup
				e.fist_cooldown = 0.0 if t < f.windup + f.swing_time else f.cooldown - (t - f.windup - f.swing_time)
				var now := ArmLook.arms(e, 0.0)
				for k: int in last.size():
					most = maxf(most, maxf(now[k].fist.distance_to(last[k].fist), now[k].shoulder.distance_to(last[k].shoulder)))
				last = now
			check(most < 12.0, "%s %s: %.1f px in a hundredth of a second" % [id, dir, most])
