class_name BotTracks
extends RefCounted
## How often a bot walks over the same ground again outdoors (David, Dec 23: they went "back and forth over
## the same patch"). Counts the patches of land it comes to while nobody bothers it, and those of them it had
## left not long ago.

## A patch is this wide (tiles).
const PATCH := 3
## Coming back after longer than this (s) is not pacing.
const SOON := 60.0
## Patches it was on just now don't count: walking along the edge of two of them isn't turning back.
const LAST := 3

## Patches it came to, and how many of those again; the same for each thing it was doing.
var came: int = 0
var again: int = 0
var by_doing: Dictionary[String, Vector2i] = {}
var _left_at: Dictionary[Vector2i, float] = {}
var _last: Array[Vector2i] = []


## The hero is on [param tile] of the world, [param doing] that ([member Bot.doing]).
func at(tile: Vector2i, time: float, doing: String) -> void:
	var patch := Vector2i((Vector2(tile) / PATCH).floor())
	if not _last.is_empty():
		_left_at[_last[-1]] = time
		if patch == _last[-1]:
			return
		if (patch - _last[-1]).length_squared() > 8:
			# Carried off: back on the beach, or out of a dungeon.
			_left_at.clear()
			_last.clear()
	if doing != "fight" and doing != "heal":
		var before := not _last.has(patch) and time - float(_left_at.get(patch, -INF)) < SOON
		came += 1
		again += int(before)
		by_doing[doing] = by_doing.get(doing, Vector2i.ZERO) + Vector2i(1, int(before))
	_last.append(patch)
	if _last.size() > LAST:
		_last.pop_front()


## How much of the ground it came to it had just been on, 0-1.
func share() -> float:
	return float(again) / came if came > 0 else 0.0
