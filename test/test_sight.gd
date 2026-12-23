extends TestCase
## Field of view: walls hide what is behind them, range limits sight, places seen are
## remembered, and outdoors you see over a cliff from above but not from below.


## A map from rows of text, top row first: '#' rock, '.' floor.
func _map(rows: Array[String]) -> DungeonMap:
	var h := rows.size()
	var w := rows[0].length()
	var solid := PackedByteArray()
	solid.resize(w * h)
	for r: int in h:
		var ty := h - 1 - r
		for tx: int in w:
			solid[ty * w + tx] = 1 if rows[r][tx] == "#" else 0
	return DungeonMap.new(w, h, solid, 1, 1)


func test_open_room_is_all_in_sight() -> void:
	var m := _map(["#######", "#.....#", "#.....#", "#.....#", "#######"])
	var s := Sight.new()
	s.look(m, Vector2i(3, 2), 10)
	for ty: int in m.height:
		for tx: int in m.width:
			# The room's four corner stones only touch the room at a point.
			var corner := (tx == 0 or tx == m.width - 1) and (ty == 0 or ty == m.height - 1)
			if not corner:
				check(s.sees(tx, ty), "sees %d,%d in a plain room (walls too)" % [tx, ty])


func test_wall_hides_what_is_behind_it() -> void:
	var m := _map([
		"#########",
		"#.......#",
		"#...#...#",
		"#.......#",
		"#########"])
	var s := Sight.new()
	# Row 2 from the top is ty 2; the pillar is at (4, 2).
	s.look(m, Vector2i(2, 2), 10)
	check(s.sees(4, 2), "sees the pillar")
	check(not s.sees(6, 2), "cell right behind the pillar is hidden")
	check(s.sees(6, 3), "but not the row above it")


func test_corner_hides_the_side_corridor() -> void:
	var m := _map([
		"###########",
		"#.........#",
		"#.#########",
		"#.#########",
		"#.#########",
		"###########"])
	var s := Sight.new()
	# Standing at the bottom of the vertical corridor, looking up it.
	s.look(m, Vector2i(1, 1), 20)
	check(s.sees(1, 4), "sees up the corridor")
	check(not s.sees(8, 4), "can't see far along the side corridor")


func test_never_sees_through_a_solid_wall() -> void:
	var m := _map([
		"###########",
		"#....#....#",
		"#....#....#",
		"#....#....#",
		"###########"])
	var s := Sight.new()
	for ty: int in range(1, 4):
		for tx: int in range(1, 5):
			s.look(m, Vector2i(tx, ty), 20)
			for y: int in range(1, 4):
				for x: int in range(6, 10):
					check(not s.sees(x, y), "%d,%d sees %d,%d through the wall" % [tx, ty, x, y])


func test_range_limits_sight_and_seen_cells_are_remembered() -> void:
	var rows: Array[String] = ["#".repeat(30)]
	rows.append("#" + ".".repeat(28) + "#")
	rows.append("#".repeat(30))
	var m := _map(rows)
	var s := Sight.new()
	s.look(m, Vector2i(1, 1), 5)
	check(s.sees(6, 1), "five tiles away")
	check(not s.sees(10, 1), "past the range")
	s.look(m, Vector2i(20, 1), 5)
	check(not s.sees(3, 1), "left behind: out of sight")
	check(s.was_seen(3, 1), "but remembered")
	check(not s.was_seen(12, 1), "never looked there")


func test_field_of_view_off_sees_everything() -> void:
	var m := _map(["#####", "#.#.#", "#####"])
	var s := Sight.new()
	s.look(m, Vector2i(1, 1), 3, true)
	check(s.sees(3, 1), "behind the wall too")


func test_cliffs_block_from_below_not_from_above() -> void:
	var m := _map(["#######", "#.....#", "#.....#", "#.....#", "#######"])
	m.tiers.resize(m.width * m.height)
	# A cliff (rock on the lower level 0) across x = 3; ground to its right is level 1.
	for ty: int in m.height:
		for tx: int in range(4, m.width):
			m.tiers[ty * m.width + tx] = 1
	m._solid[2 * m.width + 3] = 1
	check(Sight.blocks(m, 3, 2, 0), "a cliff blocks the eye on the low side")
	check(not Sight.blocks(m, 3, 2, 1), "from above you look over it")


func test_world_hides_what_the_hero_cannot_see() -> void:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	var t := defaults()
	var m := DungeonMap.generate(64, 64, 21, 0.35, true, true)
	var world := GameWorld.new(m, t, defs, 21)
	world.update_sight()
	check(world.in_sight(world.player.x, world.player.y), "sees where it stands")
	var hidden := 0
	for c: int in m.floor_cells():
		if not world.sight.sees(c % m.width, c / m.width):
			hidden += 1
	check(hidden > 0, "some of the dungeon is out of sight")
	t.field_of_view = false
	world.update_sight()
	for c: int in m.floor_cells():
		check(world.sight.sees(c % m.width, c / m.width), "field of view off: all in sight")
		break


func test_mid_hop_looks_from_the_ledge_above() -> void:
	var m := _map(["#######", "#.....#", "#.....#", "#.....#", "#######"])
	m.tiers.resize(m.width * m.height)
	# A cliff (rock on level 0) at x = 3 in the middle row, up to level 1 on its right.
	for ty: int in m.height:
		for tx: int in range(4, m.width - 1):
			m.tiers[ty * m.width + tx] = 1
	m._solid[2 * m.width + 3] = 1
	var s := Sight.new()
	s.cliff_levels = 1
	s.look(m, Vector2i(2, 2), 10)
	check(not s.sees(4, 2), "on the low ground the cliff hides what's behind it")
	s.look(m, Vector2i(2, 2), 10, false, 1)
	check(s.sees(4, 2), "looking from the level above, you see over it")


func test_normal_hills_never_hide_anything_outdoors() -> void:
	var m := _map(["#######", "#.....#", "#.....#", "#.....#", "#######"])
	m.tiers.resize(m.width * m.height)
	for ty: int in m.height:
		for tx: int in range(4, m.width - 1):
			m.tiers[ty * m.width + tx] = 2
	m._solid[2 * m.width + 3] = 1
	check(not Sight.blocks(m, 3, 2, 0, 3), "a two-level hill doesn't hide what's behind it")
	check(Sight.blocks(m, 3, 2, 0, 2), "with the TUNE height at 2 it does")


func test_narrow_things_do_not_block_the_view() -> void:
	var m := _map(["########", "#......#", "#.#..#.#", "#....#.#", "#......#", "########"])
	check(Sight.is_narrow(m, 2, 3), "a pillar is narrow")
	check(Sight.is_narrow(m, 5, 3) and Sight.is_narrow(m, 5, 2), "so is one of two cells")
	check(not Sight.is_narrow(m, 0, 3), "a wall is not")
	var long := _map(["#######", "#.....#", "#.###.#", "#.....#", "#######"])
	check(not Sight.is_narrow(long, 2, 2) and not Sight.is_narrow(long, 3, 2), "three in a row are a wall")
