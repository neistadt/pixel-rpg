extends TestCase
## Bots, their recordings and the summary of their runs (docs/bot-runs.md).

const FOLDER := "user://test_bots"

var _rules: RunRules = null


func _shared() -> RunRules:
	if _rules == null:
		_rules = RunRules.new()
	return _rules


func _order(kind: String, foes: Array[String] = [], seed_value: int = 1) -> BotRun.Order:
	var o := BotRun.Order.new()
	o.kind = kind
	o.foes = foes
	o.seed_value = seed_value
	return o


## The world and gear [param r] is watched in, as [GameView] sets them up.
func _watched(r: RunRecording, gear: Equipment) -> GameWorld:
	var rules := _shared()
	gear.apply_dict(r.gear)
	var map := BotRun.arena_map() if r.arena.is_empty() else RunRecording.unpack_arena(r.arena)
	var w := GameWorld.new(map, Tuning.from_dict(r.tuning), rules.enemies, r.world_seed)
	w.pickup_defs = rules.pickups
	w.stats.defs = rules.stats
	w.look = r.look
	w.mission.book = rules.mission
	gear.give_to(w)
	if not r.land.is_empty():
		var folder := FOLDER.path_join("watched")
		r.unpack_land(folder)
		var plan := LandStore.stored_plan(folder, rules.world)
		plan.begin(str(r.look["race"]))
		var store := LandStore.new(plan, rules.world, rules.terrain, folder)
		store.scenery = rules.scenery
		store.homes = rules.homes
		store.home_kind = Homestead.kind_for(str(r.look["race"]), w.tuning().home_fits_race)
		store.tree_amount = w.tuning().tree_amount
		store.branch_amount = w.tuning().branch_amount
		store.add_dungeons(rules.dungeons)
		var stream := LandStream.new(store)
		stream.punctual = true
		stream.home = store.plan.tile_of(store.plan.start)
		if r.is_report():
			w.resume(stream, SavedGame.from_bytes(r.frames[0][2]))
		else:
			w.enter_land(stream, r.world_seed, stream.home)
	return w


func _watch(player: RunPlayer, w: GameWorld, gear: Equipment, steps: int) -> void:
	var swap := func() -> void:
		if gear.swap_set():
			gear.give_to(w)
			w.start_swap()
	for _i: int in steps:
		if player.done():
			return
		player.before_step(w, gear.ranged_active, swap)
		w.update(1.0 / player.run.step_rate)
		player.after_step(w)
		if player.waiting(w):
			OS.delay_msec(1)


func _same_end(a: GameWorld, b: GameWorld, what: String) -> void:
	near(a.player.x + a.map.origin.x * 16.0, b.player.x + b.map.origin.x * 16.0, 0.001, what + " x")
	near(a.player.y + a.map.origin.y * 16.0, b.player.y + b.map.origin.y * 16.0, 0.001, what + " y")
	eq(a.player.hp, b.player.hp, what + " hp")
	eq(a.enemies.size(), b.enemies.size(), what + " enemies")
	eq(a.leveling.total, b.leveling.total, what + " xp")


func _gear() -> Equipment:
	return Equipment.new(_shared().weapons, _shared().shields, _shared().arrows, _shared().armors)


func test_bots_and_plan_data() -> void:
	var book := _shared().bots
	check(book != null, "bots.json: " + PixelAssets.last_error)
	for id: String in ["clumsy", "average", "skilled"]:
		check(book.skill(id) != null, "skill " + id)
	near(book.skill("clumsy").distance_error, 9.0, 0.001, "camel case keys are read")
	check(book.skill("skilled").reaction < book.skill("average").reaction, "skilled reacts faster")
	check(book.style("bow").bow and not book.style("sword").bow, "styles")
	eq(BotSkill.parse("{\"styles\": [{\"id\": \"x\", \"points\": [\"luck\"]}]}"), null, "unknown stat")
	var plan: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://tools/balance_plan.json"))
	for target: String in ["beatSeconds", "groupCost", "bossTries", "firstLevelsMinutes"]:
		check((plan["targets"] as Dictionary).has(target), "target " + target)


