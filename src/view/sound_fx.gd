class_name SoundFx
extends Node
## Plays the game's sound effects (made by [SfxSynth] from assets/audio/sfx.json) on the
## "Effects" bus. A few players per sound, so quick repeats overlap instead of cutting off,
## a slight random pitch so repeats don't sound mechanical, and at most one start of the
## same sound per frame so a crowd of hits doesn't get loud.

const EFFECTS_BUS := "Effects"
const MUSIC_BUS := "Music"
const VOICES := 3
## Random pitch, +/- this fraction.
const PITCH_SPREAD := 0.06

## Effects dip this many dB under a letterbox, so the moment stands out.
const DUCK_DB := -8.0

var _players: Dictionary = {}
var _on: bool = true
var _volume: float = 1.0
var _duck: float = 0.0
var _next: Dictionary = {}
var _played: Dictionary = {}
var _task: int = -1
var _stop: bool = false


func _init(sfx_json: String) -> void:
	name = "SoundFx"
	ensure_buses()
	var defs: Dictionary = PixelAssets.parse_json(sfx_json)
	var seed_value := 1
	for id: String in defs:
		var params: Dictionary = defs[id]
		var streams: Array[AudioStreamWAV] = []
		for i: int in clampi(int(params.get("variants", 1)), 1, VOICES):
			streams.append(SfxSynth.stream(params, seed_value + i * 100))
		seed_value += 1
		var voices: Array[AudioStreamPlayer] = []
		for i: int in VOICES:
			var player := AudioStreamPlayer.new()
			player.stream = streams[i % streams.size()]
			player.bus = EFFECTS_BUS
			add_child(player)
			voices.append(player)
		_players[id] = voices
		_next[id] = 0


## More sounds, made one after the other on another thread so the game doesn't wait for them.
## Until its turn has come a sound is silent.
func add_in_background(defs: Dictionary) -> void:
	for id: String in defs:
		var voices: Array[AudioStreamPlayer] = []
		for _i: int in VOICES:
			var player := AudioStreamPlayer.new()
			player.bus = EFFECTS_BUS
			add_child(player)
			voices.append(player)
		_players[id] = voices
		_next[id] = 0
	_task = WorkerThreadPool.add_task(_make.bind(defs))


func _make(defs: Dictionary) -> void:
	var seed_value := 5000
	for id: String in defs:
		var streams: Array[AudioStreamWAV] = []
		var params: Dictionary = defs[id]
		for i: int in clampi(int(params.get("variants", 1)), 1, VOICES):
			if _stop:
				return
			streams.append(SfxSynth.stream(params, seed_value + i * 100))
		seed_value += 1
		_made.call_deferred(id, streams)


func _made(id: String, streams: Array[AudioStreamWAV]) -> void:
	var voices: Array[AudioStreamPlayer] = _players[id]
	for i: int in voices.size():
		voices[i].stream = streams[i % streams.size()]


func _exit_tree() -> void:
	_stop = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Makes the Music and Effects buses (under Master) if they don't exist yet.
static func ensure_buses() -> void:
	for bus: String in [MUSIC_BUS, EFFECTS_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")


## Sound on or off, and the effects volume (0-1).
func set_volume(on: bool, volume: float) -> void:
	_on = on
	_volume = volume
	_apply()


## How far the effects are dipped (0 = not at all, 1 = [constant DUCK_DB]).
func duck(amount: float) -> void:
	if not is_equal_approx(amount, _duck):
		_duck = amount
		_apply()


func _apply() -> void:
	var i := AudioServer.get_bus_index(EFFECTS_BUS)
	AudioServer.set_bus_mute(i, not _on or _volume <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(_volume, 0.0001)) + DUCK_DB * _duck)


## How loud what plays now goes on, 0-1: for a scene that fades out.
func fade(volume: float) -> void:
	for id: String in _players:
		for player: AudioStreamPlayer in _players[id]:
			player.volume_db = linear_to_db(maxf(volume, 0.0001))


## True if [param id] is a known sound.
func has_sound(id: String) -> bool:
	return _players.has(id)


## Plays every sound in [param ids] (unknown ids are skipped), then forgets them.
func play_all(ids: Array[String]) -> void:
	_played.clear()
	for id: String in ids:
		play(id)
	ids.clear()


## [param volume]: 0-1, on top of the sound's own (something far away).
func play(id: String, volume: float = 1.0) -> void:
	if not _players.has(id) or _played.has(id):
		return
	_played[id] = true
	var voices: Array[AudioStreamPlayer] = _players[id]
	var k: int = _next[id]
	if voices[k].stream == null:
		return
	_next[id] = (k + 1) % voices.size()
	var player := voices[k]
	player.pitch_scale = 1.0 + randf_range(-PITCH_SPREAD, PITCH_SPREAD)
	player.volume_db = linear_to_db(maxf(volume, 0.0001))
	player.play()
