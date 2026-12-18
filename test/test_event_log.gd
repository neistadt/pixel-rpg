extends TestCase
## The debug event log: damage, deaths and enemy tags.

const DT := 1.0 / 60.0


## An open 24x24 room with the player in the middle and no enemies.
func _arena() -> GameWorld:
	var tuning := defaults()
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


func _enemy(world: GameWorld, id: String, dx: float) -> Actors.Enemy:
	for d: EnemyDef in EnemyDef.parse_all(asset("content/enemies.json")):
		if d.id == id:
			var e := Actors.Enemy.new(d, world.player.x + dx, world.player.y)
			e.stun = 10.0
			world.enemies.append(e)
			return e
	check(false, "no %s def" % id)
	return null


func _has(world: GameWorld, part: String) -> bool:
	for line: String in world.events:
		if line.contains(part):
			return true
	return false


func test_log_stamps_time_and_keeps_newest() -> void:
	var world := _arena()
	world.time = 2.25
	world.log_event("hello")
	check(world.events[0] == "2.2 hello" or world.events[0] == "2.3 hello", "stamped: %s" % world.events[0])
	for i: int in GameWorld.MAX_EVENTS + 5:
		world.log_event("line %d" % i)
	check(world.events.size() == GameWorld.MAX_EVENTS, "capped at %d" % world.events.size())
	check(world.events[-1].ends_with("line %d" % (GameWorld.MAX_EVENTS + 4)), "newest last")


func test_tags_are_unique_and_restart_per_world() -> void:
	var world := _arena()
	var a := _enemy(world, "slime", 40.0)
	var b := _enemy(world, "slime", 60.0)
	check(a.tag() == "slime#1" and b.tag() == "slime#2", "tags %s %s" % [a.tag(), b.tag()])
	var again := _arena()
	check(_enemy(again, "pip", 40.0).tag() == "pip#1", "count restarts per world")


func test_swing_logs_damage() -> void:
	var world := _arena()
	var e := _enemy(world, "slime", 14.0)
	e.hp = 1
	world.press_attack()
	world.release_attack()
	for _i: int in 30:
		world.update(DT)
	check(_has(world, "swing %s -" % e.tag()), "hit logged: %s" % str(world.events))
	check(_has(world, "hp 1->0"), "hp change logged")


func test_hero_damage_names_the_attacker() -> void:
	var world := _arena()
	var hp := world.player.hp
	world._hurt_player(1, "slime#4 bump")
	check(_has(world, "slime#4 bump hero -1, hp %d->%d" % [hp, hp - 1]), "logged: %s" % str(world.events))


func test_strip_shows_newest_lines_oldest_first() -> void:
	var events: Array[String] = []
	for i: int in 8:
		events.append("line %d" % i)
	var lines := EventLogView.strip_lines(events)
	check(lines.size() == EventLogView.STRIP_LINES, "%d lines" % lines.size())
	check(lines[0] == "line 3" and lines[-1] == "line 7", "newest at the bottom: %s" % str(lines))
	var none: Array[String] = []
	check(EventLogView.strip_lines(none).is_empty(), "empty log")
