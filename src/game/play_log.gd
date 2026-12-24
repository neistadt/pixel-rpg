class_name PlayLog
extends RefCounted
## What happens in play as rows that can be counted and searched afterwards ("hurt by a red
## slime in B1, 3 hit points left"), whoever plays: the rules note them, and don't know or care
## who holds the controls. Today the bot runs collect them ([BotRun], docs/bot-runs.md).
##
## Every feature that matters to how the game plays notes what it does, through
## [method GameWorld.note]. A kind keeps its meaning once it exists; new kinds and new things
## in [member Row.what] can be added freely.

## Raise it when the columns change.
const FORMAT := 1
## What a row holds, in order (the columns of events.csv after the run's id).
const COLUMNS: Array[String] = ["t", "kind", "what", "amount", "hp", "hp_max", "level", "place", "x", "y"]


class Row:
	extends RefCounted
	## World time (s).
	var t: float = 0.0
	## What happened ("hurt", "beaten", ...: see docs/bot-runs.md), to or by what, and how much.
	var kind: String = ""
	var what: String = ""
	var amount: float = 0.0
	## The hero right then: hit points (and how many they can have), level, where (see [method place_of]) and on which tile.
	var hp: int = 0
	var hp_max: int = 0
	var level: int = 1
	var place: String = ""
	var tile: Vector2i = Vector2i.ZERO

	func cells() -> PackedStringArray:
		return [("%.2f" % t), kind, what, String.num(amount, 2), str(hp), str(hp_max), str(level), place, str(tile.x), str(tile.y)]


## Off: nothing is kept.
var on: bool = false
var rows: Array[Row] = []


func add(w: GameWorld, kind: String, what: String, amount: float) -> void:
	if not on:
		return
	var r := Row.new()
	r.t = w.time
	r.kind = kind
	r.what = what
	r.amount = amount
	r.hp = maxi(0, w.player.hp)
	r.hp_max = w.player.max_hp
	r.level = w.leveling.level
	r.place = place_of(w)
	r.tile = Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin
	rows.append(r)


## Where the hero is, in words: "outdoors", "fort", "home", "inn", "shop", "den", "dungeon", "dungeon B2".
static func place_of(w: GameWorld) -> String:
	if w.map.fort != null and not w.map.fort is HomeSite:
		return "fort"
	if w._in_fort is HomeSite:
		var house := w._in_fort as HomeSite
		return "den" if house.kind == "den" else "home" if house.role in ["", "home"] else "inn" if house.role == "inn" else "shop"
	var z := w.hero_zone()
	if z == DungeonMap.ZONE_OUTDOORS:
		return "outdoors"
	return "dungeon" if w.hero_depth() == 0 else "dungeon B%d" % w.hero_depth()