func test_an_average_bot_wins_a_duel_and_logs_it() -> void:
	var run := BotRun.new(_order(BotRun.DUEL, ["slime"]), _shared())
	run.play()
	eq(run.result, "won", "result")
	var kinds: Dictionary = {}
	for r: PlayLog.Row in run.world.play_log.rows:
		kinds[r.kind] = true
		eq(r.cells().size(), PlayLog.COLUMNS.size(), "cells")
	for kind: String in ["attack", "hit", "beaten"]:
		check(kinds.has(kind), "logs " + kind)
	check(not run.recording.marks.is_empty(), "the fight is marked")


func test_every_run_ends() -> void:
	var o := _order(BotRun.DUEL, ["stone_slime"])
	o.limit = 1.0
	var run := BotRun.new(o, _shared())
	run.play()
	eq(run.result, "time up", "result")
	check(run.world.time < 1.0 + BotRun.AFTER + 0.1, "soon after the limit")


func test_a_recorded_fight_comes_out_the_same() -> void:
	var run := BotRun.new(_order(BotRun.GROUP, ["red_slime", "hopper", "pip"], 3), _shared())
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	check(r != null, "reads back")
	eq(r.steps, run.step, "steps")
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, r.steps + 10)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	_same_end(w, run.world, "end")


func test_watching_can_jump_and_snapshots_put_it_right() -> void:
	var run := BotRun.new(_order(BotRun.GROUP, ["red_slime", "brute"], 5), _shared())
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, 100)
	# As if this device had played differently.
	w.player.x += 9.0
	_watch(player, w, gear, 200)
	check(player.corrections >= 1, "noticed")
	player.jump(w, r.steps / 2)
	_watch(player, w, gear, r.steps)
	_same_end(w, run.world, "after a jump")
	player.jump(w, 0)
	_watch(player, w, gear, 1)
	eq(player.step, 1, "from the start again")


func test_a_recorded_journey_comes_out_the_same_with_land_made_beside_the_game() -> void:
	var o := _order(BotRun.JOURNEY, [], 5)
	o.limit = 25.0
	var run := BotRun.new(o, _shared(), FOLDER)
	run.play()
	var r := RunRecording.from_bytes(run.recording.to_bytes())
	run.clean_up()
	check(r.land.has(LandStore.PLAN_FILE), "brings its land")
	var gear := _gear()
	var w := _watched(r, gear)
	var player := RunPlayer.new(r)
	_watch(player, w, gear, r.steps + 20000)
	check(player.done(), "plays to the end")
	eq(player.corrections, 0, "corrections")
	_same_end(w, run.world, "end")
	w.land.finish()


func test_bad_recordings_are_refused() -> void:
	eq(RunRecording.from_bytes(PackedByteArray()), null, "empty")
	eq(RunRecording.from_bytes("not a recording at all".to_utf8_buffer()), null, "text")
	eq(RunRecording.from_bytes(var_to_bytes([RunRecording.FORMAT + 1, 10, PackedByteArray([1])])), null, "another format")
	eq(RunRecording.from_bytes(var_to_bytes([RunRecording.FORMAT, RunRecording.MOST_BYTES + 1, PackedByteArray([1])])), null, "too large")
	# Land files stay in their folder.
	var r := RunRecording.new()
	r.land = {"../escaped.bin": PackedByteArray([1]), "fine.bin": PackedByteArray([1])}
	r.unpack_land(FOLDER.path_join("land"))
	check(FileAccess.file_exists(FOLDER.path_join("land/fine.bin")), "fine")
	check(not FileAccess.file_exists(FOLDER.path_join("escaped.bin")), "outside")


func _row(t: float, kind: String, what: String, amount: float, hp: int) -> PlayLog.Row:
	var r := PlayLog.Row.new()
	r.t = t
	r.kind = kind
	r.what = what
	r.amount = amount
	r.hp = hp
	r.hp_max = 5
	return r


func test_fights_are_found_in_the_log() -> void:
	var rows: Array[PlayLog.Row] = [_row(1.0, "attack", "swing", 0.0, 5), _row(2.0, "hurt", "slime bump", 1.0, 4), _row(3.0, "hit", "slime", 1.0, 4),
		_row(4.0, "beaten", "slime", 3.0, 4), _row(30.0, "hit", "big", 1.0, 4), _row(31.0, "hurt", "big fist", 4.0, 0), _row(31.0, "died", "big fist", 0.0, 0)]
	var fights := FightList.of(rows, ["big"])
	eq(fights.size(), 2, "fights")
	eq(fights[0].hp_start, 5, "health before")
	near(fights[0].cost(), 0.2, 0.001, "cost")
	near(fights[0].seconds(), 2.0, 0.001, "seconds")
	eq(fights[0].beaten, 1, "beaten")
	check(fights[1].boss and fights[1].died, "a lost boss fight")
	eq(fights[1].cells(2).size(), FightList.COLUMNS.size(), "cells")


