class_name TestCase
extends RefCounted
## Base class for tests. Methods named test_* are run by test/run_tests.gd.
## GDScript has no exceptions, so checks record failures instead of throwing.

static var failures: Array[String] = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if actual != expected:
		failures.append("%s expected %s, got %s" % [message, str(expected), str(actual)])


func near(actual: float, expected: float, tolerance: float = 0.001, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s expected %f, got %f" % [message, expected, actual])


func asset(path: String) -> String:
	return FileAccess.get_file_as_string("res://assets/" + path)


func defaults() -> Tuning:
	return Tuning.from_dict(PixelAssets.parse_json(asset("tuning/defaults.json")))
