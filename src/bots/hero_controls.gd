class_name HeroControls
extends RefCounted
## What the two thumbs do during one rule step: everything a player can do, and nothing else.
## Bots play through it, and a recorded run is a list of these ([RunRecording]). A player's thumbs are
## written down as these too ([PlayRecorder]).

## What the thumbs do besides steering, added together in [member acts].
const PRESS := 1
const RELEASE := 2
## Off the attack button toward [member way]: a dash attack, or aims a bow's shot.
const SWIPE := 4
## Two quick taps of the steering thumb: a dash where the hero steers.
const DOUBLE_TAP := 8
const SWAP := 16
## A point into stat number [member stat] of [constant HeroStats.IDS].
const POINT := 32
## Taps on while somebody talks; if there are answers, number [member stat]. Before an open chest: what [method Chest.use] takes.
const TALK := 64
## Eats number [member stat] of what the hero carries ([member Provisions.held]).
const EAT := 128
## Casts spell number [member stat] of [member Magic.book], while the attack button is down.
const CAST := 256
## Learns skill number [member stat] of [method SkillDef.Book.ids].
const LEARN := 512
## [member way] counts in this many steps around the circle.
const WAYS := 256
## The same for a player's thumbs, and the parts of a px that [member thumb] is in then: too fine to feel.
const PLAYER_WAYS := 65536
const PLAYER_FINE := 256

## How far the steering thumb is from where it touched down, as the world px it asks for (y up),
## in whole px, or in parts of one ([member fine]). Zero = lifted.
var thumb: Vector2i = Vector2i.ZERO
var fine: int = 1
var acts: int = 0
var way: int = 0
var stat: int = 0


func swipe(dir: Vector2) -> void:
	acts |= SWIPE
	way = posmod(roundi(dir.angle() / TAU * _ways()), _ways())


func swipe_dir() -> Vector2:
	return Vector2.from_angle(way * TAU / _ways())


func _ways() -> int:
	return WAYS if fine == 1 else PLAYER_WAYS


## [member thumb] in world px.
func offset() -> Vector2:
	return Vector2(thumb) / float(fine)


## Does it to the hero of [param w], like [GameView] does with real thumbs. [param swap]
## switches the weapon sets.
func apply(w: GameWorld, swap: Callable) -> void:
	w.has_move_target = thumb != Vector2i.ZERO
	w.move_target = Vector2(w.player.x, w.player.y) + offset()
	if acts & POINT:
		w.stats.place(w, HeroStats.IDS[clampi(stat, 0, HeroStats.IDS.size() - 1)])
	if acts & LEARN and w.skills.book != null:
		var ids := w.skills.book.ids()
		w.skills.learn(w, ids[clampi(stat, 0, ids.size() - 1)])
	if acts & SWAP:
		swap.call()
	if acts & DOUBLE_TAP:
		w.dash(w.player.aim, false)
	if acts & PRESS:
		w.press_attack()
	if acts & SWIPE:
		if w.weapon.ranged:
			w.aim_shot(swipe_dir())
		elif not w.weapon.magic:
			w.dash(swipe_dir(), true)
	if acts & CAST:
		w.cast(stat)
	if acts & RELEASE:
		w.release_attack()
	if acts & EAT and stat < w.provisions.held.size():
		w.provisions.eat(w, w.provisions.held[stat])
	if acts & TALK and w.mission.chest != null:
		w.mission.chest.use(w, stat)
	elif acts & TALK and w.mission.talk != null:
		if w.mission.talk.is_last() and not w.mission.talk.ids.is_empty():
			w.mission.choose(w, clampi(stat, 0, w.mission.talk.ids.size() - 1))
		else:
			w.mission.next(w)
