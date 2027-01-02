extends TestCase
## Quests as data: what a definition may say, the walk through all of it, and playing one.

## A small one with everything the first mission doesn't use: two ways to end, one for orcs only, a fact
## that is told, and armor.
const WOLVES := {
	"id": "wolves", "title": "title", "start": "open", "places": ["den", "village"], "facts": ["wolves_gone", "lied"],
	"stages": {
		"open": {"goals": [{"at": "den", "text": "hunt", "until": [{"fact": "wolves_gone"}]}, {"at": "village", "text": "back", "mark": "turn_in"}]},
		"paid": {"final": true, "text": "peace"}, "sent_away": {"final": true, "text": "shame"}},
	"talks": {"elder": {"speaker": "elder",
		"entries": [
			{"when": [{"stage": ["paid", "sent_away"]}], "goto": "over"},
			{"when": [{"fact": "wolves_gone"}, {"not": {"fact": "lied"}}], "goto": "thanks", "news": true},
			{"goto": "ask"}],
		"nodes": {
			"ask": {"lines": ["ask"], "choices": [
				{"say": "go", "do": [{"mark": "den"}, {"mark": "village"}], "goto": "good"},
				{"say": "lie", "when": [{"race": "orc"}, {"not": {"wears": "armor"}}], "do": [{"fact": "lied"}, {"stage": "sent_away"}], "goto": "leave"}]},
			"good": {"lines": [{"next": "good"}]},
			"leave": {"lines": ["leave"]},
			"thanks": {"lines": ["thanks"], "do": [{"stage": "paid"}, {"give": "padded_tunic"}, {"xp": 25}]},
			"over": {"lines": ["over"]}}}}}

static var _rules: RunRules = null


func _wolves() -> Dictionary:
	return WOLVES.duplicate(true)


func _elder(d: Dictionary) -> Dictionary:
	return d["talks"]["elder"]


func _game(race: String) -> GameWorld:
	if _rules == null:
		_rules = RunRules.new()
	var w := GameWorld.new(DungeonMap.generate(32, 32, 1), defaults(), _rules.enemies, 1)
	w.look = {"sex": "male", "race": race, "seed": 1}
	w.play_log.on = true
	var gear := Equipment.new(_rules.weapons, _rules.shields, _rules.arrows, _rules.armors)
	gear.apply_dict(Equipment.NOTHING)
	gear.give_to(w)
	return w


func _quest() -> Quest:
	var q := Quest.new()
	q.def = QuestDef.from_dict(_wolves())
	q.find = _find
	q.words = {"title": "Wolves", "hunt": "Hunt them.", "back": "Go back.", "peace": "Peace.", "shame": "Shame.", "ask": ["Wolves.", "Many."], "good": ["One.", "Two."], "leave": "Out.", "thanks": "Thanks.", "over": "Yes?", "hero_go": "I'll go.", "hero_lie": "They're gone."}
	return q


static func _find(_w: GameWorld, id: String) -> Quest.Site:
	return Quest.Site.new(Vector2i(5, 6) if id == "den" else Vector2i(7, 8), id)


func _rejected(change: Callable, why: String) -> void:
	var d := _wolves()
	change.call(d)
	PixelAssets.last_error = ""
	check(QuestDef.from_dict(d) == null, "rejected: " + why)
	check(PixelAssets.last_error.contains(why), "%s: says '%s'" % [why, PixelAssets.last_error])


func test_every_quest_can_be_finished() -> void:
	for file: String in DirAccess.get_files_at("res://assets/content/quests"):
		var def := QuestDef.parse(asset("content/quests/" + file))
		check(def != null, file + ": " + PixelAssets.last_error)
		if def != null:
			eq(def.id, file.get_basename(), "named like its file")
			eq(QuestCheck.problems(def), [] as Array[String], file)


func test_the_first_mission_has_all_its_words() -> void:
	var book := MissionBook.read()
	for race: String in Homestead.KINDS:
		var story := book.roll(race, str(Homestead.KINDS[race]), 7)
		for key: String in book.quest.words():
			check(story.has(key), "%s: no words for '%s'" % [race, key])
	check(book.trip.quest.id == "first_town", "and those of the next one")
	for fact: String in Rescue.FACTS:
		check(book.quest.facts.has(fact), "knows the fact " + fact)


