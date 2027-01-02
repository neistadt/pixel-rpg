class_name BotRun
extends RefCounted
## One run of a [Bot] through the real rules ([GameWorld]), from start to end, with everything
## noted ([PlayLog]) and recorded ([RunRecording]). Every run ends: when its goal is reached, when
## a fight is lost, or when its time is up.

const DUEL := "duel"
const GROUP := "group"
const BOSS := "boss"
## Washed ashore, wanders, finds a dungeon and tries to beat its boss.
const JOURNEY := "journey"
## The style that says "not now" to the first mission and walks down the road to town ([member BotSkill.Style.passes]).
const PASSER := "passer"
## Longest runs, in seconds of the game's time.
const LIMITS: Dictionary = {DUEL: 60.0, GROUP: 90.0, BOSS: 240.0, JOURNEY: 1800.0}
## Goes on this long after the end, so that it can be seen.
const AFTER := 1.5
const AFTER_BOSS := 5.0
## Enemies start this far from the hero (tiles).
const APART := 8


## What to run.
class Order:
	extends RefCounted
	var kind: String = DUEL
	var skill: String = "average"
	var style: String = "sword"
	## Enemy ids (duel, group).
	var foes: Array[String] = []
	var level: int = 1
	var seed_value: int = 1
	## Seconds (0 = as [constant LIMITS] says).
	var limit: float = 0.0

	func id() -> String:
		var parts: Array[String] = [kind]
		if kind == DUEL and not foes.is_empty():
			parts.append(foes[0])
		parts.append_array([skill, style])
		if level > 1:
			parts.append("lv%d" % level)
		parts.append(str(seed_value))
		return "-".join(parts)


var order: Order
var rules: RunRules
var world: GameWorld
var gear: Equipment
var bot: Bot
var recording := RunRecording.new()
var tracks := BotTracks.new()
var result: String = ""
## Rule steps so far, and seconds each takes.
var step: int = 0
var dt: float
var deaths: int = 0
## Who beat the hero, and when a journey first came to a dungeon (s; -1 = never).
var killers: Array[String] = []
var dungeon_at: float = -1.0
## The first kinds of weapon used ("bow:95": what, and when in s), how many of them were known when it came to the
## first town and when it left again, how often somebody there walked up with one, how long it took to melt
## the first ice, and when the first mission was done (-1 = never).
var met: Array[String] = []
var town_at: float = -1.0
var town_met: int = 0
var left_at: float = -1.0
var left_met: int = 0
var callers: int = 0
var ice_seconds: int = -1
var mission_at: float = -1.0
var _ends_at: float = INF
var _folder: String
var _rows_read: int = 0
var _fight_until: float = -1.0
var _controls: HeroControls


## [param folder]: where a journey keeps its world while it runs.
func _init(to_do: Order, by: RunRules, folder: String = "user://bot_worlds") -> void:
	order = to_do
	rules = by
	_folder = folder.path_join(order.id())
	var tuning := rules.tuning.duplicate_tuning()
	dt = 1.0 / tuning.step_rate
	var journey := order.kind == JOURNEY
	if not journey:
		tuning.enemy_count = 0
	var map := boss_map() if order.kind == BOSS else arena_map()
	world = GameWorld.new(map, tuning, rules.enemies, order.seed_value)
	world.pickup_defs = rules.pickups
	world.stats.defs = rules.stats
	world.magic.book = rules.spells
	world.skills.book = rules.skills
	world.skills.apply(world)
	world.look = look_for(order.seed_value)
	world.play_log.on = true
	var style := rules.bots.style(order.style)
	bot = Bot.new(rules.bots.skill(order.skill), style, rules.bots.view, tuning.step_rate, hash([order.seed_value, order.skill, order.style, order.kind]), rules.bots.pace)
	gear = Equipment.new(rules.weapons, rules.shields, rules.arrows, rules.armors)
	gear.stories = rules.stories
	if not style.melee:
		gear.second_active = true
	if order.kind == JOURNEY and tuning.bare_start:
		# As everybody starts.
		gear.apply_dict(Equipment.NOTHING)
	gear.give_to(world)
	_give_level(style)
	world.refill_quiver()
	if journey:
		_wash_ashore()
	else:
		bot.start_at(order.level)
		recording.arena = RunRecording.pack_arena(map)
		_place_foes()
	recording.tuning = tuning.to_dict()
	recording.gear = gear.to_dict()
	recording.look = world.look
	recording.world_seed = order.seed_value
	recording.content = rules.texts
	recording.step_rate = tuning.step_rate


