extends TestCase
## A finger on the inventory (BagTouch).


func _pressed(on_item: bool, scrolls: bool) -> BagTouch:
	var t := BagTouch.new()
	t.slop = 10.0
	t.press(0, Vector2(100, 100), on_item, scrolls)
	return t


func test_a_tap() -> void:
	var t := _pressed(true, true)
	t.tick(0.1)
	eq(t.release(0, Vector2(105, 100), false), BagTouch.Doing.PRESSING, "a finger drifts a little")
	eq(_pressed(true, true).release(0, Vector2(100, 100), true), BagTouch.Doing.NOTHING, "the phone took it back")


func test_dragging_picks_up_at_once_where_nothing_scrolls() -> void:
	var t := _pressed(true, false)
	t.move(0, Vector2(120, 100))
	eq(t.doing, BagTouch.Doing.CARRYING, "sideways")
	var none := _pressed(false, false)
	none.move(0, Vector2(120, 100))
	eq(none.doing, BagTouch.Doing.NOTHING, "nothing there")


func test_a_bag_that_scrolls() -> void:
	var t := _pressed(true, true)
	t.move(0, Vector2(120, 105))
	t.tick(1.0)
	t.move(0, Vector2(100, 200))
	eq(t.doing, BagTouch.Doing.SCROLLING, "a sideways swipe scrolls, whatever comes after")
	var up := _pressed(true, true)
	up.move(0, Vector2(105, 60))
	eq(up.doing, BagTouch.Doing.CARRYING, "up picks up")
	var held := _pressed(true, true)
	held.tick(BagTouch.HOLD)
	held.move(0, Vector2(200, 100))
	eq(held.doing, BagTouch.Doing.CARRYING, "held first, then sideways")
	var none := _pressed(false, true)
	none.tick(1.0)
	none.move(0, Vector2(100, 130))
	eq(none.doing, BagTouch.Doing.SCROLLING, "nothing to pick up")


func test_a_bag_that_scrolls_up_and_down() -> void:
	var t := _pressed(true, true)
	t.upright = true
	t.move(0, Vector2(105, 60))
	eq(t.doing, BagTouch.Doing.SCROLLING, "up scrolls")
	var aside := _pressed(true, true)
	aside.upright = true
	aside.move(0, Vector2(120, 105))
	eq(aside.doing, BagTouch.Doing.CARRYING, "sideways picks up")


func test_only_one_finger_counts() -> void:
	var t := _pressed(true, false)
	t.press(1, Vector2(300, 300), true, false)
	t.move(1, Vector2(400, 300))
	eq(t.release(1, Vector2(400, 300), false), BagTouch.Doing.NOTHING, "the second")
	eq(t.doing, BagTouch.Doing.PRESSING, "the first goes on")
