extends SceneTree
## Headless test runner: godot --headless --path . -s res://test/run_tests.gd [-- test_a.gd test_b.gd]
## Runs every test_* method in the given files, or in all of test/test_*.gd. Exits 1 on any failure.
## scripts/check.sh starts several of these side by side.


func _initialize() -> void:
	var total := 0
	var failed := 0
	var files := OS.get_cmdline_user_args()
	if files.is_empty():
		files = DirAccess.get_files_at("res://test")
		files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		var script := load("res://test/" + file) as GDScript
		if script == null or not script.can_instantiate():
			print("FAIL %s: script did not load" % file)
			failed += 1
			continue
		var instance: Object = script.new()
		for method: Dictionary in instance.get_method_list():
			var name := str(method["name"])
			if not name.begins_with("test_"):
				continue
			total += 1
			TestCase.failures.clear()
			instance.call(name)
			if TestCase.failures.is_empty():
				print("  ok   %s.%s" % [file.get_basename(), name])
			else:
				failed += 1
				for message: String in TestCase.failures:
					print("  FAIL %s.%s: %s" % [file.get_basename(), name, message])
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)
