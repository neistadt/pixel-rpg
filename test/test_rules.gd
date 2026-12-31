extends TestCase
## Ported from the libGDX CoreLogicTest: tuning, movement, dungeon, physics, layout,
## steering, collisions and the updater's release parsing.


# ---------------------------------------------------------------- tuning

func test_defaults_have_every_field() -> void:
	var d := PixelAssets.parse_json(asset("tuning/defaults.json"))
	eq(Tuning.missing_fields(d).size(), 0, "missing fields: %s" % str(Tuning.missing_fields(d)))


func test_saved_overrides_keep_defaults_for_missing_fields() -> void:
	var base := defaults()
	var t := Tuning.from_dict({"moveSpeed": 123}, base)
	near(t.move_speed, 123.0)
	near(t.attack_range, base.attack_range)
	eq(t.steering_mode, "drag", "steering default")
	check(t.auto_aim, "auto-aim default on")


func test_round_trips_through_json() -> void:
	var t := defaults()
	t.auto_aim = false
	t.enemy_count = 3
	var back := Tuning.from_dict(PixelAssets.parse_json(JSON.stringify(t.to_dict())))
	check(t.equals(back), "round trip")
	eq(typeof(back.enemy_count), TYPE_INT, "enemy count stays an int")


func _saved_and_loaded(t: Tuning, old_defaults: Tuning, new_defaults: Tuning) -> Tuning:
	var saved := PixelAssets.parse_json(JSON.stringify(t.overrides(old_defaults)))
	return Tuning.with_overrides(saved, new_defaults)


func test_only_changed_values_are_saved_as_overrides() -> void:
	var t := defaults()
	eq(t.overrides(defaults()).size(), 0, "nothing changed")
	t.punch_damage = 0.5
	t.steering_mode = "point"
	eq(t.overrides(defaults()).keys(), ["steeringMode", "punchDamage"], "changed values")
	check(_saved_and_loaded(t, defaults(), defaults()).equals(t), "kept while the defaults stay")


func test_a_changed_default_resets_only_its_own_override() -> void:
	var t := defaults()
	t.move_speed = 150.0
	t.punch_damage = 0.5
	t.auto_aim = not t.auto_aim
	t.enemy_count += 7
	var updated := defaults()
	updated.move_speed = 135.0
	updated.enemy_count += 1
	updated.dash_time = 0.2
	var back := _saved_and_loaded(t, defaults(), updated)
	near(back.move_speed, 135.0, 0.001, "new default replaces its override")
	eq(back.enemy_count, updated.enemy_count, "whole numbers too")
	near(back.dash_time, 0.2, 0.001, "a value never changed follows its default")
	near(back.punch_damage, 0.5, 0.001, "other overrides stay")
	eq(back.auto_aim, t.auto_aim, "other toggles stay")


func test_overrides_of_removed_fields_are_ignored() -> void:
	var saved := {"goneField": {"value": 3, "default": 1}}
	check(Tuning.with_overrides(saved, defaults()).equals(defaults()), "defaults")


# ---------------------------------------------------------------- movement

func _move_tuning(proportional: bool) -> Tuning:
	var t := defaults()
	t.dead_zone = 6.0
	t.full_speed_distance = 46.0
	t.move_speed = 100.0
	t.proportional_speed = proportional
	return t


func test_inside_dead_zone_stands_still() -> void:
	eq(Movement.desired_velocity(Vector2(3, 4), _move_tuning(true)), Vector2.ZERO, "dead zone")


func test_proportional_speed_ramps_with_distance() -> void:
	near(Movement.desired_velocity(Vector2(26, 0), _move_tuning(true)).x, 50.0, 0.01, "half")
	near(Movement.desired_velocity(Vector2(500, 0), _move_tuning(true)).length(), 100.0, 0.01, "full")


func test_constant_speed_ignores_distance() -> void:
	near(Movement.desired_velocity(Vector2(0, 10), _move_tuning(false)).y, 100.0, 0.01, "constant")


