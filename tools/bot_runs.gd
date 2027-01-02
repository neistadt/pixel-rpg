extends SceneTree
## Plays the balance runs (scripts/balance.sh; docs/bot-runs.md):
##   godot --headless --path . -s res://tools/bot_runs.gd -- --out=<folder> [--shard=0/4]
##     [--duels=6] [--groups=12] [--bosses=12] [--journeys=2] [--seed=1] [--minutes=30]
##     [--set=<tuning key>=<value>,...] [--only=<part of a run's name>]
## and then, once all shards are done, puts them together and writes the summary:
##   ... -- --out=<folder> --report
## The numbers are runs per kind of bot (three skills, three styles).

const PLAN := "res://tools/balance_plan.json"
const SKILLS: Array[String] = ["average", "clumsy", "skilled"]
const STYLES: Array[String] = ["sword", "bow", "mix"]
const RUN_COLUMNS: Array[String] = ["run", "kind", "skill", "style", "foes", "start_level", "seed", "result", "seconds", "deaths", "level", "xp", "hp", "hp_max", "dungeon_at", "killers", "gave_up", "explore_s", "grind_s", "learned", "fought_s", "walked", "again", "skipped", "trees", "met", "town_at", "town_met", "left_at", "left_met", "callers", "ice_s", "first_mission_at"]

var _args: Dictionary = {}
var _out: String = ""
var _plan: Dictionary = {}


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	_out = str(_args.get("out", "build/bot-runs"))
	_plan = PixelAssets.parse_json(PixelAssets.read_text(PLAN))
	DirAccess.make_dir_recursive_absolute(_out.path_join("replays"))
	if _args.has("report"):
		_report()
	else:
		_play()
	quit()


func _number(name: String, usual: int) -> int:
	return int(str(_args.get(name, usual)))


# ------------------------------------------------------------------ playing

func _orders(rules: RunRules) -> Array[BotRun.Order]:
	var out: Array[BotRun.Order] = []
	var first := _number("seed", 1)
	var common := rules.common_enemies()
	for skill: String in SKILLS:
		# The long ones first, so that all shards end at about the same time. Everybody starts with
		# nothing, so there is one style.
		for i: int in _number("journeys", 6):
			var o := _order(BotRun.JOURNEY, skill, LiveBot.STYLE, first + i)
			o.limit = _number("minutes", 30) * 60.0
			out.append(o)
		# Those who say "not now" to the first mission only have to get to town.
		for i: int in _number("passers", 2 if _number("journeys", 6) > 0 else 0):
			var o := _order(BotRun.JOURNEY, skill, BotRun.PASSER, first + i)
			o.limit = minf(_number("minutes", 30), 8) * 60.0
			out.append(o)
	for skill: String in SKILLS:
		for style: String in STYLES:
			for i: int in _number("bosses", 12):
				var o := _order(BotRun.BOSS, skill, style, first + i)
				o.level = int(_plan["bossLevel"])
				out.append(o)
			for i: int in _number("groups", 12):
				# The same groups for every bot.
				var o := _order(BotRun.GROUP, skill, style, first + i)
				o.foes = _group(common, first + i)
				out.append(o)
			for def: EnemyDef in common:
				for i: int in _number("duels", 6):
					var o := _order(BotRun.DUEL, skill, style, first + i)
					o.foes = [def.id]
					out.append(o)
	return out


static func _order(kind: String, skill: String, style: String, seed_value: int) -> BotRun.Order:
	var o := BotRun.Order.new()
	o.kind = kind
	o.skill = skill
	o.style = style
	o.seed_value = seed_value
	return o


func _group(common: Array[EnemyDef], seed_value: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["group", seed_value])
	var weights := PackedFloat32Array()
	for def: EnemyDef in common:
		weights.append(def.weight)
	var out: Array[String] = []
	for _i: int in int(_plan["groupSize"]):
		out.append(common[rng.rand_weighted(weights)].id)
	return out