func test_the_summary_says_what_is_off() -> void:
	var runs: Array[Dictionary] = []
	var fights: Array[Dictionary] = []
	for i: int in 4:
		runs.append({"run": "d%d" % i, "kind": "duel", "skill": "average", "style": "sword", "foes": "slime", "result": "won"})
		fights.append({"run": "d%d" % i, "start": "1", "seconds": "1.5", "hp_lost": "0", "hp_max": "5", "beaten": "1"})
		runs.append({"run": "b%d" % i, "kind": "boss", "skill": "average", "style": "sword", "foes": "", "result": "died" if i > 0 else "boss beaten"})
	var report := RunReport.new(runs, fights, {"beatSeconds": [3.0, 6.0], "bossTries": [2.0, 4.0]})
	near(report.tries({"kind": "boss"}), 4.0, 0.001, "tries")
	var found := report.findings()
	eq(found.size(), 1, "findings %s" % str(found))
	check(found[0].contains("slime 1.5 s"), found[0])
	eq(RunReport.rows_of("a,b\n1,2\n")[0], {"a": "1", "b": "2"}, "csv")


func test_a_bot_leaves_what_is_too_hard_until_it_is_stronger() -> void:
	var plan := BotPlan.new(3)
	check(not plan.lost_to(BotPlan.BOSS, 2, 10.0) and not plan.lost_to(BotPlan.BOSS, 2, 20.0), "tries again")
	check(not plan.lost_to(BotPlan.BOSS, 3, 30.0), "a level later the count starts over")
	plan.lost_to(BotPlan.BOSS, 3, 40.0)
	check(plan.lost_to(BotPlan.BOSS, 3, 50.0), "enough")
	check(plan.too_hard(BotPlan.BOSS, 3) and not plan.too_hard(BotPlan.BOSS, 4), "until the next level")
	eq(plan.decisions(), "boss@50s:lv3", "for the data")
	var cell := Vector2i(4, 5)
	check(not plan.avoids(cell, 3), "its dungeon is still worth exploring")
	plan._seen_all[Vector3i(4, 5, 1)] = true
	check(plan.avoids(cell, 3) and not plan.avoids(cell, 4), "until it has seen it all")


func test_a_bot_grinds_only_when_exploring_is_too_hard_too() -> void:
	var run := BotRun.new(_order(BotRun.DUEL, ["slime"]), _shared())
	var plan := BotPlan.new(1)
	eq(plan.doing(run.world), BotPlan.GOAL, "first the goal")
	plan.lost_to(BotPlan.BOSS, 1, 0.0)
	eq(plan.doing(run.world), BotPlan.EXPLORE, "then exploring")
	plan.lost_to(BotPlan.LAND, 1, 0.0)
	eq(plan.doing(run.world), BotPlan.GRIND, "grinding comes last")
	run.world.leveling.level = 2
	eq(plan.doing(run.world), BotPlan.GOAL, "stronger: back to the goal")


func test_a_bot_heeds_the_warning_of_what_killed_it() -> void:
	var run := BotRun.new(_order("duel", ["wild_boar"]), _shared())
	var w := run.world
	var boar := Actors.Enemy.new(w.def_by_id("wild_boar"), w.player.x + 60.0, w.player.y)
	boar.mood = Actors.Enemy.Mood.WARN
	check(not run.bot.heeds(w, boar), "a new kind is worth a try")
	run.bot.learn(w, _row(1.0, "died", "wild_boar bump", 1, 0))
	check(run.bot.heeds(w, boar), "not after it killed the hero")
	w.leveling.level += 1
	check(not run.bot.heeds(w, boar), "a level stronger it tries again")
	w.player.hp = 1
	check(run.bot.heeds(w, boar), "but not badly hurt")
	boar.mood = Actors.Enemy.Mood.ANGRY
	check(not run.bot.heeds(w, boar), "one that attacks can't be left alone")