func test_mistakes_in_a_quest_are_found() -> void:
	check(QuestDef.from_dict(_wolves()) != null, PixelAssets.last_error)
	_rejected(func(d: Dictionary) -> void: d["start"] = "nowhere", "no stage 'nowhere' to start in")
	_rejected(func(d: Dictionary) -> void: _elder(d)["entries"][2]["goto"] = "gone", "no node 'gone'")
	_rejected(func(d: Dictionary) -> void: d["stages"]["open"]["goals"][0]["mark"] = "star", "no mark 'star'")
	_rejected(func(d: Dictionary) -> void: d["stages"]["open"]["goals"][0].erase("text"), "a goal without a text")
	_rejected(func(d: Dictionary) -> void: d["stages"]["paid"].erase("text"), "says how it ended")
	_rejected(func(d: Dictionary) -> void: _elder(d)["entries"].pop_back(), "the last entry must always fit")
	_rejected(func(d: Dictionary) -> void: _elder(d)["nodes"]["ask"]["choices"].pop_front(), "no answer that always fits")
	_rejected(func(d: Dictionary) -> void: _elder(d)["nodes"]["thanks"]["do"].append({"dance": true}), "isn't one of")
	_rejected(func(d: Dictionary) -> void: _elder(d)["nodes"]["thanks"]["do"].append({"mark": "moon"}), "no place 'moon'")
	_rejected(func(d: Dictionary) -> void: _elder(d)["entries"][1]["when"] = [{"fact": "sheep_gone"}], "no fact 'sheep_gone'")
	_rejected(func(d: Dictionary) -> void: _elder(d)["entries"][1]["when"] = [{"knows": "secret"}], "can't know 'secret'")
	_rejected(func(d: Dictionary) -> void: _elder(d)["nodes"]["good"]["do"] = [{"start": "race"}], "nothing is said after 'race'")


func test_quests_that_get_stuck_are_found() -> void:
	eq(QuestCheck.problems(QuestDef.from_dict(_wolves())), [] as Array[String], "this one is fine")
	# The liar is no longer sent away, and nobody ever thanks them.
	var d := _wolves()
	_elder(d)["nodes"]["ask"]["choices"][1]["do"] = [{"fact": "lied"}]
	var wrong := QuestCheck.problems(QuestDef.from_dict(d))
	check(wrong.any(func(p: String) -> bool: return p.begins_with("stuck in stage open with lied")), str(wrong))
	check(wrong.has("never gets to stage sent_away"), str(wrong))
	# Something nobody can get to hear.
	d = _wolves()
	_elder(d)["nodes"]["secret"] = {"lines": ["over"]}
	eq(QuestCheck.problems(QuestDef.from_dict(d)), ["nobody ever hears elder.secret"] as Array[String])


func test_another_quest_plays_without_any_code() -> void:
	var w := _game("human")
	var q := _quest()
	eq(q.stage, "open")
	eq(q.goal(w), "", "nothing marked yet")
	q.open(w, "elder")
	eq(q.talk.pages, ["Wolves.", "Many."] as Array[String])
	q.choose(w, 0)
	check(q.talk.node == "ask", "no answer before the last page")
	q.next(w)
	eq(q.talk.ids, ["go"] as Array[String], "humans don't lie")
	q.choose(w, 0)
	eq(q.talk.text(), "One.")
	q.next(w)
	check(q.talk == null and w.save_wanted, "over, and saved")
	eq(q.goal(w), "den")
	q.learn(w, "wolves_gone")
	eq(q.goal(w), "village", "back again")
	check(q.entry(w, "elder").news, "somebody has something to say")
	# Closed and opened again.
	var again := _quest()
	again.apply_dict(bytes_to_var(var_to_bytes(q.to_dict())))
	eq([again.stage, again.facts, again.marked, again.told], [q.stage, q.facts, q.marked, q.told], "as it was")
	var before := w.leveling.total
	again.open(w, "elder")
	again.next(w)
	check(again.is_over() and again.stage == "paid", "paid")
	check(w.gear.bag().has("padded_tunic"), "for the player to put on")
	eq(w.leveling.total, before + 25, "experience")
	var rows := w.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for row: String in ["talk go", "mission marked den", "mission wolves gone", "mission stage paid", "mission armor padded_tunic", "mission xp"]:
		check(rows.has(row), "logged: " + row)


func test_an_answer_only_for_some() -> void:
	var w := _game("orc")
	var q := _quest()
	q.open(w, "elder")
	q.next(w)
	eq(q.talk.ids, ["go", "lie"] as Array[String])
	q.choose(w, 1)
	q.next(w)
	eq(q.stage, "sent_away", "another ending")
	w.gear.take_armor("padded_tunic")
	q = _quest()
	q.open(w, "elder")
	eq(q.talk.ids, ["go"] as Array[String], "not in armor")


