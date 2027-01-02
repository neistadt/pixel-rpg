extends TestCase
## The menus fit on every shape of screen, tablets too.

const SPELLS := 5


func test_menus_fit_on_tablets_and_phones() -> void:
	# 16:10 and 4:3 tablets, an opened foldable, phones.
	for size: Vector2 in [Vector2(1920, 1200), Vector2(1600, 1200), Vector2(2048, 1536), Vector2(2200, 1800), Vector2(1920, 1080), Vector2(2400, 1080)]:
		for room: Vector2 in [size, Vector2(size.y, size.x)]:
			var wide := room.x > room.y
			var game_unit := float(maxi(2, int(size.y) / 180))
			for needed: Vector2 in [HeroBook.room_for(wide), SpellsView.room_for(wide, SPELLS)]:
				var unit := MenuScreen.fitting(game_unit, room, needed)
				check(needed.x * unit <= room.x and needed.y * unit <= room.y, "%s fits in %s" % [needed, room])
				check(unit >= 4.0, "and can be read")


func test_the_usual_phone_keeps_its_size() -> void:
	for needed: Vector2 in [HeroBook.room_for(true), SpellsView.room_for(true, SPELLS)]:
		eq(MenuScreen.fitting(6.0, Vector2(2300, 1080), needed), 6.0, "sideways, beside the camera")
	eq(MenuScreen.fitting(6.0, Vector2(1080, 2250), SpellsView.room_for(false, SPELLS)), 6.0, "upright")
	eq(MenuScreen.fitting(6.0, Vector2(1080, 2250), HeroBook.room_for(false)), 5.0, "the tabs take a little more")
	eq(MenuScreen.fitting(6.0, Vector2(300, 200), Vector2.ZERO), 6.0, "what adapts by itself")


func test_the_tabs_and_their_pages_fit() -> void:
	var stats := StatDef.parse_all(asset("content/stats.json"))
	for wide: bool in [false, true]:
		# The least room there is, and more than it takes.
		for room: Vector2 in [HeroBook.room_for(wide), HeroBook.room_for(wide) * 1.3]:
			var safe := Rect2(Vector2(30.0, 50.0), room * 4.0)
			var page := HeroBook.page_in(safe, 4.0, wide)
			check(safe.encloses(page), "the page is on the screen")
			check(page.position.x - safe.position.x >= 160.0 if wide else safe.end.y - page.end.y >= 116.0, "with room for the tabs")
			for needed: Vector2 in [InventoryView.room_for(wide), StatsView.room_for(wide, stats)]:
				check(needed.x * 4.0 <= page.size.x and needed.y * 4.0 <= page.size.y, "%s fits in %s" % [needed, page.size / 4.0])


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
	var pages: Array[MenuPage] = [InventoryView.new(font), SkillsView.new(font), StatsView.new(font), QuestsView.new(font)]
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


func test_the_spells_are_between_what_is_worn() -> void:
	for wide: bool in [false, true]:
		var cell := InventoryView.PLACE_W_SIDEWAYS if wide else InventoryView.PLACE_W
		# The columns without places around the hero.
		var free := Vector2(2.0 * cell, 4.0 * cell) if wide else Vector2(cell, 4.0 * cell)
		for many: int in [2, 4]:
			var row := InventoryView.spell_row(many, wide)
			eq(row.size(), many, "one each")
			check(row[0].position.x >= free.x and row[-1].end.x <= free.y, "wide %s, %d: %s to %s" % [wide, many, row[0], row[-1]])
			for i: int in many - 1:
				check(row[i].end.x <= row[i + 1].position.x, "apart")


func test_a_spell_under_the_hero_opens_its_slot() -> void:
	var w := _world()
	var bag := InventoryView.new(PixelAssets.parse_font(asset("ui/font5x7.json")))
	bag.begin(w)
	var wanted: Array[int] = []
	bag.spells_wanted.connect(func(slot: int) -> void: wanted.append(slot))
	bag._choose("slot:2")
	eq(wanted, [2] as Array[int], "the third")
	var spells := SpellsView.new(PixelAssets.parse_font(asset("ui/font5x7.json")))
	spells.show_for(w, -1.0, 2)
	eq(spells._picked, 2, "is the one to fill")
	bag.free()
	spells.free()
