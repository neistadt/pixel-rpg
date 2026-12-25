class_name RunPlayer
extends RefCounted
## Plays a [RunRecording] again: hands its thumbs to the game step by step, and puts the world right
## at each snapshot. [GameView] draws it like any game.

## A mark in a recording: the bot found out about a feature.
const LEARNED := "learned "

var run: RunRecording
## The next step to play.
var step: int = 0
## What the thumbs do right now (for showing them), and whether one is on the attack button.
var controls := HeroControls.new()
var pressing: bool = false
## How often a snapshot had to put the hero right by more than a pixel, and the farthest (px): how
## much this machine or build plays differently.
var corrections: int = 0
var worst: float = 0.0
var _change: int = 0
var _frame: int = 0
## The snapshot to go to once the land there is ready (-1 = none).
var _going_to: int = 0
## The world was waiting for land before this step.
var _waited: bool = false
## The step's thumbs were already handed over (the world was waiting for land).
var _handed: bool = false


func _init(recording: RunRecording) -> void:
	run = recording
	controls.fine = run.fine


func done() -> bool:
	return _going_to < 0 and step >= run.steps


## Played here and now ([LiveBot]), not recorded.
func is_live() -> bool:
	return false


## "1:05 / 20:00"
func progress() -> String:
	var line := "%s / %s" % [ReplayBar.clock(float(step) / run.step_rate), ReplayBar.clock(run.seconds())]
	for m: Array in run.marks:
		var since := step - int(m[0])
		if since >= 0 and since < BotLearning.SAY_FOR * run.step_rate and str(m[1]).begins_with(LEARNED):
			return line + BotLearning.news(str(m[1]).trim_prefix(LEARNED))
	return line


## The land around the hero is being read.
func waiting(w: GameWorld) -> bool:
	return w.land != null and w.land.loading


## Before the world's next step.
func before_step(w: GameWorld, ranged_now: bool, swap: Callable) -> void:
	_waited = waiting(w)
	if _handed:
		return
	if _going_to >= 0:
		if _waited:
			return
		_arrive(w, ranged_now, swap)
	if _frame < run.frames.size() and int(run.frames[_frame][0]) == step:
		_correct(w, run.frames[_frame][1], ranged_now, swap)
		_frame += 1
	_read(step)
	controls.apply(w, swap)
	_handed = true


## After it.
func after_step(w: GameWorld) -> void:
	if not _handed or (_waited and waiting(w)):
		return
	_handed = false
	step += 1


func _read(at: int) -> void:
	controls.acts = 0
	while _change < run.changes.size() and run.changes[_change] <= at:
		controls.thumb = Vector2i(run.changes[_change + 1], run.changes[_change + 2])
		controls.acts = run.changes[_change + 3]
		controls.way = run.changes[_change + 4]
		controls.stat = run.changes[_change + 5]
		_change += RunRecording.INTS_PER_CHANGE
	if controls.acts & HeroControls.PRESS:
		pressing = true
	if controls.acts & HeroControls.RELEASE:
		pressing = false


func _correct(w: GameWorld, s: Dictionary, ranged_now: bool, swap: Callable) -> void:
	if not WorldSnapshot.fits(w, s):
		# Lost track altogether (another build's rules): start again from here.
		corrections += 1
		_go(w, _frame)
		return
	var was := Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * GridPhysics.TILE
	if bool(s["ranged"]) != ranged_now:
		swap.call()
	WorldSnapshot.put(w, s)
	var off := was.distance_to(Vector2(w.player.x, w.player.y) + Vector2(w.map.origin) * GridPhysics.TILE)
	if off > 1.0 and step > 0:
		corrections += 1
		worst = maxf(worst, off)


# ------------------------------------------------------------------ jumping

## Goes on from the last snapshot at or before [param to].
func jump(w: GameWorld, to: int) -> void:
	_go(w, run.frame_before(clampi(to, 0, run.steps)))


## To the next moment worth seeing.
func jump_to_next_mark(w: GameWorld) -> void:
	for m: Array in run.marks:
		# A little before it; the snapshot is earlier still.
		var at := int(m[0]) - run.step_rate
		if int(run.frames[run.frame_before(maxi(0, at))][0]) > step:
			jump(w, at)
			return


func _go(w: GameWorld, frame: int) -> void:
	_going_to = frame
	_handed = false
	pressing = false
	var game := SavedGame.from_bytes(run.frames[frame][2])
	if game != null and w.land != null:
		w.resume(w.land, game)


func _arrive(w: GameWorld, ranged_now: bool, swap: Callable) -> void:
	_frame = _going_to
	_going_to = -1
	step = int(run.frames[_frame][0])
	for list: Array in [w.slashes, w.blasts, w.deaths, w.chunks, w.claws, w.gains]:
		list.clear()
	w.cues.clear()
	w.sounds.clear()
	var s: Dictionary = run.frames[_frame][1]
	if bool(s["ranged"]) != ranged_now:
		swap.call()
	if WorldSnapshot.fits(w, s):
		WorldSnapshot.put(w, s)
	_frame += 1
	# The thumbs as they were left before.
	_change = 0
	controls = HeroControls.new()
	controls.fine = run.fine
	pressing = false
	if step > 0:
		_read(step - 1)
	pressing = w.player.holding
