extends SceneTree
## Drop frequency simulation (part of the balance run, issue #22). Plays many long runs of kills
## against the real enemy data, drop rolls (Loot), pickups and TUNE defaults, for three play
## styles, and prints how often hearts and arrows come and how the quiver holds up.
## Run: scripts/balance.sh   (godot --headless --path . -s res://tools/balance_drops.gd)
##
## Fights are not simulated here: each kill costs the hero damage and arrows from the simple
## per-style model below (an assumption to tune once the fight bot from issue #22 exists).

const RUNS := 200
const KILLS := 500
## Damage the hero takes per kill: a base plus a share of the enemy's hp (longer fights hurt more).
const MELEE_HURT := [0.15, 0.06]
const RANGED_HURT := [0.05, 0.03]
## Share of arrows that hit.
const HIT_RATE := 0.75


func _initialize() -> void:
	var tuning := Tuning.from_dict(PixelAssets.parse_json(_read("tuning/defaults.json")))
	var defs := EnemyDef.parse_all(_read("content/enemies.json"))
	var pickups := PickupDef.parse_all(_read("content/pickups.json"))
	var arrows := ArrowDef.parse_all(_read("content/arrows.json"))
	var arrow_damage := arrows[0].damage if not arrows.is_empty() else 1
	print("Drop simulation: %d runs x %d kills per style, quiver %d, drop rate x%.2f, need boost %.2f" % [
		RUNS, KILLS, tuning.quiver_size, tuning.drop_rate_factor, tuning.drop_need_boost])
	print("")
	print("Per enemy (base chance x rolls; drops per kill measured for a hero at half health, half quiver)")
	print("  %-14s %7s %6s %12s" % ["enemy", "chance", "rolls", "drops/kill"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for def: EnemyDef in defs:
		var total := 0
		for _i: int in 4000:
			var need := Loot.Need.new(3, Actors.Player.MAX_HP, tuning.quiver_size / 2, tuning.quiver_size)
			total += Loot.roll(def, need, pickups, tuning.drop_rate_factor, tuning.drop_need_boost, rng).size()
		print("  %-14s %6.0f%% %6d %12.3f" % [def.id, def.drop_chance * 100.0, def.drop_rolls, total / 4000.0])
	print("")
	print("Per play style (random dungeon spawns, pips in swarms; pickups always collected)")
	print("  %-8s %10s %10s %10s %10s %12s %12s" % ["style", "hearts/100", "bundles/100", "deaths/100", "kills/heart", "arrows/kill", "melee kills"])
	for style: String in ["melee", "ranged", "mixed"]:
		_run_style(style, defs, pickups, tuning, arrow_damage, rng)
	quit(0)


func _run_style(style: String, defs: Array[EnemyDef], pickups: Array[PickupDef], tuning: Tuning, arrow_damage: int, rng: RandomNumberGenerator) -> void:
	var hearts := 0
	var bundles := 0
	var deaths := 0
	var kills := 0
	var shots := 0
	var melee_kills := 0
	for _r: int in RUNS:
		var hp := float(Actors.Player.MAX_HP)
		var quiver := tuning.quiver_size
		var queue: Array[EnemyDef] = []
		for _k: int in KILLS:
			if queue.is_empty():
				queue = _spawn(defs, tuning, rng)
			var def: EnemyDef = queue.pop_back()
			var needed := ceili(float(def.hp + (def.shell.hp if def.shell != null else 0)) / arrow_damage / HIT_RATE)
			# Ranged: shoots while it has arrows; "ranged" then fights the rest in melee,
			# "mixed" keeps the bow for tougher enemies (3+ hp) and swings at the small ones.
			var shoot := style != "melee" and quiver >= needed and (style == "ranged" or def.hp >= 3)
			var hurt: Array = RANGED_HURT if shoot else MELEE_HURT
			if shoot:
				quiver -= needed
				shots += needed
			else:
				melee_kills += 1
			hp -= float(hurt[0]) + float(hurt[1]) * def.hp
			kills += 1
			if hp <= 0.0:
				deaths += 1
				hp = Actors.Player.MAX_HP
				quiver = tuning.quiver_size
			var need := Loot.Need.new(ceili(hp), Actors.Player.MAX_HP, quiver, tuning.quiver_size)
			for p: PickupDef in Loot.roll(def, need, pickups, tuning.drop_rate_factor, tuning.drop_need_boost, rng):
				if p.heal > 0:
					hearts += 1
					hp = minf(Actors.Player.MAX_HP, hp + p.heal)
				if p.arrows > 0:
					bundles += 1
					quiver = mini(tuning.quiver_size, quiver + p.arrows)
	var per := 100.0 / kills
	print("  %-8s %10.1f %10.1f %10.1f %10.1f %12.2f %11.0f%%" % [style, hearts * per, bundles * per, deaths * per,
		float(kills) / maxi(1, hearts), float(shots) / kills, 100.0 * melee_kills / kills])


## One random spawn, as the dungeon picks them (bosses excluded; swarm types in groups).
func _spawn(defs: Array[EnemyDef], tuning: Tuning, rng: RandomNumberGenerator) -> Array[EnemyDef]:
	var total := 0
	for d: EnemyDef in defs:
		total += d.weight
	var roll := rng.randi_range(0, total - 1)
	var pick := defs[0]
	for d: EnemyDef in defs:
		roll -= d.weight
		if roll < 0:
			pick = d
			break
	var group: Array[EnemyDef] = [pick]
	if pick.swarm != null and rng.randf() < pick.swarm.chance * tuning.swarm_chance_factor:
		for _i: int in rng.randi_range(pick.swarm.min_count, pick.swarm.max_count) - 1:
			group.append(pick)
	return group


func _read(path: String) -> String:
	return FileAccess.get_file_as_string("res://assets/" + path)
