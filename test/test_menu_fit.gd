extends TestCase
## The menus fit on every shape of screen, tablets too.


func test_menus_fit_on_tablets_and_phones() -> void:
	# 16:10 and 4:3 tablets, an opened foldable, phones.
	for size: Vector2 in [Vector2(1920, 1200), Vector2(1600, 1200), Vector2(2048, 1536), Vector2(2200, 1800), Vector2(1920, 1080), Vector2(2400, 1080)]:
		for room: Vector2 in [size, Vector2(size.y, size.x)]:
			var wide := room.x > room.y
			var game_unit := float(maxi(2, int(size.y) / 180))
			for needed: Vector2 in [HeroBook.room_for(wide)]:
				var unit := MenuScreen.fitting(game_unit, room, needed)
				check(needed.x * unit <= room.x and needed.y * unit <= room.y, "%s fits in %s" % [needed, room])
				check(unit >= 4.0, "and can be read")


func test_the_usual_phone_keeps_its_size() -> void:
	eq(MenuScreen.fitting(6.0, Vector2(2300, 1080), HeroBook.room_for(true)), 6.0, "sideways, beside the camera")
	eq(MenuScreen.fitting(6.0, Vector2(1080, 2250), HeroBook.room_for(false)), 5.0, "the tabs take a little more")
	eq(MenuScreen.fitting(6.0, Vector2(300, 200), Vector2.ZERO), 6.0, "what adapts by itself")


func test_the_tabs_and_their_pages_fit() -> void:
	var stats := StatDef.parse_all(asset("content/stats.json"))
	var spells := SpellDef.parse_all(asset("content/spells.json"))
	var scrolls := spells.filter(func(d: SpellDef) -> bool: return d.from_scroll).size()
	for wide: bool in [false, true]:
		# The least room there is, and more than it takes.
		for room: Vector2 in [HeroBook.room_for(wide), HeroBook.room_for(wide) * 1.3]:
			var safe := Rect2(Vector2(30.0, 50.0), room * 4.0)
			var page := HeroBook.page_in(safe, 4.0, wide)
			check(safe.encloses(page), "the page is on the screen")
			check(page.position.x - safe.position.x >= 160.0 if wide else safe.end.y - page.end.y >= 116.0, "with room for the tabs")
			for needed: Vector2 in [InventoryView.room_for(wide), StatsView.room_for(wide, stats)]:
				check(needed.x * 4.0 <= page.size.x and needed.y * 4.0 <= page.size.y, "%s fits in %s" % [needed, page.size / 4.0])
			# However many of them are learned.
			for left: int in scrolls + 1:
				var needed := SpellbookView.room_for(wide, spells.size() - left, left)
				check(needed.x * 4.0 <= page.size.x and needed.y * 4.0 <= page.size.y, "%d scrolls: %s fits in %s" % [left, needed, page.size / 4.0])


func test_the_bag_takes_the_room_there_is() -> void:
	for wide: bool in [false, true]:
		for more: Vector2 in [Vector2.ZERO, Vector2(28.0, 28.0), Vector2(30.0, 60.0)]:
			var size := InventoryView.room_for(wide) + more
			var pockets := InventoryView.pockets_in(size, wide)
			var least := InventoryView.LEAST_SIDEWAYS if wide else InventoryView.LEAST_UPRIGHT
			eq(pockets, least + Vector2i(more / InventoryView.PITCH), "%s, %s more" % ["sideways" if wide else "upright", more])


## A swipe on a bag with many things, along the way it scrolls.
func test_the_bag_scrolls_up_and_down_upright_and_left_and_right_sideways() -> void:
	var w := _world()
	var armors: Array[ArmorDef] = []
	for i: int in 60:
		var def := ArmorDef.new()
		def.id = "shirt%d" % i
		armors.append(def)
	w.gear = Equipment.new([], [], [], armors)
	for screen: Vector2 in [Vector2(1080, 2250), Vector2(2250, 1080)]:
		var wide := screen.x > screen.y
		var book := _book(w)
		book.show_for(w)
		book.refresh(screen, Rect2(Vector2.ZERO, screen), 5.0)
		var bag := book.page() as InventoryView
		w.gear.found.clear()
		for i: int in bag._across() * (bag._along() + 3) - 1:
			w.gear.found.append("shirt%d" % i)
		var along := Vector2.LEFT if wide else Vector2.UP
		for way: Vector2 in [Vector2(along.y, along.x), along]:
			bag._bag_area = Rect2(Vector2.ZERO, screen)
			var touch := InputEventScreenTouch.new()
			touch.position = screen / 2.0
			touch.pressed = true
			bag.handle(touch)
			var up := InputEventScreenTouch.new()
			up.position = screen / 2.0 + way * 2.0 * InventoryView.PITCH * 5.0
			bag.handle(up)
			eq(bag._scroll_to, 2.0 if way == along else 0.0, "wide %s, swiped %s" % [wide, way])
		book.free()