func test_a_bot_finds_its_way_back() -> void:
	var plan := BotPlan.new(3)
	# East, then north around a lake, with a dead end on the way.
	for x: int in range(0, 101, 5):
		plan.walked(Vector2i(x, 0))
	for y: int in range(0, 61, 5):
		plan.walked(Vector2i(100, y))
	var way := plan.way_back(Vector2i(100, 60), Vector2i(1, 1))
	eq(way[0], Vector2i(100, 60), "from here")
	eq(way[-1], Vector2i(0, 0), "to there")
	check(way.has(Vector2i(100, 0)), "around the corner")
	plan.walked(Vector2i(500, 500))
	eq(plan.way_back(Vector2i(500, 500), Vector2i(0, 0)).size(), 0, "no way to where it was carried from")


func test_a_batch_that_is_playing_shows_how_far_it_is() -> void:
	var live := LiveBatch.new()
	var over: Array[bool] = []
	live.over.connect(func() -> void: over.append(true))
	live.point_to("", 1000.0)
	eq(live.line(), "", "nothing plays")
	var pointer := "{\"format\": 1, \"batch\": 7, \"machines\": 2, \"started\": 900}"
	live.point_to(pointer, 1000.0)
	eq(live.line(), "A NEW BATCH IS STARTING", "no results yet")
	live.add_results(0, "{\"format\": 1, \"done\": 3, \"won\": 1, \"total\": 20, \"runs\": [{\"file\": \"a.run\"}]}")
	live.add_results(1, "{\"format\": 1, \"done\": 4, \"won\": 0, \"total\": 20, \"runs\": []}")
	live.add_results(1, "broken")
	eq(live.line(), "PLAYING 7 OF 20, 1 BOSS BEATEN", "all machines together")
	eq(live.runs()[0]["release"], "bot-runs-7", "from the batch's own release")
	live.point_to(pointer, 1010.0)
	check(over.is_empty() and live.runs().size() == 1, "still playing")
	live.point_to("", 1020.0)
	check(over.size() == 1 and live.line() == "", "done")
	live.point_to(pointer, 900.0 + LiveBatch.TOO_OLD + 1.0)
	eq(live.line(), "", "one that was left behind doesn't count")
	live.free()


func _stored_worlds() -> PackedStringArray:
	return DirAccess.get_directories_at("user://worlds") if DirAccess.dir_exists_absolute("user://worlds") else PackedStringArray()


func test_a_live_bot_plays_a_world_that_is_not_stored() -> void:
	var rules := _shared()
	var bot := LiveBot.new(rules.bots.skill("average"), rules.bots, 5)
	var gear := _gear()
	var w := GameWorld.new(BotRun.arena_map(), rules.tuning.duplicate_tuning(), rules.enemies, bot.run.world_seed)
	w.pickup_defs = rules.pickups
	w.stats.defs = rules.stats
	gear.give_to(w)
	bot.begin(w, 120)
	var plan := LandStore.plan_for("", rules.world, WorldPlanner.Options.from_tuning(w.tuning()), 5)
	var store := LandStore.new(plan, rules.world, rules.terrain, "")
	store.scenery = rules.scenery
	store.homes = rules.homes
	store.add_dungeons(rules.dungeons)
	var stream := LandStream.new(store)
	stream.home = plan.tile_of(plan.start)
	var worlds := _stored_worlds()
	w.enter_land(stream, 5, stream.home)
	var from := Vector2.INF
	for _i: int in 20000:
		if bot.step >= 120 * 12:
			break
		_watch(bot, w, gear, 1)
		if from == Vector2.INF and bot.step == 1:
			from = Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * 16.0
	near(float(bot.step), 120.0 * 12.0, 0.1, "12 seconds, not counting the land's making")
	check(from.distance_to(Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * 16.0) > 60.0, "it goes somewhere")
	check(bot.progress().begins_with("0:12"), bot.progress())
	w.save_land()
	stream.finish()
	eq(_stored_worlds(), worlds, "no new world is kept")
	eq(bot.run.gear, Equipment.NOTHING, "starts with nothing, like everybody")
	eq(RunCard.texts({"kind": RunCard.LIVE, "skill": "clumsy"}, false), ["clumsy", "misses a lot"], "its card")