func test_games_from_before_quests_were_data_go_on() -> void:
	var stages: Array[String] = ["new", "asked", "search", "search", "done"]
	for n: int in stages.size():
		var m := Mission.new()
		m.apply_dict({"story": {"more": ["a", "b"]}, "stage": n, "told": 2, "met": 3, "marked": ["home"], "found": true, "rescue": {"step": Rescue.Step.HOME, "chest": [4, 5]}})
		eq(m.quest.stage, stages[n])
		eq(m.quest.marked, ["home"] as Array[String])
		eq(int(m.quest.told["more"]), 2, "told already")
		check(m.quest.has_fact("reached_ruins") and m.quest.has_fact("pet_home"), "what happened")
		check(not m.lesson, "no lesson")
	# A recorded run from then, in the middle of the lesson and of a talk.
	var old := {"story": {}, "stage": 2, "told": 0, "lesson": [1, 0, 0.5, 2], "bark": ["Hm.", 1.0, 2.0, 4, true], "talk": ["person", ["a"], 0, [], [], ""]}
	var run := Mission.new()
	run.apply_snapshot(old)
	check(run.lesson and run.blocked == 1 and run.talk == null and run._spoke, "goes on")
	near(run._throw_in, 0.5)


func test_what_is_in_the_bag_is_not_given_again() -> void:
	var w := _game("human")
	var q := _quest()
	w.gear.take_armor("padded_tunic")
	w.gear.take_shield("tower_shield")
	w.gear.wear(w, "padded_tunic", false)
	w.gear.wear(w, "tower_shield", false)
	q._give(w, "padded_tunic")
	q._give(w, "old_shield")
	check(w.gear.worn("Shirt") == "" and not w.gear.shield_equipped(), "left in the bag")
	check(not w.gear.items().has("old_shield"), "no second shield")


func test_one_of_several_quests_is_tracked() -> void:
	var w := _game("human")
	var first := _quest()
	var second := _quest()
	var d := _wolves()
	d["id"] = "bears"
	second.def = QuestDef.from_dict(d)
	# Not taken on yet.
	var later := second.words
	second.words = {}
	var quests := QuestLog.new([first, second])
	quests.update(w)
	eq(quests.tracked, "wolves", "the first one by itself")
	eq(quests.known(), [first] as Array[Quest])
	check(quests.mark(w) == null, "nobody said where")
	first.mark(w, "den")
	first.mark(w, "village")
	eq([quests.mark(w).kind, quests.mark(w).place.tile], ["spot", Vector2i(5, 6)], "somewhere to go")
	first.learn(w, "wolves_gone")
	eq([quests.mark(w).kind, quests.mark(w).place.tile], ["turn_in", Vector2i(7, 8)], "and back again")
	second.words = later
	quests.update(w)
	eq(quests.tracked, "wolves", "a new one doesn't take over")
	quests.track(w, "")
	quests.update(w)
	check(quests.tracked == "" and quests.mark(w) == null, "none, if the player wants it so")
	var again := QuestLog.new([first, second])
	again.apply_dict(quests.to_dict())
	again.update(w)
	eq(again.tracked, "", "also after closing the game")
	quests.track(w, "wolves")
	first.stage = "paid"
	quests.update(w)
	eq(quests.tracked, "bears", "the next one when it is over")
	eq(quests.known(), [second, first] as Array[Quest], "what is over comes last")
	eq(first.outcome(), "Peace.")
	second.stage = "paid"
	quests.update(w)
	eq(quests.tracked, "", "nothing left to do")
	check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "quest" and r.what == "tracks bears"), "logged")


func test_a_long_list_of_quests_has_pages() -> void:
	eq([QuestsView.pages_of(0, 5), QuestsView.pages_of(5, 5)], [1, 1], "all of it fits")
	eq([QuestsView.pages_of(6, 5), QuestsView.pages_of(8, 5), QuestsView.pages_of(9, 5)], [2, 2, 3], "4 on each")


func test_words_of_a_quest_are_picked_once() -> void:
	var book := QuestBook.read("first_town")
	check(book != null, PixelAssets.last_error)
	var names := {"town": "Oakham", "known": "Home of plum pie", "way": "north-east", "npc": "Ada", "child": "Will", "place": "farm"}
	var different: Dictionary = {}
	for n: int in 40:
		var words := book.roll(names, n)
		eq(words, book.roll(names, n), "the same seed, the same words")
		different[str(words["lead"]) + str(words["where_to"])] = true
		for key: String in book.quest.words():
			for line: Variant in words[key] if words[key] is Array else [words[key]]:
				for called: String in ["", "Anna"]:
					check(not Acquaintances.fill(str(line), called).contains("{"), "all filled in: " + str(line))
	check(different.size() > 15, "many ways to say it")
	eq((book.roll(names, 1)["way"] as Array).size(), 6, "all of a list that is told line by line")
	check(QuestBook.from(book.quest, {"lines": {"title": ["x"]}}) == null and PixelAssets.last_error.contains("without words"), "missing words are found")