func test_approach_is_limited_by_max_delta() -> void:
	near(Movement.approach(Vector2.ZERO, Vector2(100, 0), 10.0).x, 10.0)


func test_arc_check() -> void:
	check(Movement.in_arc(Vector2(1, 0), Vector2(1, 0.5), 90.0), "inside")
	check(not Movement.in_arc(Vector2(1, 0), Vector2(-1, 0), 120.0), "behind")
	check(Movement.in_arc(Vector2(1, 0), Vector2(-1, 0), 360.0), "full circle")


# ---------------------------------------------------------------- dungeon

func test_same_seed_same_map() -> void:
	var a := DungeonMap.generate(64, 64, 42)
	var b := DungeonMap.generate(64, 64, 42)
	check(a.floor_cells() == b.floor_cells(), "deterministic")


func test_borders_are_solid_and_start_is_open() -> void:
	var m := DungeonMap.generate(64, 64, 7)
	for i: int in 64:
		check(m.is_solid(i, 0) and m.is_solid(i, 63) and m.is_solid(0, i) and m.is_solid(63, i), "border %d" % i)
	check(not m.is_solid(m.start_x, m.start_y), "start open")


func test_all_floor_is_reachable_from_start() -> void:
	var m := DungeonMap.generate(96, 96, 123)
	var seen := PackedByteArray()
	seen.resize(m.width * m.height)
	var queue: Array[int] = [m.start_y * m.width + m.start_x]
	seen[queue[0]] = 1
	var reached := 1
	while not queue.is_empty():
		var c: int = queue.pop_back()
		var x := c % m.width
		var y := c / m.width
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + step.x
			var ny := y + step.y
			if not m.is_solid(nx, ny):
				var n := ny * m.width + nx
				if seen[n] == 0:
					seen[n] = 1
					reached += 1
					queue.append(n)
	eq(reached, m.floor_cells().size(), "all floor reachable")
	check(m.floor_cells().size() > 96 * 96 / 4, "enough floor")


# ---------------------------------------------------------------- physics

func _room() -> DungeonMap:
	# 3x3 grid, only the center cell (1,1) is open.
	var solid := PackedByteArray([1, 1, 1, 1, 0, 1, 1, 1, 1])
	return DungeonMap.new(3, 3, solid, 1, 1)


func test_stops_at_wall() -> void:
	var r := GridPhysics.move(_room(), 24.0, 24.0, 5.0, 5.0, 50.0, 0.0)
	check(r.hit_x, "hit")
	check(r.x + 5.0 <= 32.0 and r.x + 5.0 > 31.0, "stopped at the wall, x=%f" % r.x)


func test_slides_along_wall() -> void:
	var r := GridPhysics.move(_room(), 24.0, 24.0, 5.0, 5.0, 50.0, 2.0)
	near(r.y, 26.0, 0.001, "slid")


# ---------------------------------------------------------------- layout and steering

func test_attack_button_sits_in_the_bottom_corner_of_the_chosen_side() -> void:
	for dims: Vector2i in [Vector2i(2400, 1080), Vector2i(1080, 2400)]:
		var right := ControlsLayout.compute(dims.x, dims.y, ControlsLayout.Side.RIGHT)
		check(right.button_x > dims.x / 2 and right.button_y > dims.y / 2, "right corner %s" % str(dims))
		check(right.contains(Vector2(right.button_x, right.button_y)), "on screen")
		var left := ControlsLayout.compute(dims.x, dims.y, ControlsLayout.Side.LEFT)
		check(left.button_x < dims.x / 2, "left corner %s" % str(dims))


func test_button_hit_area_is_generous_but_local() -> void:
	var l := ControlsLayout.compute(2400, 1080, ControlsLayout.Side.RIGHT)
	check(l.hits_button(Vector2(l.button_x + l.button_radius * 1.2, l.button_y)), "near edge hits")
	check(not l.hits_button(Vector2(1200, 540)), "center misses")


