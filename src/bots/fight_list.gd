class_name FightList
extends RefCounted
## The fights in a run, found in its [PlayLog]: a fight starts with the first blow either way and
## is over once none has landed for a while. Works the same whoever plays.

## Kinds of rows that mean fighting.
const FIGHTING: Array[String] = ["hit", "hurt", "block", "armor"]
## A fight is over after this long without any (s).
const PAUSE := 5.0
## The columns of fights.csv after the run's id.
const COLUMNS: Array[String] = ["fight", "start", "seconds", "place", "level", "foes", "beaten", "hp_start", "hp_max", "hp_lost", "hurts", "blocks", "swings", "boss", "died"]


class Fight:
	extends RefCounted
	var start: float = 0.0
	## Until the last blow.
	var end: float = 0.0
	var place: String = ""
	var level: int = 1
	## Enemy id -> how many of it were beaten (0: only fought).
	var foes: Dictionary = {}
	var beaten: int = 0
	var hp_start: int = 0
	var hp_max: int = 1
	var hp_lost: int = 0
	var hurts: int = 0
	var blocks: int = 0
	var swings: int = 0
	var boss: bool = false
	var died: bool = false

	func seconds() -> float:
		return end - start

	## What it cost, as a share of all the health the hero can have.
	func cost() -> float:
		return float(hp_lost) / maxi(1, hp_max)

	func cells(number: int) -> PackedStringArray:
		var ids: Array[String] = []
		for id: String in foes:
			ids.append("%s:%d" % [id, foes[id]])
		return [str(number), "%.2f" % start, "%.2f" % seconds(), place, str(level), " ".join(ids), str(beaten), str(hp_start), str(hp_max),
			str(hp_lost), str(hurts), str(blocks), str(swings), str(int(boss)), str(int(died))]


static func of(rows: Array[PlayLog.Row], bosses: Array[String]) -> Array[Fight]:
	var out: Array[Fight] = []
	var f: Fight = null
	var last := -INF
	for r: PlayLog.Row in rows:
		var blow := FIGHTING.has(r.kind)
		if f != null and r.t - last > PAUSE:
			f = null
		if f == null:
			if not blow:
				continue
			f = Fight.new()
			f.start = r.t
			f.place = r.place
			f.level = r.level
			f.hp_max = r.hp_max
			f.hp_start = r.hp + (int(r.amount) if r.kind == "hurt" else 0)
			out.append(f)
		if blow:
			last = r.t
			f.end = r.t
		match r.kind:
			"hit", "armor":
				f.foes[r.what] = int(f.foes.get(r.what, 0))
			"beaten":
				f.foes[r.what] = int(f.foes.get(r.what, 0)) + 1
				f.beaten += 1
				f.end = r.t
			"hurt":
				f.hurts += 1
				f.hp_lost += int(r.amount)
			"block":
				f.blocks += 1
			"attack":
				f.swings += 1
			"died":
				f.died = true
				f = null
				continue
		f.boss = f.boss or bosses.has(r.what)
	return out