func test_a_scout_wants_what_is_dark_and_new() -> void:
	var size := 60
	var state := PackedByteArray()
	state.resize(size * size)
	for y: int in size:
		for x: int in 30:
			state[y * size + x] = WorldChart.SEEN
	near(BotScout._darkness(state, size, size, Vector2i(12, 30)), 0.0, 0.001, "all known around")
	check(BotScout._darkness(state, size, size, Vector2i(29, 30)) > 0.35, "the edge of the dark")
	var plan := BotPlan.new(3)
	for x: int in range(0, 200, 10):
		plan.walked(Vector2i(x, 0))
	check(plan.was_near(Vector2i(20, 5)) and not plan.was_near(Vector2i(190, 5)) and not plan.was_near(Vector2i(20, 60)), "been there")
	var rng := RandomNumberGenerator.new()
	var scout := BotScout.new(rng, plan, Vector2(200.0, 100.0))
	var frog := Actors.Enemy.new(_shared().enemy("frog"), 0.0, 0.0)
	scout._saw(frog)
	scout._saw(frog)
	eq(scout._looked["frog"], 1, "one frog is one frog")


func test_a_bot_follows_the_shore_it_wakes_up_on() -> void:
	var o := _order(BotRun.JOURNEY, [], 3)
	o.limit = 25.0
	# An open beach, without the first one's rocks around it.
	var rules := RunRules.new()
	rules.scenery.cove = null
	rules.mission = null
	rules.bots.skill("average").curious = 0.0
	var run := BotRun.new(o, rules, FOLDER)
	var aims: Dictionary = {}
	while not run.done():
		run.advance()
		aims[run.bot.doing] = int(aims.get(run.bot.doing, 0)) + 1
	run.clean_up()
	check(aims.has("water"), "what it did: %s" % str(aims))


## From the signpost to the ruins, without being told.
func test_a_bot_does_the_first_mission() -> void:
	# On 1 it loses to the guardian and trains for longer than this looks on.
	var o := _order(BotRun.JOURNEY, [], 2)
	o.style = "sword"
	o.limit = 400.0
	var run := BotRun.new(o, _shared(), FOLDER)
	while not run.done() and not run.world.mission.quest.is_over():
		run.advance()
	run.clean_up()
	var did := run.world.play_log.rows.map(func(r: PlayLog.Row) -> String: return r.kind + " " + r.what)
	for what: String in ["child met", "child home", "talk offer", "mission shield old_shield", "lesson blocked", "mission reached ruins",
			"mission guardian beaten", "mission chest padded_tunic", "mission den open", "pet friend", "mission stage done"]:
		check(did.has(what), what)


func _learning(style: String = "mix") -> BotLearning:
	return BotLearning.new(_shared().bots.skill("average"), _shared().bots.style(style), _shared().bots.pace)


func test_a_new_bot_is_clumsy_and_only_moves_and_taps() -> void:
	var best := _shared().bots.skill("average")
	var l := _learning()
	var s := l.skill()
	check(s.aim_error > best.aim_error * 2.0 and s.reaction > best.reaction and s.notices < best.notices * 0.5, "clumsy")
	eq([s.blocks, s.dashes, s.charges], [0.0, 0.0, 0.0], "doesn't know these")
	eq(l.found_text(), "-auto_aim -shield -dash -charge -swap -swipe", "nothing yet")
	eq(_learning("sword").found_text(), "-auto_aim -shield -dash -charge", "no bow, nothing to find out about it")
	l.fought = 100000.0
	near(l.skill().aim_error, best.aim_error, 0.01, "as good as it gets")


func test_a_bot_finds_out_and_gets_used_to_it() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var l := _learning()
	var tries := 0
	while not l.saw(BotLearning.DASH, 12.0, rng) and tries < 100:
		tries += 1
	check(l.knows(BotLearning.DASH), "found")
	eq(l.newest, BotLearning.DASH, "newest")
	check(l.found_text().contains("dash@12s"), l.found_text())
	var first := l.skill().dashes
	check(first > 0.0, "tries it")
	for _i: int in 30:
		check(not l.saw(BotLearning.DASH, 20.0, rng), "only news once")
	check(l.skill().dashes > first * 2.0, "uses it more")
	check(not _learning("sword").saw(BotLearning.SWAP, 1.0, rng), "nothing to swap")


func test_fights_at_a_higher_level_start_with_practice() -> void:
	var rng := RandomNumberGenerator.new()
	var known: Array[int] = []
	for level: int in [1, 5]:
		var n := 0
		for i: int in 40:
			rng.seed = i
			var l := _learning()
			l.start_at(level, rng)
			n += l.found.size()
		known.append(n)
	check(known[1] > known[0] * 1.5, "found by level 1 and 5: %s" % str(known))