func test_trackpad_home_is_on_screen_opposite_the_button() -> void:
	for dims: Vector2i in [Vector2i(2400, 1080), Vector2i(1080, 2400)]:
		for side: int in [ControlsLayout.Side.LEFT, ControlsLayout.Side.RIGHT]:
			var l := ControlsLayout.compute(dims.x, dims.y, side)
			check(l.contains(Vector2(l.home_x, l.home_y)), "home on screen")
			check((l.home_x < dims.x / 2) != (l.button_x < dims.x / 2), "opposite sides")


func test_pad_offset_scales_radius_to_full_speed_and_flips_y() -> void:
	var off := Steering.pad_offset(Vector2(300, 100), Vector2(200, 200), 100.0, 40.0)
	near(off.x, 40.0)
	near(off.y, 40.0)


func test_the_joystick_knob_stays_on_its_ring() -> void:
	eq(Steering.knob(Vector2(130, 200), Vector2(100, 200), 80.0), Vector2(130, 200), "under the thumb")
	eq(Steering.knob(Vector2(900, 200), Vector2(100, 200), 80.0), Vector2(180, 200), "at the rim, however far the thumb went")


func test_unknown_mode_falls_back_to_point() -> void:
	eq(Steering.mode_of("trackpad"), Steering.TRACKPAD, "trackpad")
	eq(Steering.mode_of("nonsense"), Steering.POINT, "fallback")


# ---------------------------------------------------------------- collisions
# Normal points from b to a. a sits to the right of b, so n = (1, 0).

func _ball(vx: float, inv_mass: float) -> Body:
	var b := Body.new()
	b.vx = vx
	b.inv_mass = inv_mass
	return b


func test_equal_masses_trade_velocity_in_an_elastic_bump() -> void:
	var a := _ball(-10.0, 1.0)
	var b := _ball(0.0, 1.0)
	Collisions.resolve(a, b, Vector2(1, 0), 1.0)
	near(a.vx, 0.0)
	near(b.vx, -10.0)


func test_immovable_body_makes_the_mover_rebound() -> void:
	var a := _ball(-10.0, 1.0 / 3.0)
	var wall := _ball(0.0, 0.0)
	Collisions.resolve(a, wall, Vector2(1, 0), 0.5)
	near(a.vx, 5.0)
	near(wall.vx, 0.0)


func test_heavier_body_wins_the_shove() -> void:
	var player := _ball(-90.0, 1.0 / 3.0)
	var pip := _ball(0.0, 1.0)
	Collisions.resolve(player, pip, Vector2(1, 0), 0.3)
	check(-pip.vx > -player.vx, "pip flies faster than the player slows")
	check(player.vx < 0.0, "player keeps moving")
	near(3.0 * player.vx + pip.vx, 3.0 * -90.0, 0.01, "momentum conserved")


func test_separating_bodies_are_left_alone() -> void:
	var a := _ball(5.0, 1.0)
	var b := _ball(0.0, 1.0)
	near(Collisions.resolve(a, b, Vector2(1, 0), 0.5), 0.0)
	near(a.vx, 5.0)


# ---------------------------------------------------------------- world

func test_world_runs_and_shield_blocks_from_the_front() -> void:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	var t := defaults()
	var world := GameWorld.new(DungeonMap.generate(64, 64, 5), t, defs, 5)
	check(world.enemies.size() > 0, "enemies spawned")
	world.player.aim = Vector2.RIGHT
	check(world.shield_blocks(Vector2(1, 0.2)), "front blocked")
	check(not world.shield_blocks(Vector2(-1, 0)), "behind not blocked")
	world.has_move_target = true
	world.move_target = Vector2(world.player.x + 100.0, world.player.y)
	for _i: int in 120:
		world.queue_attack()
		world.update(1.0 / 60.0)
	check(world.player.hp > 0, "still alive")


