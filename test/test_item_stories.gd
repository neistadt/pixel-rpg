extends TestCase
## What is told about items ([ItemStories]), and the chest lesson.


func _gear(stories: ItemStories) -> Equipment:
	var e := Equipment.new(WeaponDef.parse_all(asset("content/weapons.json")), ShieldDef.parse_all(asset("content/shields.json")), ArrowDef.parse_all(asset("content/arrows.json")), ArmorDef.parse_all(asset("content/armors.json")))
	e.stories = stories
	return e


func _world(seed_value: int) -> GameWorld:
	return GameWorld.new(DungeonMap.generate(32, 32, 1), defaults(), EnemyDef.parse_all(asset("content/enemies.json")), seed_value)


func test_everything_a_hero_can_find_has_a_story() -> void:
	var stories := ItemStories.read()
	check(stories != null, PixelAssets.last_error)
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	for id: String in ["short_sword", "bow", "arrows", Mission.SHIELD, Rescue.WAND, Rescue.TUNIC, Rescue.KEY, "ragged_shirt", "ragged_leggings"]:
		check(stories.items.has(id), id)
	var e := _gear(stories)
	for id: String in stories.items:
		check(e.item(id) != null or KeyDef.parse_all(asset("content/keys.json")).any(func(k: KeyDef) -> bool: return k.id == id), "no such item: " + id)
		for piece: String in ItemStories.PIECES:
			for line: String in stories.items[id][piece]:
				check(line.length() < 60 and line.ends_with("."), line)
				for ch: String in line:
					check(ch == " " or font.glyphs.has(ch.to_upper()) or font.glyphs.has(ch), "no letter '%s': %s" % [ch, line])


func test_bad_stories_are_refused() -> void:
	check(ItemStories.parse('{"items": {"bow": {"make": ["A."], "past": []}}}') == null, "a piece is missing")
	check(ItemStories.parse('{"items": {}}') == null, "empty")


func test_an_item_keeps_its_story() -> void:
	var stories := ItemStories.read()
	var w := _world(5)
	var e := _gear(stories)
	e.apply_dict(Equipment.NOTHING)
	e.give_to(w)
	var before := e.story_of(w, Rescue.TUNIC)
	eq(e.story_of(w, Rescue.TUNIC), before, "the same each time it is looked at")
	check(not e.told.has(Rescue.TUNIC), "not the hero's yet")
	e.find(w, Rescue.TUNIC)
	eq(e.told[Rescue.TUNIC], before, "as read in the chest")
	var later := _gear(ItemStories.parse('{"items": {"padded_tunic": {"make": ["New."], "past": ["New."], "odd": ["New."]}}}'))
	later.apply_dict(e.to_dict())
	eq(later.story_of(_world(6), Rescue.TUNIC), before, "also when there are other words, or in another world")
	var all: Dictionary = {}
	for s: int in 40:
		all[stories.of("bow", s)] = true
	check(all.size() > 15, "%d different ones" % all.size())
	eq(stories.of("longsword", 1), "", "nothing is known about it")
	var without := _gear(null)
	eq(without.story_of(w, "bow"), "")


func test_the_chest_lesson_ends_with_everything_taken() -> void:
	for more: bool in [true, false]:
		var l := GearLesson.about_chest(asset("content/chest_lesson.json"), "Padded tunic", more)
		check(l != null and l.about == Tips.CHEST, "about the chest")
		var at: Array[String] = []
		while l.step() != null:
			check(not l.step().say.contains("{"), l.step().say)
			at.append(l.step().at)
			l.go_on()
		eq(at, (["thing:0", "details", "take", "all"] if more else ["thing:0", "details", "take"]) as Array[String])


## The screen itself: taps on it, and what the lesson points at.
func test_the_chest_screen() -> void:
	var w := _world(5)
	var e := _gear(ItemStories.read())
	e.apply_dict(Equipment.NOTHING)
	e.give_to(w)
	var box := w.mission.rescue.box
	box.things.assign([Rescue.TUNIC, Rescue.WAND, Rescue.KEY])
	box.words = {"ruins": "the Broken Hall"}
	var view := ChestView.new(PixelAssets.parse_font(asset("ui/font5x7.json")))
	var told: Array[int] = []
	view.choosing = func(choice: int) -> void: told.append(choice)
	check(not view.follow(w) and not view.open, "nothing open")
	box.open(w)
	check(view.follow(w) and view.open, "opens with it")
	view._choose("thing:1")
	view._choose("next")
	eq(view._look, 2)
	view._choose("next")
	eq(view._look, 0, "round and round")
	view._choose("take")
	eq(box.things, [Rescue.WAND, Rescue.KEY] as Array[String])
	eq(view._look, -1, "back to the chest")
	view._choose("thing:0")
	view._choose("close")
	check(box.is_open and view._look == -1, "X closes the closer look first")
	view._choose("outside")
	check(box.is_open, "a tap beside the chest does nothing")
	view._choose("all")
	view.follow(w)
	check(not view.open and box.things.is_empty(), "closes with it")
	eq(told, [0, Chest.ALL] as Array[int], "written down for recorded runs")
	view.free()
