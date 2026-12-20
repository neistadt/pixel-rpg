extends TestCase
## Phone-friendly TUNE controls and the notch/corner safe area.


func test_small_moves_stay_a_tap() -> void:
	var i := TouchControls.DragIntent.new(14.0)
	i.press(Vector2(100, 100))
	eq(i.move(Vector2(108, 105)), TouchControls.DragIntent.UNDECIDED, "jitter")
	check(i.release(), "tap")


func test_vertical_drag_scrolls_and_is_not_a_tap() -> void:
	var i := TouchControls.DragIntent.new(14.0)
	i.press(Vector2(100, 100))
	eq(i.move(Vector2(110, 130)), TouchControls.DragIntent.VERTICAL, "mostly vertical")
	# Later sideways movement doesn't turn a scroll into a slider drag.
	eq(i.move(Vector2(300, 130)), TouchControls.DragIntent.VERTICAL, "sticks")
	check(not i.release(), "no tap")


func test_diagonal_drag_scrolls() -> void:
	var i := TouchControls.DragIntent.new(14.0)
	i.press(Vector2.ZERO)
	eq(i.move(Vector2(20, 18)), TouchControls.DragIntent.VERTICAL, "diagonal")


func test_sideways_drag_moves_a_slider() -> void:
	var i := TouchControls.DragIntent.new(14.0)
	i.press(Vector2(100, 100))
	eq(i.move(Vector2(130, 104)), TouchControls.DragIntent.HORIZONTAL, "sideways")
	eq(i.move(Vector2(130, 400)), TouchControls.DragIntent.HORIZONTAL, "sticks")
	check(not i.release(), "no tap")


func test_slider_value_follows_the_finger_and_clamps() -> void:
	near(TouchControls.value_at(150.0, 100.0, 200.0, 0.0, 10.0), 2.5)
	near(TouchControls.value_at(0.0, 100.0, 200.0, 0.0, 10.0), 0.0, 0.001, "left")
	near(TouchControls.value_at(900.0, 100.0, 200.0, 0.0, 10.0), 10.0, 0.001, "right")


func test_safe_rect_avoids_the_notch_and_corners() -> void:
	# Portrait phone with a 100 px notch at the top.
	var r := ControlsLayout.safe_rect(1080, 2400, Rect2i(0, 100, 1080, 2300), 0.03)
	eq(r, Rect2i(32, 100, 1016, 2268), "notch top, corner margin elsewhere")
	eq(ControlsLayout.safe_rect(1080, 2400, Rect2i(), 0.0), Rect2i(0, 0, 1080, 2400), "no insets")


func test_attack_button_stays_inside_the_safe_area() -> void:
	# Landscape with the notch on the right, where the attack button lives.
	var safe := Rect2i(0, 0, 2280, 1080)
	var l := ControlsLayout.compute(2400, 1080, ControlsLayout.Side.RIGHT, safe)
	var plain := ControlsLayout.compute(2400, 1080, ControlsLayout.Side.RIGHT)
	eq(l.button_x, plain.button_x - 120, "shifted by the notch")
	check(l.button_x + l.button_radius < 2280, "clear of the notch")


func test_edge_swipe_does_not_count_as_a_tap() -> void:
	var taps := TouchControls.TapFilter.new(20.0)
	var area := TouchControls.TapFilter.main_area(Vector2(1080, 2400), 100.0)
	# Swipe up from the bottom edge (home / app switcher), lifted mid-screen.
	taps.press(0, Vector2(540, 2390), area)
	check(not taps.release(0, Vector2(540, 1200), false), "swipe up from the edge")
	# Back gesture from the side edge, lifted almost where it started.
	taps.press(0, Vector2(5, 1200), area)
	check(not taps.release(0, Vector2(10, 1200), false), "edge tap")


func test_tap_inside_counts_but_drags_and_cancels_do_not() -> void:
	var taps := TouchControls.TapFilter.new(20.0)
	var area := TouchControls.TapFilter.main_area(Vector2(1080, 2400), 100.0)
	taps.press(0, Vector2(540, 1200), area)
	check(taps.release(0, Vector2(550, 1205), false), "tap")
	taps.press(0, Vector2(540, 1200), area)
	check(not taps.release(0, Vector2(540, 900), false), "drag")
	taps.press(1, Vector2(540, 1200), area)
	check(not taps.release(1, Vector2(540, 1200), true), "canceled by the system")
	check(not taps.release(2, Vector2(540, 1200), false), "release without a press")


func test_tune_tab_index_finds_saved_tab() -> void:
	eq(TuningPanel.tab_index(TuningPanel.TABS, "Outdoors"), TuningPanel.TABS.find("Outdoors"), "exact")
	eq(TuningPanel.tab_index(TuningPanel.TABS, "outdoors"), TuningPanel.TABS.find("Outdoors"), "any case")
	eq(TuningPanel.tab_index(TuningPanel.TABS, ""), 0, "nothing saved")
	eq(TuningPanel.tab_index(TuningPanel.TABS, "Gone"), 0, "renamed tab")


func test_every_tune_tab_has_a_builder() -> void:
	for title: String in TuningPanel.TABS:
		var script: Script = load("res://src/view/tuning_panel.gd")
		var found := false
		for m: Dictionary in script.get_script_method_list():
			if str(m["name"]) == "_tab_" + title.to_lower():
				found = true
		check(found, title)
