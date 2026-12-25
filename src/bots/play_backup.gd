class_name PlayBackup
extends RefCounted
## What [PlayRecorder] keeps in memory, on the device too, so that the last moments are still there after a crash
## ([CrashReporter]). Every step's thumbs are written before the step is played, so what crashed the game is in it.
##
## Two files take turns, each about as long as the recorder looks back: the old one goes when the new one is that long. Each begins
## with a snapshot. They belong to the process that wrote them, and go away when the game is left the usual way.

const FOLDER := "user://last_play"
const NEW := "new.bin"
const OLD := "old.bin"
## Rule steps between two signs of life.
const EVERY := 30


## What the files of one process hold.
class Kept:
	extends RefCounted
	var pid: int = 0
	var folder: String = ""
	var look: Dictionary = {}
	var world_seed: int = 0
	var step_rate: int = 120
	var fine: int = 1
	var tuning: Dictionary = {}
	var facts: Dictionary = {}
	## The menu that was open, "" if the game went on.
	var menu: String = ""
	var last_step: int = 0
	var pieces: Array[PlayRecorder.Piece] = []
	var rows: Array[PlayLog.Row] = []


## func() -> Dictionary: [method GameView.report_facts].
var facts: Callable
var _root: String
var _file: FileAccess = null
var _began: int = 0
var _alive_at: int = 0
var _last_row: PlayLog.Row = null
var _menu: String = ""


func _init(root: String = FOLDER) -> void:
	_root = root


## A new piece [param p] of the game [param w].
func piece(p: PlayRecorder.Piece, w: GameWorld, step_rate: int, fine: int) -> void:
	if _file == null or p.step - _began >= roundi(PlayRecorder.KEEP * step_rate):
		_turn(p.step)
		if _file == null:
			return
		_put({"pid": OS.get_process_id(), "folder": w.land.store.folder(), "look": w.look, "seed": w.world_seed()})
	_put({"step": p.step, "rate": step_rate, "fine": fine, "facts": facts.call() if facts.is_valid() else {}, "tuning": w.tuning().to_dict(),
		"snapshot": p.snapshot, "game": p.game.to_bytes()}, true)


## The thumbs changed: as in [member RunRecording.changes].
func change(ints: PackedInt32Array) -> void:
	_put(ints)


## Before every step.
func alive(step: int, rows: Array[PlayLog.Row]) -> void:
	pause("")
	_note(rows)
	if absi(step - _alive_at) >= EVERY:
		_alive_at = step
		_put(step)


## The game stands still in [param menu].
func pause(menu: String) -> void:
	if menu != _menu:
		_menu = menu
		_put(menu)


func _note(rows: Array[PlayLog.Row]) -> void:
	if rows.is_empty() or rows[-1] == _last_row:
		return
	var many: Array = []
	for i: int in range(rows.rfind(_last_row) + 1 if _last_row != null else 0, rows.size()):
		var r := rows[i]
		many.append([r.t, r.kind, r.what, r.amount, r.hp, r.hp_max, r.level, r.place, r.tile])
	if _put(many):
		_last_row = rows[-1]


func _turn(step: int) -> void:
	_file = null
	DirAccess.make_dir_recursive_absolute(_root)
	if FileAccess.file_exists(_root.path_join(NEW)):
		DirAccess.rename_absolute(_root.path_join(NEW), _root.path_join(OLD))
	_file = FileAccess.open(_root.path_join(NEW), FileAccess.WRITE)
	_began = step
	# All that is known goes into the new file.
	_last_row = null


## Length, then the value. Out of the app's hands at once: a crash right after doesn't lose it.
func _put(value: Variant, small: bool = false) -> bool:
	if _file == null:
		return false
	var bytes := var_to_bytes(value)
	if small:
		bytes = var_to_bytes([bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD)])
	_file.store_32(bytes.size())
	_file.store_buffer(bytes)
	_file.flush()
	return true


## The game was left the usual way, or another begins: nothing is kept.
func forget() -> void:
	_file = null
	_last_row = null
	_menu = ""
	forget_all(_root)


static func forget_all(root: String = FOLDER) -> void:
	for name: String in [NEW, OLD]:
		if FileAccess.file_exists(root.path_join(name)):
			DirAccess.remove_absolute(root.path_join(name))


## What the process [param pid] left behind, or null.
static func read(pid: int, root: String = FOLDER) -> Kept:
	var kept := Kept.new()
	for name: String in [OLD, NEW]:
		var path := root.path_join(name)
		var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
		var is_first := true
		var at := 0
		# The last thing may be half written.
		while at + 4 <= bytes.size() and at + 4 + bytes.decode_u32(at) <= bytes.size():
			var length := bytes.decode_u32(at)
			if length < 4:
				break
			var value: Variant = bytes_to_var(bytes.slice(at + 4, at + 4 + length))
			at += 4 + length
			if is_first:
				is_first = false
				if not value is Dictionary or int((value as Dictionary).get("pid", 0)) != pid:
					break
				_begin(kept, value as Dictionary)
			else:
				_add(kept, value)
	return kept if not kept.pieces.is_empty() else null


static func _begin(kept: Kept, d: Dictionary) -> void:
	kept.pid = int(d["pid"])
	kept.folder = str(d["folder"])
	kept.look = d["look"]
	kept.world_seed = int(d["seed"])
	# The new file has the whole history.
	kept.rows.clear()


static func _add(kept: Kept, value: Variant) -> void:
	if value is int:
		kept.last_step = maxi(kept.last_step, int(value))
	elif value is String:
		kept.menu = value
	elif value is PackedInt32Array:
		var ints: PackedInt32Array = value
		kept.last_step = maxi(kept.last_step, ints[0])
		if not kept.pieces.is_empty():
			kept.pieces[-1].changes.append_array(ints)
	elif value is Array and not (value as Array).is_empty():
		var list: Array = value
		if list[0] is int:
			_add_piece(kept, bytes_to_var((list[1] as PackedByteArray).decompress(int(list[0]), FileAccess.COMPRESSION_ZSTD)))
			return
		for cells: Array in list:
			var r := PlayLog.Row.new()
			r.t = cells[0]
			r.kind = cells[1]
			r.what = cells[2]
			r.amount = cells[3]
			r.hp = cells[4]
			r.hp_max = cells[5]
			r.level = cells[6]
			r.place = cells[7]
			r.tile = cells[8]
			kept.rows.append(r)


static func _add_piece(kept: Kept, d: Dictionary) -> void:
	var p := PlayRecorder.Piece.new()
	p.step = int(d["step"])
	p.snapshot = d["snapshot"]
	p.game = SavedGame.from_bytes(d["game"])
	if p.game == null:
		return
	kept.step_rate = int(d["rate"])
	kept.fine = int(d["fine"])
	kept.facts = d["facts"]
	kept.tuning = d["tuning"]
	kept.last_step = maxi(kept.last_step, p.step)
	if not kept.pieces.is_empty() and kept.pieces[-1].step == p.step:
		kept.pieces.pop_back()
	kept.pieces.append(p)
