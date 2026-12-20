extends TestCase
## Eyes adjusting at a doorway: glare stepping outdoors, dark stepping inside.


func test_glare_holds_then_settles_to_nothing() -> void:
	var eyes := EyeAdaptation.new()
	eq(eyes.amount(), 0.0, "before any doorway")
	eyes.start(true, 1.0)
	check(eyes.active() and eyes.to_bright, "glare starts")
	eq(eyes.amount(), 1.0, "full at first")
	eyes.advance(EyeAdaptation.HOLD)
	eq(eyes.amount(), 1.0, "holds")
	var last := 1.0
	for i: int in 9:
		eyes.advance(0.1)
		check(eyes.amount() < last, "keeps easing off (step %d)" % i)
		last = eyes.amount()
	eyes.advance(0.2)
	check(not eyes.active(), "done")
	eq(eyes.amount(), 0.0, "gone")


func test_going_inside_adjusts_to_the_dark() -> void:
	var eyes := EyeAdaptation.new()
	eyes.start(false, 2.0)
	check(not eyes.to_bright, "dark")
	eyes.advance(EyeAdaptation.HOLD + 1.0)
	near(eyes.amount(), 0.25, 0.001, "halfway")


func test_zero_time_turns_it_off() -> void:
	var eyes := EyeAdaptation.new()
	eyes.start(true, 0.0)
	check(not eyes.active(), "off")
	eq(eyes.amount(), 0.0, "nothing")


func test_defaults_turn_it_on() -> void:
	var t := defaults()
	check(t.eye_adaptation, "on")
	check(t.eye_adapt_time > 0.5, "lasts a moment")