## An open 24x24 room with the player in a corner, far from where the tests put enemies.
func _arena(t: Tuning) -> GameWorld:
	var w := 24
	var solid := PackedByteArray()
	solid.resize(w * w)
	for ty: int in w:
		for tx: int in w:
			solid[ty * w + tx] = 1 if tx == 0 or ty == 0 or tx == w - 1 or ty == w - 1 else 0
	t.enemy_count = 0
	var no_defs: Array[EnemyDef] = []
	return GameWorld.new(DungeonMap.new(w, w, solid, 2, 2), t, no_defs, 1)


## A stunned enemy, so its AI doesn't steer and only the bumps move it.
func _sliding_enemy(id: String, px: float, vx: float) -> Actors.Enemy:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	for d: EnemyDef in defs:
		if d.id == id:
			var e := Actors.Enemy.new(d, px, 200.0)
			e.vx = vx
			e.stun = 5.0
			return e
	check(false, "no enemy def " + id)
	return null


func test_heavy_enemy_bowls_a_light_one_aside() -> void:
	var world := _arena(defaults())
	var brute := _sliding_enemy("brute", 200.0, 80.0)
	var pip := _sliding_enemy("pip", 200.0 + brute.radius + 2.0, 0.0)
	world.enemies.append(brute)
	world.enemies.append(pip)
	for _i: int in 10:
		world.update(1.0 / 60.0)
	check(pip.vx > brute.vx, "pip thrown ahead of the brute (pip %.1f, brute %.1f)" % [pip.vx, brute.vx])
	check(brute.vx > 0.0, "brute keeps going")
	check(pip.x - brute.x >= pip.radius + brute.radius - 0.5, "pushed apart")


func test_enemies_pass_through_each_other_when_toggled_off() -> void:
	var t := defaults()
	t.enemy_collisions = false
	var world := _arena(t)
	var a := _sliding_enemy("slime", 200.0, 0.0)
	var b := _sliding_enemy("slime", 202.0, 0.0)
	world.enemies.append(a)
	world.enemies.append(b)
	world.update(1.0 / 60.0)
	check(b.x - a.x < a.radius + b.radius, "still overlapping")


# ---------------------------------------------------------------- updater

func _release(tag: String, apk: String, draft: bool = false) -> Dictionary:
	var assets: Array = [{"name": "notes.txt", "browser_download_url": "https://x/notes.txt"}]
	if not apk.is_empty():
		assets.append({"name": apk, "browser_download_url": "https://x/" + apk})
	return {"tag_name": tag, "draft": draft, "assets": assets}


func test_release_parser_picks_highest_build() -> void:
	var json := JSON.stringify([_release("build-9", "libgdx.apk"), _release("build-1003", "a1003.apk"),
		_release("godot-2000", "side.apk"), _release("build-1012", "draft.apk", true), _release("build-1011", ""),
		_release("build-1010", "a1010.apk")])
	var latest := ReleaseParser.latest_build(json)
	check(latest != null, "found")
	eq(latest.build_number, 1010, "highest usable build")
	eq(latest.apk_url, "https://x/a1010.apk", "url")
	check(ReleaseParser.latest_build("[]") == null, "none")


func test_release_manifest_gives_build_and_apk() -> void:
	var latest := ReleaseParser.from_manifest('{"build": 1063, "apk_url": "https://x/pixel-rpg-build-1063.apk"}')
	check(latest != null, "found")
	eq(latest.build_number, 1063, "build")
	eq(latest.apk_url, "https://x/pixel-rpg-build-1063.apk", "url")
	check(ReleaseParser.from_manifest("Not Found") == null, "not json")
	check(ReleaseParser.from_manifest('{"build": 1063}') == null, "no apk")
	check(ReleaseParser.from_manifest('{"build": 0, "apk_url": "https://x/a.apk"}') == null, "no build")


