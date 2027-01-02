class_name RunReport
extends RefCounted
## Sums up many runs on one page: what is outside the targets first, then a few small tables. It
## is written to be read by an agent with few tokens (and by David on his phone); everything
## behind it is in the CSV files next to it (docs/bot-runs.md).

## Fewer runs than this say nothing.
const ENOUGH := 3

## Rows of runs.csv and fights.csv, as column -> text.
var runs: Array[Dictionary] = []
var fights: Array[Dictionary] = []
## tools/balance_plan.json's targets: name -> [least, most].
var targets: Dictionary = {}
var _by_id: Dictionary = {}


static func rows_of(csv: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lines := csv.split("\n", false)
	if lines.is_empty():
		return out
	var names := lines[0].split(",")
	for i: int in range(1, lines.size()):
		var cells := lines[i].split(",")
		var row: Dictionary = {}
		for k: int in mini(names.size(), cells.size()):
			row[names[k]] = cells[k]
		out.append(row)
	return out


static func median(list: Array[float]) -> float:
	if list.is_empty():
		return NAN
	var sorted: Array[float] = list.duplicate()
	sorted.sort()
	var m := sorted.size() / 2
	return sorted[m] if sorted.size() % 2 == 1 else (sorted[m - 1] + sorted[m]) / 2.0


func _init(run_rows: Array[Dictionary], fight_rows: Array[Dictionary], goals: Dictionary) -> void:
	runs = run_rows
	fights = fight_rows
	targets = goals
	for r: Dictionary in runs:
		_by_id[r["run"]] = r


## The runs that match all of [param what] (column -> text).
## The runs that are like [param what]. Those that walk past the first mission only show how the beginning goes,
## so they are left out unless asked for.
func pick(what: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in runs:
		if r["style"] == BotRun.PASSER and not what.has("style"):
			continue
		if what.keys().all(func(key: String) -> bool: return r[key] == what[key]):
			out.append(r)
	return out


func _share(list: Array[Dictionary], result: String) -> float:
	var n := 0
	for r: Dictionary in list:
		n += int(r["result"] == result)
	return float(n) / list.size() if not list.is_empty() else NAN


## The fights of [param list], put together per run: [seconds, share of health lost].
func _whole_fights(list: Array[Dictionary]) -> Array[Array]:
	var ids: Dictionary = {}
	for r: Dictionary in list:
		ids[r["run"]] = true
	var sums: Dictionary = {}
	for f: Dictionary in fights:
		if not ids.has(f["run"]):
			continue
		var s: Array = sums.get(f["run"], [INF, 0.0, 0.0])
		var start := float(f["start"])
		sums[f["run"]] = [minf(s[0], start), maxf(s[1], start + float(f["seconds"])), float(s[2]) + float(f["hp_lost"]) / maxf(1.0, float(f["hp_max"]))]
	var out: Array[Array] = []
	for id: String in sums:
		out.append([sums[id][1] - sums[id][0], sums[id][2]])
	return out


## Median seconds from the first blow to the last, of the fights that were won.
func beat_seconds(what: Dictionary) -> float:
	var times: Array[float] = []
	for f: Array in _whole_fights(pick(what).filter(func(r: Dictionary) -> bool: return r["result"] == "won")):
		times.append(f[0])
	return median(times)


## Median share of all health that a fight costs (lost = 1 at least).
func cost(what: Dictionary) -> float:
	var shares: Array[float] = []
	for f: Array in _whole_fights(pick(what)):
		shares.append(f[1])
	return median(shares)


## How many tries a win takes on average (INF: never won).
func tries(what: Dictionary) -> float:
	var won := _share(pick(what), "boss beaten")
	return NAN if is_nan(won) else INF if won == 0.0 else 1.0 / won


## Minutes of play per level gained in the journeys.
func minutes_per_level(what: Dictionary) -> float:
	var minutes := 0.0
	var levels := 0
	for r: Dictionary in pick(what):
		minutes += float(r["seconds"]) / 60.0
		levels += int(r["level"]) - int(r["start_level"])
	return NAN if minutes == 0.0 else INF if levels == 0 else minutes / levels


func _values(column: String, kind: String) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in runs:
		if r["kind"] == kind and not out.has(r[column]):
			out.append(r[column])
	return out


# ------------------------------------------------------------------ the page

func text(title: String) -> String:
	var out: Array[String] = ["# " + title, ""]
	var flags := findings()
	out.append("Outside the targets (average player):" if not flags.is_empty() else "Everything is within the targets (average player).")
	for f: String in flags:
		out.append("- " + f)
	out.append("")
	_add_bots(out)
	_add_enemies(out)
	_add_journeys(out)
	_add_beginnings(out)
	out.append("Everything behind this: runs.csv, fights.csv, events.csv (docs/bot-runs.md says how to search them).")
	return "\n".join(out) + "\n"


## What is outside the targets, for the average player.
func findings() -> Array[String]:
	var out: Array[String] = []
	var quick: Array[String] = []
	var slow: Array[String] = []
	for foe: String in _values("foes", BotRun.DUEL):
		if _how_many(foe) > 1:
			continue
		var s := beat_seconds({"kind": BotRun.DUEL, "skill": "average", "foes": foe})
		var side := _side(s, "beatSeconds")
		if side != 0:
			(quick if side < 0 else slow).append("%s %s s" % [foe, _num(s)])
	if not quick.is_empty():
		out.append("Beaten too quickly (%s): %s" % [_goal("beatSeconds", "s"), ", ".join(quick)])
	if not slow.is_empty():
		out.append("Take too long to beat (%s): %s" % [_goal("beatSeconds", "s"), ", ".join(slow)])
	var c := cost({"kind": BotRun.GROUP, "skill": "average"})
	if _side(c, "groupCost") != 0:
		out.append("A group costs too %s: %d%% of health (%d-%d%%)" % ["little" if _side(c, "groupCost") < 0 else "much", roundi(c * 100.0), roundi(targets["groupCost"][0] * 100.0), roundi(targets["groupCost"][1] * 100.0)])
	var t := tries({"kind": BotRun.BOSS, "skill": "average"})
	if _side(t, "bossTries") != 0:
		out.append("The boss is too %s: %s (%s)" % ["easy" if _side(t, "bossTries") < 0 else "hard", _tries_text(t), _goal("bossTries", "tries")])
	var m := minutes_per_level({"kind": BotRun.JOURNEY, "skill": "average"})
	if _side(m, "firstLevelsMinutes") != 0:
		out.append("The first levels come too %s: one per %s min (%s)" % ["quickly" if _side(m, "firstLevelsMinutes") < 0 else "slowly", _num(m), _goal("firstLevelsMinutes", "min")])
	return out


## How many of [param foe] a duel is against: some only come as a swarm.
func _how_many(foe: String) -> int:
	var beaten: Dictionary = {}
	for f: Dictionary in fights:
		if (_by_id.get(f["run"], {}) as Dictionary).get("foes") == foe and _by_id[f["run"]]["kind"] == BotRun.DUEL:
			beaten[f["run"]] = int(beaten.get(f["run"], 0)) + int(f["beaten"])
	return 1 if beaten.is_empty() else int(beaten.values().max())


func _side(value: float, target: String) -> int:
	if is_nan(value) or not targets.has(target):
		return 0
	return -1 if value < float(targets[target][0]) else 1 if value > float(targets[target][1]) else 0


func _goal(target: String, unit: String) -> String:
	return "want %s-%s %s" % [_num(targets[target][0]), _num(targets[target][1]), unit]


static func _num(n: float) -> String:
	return "-" if is_nan(n) else "never" if is_inf(n) else str(snappedf(n, 0.1)).trim_suffix(".0")


static func _percent(n: float) -> String:
	return "-" if is_nan(n) else "%d%%" % roundi(n * 100.0)


static func _tries_text(t: float) -> String:
	return "nobody beat it" if is_inf(t) else "%s tries for a win" % _num(t)


func _add_bots(out: Array[String]) -> void:
	out.append_array(["| Bot | Group won | Group cost | Boss tries |", "|---|---|---|---|"])
	for skill: String in ["clumsy", "average", "skilled"]:
		for style: String in ["sword", "bow", "mix"]:
			var who := {"skill": skill, "style": style}
			if pick(who.merged({"kind": BotRun.GROUP})).is_empty() and pick(who.merged({"kind": BotRun.BOSS})).is_empty():
				continue
			out.append("| %s %s | %s | %s | %s |" % [skill, style, _percent(_share(pick(who.merged({"kind": BotRun.GROUP})), "won")),
				_percent(cost(who.merged({"kind": BotRun.GROUP}))), _num(tries(who.merged({"kind": BotRun.BOSS})))])
	out.append("")


func _add_enemies(out: Array[String]) -> void:
	var foes := _values("foes", BotRun.DUEL)
	if foes.is_empty():
		return
	out.append_array(["One against one (average player):", "", "| Enemy | Seconds to beat: sword, bow, mix | Health lost | Won |", "|---|---|---|---|"])
	for foe: String in foes:
		var who := {"kind": BotRun.DUEL, "skill": "average", "foes": foe}
		var times: Array[String] = []
		for style: String in ["sword", "bow", "mix"]:
			times.append(_num(beat_seconds(who.merged({"style": style}))))
		var many := _how_many(foe)
		out.append("| %s | %s | %s | %s |" % [foe if many <= 1 else "%s (swarm of %d)" % [foe, many], ", ".join(times), _percent(cost(who)), _percent(_share(pick(who), "won"))])
	out.append("")


## How many met all three kinds of weapon before the first town (David, Jan 1: hard to miss), for those who take
## the first mission and those who walk past it.
func _add_beginnings(out: Array[String]) -> void:
	for style: String in _values("style", BotRun.JOURNEY):
		var all := pick({"kind": BotRun.JOURNEY, "style": style})
		var came := all.filter(func(r: Dictionary) -> bool: return float(r.get("town_at", -1.0)) >= 0.0)
		var left := came.filter(func(r: Dictionary) -> bool: return float(r["left_at"]) >= 0.0)
		var knew := came.filter(func(r: Dictionary) -> bool: return int(r["town_met"]) >= Skills.WAYS.size())
		var knew_after := left.filter(func(r: Dictionary) -> bool: return int(r["left_met"]) >= Skills.WAYS.size())
		var called := came.filter(func(r: Dictionary) -> bool: return int(r["callers"]) > 0)
		var ice: Array[float] = []
		var missions: Array[float] = []
		for r: Dictionary in all:
			if int(r.get("ice_s", -1)) >= 0:
				ice.append(float(r["ice_s"]))
			if float(r.get("first_mission_at", -1.0)) >= 0.0:
				missions.append(float(r["first_mission_at"]) / 60.0)
		if came.is_empty() and ice.is_empty() and missions.is_empty():
			continue
		out.append("Sword, bow and magic (%s, %d runs): %d came to the first town, %d of them had used all three; %d left it, %d of them had; somebody in town walked up to %d. Ice melted in %s s, the first mission took %s min (median)." %
			[style, all.size(), came.size(), knew.size(), left.size(), knew_after.size(), called.size(), _num(median(ice)), _num(median(missions))])
	out.append("")


func _add_journeys(out: Array[String]) -> void:
	var all := pick({"kind": BotRun.JOURNEY})
	if all.is_empty():
		return
	var found: Array[float] = []
	var deaths := 0
	var minutes := 0.0
	for r: Dictionary in all:
		if float(r["dungeon_at"]) >= 0.0:
			found.append(float(r["dungeon_at"]) / 60.0)
		deaths += int(r["deaths"])
		minutes += float(r["seconds"]) / 60.0
	out.append("Journeys (wander, find a dungeon, beat its boss; %d runs): %d found a dungeon (after %s min, median), %d beat a boss, one death every %s min." %
		[all.size(), found.size(), _num(median(found)), roundi(_share(all, "boss beaten") * all.size()), _num(minutes / deaths if deaths > 0 else INF)])
	_add_tracks(out, all)
	out.append_array(["", "| Journeys | Found a dungeon | Beat a boss | Deaths each | Min per level |", "|---|---|---|---|---|"])
	for skill: String in ["clumsy", "average", "skilled"]:
		var who := {"kind": BotRun.JOURNEY, "skill": skill}
		var some := pick(who)
		if some.is_empty():
			continue
		var by_found := some.filter(func(r: Dictionary) -> bool: return float(r["dungeon_at"]) >= 0.0)
		var died := 0
		for r: Dictionary in some:
			died += int(r["deaths"])
		out.append("| %s | %d of %d | %d of %d | %s | %s |" % [skill, by_found.size(), some.size(), roundi(_share(some, "boss beaten") * some.size()), some.size(),
			_num(float(died) / some.size()), _num(minutes_per_level(who))])
	out.append("")
	_add_leveling(out, all)
	_add_learning(out, all)
	var killers: Dictionary = {}
	for r: Dictionary in all:
		for by: String in str(r["killers"]).split(" ", false):
			killers[by] = int(killers.get(by, 0)) + 1
	var names: Array = killers.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(killers[a]) > int(killers[b]))
	if not names.is_empty():
		out.append("Killed by: " + ", ".join(names.slice(0, 8).map(func(n: String) -> String: return "%s %d" % [n, killers[n]])) + ".")
	out.append("")


## How much they went back and forth over the same ground (see [BotTracks]).
func _add_tracks(out: Array[String], all: Array[Dictionary]) -> void:
	var walked := 0
	var again := 0
	for r: Dictionary in all:
		walked += int(r.get("walked", 0))
		again += int(r.get("again", 0))
	if walked > 0:
		out.append("Of the ground they came to outdoors they had left %s less than a minute before (about 10%% is normal; much more is pacing)." % _percent(float(again) / walked))


## What was too hard for the bots, and what getting stronger took (see [BotPlan]).
func _add_leveling(out: Array[String], all: Array[Dictionary]) -> void:
	var gave_up: Dictionary = {}
	var explored := 0.0
	var ground := 0.0
	var seconds := 0.0
	for r: Dictionary in all:
		for what: String in str(r.get("gave_up", "")).split(" ", false):
			var name := what.get_slice("@", 0)
			gave_up[name] = int(gave_up.get(name, 0)) + 1
		explored += float(r.get("explore_s", 0.0))
		ground += float(r.get("grind_s", 0.0))
		seconds += float(r["seconds"])
	var parts: Array[String] = []
	for name: String in gave_up:
		parts.append("%s %d times" % [name, gave_up[name]])
	out.append("Too hard at first: %s. Getting stronger took %s of the time exploring and %s grinding." %
		[", ".join(parts) if not parts.is_empty() else "nothing", _percent(explored / seconds), _percent(ground / seconds)])
	var levels: Array[String] = []
	for skill: String in ["clumsy", "average", "skilled"]:
		var at: Array[float] = []
		for r: Dictionary in all:
			if r["skill"] == skill and r["result"] == "boss beaten":
				at.append(float(r["level"]))
		levels.append("%s %s" % [skill, _num(median(at))])
	out.append("Level when they beat the boss (median): %s." % ", ".join(levels))


## Which features the bots found out about by themselves (see [BotLearning]): what few find, or late,
## players may never find either.
func _add_learning(out: Array[String], all: Array[Dictionary]) -> void:
	var parts: Array[String] = []
	for f: String in BotLearning.FEATURES:
		var at: Array[float] = []
		var could := 0
		for r: Dictionary in all:
			for what: String in str(r.get("learned", "")).split(" ", false):
				if what.trim_prefix("-").get_slice("@", 0) != f:
					continue
				could += 1
				if not what.begins_with("-"):
					at.append(float(what.get_slice("@", 1)) / 60.0)
		if could > 0:
			parts.append("%s %d of %d (after %s min)" % [f, at.size(), could, _num(median(at))])
	if not parts.is_empty():
		out.append("Found out by themselves: %s." % ", ".join(parts))
	var skipped: Dictionary[String, int] = {}
	for r: Dictionary in all:
		for id: String in str(r.get("skipped", "")).split(" ", false):
			skipped[id] = skipped.get(id, 0) + 1
	if not skipped.is_empty():
		out.append("Tips tapped away unread: %s." % ", ".join(skipped.keys().map(func(id: String) -> String: return "%s %d of %d" % [id, skipped[id], all.size()])))
