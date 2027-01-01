extends TestCase
## The menus fit on every shape of screen, tablets too.

const STATS := 6
const SPELLS := 5


func test_menus_fit_on_tablets_and_phones() -> void:
	# 16:10 and 4:3 tablets, an opened foldable, phones.
	for size: Vector2 in [Vector2(1920, 1200), Vector2(1600, 1200), Vector2(2048, 1536), Vector2(2200, 1800), Vector2(1920, 1080), Vector2(2400, 1080)]:
		for room: Vector2 in [size, Vector2(size.y, size.x)]:
			var wide := room.x > room.y
			var game_unit := float(maxi(2, int(size.y) / 180))
			for needed: Vector2 in [InventoryView.room_for(wide), StatsView.room_for(wide, STATS), SpellsView.room_for(wide, SPELLS), SkillsView.room_for(wide)]:
				var unit := MenuScreen.fitting(game_unit, room, needed)
				check(needed.x * unit <= room.x and needed.y * unit <= room.y, "%s fits in %s" % [needed, room])
				check(unit >= 4.0, "and can be read")


func test_the_usual_phone_keeps_its_size() -> void:
	for needed: Vector2 in [InventoryView.room_for(true), StatsView.room_for(true, STATS), SpellsView.room_for(true, SPELLS), SkillsView.room_for(true)]:
		eq(MenuScreen.fitting(6.0, Vector2(2300, 1080), needed), 6.0, "sideways, beside the camera")
	for needed: Vector2 in [InventoryView.room_for(false), StatsView.room_for(false, STATS), SpellsView.room_for(false, SPELLS), SkillsView.room_for(false)]:
		eq(MenuScreen.fitting(6.0, Vector2(1080, 2250), needed), 6.0, "upright")
	eq(MenuScreen.fitting(6.0, Vector2(300, 200), Vector2.ZERO), 6.0, "what adapts by itself")