func test_the_summary_says_what_bots_find_out() -> void:
	var runs: Array[Dictionary] = []
	for learned: String in ["dash@60s -charge", "dash@180s -charge -swap"]:
		runs.append({"run": learned, "kind": "journey", "skill": "average", "style": "mix", "foes": "", "result": "time up", "start_level": "1", "dungeon_at": "-1", "deaths": "0", "seconds": "600", "killers": "", "level": "2", "learned": learned})
	var fights: Array[Dictionary] = []
	var page := RunReport.new(runs, fights, {}).text("t")
	check(page.contains("dash 2 of 2 (after 2 min), charge 0 of 2 (after - min), swap 0 of 1"), page)


func test_watching_says_what_a_bot_finds_out() -> void:
	var r := RunRecording.new()
	r.step_rate = 60
	r.steps = 6000
	r.marks = [[600, RunPlayer.LEARNED + BotLearning.DASH]]
	var player := RunPlayer.new(r)
	player.step = 599
	check(not player.progress().contains("FOUND OUT"), "not yet")
	player.step = 700
	check(player.progress().contains("FOUND OUT: DASHING"), player.progress())
	player.step = 1200
	check(not player.progress().contains("FOUND OUT"), "for a moment")


func test_a_bot_takes_its_time_on_the_first_beach() -> void:
	# Two worlds together, since one with much to do right away leaves little time for it.
	var aims: Dictionary = {}
	for seed_value: int in [3, 4]:
		var o := _order(BotRun.JOURNEY, [], seed_value)
		o.limit = 60.0
		var run := BotRun.new(o, _shared(), FOLDER)
		while not run.done():
			run.advance()
			aims[run.bot.doing] = int(aims.get(run.bot.doing, 0)) + 1
		run.clean_up()
	check(int(aims.get("stroll", 0)) > 120 * 4 * 2, "looks around where it woke up: %s" % str(aims))
	check(int(aims.get("stroll", 0)) < 120 * 50 * 2, "but not all the time: %s" % str(aims))


func test_tracks_count_going_back_and_forth() -> void:
	var on := BotTracks.new()
	for x: int in 60:
		on.at(Vector2i(x, 0), x * 0.2, "stroll")
	eq([on.came, on.again], [20, 0], "straight on")
	var pacing := BotTracks.new()
	for i: int in 120:
		pacing.at(Vector2i(absi(i % 60 - 30), 0), i * 0.2, "stroll")
	check(pacing.share() > 0.5, "back and forth: %s" % pacing.share())
	var later := BotTracks.new()
	for i: int in 60:
		later.at(Vector2i(absi(i - 30), 0), i * 10.0, "stroll")
	check(later.share() < 0.3, "much later is no pacing: %s" % later.share())
	on.at(Vector2i(500, 0), 13.0, "stroll")
	on.at(Vector2i(0, 0), 14.0, "stroll")
	eq(on.again, 0, "carried off: starts over")


func test_bots_dont_pace_over_the_same_patch() -> void:
	var strolled := Vector2i.ZERO
	# With an errand to run there is no time to stroll.
	var rules := RunRules.new()
	rules.mission = null
	for seed_value: int in [1, 3, 5]:
		var o := _order(BotRun.JOURNEY, [], seed_value)
		o.limit = 60.0
		var run := BotRun.new(o, rules, FOLDER)
		while not run.done():
			run.advance()
		run.clean_up()
		strolled += run.tracks.by_doing.get("stroll", Vector2i.ZERO)
	check(strolled.x > 40, "strolls: %s" % strolled)
	check(strolled.y < strolled.x * 0.2, "over fresh ground: %s" % strolled)


func test_bots_tap_some_tips_away_and_learn_nothing_from_them() -> void:
	var book := _shared().bots
	check(book.skill("clumsy").skips_tips > book.skill("average").skips_tips and book.skill("average").skips_tips > book.skill("skilled").skips_tips, "the clumsy ones most")
	for skips: float in [0.0, 1.0]:
		var how := BotSkill.new()
		how.skips_tips = skips
		var w := BotRun.new(_order(BotRun.DUEL, ["frog"], 1), _shared(), FOLDER).world
		w.tips.book = _shared().tips
		var bot := Bot.new(how, book.style("sword"), book.view, 60, 1, book.pace)
		w.play_log.rows.clear()
		w.note("tip", "dash")
		eq(bot.learn(w, w.play_log.rows[0]), skips == 0.0, "learns from it")
		eq(bot.learning.knows(BotLearning.DASH), skips == 0.0, "knows how to dash")
		eq(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == Tips.SKIPPED and r.what == "dash"), skips == 1.0, "noted")
		w.note("tip", "on")
		bot.learn(w, w.play_log.rows[-1])
		eq(bot.learning.skipped.size(), int(skips), "the switch is no tip")