func _play() -> void:
	var tweaks: Dictionary = {}
	for pair: String in str(_args.get("set", "")).split(",", false):
		var kv := pair.split("=")
		var value: Variant = JSON.parse_string(kv[1]) if kv.size() == 2 else null
		if not Tuning.FIELDS.has(kv[0]) or value == null:
			push_error("Can't set '%s'" % pair)
			return
		tweaks[kv[0]] = value
	var rules := RunRules.new(tweaks)
	var shard := str(_args.get("shard", "0/1")).split("/")
	var mine := int(shard[0])
	var only := str(_args.get("only", ""))
	var runs := _file("runs", mine)
	var fights := _file("fights", mine)
	var events := _file("events", mine)
	var bosses: Array[String] = []
	for def: EnemyDef in rules.enemies:
		if def.boss:
			bosses.append(def.id)
	var orders := _orders(rules)
	# For whoever shows how far it is (scripts/live_bot_runs.py).
	_write("total", str(orders.size()))
	for i: int in orders.size():
		var o := orders[i]
		if i % int(shard[1]) != mine or (only != "" and not o.id().contains(only)):
			continue
		var run := BotRun.new(o, rules, "user://bot_worlds")
		run.play()
		var info := run.info()
		# Only for the list and the recording: the data stays the same whenever it is played.
		var stamp := {"build": _number("build", 0), "played": int(Time.get_unix_time_from_system())}
		runs.store_line(_csv(RUN_COLUMNS.map(func(c: String) -> String: return str(info[c]))))
		runs.flush()
		var rows := run.world.play_log.rows
		var list := FightList.of(rows, bosses)
		for k: int in list.size():
			fights.store_line(o.id() + "," + _csv(list[k].cells(k + 1)))
		for r: PlayLog.Row in rows:
			events.store_line(o.id() + "," + _csv(r.cells()))
		if only != "" or _is_worth_watching(o):
			var f := FileAccess.open(_out.path_join("replays/%s.run" % o.id()), FileAccess.WRITE)
			run.recording.info.merge(stamp)
			f.store_buffer(run.recording.to_bytes())
			f.close()
			var about := FileAccess.open(_out.path_join("replays/%s.json" % o.id()), FileAccess.WRITE)
			about.store_string(JSON.stringify(info.merged(stamp)))
			about.close()
		run.clean_up()
		if o.kind == BotRun.JOURNEY or i % 50 == mine:
			print("%d/%d %s: %s after %d s" % [i + 1, orders.size(), o.id(), run.result, roundi(run.world.time)])
	runs.close()
	fights.close()
	events.close()
	print("shard %d done" % mine)


## Which recordings to keep: every journey, and one fight of each sort. Any other run can be
## played again, and comes out the same, with --only.
func _is_worth_watching(o: BotRun.Order) -> bool:
	return o.kind == BotRun.JOURNEY or (o.seed_value == _number("seed", 1) and (o.kind != BotRun.DUEL or (o.skill == "average" and o.style != "bow")))


func _file(name: String, shard: int) -> FileAccess:
	return FileAccess.open(_out.path_join("%s.%d.part" % [name, shard]), FileAccess.WRITE)


static func _csv(cells: Array) -> String:
	return ",".join(cells.map(func(c: Variant) -> String: return str(c).replace(",", ";").replace("\n", " ")))


# ------------------------------------------------------------------ the report

func _report() -> void:
	var fight_columns: Array[String] = ["run"]
	fight_columns.append_array(FightList.COLUMNS)
	var event_columns: Array[String] = ["run"]
	event_columns.append_array(PlayLog.COLUMNS)
	var runs := _join("runs", RUN_COLUMNS)
	var fights := _join("fights", fight_columns)
	_join("events", event_columns)
	var report := RunReport.new(RunReport.rows_of(runs), RunReport.rows_of(fights), _plan["targets"])
	var title := "Balance runs: %d fights, %d journeys" % [report.runs.size() - report.pick({"kind": BotRun.JOURNEY}).size(), report.pick({"kind": BotRun.JOURNEY}).size()]
	var tried := str(_args.get("set", ""))
	if tried != "":
		title += " (trying %s)" % tried
	var page := report.text(title)
	_write("summary.md", page)
	print(page)
	# What the phone lists (see [RunsView]).
	var list: Array[Dictionary] = []
	for file: String in DirAccess.get_files_at(_out.path_join("replays")):
		if file.ends_with(".json") and file != "runs.json":
			var path := _out.path_join("replays").path_join(file)
			var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			info["file"] = file.trim_suffix(".json") + ".run"
			info["bytes"] = FileAccess.get_file_as_bytes(path.trim_suffix(".json") + ".run").size()
			list.append(info)
			DirAccess.remove_absolute(path)
	_write("replays/runs.json", JSON.stringify({"format": RunRecording.FORMAT, "made": int(Time.get_unix_time_from_system()), "commit": str(_args.get("commit", "")), "runs": list}))


## Puts the shards' parts together into one CSV file, and returns it.
func _join(name: String, columns: Array[String]) -> String:
	var all := ",".join(columns) + "\n"
	for file: String in DirAccess.get_files_at(_out):
		if file.begins_with(name + ".") and file.ends_with(".part"):
			all += FileAccess.get_file_as_string(_out.path_join(file))
			DirAccess.remove_absolute(_out.path_join(file))
	_write(name + ".csv", all)
	return all


func _write(name: String, text: String) -> void:
	var f := FileAccess.open(_out.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()