func test_release_manifest_keeps_notes_newer_than_installed() -> void:
	var json := JSON.stringify({"build": 1053, "apk_url": "https://x/a.apk", "notes": [
		{"build": 1051, "changes": ["Smooth field of view (#49)"]},
		{"build": 1053, "changes": ["Fix outdoor stutter; chunked ground (#50)", "Docs tweak"]},
		{"build": 1050, "changes": ["Old change (#48)"]},
		{"build": 1052, "changes": []}, "junk"]})
	var latest := ReleaseParser.from_manifest(json, 1050)
	eq(latest.notes.size(), 3, "only builds after 1050")
	eq(latest.notes[0].build_number, 1053, "newest first")
	eq(latest.notes[0].changes, ["Fix outdoor stutter; chunked ground", "Docs tweak"] as Array[String], "PR number dropped")
	eq(latest.notes[2].build_number, 1051, "oldest last")
	eq(ReleaseParser.from_manifest('{"build": 1063, "apk_url": "https://x/a.apk"}').notes.size(), 0, "old manifest")


func test_release_manifest_names_the_new_app() -> void:
	var latest := ReleaseParser.from_manifest('{"build": 1440, "apk_url": "https://x/a.apk", "package": "com.example.game", "name": "GAME"}', 1450)
	eq(latest.package, "com.example.game", "package")
	eq(latest.app_name, "GAME", "name")
	eq(ReleaseParser.from_manifest('{"build": 1440, "apk_url": "https://x/a.apk"}').package, "", "an update of this app")


func test_title_offers_the_new_app_whatever_its_build() -> void:
	var title := TitleView.new()
	title._build_number = 1450
	title._apply_manifest('{"build": 1440, "apk_url": "https://x/a.apk", "package": "com.example.game", "name": "GAME"}')
	eq(title._button_label, "GET GAME", "button")
	check(title._button_enabled, "to tap")
	check(not title._note_lines(30).is_empty(), "says that the saved games come along")
	title._on_update_status("installed")
	eq(title._button_label, "OPEN GAME", "then it opens it")
	title._apply_manifest('{"build": 1440, "apk_url": "https://x/a.apk"}')
	eq(title._button_label, "UP TO DATE", "an older build of this app is no update")
	title.free()


func test_moving_in_says_what_happened() -> void:
	eq(MoveIn.lines("").size(), 0, "nothing to bring")
	check(MoveIn.lines("brought:3")[0].contains("here now"), "brought")
	check(MoveIn.lines("old_app_too_old")[1].contains("update it"), "the old app has to be updated")
	check(MoveIn.lines("error:x")[1].contains("Keep it"), "failed: keep the old app")


func test_pixel_text_wraps_at_spaces() -> void:
	eq(PixelText.wrap("fix outdoor stutter now", 11), PackedStringArray(["fix outdoor", "stutter now"]), "wrap")
	eq(PixelText.wrap("abcdefghij x", 4), PackedStringArray(["abcd", "efgh", "ij x"]), "long word cut")
	eq(PixelText.wrap("  ", 5).size(), 0, "blank")


func test_update_status_shows_download_percent() -> void:
	var s := UpdateStatus.parse("progress:2621440:10485760")
	eq(s.kind, "downloading", "kind")
	near(s.fraction, 0.25)
	eq(s.label, "DOWNLOADING 25%", "label")
	eq(UpdateStatus.parse("progress:10485760:10485760").label, "DOWNLOADING 100%", "done")


func test_update_status_without_size_shows_megabytes() -> void:
	var s := UpdateStatus.parse("progress:3145728:-1")
	near(s.fraction, -1.0)
	eq(s.label, "DOWNLOADING 3.0 MB", "label")


func test_update_status_other_states() -> void:
	eq(UpdateStatus.parse("downloading").label, "DOWNLOADING...", "start")
	near(UpdateStatus.parse("installing").fraction, 1.0)
	eq(UpdateStatus.parse("installed").kind, "installed", "another app is there")
	eq(UpdateStatus.parse("needs_permission").kind, "needs_permission", "permission")
	eq(UpdateStatus.parse("error:timeout").label, "UPDATE FAILED - RETRY", "error")
