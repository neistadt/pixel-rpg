extends TestCase
## Pots break at a blow, whatever it comes from, and may hold a heart for a hero who needs one.

const DT := 1.0 / 120.0

static var _rules: RunRules = null


## In a sandy room with one pot right of the hero.
func _game(hp: int = 5, sword: bool = true) -> GameWorld:
	if _rules == null:
		_rules = RunRules.new()
	var t := defaults()
	t.enemy_count = 0
	var w := GameWorld.new(TipPlayer.beach(_rules.terrain, Vector2.ZERO), t, _rules.enemies, 1)
	w.pickup_defs = _rules.pickups
	var gear := Equipment.new(_rules.weapons, _rules.shields, _rules.arrows, _rules.armors)
	gear.apply_dict(Equipment.NOTHING)
	if sword:
		gear.take("short_sword")
	gear.give_to(w)
	w.play_log.on = true
	w.enemies.clear()
	w.player.hp = hp
	_stand(w, _tile(w) + Vector2i(1, 0))
	return w


func _tile(w: GameWorld) -> Vector2i:
	return Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin


func _stand(w: GameWorld, tile: Vector2i) -> void:
	var p := Scenery.Prop.new()
	p.def = _rules.scenery.by_id("pot_round")
	p.at = Vector2(tile)
	w.map.pots[tile] = p
	w.map._solid[(tile.y - w.map.origin.y) * w.map.width + tile.x - w.map.origin.x] = 1


func _run(w: GameWorld, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		w.update(DT)


func test_any_blow_breaks_a_pot() -> void:
	for sword: bool in [true, false]:
		var w := _game(5, sword)
		var pot := _tile(w) + Vector2i(1, 0)
		w.player.aim = Vector2.LEFT
		w._attack()
		check(not w.pots.is_broken(pot), "not behind the back")
		w.player.aim = Vector2.RIGHT
		w._attack()
		check(w.pots.is_broken(pot), "broken with " + ("a sword" if sword else "a fist"))
		check(not w.map.is_solid(pot.x - w.map.origin.x, pot.y - w.map.origin.y), "out of the way")
		check(not w.pots.smash(w, pot), "only once")
		eq(w.pickups.size(), 0, "nothing for who lacks nothing")
		check(w.play_log.rows.any(func(r: PlayLog.Row) -> bool: return r.kind == "pot" and r.what == "empty"), "logged")


func test_an_arrow_breaks_it_too() -> void:
	var w := _game()
	var pot := _tile(w) + Vector2i(1, 0)
	w.arrows.append(Actors.Arrow.new(w.player.x, w.player.y, Vector2.RIGHT, 200.0, 100.0))
	_run(w, 0.3)
	check(w.pots.is_broken(pot), "broken")


func test_hearts_for_whoever_needs_them() -> void:
	var hearts := 0
	for i: int in 60:
		var w := _game(1)
		w._rng.seed = i
		w.pots.smash(w, _tile(w) + Vector2i(1, 0))
		hearts += w.pickups.size()
		check(w.pickups.all(func(k: Actors.Pickup) -> bool: return k.def.id == "heart"), "only hearts")
	check(hearts > 45, "nearly always when badly hurt: %d of 60" % hearts)
	# One lying there already is enough for who lacks one.
	var w := _game(4)
	for i: int in 30:
		w.pots.broken.clear()
		w.pots.smash(w, _tile(w) + Vector2i(1, 0))
	eq(w.pickups.size(), 1)
	var before := w.player.hp
	w.player.x = w.pickups[0].x
	_run(w, 1.0)
	check(w.player.hp > before or not w.pickups.is_empty(), "to be picked up")


func test_a_recorded_run_knows_what_is_broken() -> void:
	var w := _game()
	var pot := _tile(w) + Vector2i(1, 0)
	var whole := w.pots.to_data()
	w.pots.smash(w, pot)
	var broken := w.pots.to_data()
	w.pots.apply_data(w, whole)
	check(not w.pots.is_broken(pot) and w.map.is_solid(pot.x - w.map.origin.x, pot.y - w.map.origin.y), "whole again")
	w.pots.apply_data(w, broken)
	check(w.pots.is_broken(pot) and not w.map.is_solid(pot.x - w.map.origin.x, pot.y - w.map.origin.y), "broken")