func test_something_happens_by_itself() -> void:
	var w := _game("human")
	var d := _wolves()
	d["stages"]["open"]["once"] = [{"when": [{"fact": "wolves_gone"}], "do": [{"stage": "paid"}, {"xp": 10}]}]
	var q := _quest()
	q.def = QuestDef.from_dict(d)
	check(q.def != null, PixelAssets.last_error)
	q.update(w)
	eq(q.stage, "open", "not yet")
	var before := w.leveling.total
	q.learn(w, "wolves_gone")
	q.update(w)
	q.update(w)
	eq([q.stage, w.leveling.total - before], ["paid", 10], "once")
	check(w.gains.any(func(g: Actors.Gain) -> bool: return g.text == "Wolves: +10 XP"), "and it shows")
	_rejected(func(o: Dictionary) -> void: o["stages"]["open"]["once"] = [{"when": [], "do": [{"stage": "paid"}]}], "at once")
	_rejected(func(o: Dictionary) -> void: o["stages"]["open"]["once"] = [{"when": [{"fact": "lied"}], "do": [{"xp": 5}]}], "lead to another stage")
	_rejected(func(o: Dictionary) -> void: o["stages"]["open"]["once"] = [{"when": [{"fact": "sheep"}], "do": [{"stage": "paid"}]}], "no fact 'sheep'")


func test_a_long_title_stays_in_its_row() -> void:
	eq(QuestsView.shortened("Find Oakham", 19), "Find Oakham")
	eq(QuestsView.shortened("The road to Stonedale", 14), "The road to..")


func test_talks_show_what_they_give() -> void:
	var w := _game("human")
	var q := _quest()
	q._say(w, "elder", "thanks")
	eq(q.talk.gifts, ["padded_tunic", "xp 25"] as Array[String], "before it is handed over")
	check(not q.talk.is_promise and q.talk.gifts_page == q.talk.pages.size() - 1, "with the last page")
	var later := _quest()
	later.talk_from_data(q.talk_to_data())
	eq(later.talk.gifts, q.talk.gifts, "in recorded runs too")
	later.talk_from_data(q.talk_to_data().slice(0, 7))
	check(later.talk != null and later.talk.gifts.is_empty(), "and in those from before")
	q.next(w)
	check(w.gear.items().has("padded_tunic"), "straight into the inventory")
	q._say(w, "elder", "thanks")
	eq(q.talk.gifts, ["xp 25"] as Array[String], "not what they keep their own of")


func test_gifts_come_with_the_line_about_them_and_after_an_answer() -> void:
	var d := _wolves()
	_elder(d)["nodes"]["thanks"]["lines"] = [{"gives": "thanks"}, "over"]
	_elder(d)["nodes"]["ask"]["choices"][0]["do"].append({"give": "bow"})
	var q := _quest()
	q.def = QuestDef.from_dict(d)
	check(q.def != null, PixelAssets.last_error)
	var w := _game("human")
	q._say(w, "elder", "thanks")
	eq([q.talk.pages.size(), q.talk.gifts_page], [2, 0], "the first line is about it")
	q._say(w, "elder", "ask")
	check(q.talk.gifts.is_empty(), "nothing yet")
	q.next(w)
	q.choose(w, 0)
	eq(q.talk.gifts, ["bow"] as Array[String], "shown with what is said next")
	check(w.gear.owns_bow(), "theirs already")


func test_only_what_the_giver_hands_over_is_promised() -> void:
	var d := _wolves()
	_elder(d)["nodes"]["ask"]["reward"] = [{"give": "padded_tunic"}, {"xp": 25}]
	var q := _quest()
	q.def = QuestDef.from_dict(d)
	check(q.def != null, PixelAssets.last_error)
	var w := _game("human")
	q._say(w, "elder", "ask")
	check(q.talk.is_promise and q.talk.gifts.size() == 2 and not w.gear.items().has("padded_tunic"), "told, not given")
	_rejected(func(bad: Dictionary) -> void: _elder(bad)["nodes"]["ask"]["reward"] = [{"xp": 40}], "which nobody gives in the end")
	_rejected(func(bad: Dictionary) -> void: _elder(bad)["nodes"]["ask"]["reward"] = [{"give": "willow_wand"}], "which nobody gives in the end")
	_rejected(func(bad: Dictionary) -> void: _elder(bad)["nodes"]["ask"]["reward"] = [{"mark": "den"}], "is no reward")


## A tap on a gift opens the closer look, and the talk waits.
func test_a_gift_can_be_looked_at() -> void:
	var w := _game("human")
	w.mission.quest = _quest()
	w.mission.quest._say(w, "elder", "thanks")
	var view := TalkView.new(PixelAssets.parse_font(asset("ui/font5x7.json")))
	view.follow(w, null, 0.1)
	view.hurry()
	view._choose("gift:padded_tunic")
	check(w.mission.talk != null and view._look == "padded_tunic", "open")
	check(view.back() and view._look == "", "closed, and the talk goes on")
	check(not view.back(), "nothing more to close")
	view.free()