## The hero that plays the runs of this seed.
static func look_for(seed_value: int) -> Dictionary:
	return {"sex": "female" if seed_value % 2 == 0 else "male", "race": ["human", "elf", "orc"][posmod(seed_value, 3)], "seed": seed_value}


## An open room with a few pillars.
static func arena_map() -> DungeonMap:
	var map := _room(Vector2i(30, 22), Rect2i(1, 1, 28, 20))
	for at: Vector2i in [Vector2i(7, 5), Vector2i(21, 5), Vector2i(7, 15), Vector2i(21, 15)]:
		for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
			map._solid[(at.y + d.y) * map.width + at.x + d.x] = 1
	return map


## A small hall before a dungeon's boss room.
static func boss_map() -> DungeonMap:
	var map := _room(Vector2i(24, 28), Rect2i(6, 1, 12, 4))
	map._add_boss_room()
	return map


static func _room(size: Vector2i, open: Rect2i) -> DungeonMap:
	var solid := PackedByteArray()
	solid.resize(size.x * size.y)
	for i: int in solid.size():
		solid[i] = 0 if open.has_point(Vector2i(i % size.x, i / size.x)) else 1
	var middle := open.get_center()
	return DungeonMap.new(size.x, size.y, solid, middle.x, middle.y)


## Level and points, as if the bot had come this far.
func _give_level(style: BotSkill.Style) -> void:
	world.leveling.level = order.level
	var tries := 0
	while world.stats.left(order.level, world.tuning()) > 0 and tries < 200 and not style.points.is_empty():
		world.stats.place(world, style.points[tries % style.points.size()])
		tries += 1
	world.stats.apply(world)
	while world.skills.book != null and Bot.next_skill(world, style) != "":
		world.skills.learn(world, Bot.next_skill(world, style))
	world.player.hp = world.player.max_hp
	world.stamina.refill()
	world.play_log.rows.clear()


func _place_foes() -> void:
	var hero := Vector2(world.player.x, world.player.y)
	for id: String in order.foes:
		var def := rules.enemy(id)
		if def == null:
			push_error("No enemy '%s'" % id)
			continue
		# Swarms come as one.
		var n := (def.swarm.min_count + def.swarm.max_count) / 2 if def.swarm != null else 1
		var at := hero + Vector2.from_angle(world.rng().randf() * TAU) * APART * GridPhysics.TILE
		for _try: int in 40:
			if not GridPhysics.overlaps(world.map, at.x, at.y, def.radius, def.radius):
				break
			at = hero + Vector2.from_angle(world.rng().randf() * TAU) * APART * GridPhysics.TILE
		world.enemies.append(Actors.Enemy.new(def, at.x, at.y))
		if n > 1:
			world._spawn_swarm(def, at, n - 1)


## A new game in the larger world, like [method GameView.walk_world] starts one.
func _wash_ashore() -> void:
	clean_up()
	var plan := LandStore.plan_for(_folder, rules.world, WorldPlanner.Options.from_tuning(world.tuning()), order.seed_value, str(world.look["race"]))
	var stream := LandStream.new(LandStore.new(plan, rules.world, rules.terrain, _folder))
	stream.in_step = true
	stream.store.scenery = rules.scenery
	stream.store.homes = rules.homes
	stream.store.towns = rules.towns
	stream.store.tales = rules.tales
	stream.store.foods = rules.foods
	stream.store.home_kind = Homestead.kind_for(str(world.look["race"]), world.tuning().home_fits_race)
	world.mission.book = rules.mission
	stream.store.tree_amount = world.tuning().tree_amount
	stream.store.branch_amount = world.tuning().branch_amount
	stream.store.add_dungeons(rules.dungeons)
	stream.store.dungeon_floors = world.tuning().dungeon_floors
	stream.store.most_stairs = world.tuning().stairs_per_floor
	stream.home = plan.tile_of(plan.start)
	world.enter_land(stream, order.seed_value, stream.home)
	world.tips.book = rules.tips
	world.tips.restart(true)
	while stream.loading:
		world.update(0.0)


## Deletes the world a journey made.
func clean_up() -> void:
	if DirAccess.dir_exists_absolute(_folder):
		for file: String in DirAccess.get_files_at(_folder):
			DirAccess.remove_absolute(_folder.path_join(file))
		DirAccess.remove_absolute(_folder)


func done() -> bool:
	return world.time >= _ends_at


## Plays to the end.
func play() -> void:
	while not done():
		advance()
	finish()


