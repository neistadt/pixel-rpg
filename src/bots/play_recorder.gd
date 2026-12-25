class_name PlayRecorder
extends RefCounted
## Keeps the last half minute of a player's game while they play, as a [RunRecording], and longer what happened: what their thumbs
## did in every step ([HeroControls]) and a [WorldSnapshot] every few seconds. It never leaves the device
## unless they report a bug ([BugReport]) or a crash ([member backup]). Only games in the larger world are kept.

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
## Keeps the same where a crash doesn't take it, if there is one.
var backup: PlayBackup = null
var _pieces: Array[Piece] = []
var _last_thumb: Vector2i = Vector2i.ZERO
## Something else than the thumbs changed the game (a menu, another place), so the next step needs a snapshot.
var _is_stale: bool = true
## See [method WorldSnapshot.take].
var _asleep: Dictionary = {}


func _init() -> void:
	controls.fine = HeroControls.PLAYER_FINE


## The game stands still: whatever happens in the menus until it goes on isn't written down. [param menu]: which it is, "" if none.
func pause(menu: String = "") -> void:
	_is_stale = true
	controls.acts = 0
	if backup != null and menu != "":
		backup.pause(menu)


func is_empty() -> bool:
	return _pieces.is_empty()


## Another world.
func reset() -> void:
	_pieces.clear()
	_asleep.clear()
	pause()
	if backup != null:
		backup.forget()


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
		var now := PackedInt32Array([step, controls.thumb.x, controls.thumb.y, controls.acts, controls.way, controls.stat])
		_pieces[-1].changes.append_array(now)
		if backup != null:
			backup.change(now)
	controls.acts = 0
	if backup != null:
		backup.alive(step, w.play_log.rows)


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
	if backup != null:
		backup.piece(p, w, step_rate, controls.fine)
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
	return _record(pieces, step, w.tuning().to_dict(), w.look, w.world_seed(), step_rate, controls.fine, folder, w.land.store.world, "reported")


## The same of a game that crashed, as far as [param kept] goes. Null if its land isn't there anymore.
static func crashed(kept: PlayBackup.Kept, def: WorldDef) -> RunRecording:
	if not FileAccess.file_exists(kept.folder.path_join(LandStore.PLAN_FILE)):
		return null
	var pieces := kept.pieces.duplicate()
	while pieces.size() > 1 and pieces[1].step <= kept.last_step - roundi(KEEP * kept.step_rate):
		pieces.pop_front()
	# The step that crashed comes at most this much later.
	return _record(pieces, kept.last_step + PlayBackup.EVERY, kept.tuning, kept.look, kept.world_seed, kept.step_rate, kept.fine, kept.folder, def, "crashed")


static func _record(pieces: Array[Piece], end: int, tuning: Dictionary, look: Dictionary, world_seed: int, rate: int, fine: int, folder: String, def: WorldDef, mark: String) -> RunRecording:
	var first: Piece = pieces[0]
	var r := RunRecording.new()
	r.info = {"kind": RunRecording.REPORT}
	r.tuning = tuning
	r.gear = first.game.gear
	r.look = look
	r.world_seed = world_seed
	r.step_rate = rate
	r.fine = fine
	var tiles: Array[Vector2i] = []
	for p: Piece in pieces:
		r.add_snapshot(p.step - first.step, p.snapshot.duplicate(), p.game)
		tiles.append(p.game.tile())
		for i: int in range(0, p.changes.size(), RunRecording.INTS_PER_CHANGE):
			var change := p.changes.slice(i, i + RunRecording.INTS_PER_CHANGE)
			change[0] -= first.step
			r.changes.append_array(change)
	# One more, so that the last snapshot is shown.
	r.steps = end - first.step + 1
	r.marks.append([r.steps - 1, mark])
	r.pack_land_near(folder, def, tiles)
	return r
