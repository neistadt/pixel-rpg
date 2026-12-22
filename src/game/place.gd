class_name Place
extends RefCounted
## One map of a larger world with whoever and whatever is on it: the land around the hero, or
## a dungeon under it ([DungeonSite]). [GameWorld] is always in one of them; the others wait
## here as they were left.

var map: DungeonMap
var sight: Sight
var chart: WorldChart
var enemies: Array[Actors.Enemy] = []
var corpses: Array[Actors.Corpse] = []
var pickups: Array[Actors.Pickup] = []
var pending_spawns: Array[float] = []
var pending_zones: Array[int] = []
## Nobody has been put here yet.
var fresh: bool = false


## A dungeon entered for the first time since the game started, with what the hero saw of
## it before that.
static func entered(dungeon: DungeonMap, like: Sight) -> Place:
	var p := Place.new()
	p.fresh = true
	p.map = dungeon
	p.sight = Sight.new()
	p.sight.background = like.background
	p.sight.recall(dungeon)
	p.chart = WorldChart.new()
	p.chart.recall(dungeon)
	return p


## The place [param w] is in, as it is now.
static func of(w: GameWorld) -> Place:
	var p := Place.new()
	p.map = w.map
	p.sight = w.sight
	p.chart = w.chart
	p.enemies = w.enemies
	p.corpses = w.corpses
	p.pickups = w.pickups
	p.pending_spawns = w._pending_spawns
	p.pending_zones = w._pending_zones
	# For the view, which shows remembered places when the hero comes back.
	p.map.seen = p.chart.state.duplicate()
	return p


## Puts [param w] in it.
func enter(w: GameWorld) -> void:
	w.map = map
	w.sight = sight
	w.chart = chart
	w.enemies = enemies
	w.corpses = corpses
	w.pickups = pickups
	w._pending_spawns = pending_spawns
	w._pending_zones = pending_zones
