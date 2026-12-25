class_name PlayRecorder
extends RefCounted
## Keeps the last half minute of a player's game while they play, as a [RunRecording], and longer what happened: what their thumbs
## did in every step ([HeroControls]) and a [WorldSnapshot] every few seconds. It is only in memory, and thrown away
## unless they report a bug ([BugReport]). Only games in the larger world are kept.

## Seconds of play to go back.
const KEEP := 30.0
## Seconds to go back for what happened ([PlayLog]).
const HISTORY := 600.0


## The game from one snapshot to the next.
class Piece:
	extends RefCounted
	var step: int = 0
	var snapshot: Dictionary = {}
	var game: SavedGame = null
	## As in [member RunRecording.changes].
	var changes: PackedInt32Array = []


## What the thumbs do in the next step.
var controls := HeroControls.new()
var step: int = 0
var step_rate: int = 120
var _pieces: Array[Piece] = []
var _last_thumb: Vector2i = Vector2i.ZERO
## Something else than the thumbs changed the game (a menu, another place), so the next step needs a snapshot.
var _is_stale: bool = true
## See [method WorldSnapshot.take].
var _asleep: Dictionary = {}


func _init() -> void:
	controls.fine = HeroControls.PLAYER_FINE


## The game stands still: whatever happens in the menus until it goes on isn't written down.
func pause() -> void:
	_is_stale = true
	controls.acts = 0


func is_empty() -> bool:
	return _pieces.is_empty()


## Another world.
func reset() -> void:
	_pieces.clear()
	_asleep.clear()
	pause()


## Before each step of the rules, with the thumbs already on [param w]. Rounds where they steer to what is
## written down, so that it comes out the same when it is played again.
func before_step(w: GameWorld, ranged: bool) -> void:
	controls.thumb = Vector2i.ZERO
	if w.has_move_target:
		controls.thumb = Vector2i(((w.move_target - Vector2(w.player.x, w.player.y)) * controls.fine).round())
		w.move_target = Vector2(w.player.x, w.player.y) + controls.offset()
	if w.land == null:
		# Nobody trims what happens there.
		w.play_log.rows.clear()
	if w.land == null or w.land.loading:
		pause()
		return
	if _is_stale or _pieces.is_empty() or step - _pieces[-1].step >= RunRecording.FRAME_EVERY:
		_start_piece(w, ranged)
	if not _pieces.is_empty() and (controls.thumb != _last_thumb or controls.acts != 0):
		_last_thumb = controls.thumb
		_pieces[-1].changes.append_array([step, controls.thumb.x, controls.thumb.y, controls.acts, controls.way, controls.stat])
	controls.acts = 0


## After it: it took [param dt] seconds.
func after_step(dt: float) -> void:
	step += maxi(1, roundi(dt * step_rate))


func _start_piece(w: GameWorld, ranged: bool) -> void:
	var p := _piece_of(w, ranged)
	if p == null:
		return
	if not _pieces.is_empty() and _pieces[-1].step == step:
		_pieces.pop_back()
	_pieces.append(p)
	_is_stale = false
	# What the thumbs just did is in the snapshot already. How they are held is written down anew.
	controls.acts = 0
	_last_thumb = Vector2i.MAX
	while _pieces.size() > 1 and _pieces[1].step <= step - roundi(KEEP * step_rate):
		_pieces.pop_front()
	var old := 0
	var rows := w.play_log.rows
	while old < rows.size() and rows[old].t < w.time - HISTORY:
		old += 1
	w.play_log.rows = rows.slice(old)


func _piece_of(w: GameWorld, ranged: bool) -> Piece:
	var p := Piece.new()
	p.game = SavedGame.of(w)
	if p.game == null:
		return null
	p.step = step
	p.snapshot = WorldSnapshot.take(w, ranged, _asleep)
	return p


## The last half minute until now, ending exactly as [param w] is, with the land it happened on from [param folder] (store
## the land first, see [method GameWorld.save_land]). Null if there is nothing to show.
func recording(w: GameWorld, ranged: bool, folder: String) -> RunRecording:
	var end := _piece_of(w, ranged) if w.land != null and not w.land.loading else null
	var pieces := _pieces.duplicate()
	if end != null:
		if not pieces.is_empty() and pieces[-1].step == step:
			pieces.pop_back()
		pieces.append(end)
	if pieces.is_empty() or not FileAccess.file_exists(folder.path_join(LandStore.PLAN_FILE)):
		return null
	var first: Piece = pieces[0]
	var r := RunRecording.new()
	r.info = {"kind": RunRecording.REPORT}
	r.tuning = w.tuning().to_dict()
	r.gear = first.game.gear
	r.look = w.look
	r.world_seed = w.world_seed()
	r.step_rate = step_rate
	r.fine = controls.fine
	var tiles: Array[Vector2i] = []
	for p: Piece in pieces:
		r.add_snapshot(p.step - first.step, p.snapshot.duplicate(), p.game)
		tiles.append(p.game.tile())
		for i: int in range(0, p.changes.size(), RunRecording.INTS_PER_CHANGE):
			var change := p.changes.slice(i, i + RunRecording.INTS_PER_CHANGE)
			change[0] -= first.step
			r.changes.append_array(change)
	# One more, so that the last snapshot is shown.
	r.steps = step - first.step + 1
	r.marks.append([r.steps - 1, "reported"])
	r.pack_land_near(folder, w.land.store.world, tiles)
	return r
