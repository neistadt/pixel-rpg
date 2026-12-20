extends TestCase
## Eyes adjusting between the bright outdoors and the dark dungeon.


func test_stepping_out_glares_then_settles() -> void:
	var eyes := EyeAdaptation.new()
	eyes.settle(false)
	eq(eyes.indoor_gain(), 1.0, "the dungeon looks normal inside")
	check(eyes.outdoor_gain() > 2.0, "the outdoors glares from inside")
	var last := eyes.outdoor_gain()
	for i: int in 10:
		eyes.advance(true, 0.1, 1.6)
		check(eyes.outdoor_gain() < last, "glare eases (step %d)" % i)
		last = eyes.outdoor_gain()
	for i: int in 40:
		eyes.advance(true, 0.1, 1.6)
	eq(eyes.outdoor_gain(), 1.0, "settled outside")
	check(eyes.indoor_gain() < 0.5, "now the dungeon looks dark")


func test_stepping_in_starts_dark() -> void:
	var eyes := EyeAdaptation.new()
	eyes.settle(true)
	eyes.advance(false, 0.05, 1.6)
	check(eyes.indoor_gain() < 0.5, "dark at first")
	for i: int in 60:
		eyes.advance(false, 0.1, 1.6)
	eq(eyes.indoor_gain(), 1.0, "eyes adjusted")


func test_zero_time_adjusts_at_once() -> void:
	var eyes := EyeAdaptation.new()
	eyes.settle(true)
	eyes.advance(false, 0.016, 0.0)
	eq(eyes.level, 0.0, "at once")


func test_defaults_turn_it_on() -> void:
	var t := defaults()
	check(t.eye_adaptation, "on")
	check(t.eye_adapt_time > 0.5, "lasts a moment")