func test_the_summary_says_which_tips_were_tapped_away() -> void:
	var runs: Array[Dictionary] = []
	for skipped: String in ["dash spin", "", "dash"]:
		runs.append({"run": skipped, "kind": "journey", "skill": "average", "style": "mix", "foes": "", "result": "time up", "start_level": "1", "dungeon_at": "-1", "deaths": "0", "seconds": "600", "killers": "", "level": "2", "skipped": skipped})
	var fights: Array[Dictionary] = []
	var page := RunReport.new(runs, fights, {}).text("t")
	check(page.contains("Tips tapped away unread: dash 2 of 3, spin 1 of 3."), page)


func test_the_card_of_a_run_says_how_it_went_and_on_which_build() -> void:
	var run := {"kind": "journey", "skill": "average", "style": "mix", "result": "boss beaten", "seconds": 792.0, "deaths": 1, "level": 4, "dungeon_at": 410.0, "build": 1286, "played": 0}
	eq(RunCard.texts(run, false), ["boss beaten", "average", "LV 4, 1 death", "build 1286"], "journey")
	eq(RunCard.texts(run, true), ["boss beaten", "average", "LV 4, 1 death", "dungeon at 6:50", "build 1286"], "picked: more")
	run = {"kind": "group", "skill": "clumsy", "style": "bow", "result": "died", "foes": "red_slime pip hopper", "level": 1, "hp": 0, "hp_max": 5}
	eq(RunCard.texts(run, false), ["died", "clumsy", "red slime + pip +", "hopper"], "group, from an older list")
	run["build"] = 1300
	run["played"] = 1798077900
	var lines := RunCard.texts(run, true)
	check(lines[-2].begins_with("build 1300 Dec ") and lines[-1].begins_with("at ") and lines[-1].ends_with("M"), str(lines))


func test_the_newest_build_comes_first() -> void:
	var runs: Array[Dictionary] = [{"run": "none", "played": 90}, {"run": "a", "build": 1286, "played": 50}, {"run": "b", "build": 1288, "played": 10}, {"run": "c", "build": 1288, "played": 20}]
	eq(RunsView.newest_first(runs).map(func(r: Dictionary) -> String: return r["run"]), ["c", "b", "a", "none"], "order")


func test_times_read_like_a_clock() -> void:
	eq(ReplayBar.date({"month": 12, "day": 24, "hour": 0, "minute": 5}), "Dec 24, 12:05 AM", "midnight")
	eq(ReplayBar.date({"month": 1, "day": 2, "hour": 20, "minute": 30}), "Jan 2, 8:30 PM", "evening")


func test_every_recorded_journey_starts_with_nothing() -> void:
	var o := _order(BotRun.JOURNEY)
	o.style = "mix"
	var run := BotRun.new(o, _shared(), FOLDER)
	check(run.world.weapon.unarmed and not run.world.has_shield() and not run.gear.can_swap(), "bare hands: %s" % [[run.world.weapon.unarmed, run.world.has_shield(), run.gear.can_swap()]])
	run.world.land.finish()
	run.clean_up()


func test_the_summary_lists_journeys_by_skill() -> void:
	var runs: Array[Dictionary] = []
	for skill: String in ["clumsy", "skilled", "skilled"]:
		runs.append({"run": skill, "kind": "journey", "skill": skill, "style": "sword", "foes": "", "result": "boss beaten", "start_level": "1", "dungeon_at": "60" if skill == "skilled" else "-1", "deaths": "3", "seconds": "600", "killers": "", "level": "2"})
	var fights: Array[Dictionary] = []
	var page := RunReport.new(runs, fights, {}).text("t")
	check(page.contains("| clumsy | 0 of 1 | 1 of 1 | 3 | 10 |") and page.contains("| skilled | 2 of 2 | 2 of 2 | 3 | 10 |"), page)
	check(not page.contains("clumsy sword"), "no fights, no row")