func _book(w: GameWorld) -> HeroBook:
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	var pages: Array[MenuPage] = [InventoryView.new(font), SkillsView.new(font), SpellbookView.new(font), StatsView.new(font), QuestsView.new(font)]
	var book := HeroBook.new(font, pages, func(_path: String) -> Texture2D: return null)
	book.refresh(Vector2(1080, 2250), Rect2(0, 0, 1080, 2250), 6.0)
	return book


func _world() -> GameWorld:
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(DungeonMap.generate(48, 48, 3), t, EnemyDef.parse_all(asset("content/enemies.json")), 3)
	w.stats.defs = StatDef.parse_all(asset("content/stats.json"))
	w.skills.book = SkillDef.parse(asset("content/skills.json"))
	return w


func test_the_character_screen_opens_where_it_was_left() -> void:
	var w := _world()
	var book := _book(w)
	book.show_for(w)
	eq(book.tab, "inventory", "first the inventory")
	book.turn_to("stats")
	check(book.page().open and not book._pages["inventory"].open, "one page at a time")
	book.back()
	check(not book.open and not book.page().open, "closed")
	book.show_for(w)
	eq(book.tab, "stats", "the one used last")
	book.show_for(w, "skills")
	eq(book.tab, "skills", "or the one asked for")
	(book.page() as SkillsView).show_dev()
	book.back()
	check(book.open, "back first closes what lies over the page")
	book.free()


func test_a_tab_tells_of_new_points_until_it_was_looked_at() -> void:
	var w := _world()
	var t := w.tuning()
	var book := _book(w)
	w.leveling.restore(3, 0, 0)
	book.show_for(w)
	eq([book.badge("skills"), book.badge("stats"), book.badge("quests")], [2 * t.skill_points_per_level, 2 * t.points_per_level, 0], "to spend")
	book.turn_to("stats")
	eq(book.badge("stats"), 2 * t.points_per_level, "still there while it is open")
	book.turn_to("inventory")
	eq(book.badge("stats"), 0, "looked at")
	w.leveling.restore(4, 0, 0)
	eq(book.badge("stats"), 3 * t.points_per_level, "there are new ones")
	book.free()


func test_points_can_be_taken_back_until_the_screen_is_closed() -> void:
	var w := _world()
	var book := _book(w)
	w.leveling.restore(3, 0, 0)
	book.show_for(w, "stats")
	book.page()._choose("add")
	book.turn_to("quests")
	book.turn_to("stats")
	book.page()._choose("take")
	eq(w.stats.points("health"), 0, "also after a look at another tab")
	book.page()._choose("add")
	book.close()
	book.show_for(w, "stats")
	book.page()._choose("take")
	eq(w.stats.points("health"), 1, "kept")
	book.free()


func test_a_tap_on_a_slice_picks_its_slot() -> void:
	for inward: float in [-1.0, 1.0]:
		for many: int in [2, 4]:
			var ways := Gestures.SpellFlick.ways_for(many, inward)
			for i: int in many:
				for out: float in [10.0, 90.0]:
					eq(MagicLook.slice_at(ways[i] * out, 100.0, many, inward), i, "slice %d of %d, %d out" % [i, many, out])
				eq(MagicLook.slice_at(ways[i] * 110.0, 100.0, many, inward), -1, "past the crust")
			eq(MagicLook.slice_at(Vector2(-inward, 1.0) * 30.0, 100.0, many, inward), -1, "where no slice is")


func test_the_wheel_fits_in_its_room() -> void:
	for inward: float in [-1.0, 1.0]:
		var at := Vector2(SpellbookView.FAN.x * 0.5 - inward * 0.07, 1.06)
		for way: Vector2 in Gestures.SpellFlick.ways_for(4, inward):
			for point: Vector2 in MagicLook.slice(at + way * 0.05, 1.0, way.angle(), PI / 4.0):
				check(Rect2(Vector2.ZERO, SpellbookView.FAN).grow(0.03).has_point(point), "%s at %s" % [point, at])


func test_the_spells_have_a_tab_once_there_is_something_on_it() -> void:
	var w := _world()
	w.magic.book = SpellDef.parse_all(asset("content/spells.json"))
	var book := _book(w)
	book.show_for(w, "spells")
	check(book.tab == "inventory" and not book.tabs().has("spells"), "nothing yet")
	w.magic.scrolls.find(w, "ice_lance")
	check(book.tabs().has("spells"), "with the first scroll")
	eq(book.badge("spells"), 0, "can't be learned yet")
	w.leveling.restore(3, 0, 0)
	eq(book.badge("spells"), 1, "one to learn")
	book.turn_to("spells")
	var page := book.page() as SpellbookView
	check(not page._known().any(func(d: SpellDef) -> bool: return d.id == "ice_lance" or d.id == "gale"), "only what they know")
	page._choose("scroll:ice_lance")
	check(page.is_covered(), "a closer look")
	book.back()
	check(book.open and not page.is_covered(), "back closes that first")
	page._choose("learn:ice_lance")
	check(w.magic.scrolls.learned.has("ice_lance"), "learned")
	page._choose("slot:1")
	page._choose("spell:ice_lance")
	eq(w.magic.equipped()[1], "ice_lance", "in the slice picked")
	book.free()