## One rule step.
func advance() -> void:
	if step % RunRecording.FRAME_EVERY == 0 and not (world.land != null and world.land.loading):
		recording.add_frame(step, world, gear.second_active)
	_controls = bot.decide(world)
	recording.note_controls(step, _controls)
	_controls.apply(world, swap)
	world.update(dt)
	if town_at >= 0.0 and left_at < 0.0 and world.below == null and world.townsfolk.town() == null:
		left_at = world.time
		left_met = met.size()
	if world.below == null and world.land != null and not world.land.loading:
		tracks.at(BotGuide.cell_of(Vector2(world.player.x, world.player.y)) + world.map.origin, world.time, bot.doing)
	if world.swap_requested:
		world.swap_requested = false
		if gear.weapon().ranged:
			swap()
	step += 1
	_read_rows()
	if result == "":
		result = _outcome()
		if result != "":
			_ends_at = world.time + (AFTER_BOSS if result == "boss beaten" else AFTER)


## The other weapon, like the SWAP button.
func swap() -> void:
	if gear.swap_set():
		gear.give_to(world)
		world.start_swap()


func _outcome() -> String:
	if order.kind == JOURNEY:
		if not world.beaten.is_empty():
			return "boss beaten"
	elif deaths > 0:
		return "died"
	elif order.kind == BOSS:
		if not world.boss_alive():
			return "boss beaten"
	elif world.enemies.is_empty() and world.spawned.is_empty():
		return "won"
	var limit := order.limit if order.limit > 0.0 else float(LIMITS[order.kind])
	return "time up" if world.time >= limit else ""


## Marks what is worth jumping to.
func _read_rows() -> void:
	var rows := world.play_log.rows
	while _rows_read < rows.size():
		var r := rows[_rows_read]
		_rows_read += 1
		if bot.learn(world, r) and order.kind == JOURNEY:
			recording.marks.append([step, RunPlayer.LEARNED + bot.learning.newest])
		_note_beginning(r)
		if r.kind == "died":
			deaths += 1
			killers.append(r.what.get_slice(" ", 0))
			recording.marks.append([step, "died"])
			if order.kind == JOURNEY and bot.plan.lost(world):
				recording.marks.append([step, "too hard"])
		elif r.kind == "boss met":
			recording.marks.append([step, "boss"])
		elif r.kind == "place":
			recording.marks.append([step, r.what])
			if dungeon_at < 0.0 and r.what.begins_with("dungeon"):
				dungeon_at = r.t
		elif FightList.FIGHTING.has(r.kind):
			if r.t > _fight_until:
				recording.marks.append([step, "fight"])
			_fight_until = r.t + FightList.PAUSE


## How the hero met each kind of weapon (David, Jan 1: all of them before the first town).
func _note_beginning(r: PlayLog.Row) -> void:
	match r.kind:
		"weapon":
			met.append("%s:%d" % [r.what.trim_prefix("met "), roundi(r.t)])
		"town":
			if town_at < 0.0:
				town_at = r.t
				town_met = met.size()
		"caller":
			if r.what.ends_with("comes"):
				callers += 1
		"ice", "cart":
			if r.what == "gone" and ice_seconds < 0:
				ice_seconds = int(r.amount)
		"mission":
			if r.what == "stage done":
				mission_at = r.t


func finish() -> void:
	recording.steps = step
	recording.info = info()
	if world.land != null:
		world.land.finish()
		world.save_land()
		recording.pack_land(_folder, rules.terrain, rules.forts)


## A line about it, for lists and runs.csv.
func info() -> Dictionary:
	return {
		"run": order.id(), "kind": order.kind, "skill": order.skill, "style": order.style, "foes": " ".join(order.foes),
		"start_level": order.level, "seed": order.seed_value, "result": result, "seconds": snappedf(world.time, 0.1), "deaths": deaths,
		"level": world.leveling.level, "trees": world.skills.summary(), "xp": world.leveling.total, "hp": maxi(0, world.player.hp), "hp_max": world.player.max_hp,
		"dungeon_at": snappedf(dungeon_at, 0.1), "killers": " ".join(killers),
		"gave_up": bot.plan.decisions(), "explore_s": roundi(bot.plan.spent[BotPlan.EXPLORE]), "grind_s": roundi(bot.plan.spent[BotPlan.GRIND]),
		"learned": bot.learning.found_text(), "fought_s": roundi(bot.learning.fought),
		"walked": tracks.came, "again": tracks.again, "skipped": " ".join(bot.learning.skipped),
		"met": " ".join(met), "town_at": snappedf(town_at, 0.1), "town_met": town_met, "left_at": snappedf(left_at, 0.1), "left_met": left_met, "callers": callers, "ice_s": ice_seconds, "first_mission_at": snappedf(mission_at, 0.1),
	}
