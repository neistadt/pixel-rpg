extends SceneTree
## What is in the recording of a reported bug (scripts/bug_report.py gets it): a line for every snapshot, and the
## picture of the screen beside it as picture.webp.
##   godot --headless --path . -s res://tools/bug_report.gd -- <file.run>


func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var r := RunRecording.from_bytes(FileAccess.get_file_as_bytes(path))
	if r == null:
		print("Not a recording this build can read")
		quit(1)
		return
	if not r.picture.is_empty():
		var f := FileAccess.open(path.get_base_dir().path_join("picture.webp"), FileAccess.WRITE)
		f.store_buffer(r.picture)
		print("Picture: " + f.get_path())
	print("Seed %d, %s, %.1f s, build %d" % [r.world_seed, r.look, r.seconds(), int(r.info.get("build", 0))])
	print("Worn: %s, %s, %s, %s" % [r.gear.get("melee", ""), r.gear.get("ranged", ""), r.gear.get("shield", ""), r.gear.get("clothes", {})])
	for frame: Array in r.frames:
		var s: Dictionary = frame[1]
		var hero: Dictionary = s["player"]
		var at := Vector2(float(hero.get("x", 0.0)), float(hero.get("y", 0.0))) / GridPhysics.TILE + Vector2(s["origin"])
		var near: Array[String] = []
		for e: Dictionary in s["enemies"]:
			var where := Vector2(float(e.get("x", 0.0)), float(e.get("y", 0.0))) / GridPhysics.TILE + Vector2(s["origin"])
			if where.distance_to(at) < 12.0:
				near.append("%s %.1f,%.1f" % [e["id"], where.x, where.y])
		print("%5.1f s  tile %.2f,%.2f  hp %s%s  near: %s" % [float(frame[0]) / r.step_rate, at.x, at.y, hero.get("hp", Actors.Player.MAX_HP), "  in a dungeon" if s["below"] else "", ", ".join(near) if not near.is_empty() else "-"])
	quit()
