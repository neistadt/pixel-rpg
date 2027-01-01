class_name BotTestCase
extends TestCase
## What tests with bots and recordings share.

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
	w.magic.book = rules.spells
	w.skills.book = rules.skills
	w.skills.apply(w)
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
		player.before_step(w, gear.second_active, swap)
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
