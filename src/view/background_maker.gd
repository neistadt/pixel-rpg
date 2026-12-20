class_name BackgroundMaker
extends RefCounted
## Builds the next area's map on a background thread before it's needed, so walking
## through a door doesn't wait for the generator. [method take] hands over the map when the
## world asks for it (waiting for the build if it's still running, or building it right
## away if it was never started).

## func(seed: int, width: int, height: int) -> DungeonMap
var _make: Callable
var _task: int = -1
var _args: Vector3i = Vector3i(-1, -1, -1)
var _result: DungeonMap = null


func _init(make: Callable) -> void:
	_make = make


## Starts building the map for these arguments (does nothing if it already is).
func start(seed_value: int, w: int, h: int) -> void:
	var args := Vector3i(seed_value, w, h)
	if args == _args:
		return
	finish()
	_args = args
	_result = null
	_task = WorkerThreadPool.add_task(func() -> void:
		_result = _make.call(seed_value, w, h), false, "build next area")


## The map built for these arguments, once the background build is done (null before).
func ready_map() -> DungeonMap:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	return _result if _task < 0 else null


## The map for these arguments: the background one if it matches (waiting for it if need
## be), else built now.
func take(seed_value: int, w: int, h: int) -> DungeonMap:
	if Vector3i(seed_value, w, h) == _args:
		finish()
		var m := _result
		_result = null
		_args = Vector3i(-1, -1, -1)
		if m != null:
			return m
	return _make.call(seed_value, w, h)


## Waits for a running build (before the game goes away).
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
