extends TestCase
## Food and drink the hero carries (Provisions, foods.json).

const DT := 1.0 / 60.0

static var _rules: RunRules


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _game() -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), t, _shared().enemies, 1)
	w.play_log.on = true
	w.clear_enemies()
	return w


func _food(id: String) -> FoodDef:
	return _shared().foods.filter(func(f: FoodDef) -> bool: return f.id == id)[0]


func _wait(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.provisions.update(w, DT)


## Gives the hero one of [param id] and has them eat it.
func _have(w: GameWorld, id: String) -> void:
	w.provisions.add(w, _food(id), id)
	w.provisions.eat(w, w.provisions.held[-1])


func test_every_food_has_a_shop_and_a_picture() -> void:
	check(not _shared().foods.is_empty(), "foods: " + PixelAssets.last_error)
	for f: FoodDef in _shared().foods:
		check(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + f.sprite_path)) != null, f.id + " has a picture")
		for role: String in f.by:
			check(_shared().towns.signs.has(role), "%s: a shop %s" % [f.id, role])


func test_a_town_known_for_its_drink_hands_out_that_one() -> void:
	var tales := _shared().tales
	for k: int in 300:
		var s := tales.roll("human", ["inn", "smith", "food", "cloth", "herbs"] as Array[String], k)
		for f: FoodDef in _shared().foods:
			var called := tales.food_name(s, f)
			check(called != "" and not called.contains("{") and not called.contains("?"), "a whole name: " + called)
			eq(called, tales.food_name(s, f), "always the same")
		if s.fact_id == "drink":
			eq(tales.food_name(s, _food("brew")), s.words["brew"], "its own drink")


func test_a_drink_gives_hearts_back_but_never_too_many() -> void:
	var w := _game()
	w.player.hp = 1
	_have(w, "brew")
	_wait(w, 0.1)
	eq(w.player.hp, 1 + _food("brew").heal, "at once")
	eq(w.provisions.portions(), 0, "the bottle is empty")
	_wait(w, Provisions.BITE)
	w.player.hp = w.player.max_hp
	_have(w, "brew")
	_wait(w, 0.1)
	eq(w.player.hp, w.player.max_hp, "full is full")


func test_a_pie_does_good_for_a_while() -> void:
	var w := _game()
	w.player.hp = 1
	_have(w, "pie")
	_wait(w, 0.5)
	eq(w.player.hp, 2, "the first bite")
	_wait(w, _food("pie").over)
	eq(w.player.hp, 1 + _food("pie").heal, "all of it")


func test_too_much_drink_sways_until_it_wears_off() -> void:
	var w := _game()
	_have(w, "brew")
	_wait(w, Provisions.BITE + 0.1)
	eq(w.provisions.drunk(), 0.0, "one is fine")
	eq(w.provisions.sway(1.0), Vector2.ZERO, "steady")
	_have(w, "brew")
	_wait(w, Provisions.BITE + 0.1)
	_have(w, "brew")
	check(w.provisions.drunk() > 0.5, "three are not")
	_wait(w, 0.7)
	check(w.provisions.sway(1.0).length() > 1.0, "the view sways")
	eq(w.provisions.sway(0.0), Vector2.ZERO, "unless it is turned off")
	var way := w.provisions.stray(Vector2(80.0, 0.0), 1.0)
	check(absf(way.y) > 1.0 and absf(way.length() - 80.0) < 0.01, "feet stray, as fast as ever: %s" % way)
	check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "food" and r.what == "drunk"), "noted")
	_wait(w, Provisions.WEARS_OFF * 3.0)
	eq(w.provisions.drunk(), 0.0, "worn off")


func test_tea_clears_the_head() -> void:
	var w := _game()
	w.provisions.tipsy = 3.0
	w.stamina.value = 1.0
	_have(w, "tea")
	eq(w.provisions.drunk(), 0.0, "sober")
	eq(w.stamina.value, w.stamina.most, "and rested")


func test_nobody_eats_without_a_pause() -> void:
	var w := _game()
	w.player.hp = 1
	_have(w, "biscuit")
	w.provisions.add(w, _food("biscuit"), "biscuit")
	w.provisions.eat(w, w.provisions.held[0])
	eq(w.provisions.portions(), 1, "still chewing")


func test_the_pouch_is_limited_and_saved() -> void:
	var w := _game()
	for _i: int in Provisions.SAME:
		check(w.provisions.has_room_for(_food("pie"), "plum pie"), "room")
		w.provisions.add(w, _food("pie"), "plum pie")
	check(not w.provisions.has_room_for(_food("pie"), "plum pie"), "enough of that")
	check(w.provisions.has_room_for(_food("pie"), "pear pie"), "but another town's")
	var again := Provisions.new()
	again.apply_data(w.provisions.to_data(), _shared().foods)
	eq(again.to_data(), w.provisions.to_data(), "the same after closing the game")


func test_everything_to_eat_can_be_tapped() -> void:
	for size: Vector2i in [Vector2i(1080, 2400), Vector2i(2400, 1080), Vector2i(1200, 1600)]:
		for side: int in [ControlsLayout.Side.LEFT, ControlsLayout.Side.RIGHT]:
			var l := ControlsLayout.compute(size.x, size.y, side)
			eq(l.food_y, l.swap_y, "in the place of SWAP")
			eq(absi(l.food_x - l.button_x), l.button_radius - l.swap_radius, "in line with the attack button")
			var arrows := ControlsLayout.SWAP_ARROWS * maxi(2, mini(l.width, l.height) / 180)
			near(absf(l.swap_x - l.button_x) + l.swap_radius + arrows, l.button_radius, 1.0, "SWAP too, with its arrows")
			check((l.food_x > l.button_x) == (side == ControlsLayout.Side.RIGHT), "on the side of the edge")
			check(not l.hits_button(Vector2(l.food_x, l.food_y)), "clear of the attack button")
			l.place_food(1.0)
			check(not l.hits_swap(Vector2(l.food_x, l.food_y)) and not l.hits_food(Vector2(l.swap_x, l.swap_y)), "clear of SWAP once that is there")
			l.place_food(0.0)
			for count: int in [1, 5, Provisions.MOST]:
				var s := l.food_scale(mini(size.x, size.y) / 180, count)
				var panel := l.food_panel(count, s)
				check(Rect2(Vector2.ZERO, size).encloses(panel), "%s: %d fit on the screen: %s" % [size, count, panel])
				check(not panel.has_point(Vector2(l.food_x, l.food_y)), "beside the button")
				check(not panel.has_point(Vector2(l.button_x, l.button_y)), "and not over the attack button")
				for i: int in count:
					check(panel.encloses(l.food_row(i, count, s)), "row %d" % i)


func test_what_food_does_fits_its_row() -> void:
	for f: FoodDef in _shared().foods:
		check(not f.effects().is_empty() and f.effects().size() <= 2, "%s: at most two lines" % f.id)
		for line: String in f.effects():
			check(line.length() <= 24, "%s: %s" % [f.id, line])


func test_eating_always_shows_that_it_did_something() -> void:
	for f: FoodDef in _shared().foods:
		for hp: int in [1, 0]:
			var w := _game()
			w.player.hp = hp if hp > 0 else w.player.max_hp
			w.provisions.add(w, f, f.id)
			w.gains.clear()
			w.provisions.eat(w, w.provisions.held[-1])
			_wait(w, 0.1)
			check(not w.gains.is_empty(), "%s with %d hp says so" % [f.id, w.player.hp])
			check(w.provisions.last == f and w.provisions.ate < Provisions.SHOWS, "and it can be seen")
