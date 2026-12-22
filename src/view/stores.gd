class_name Stores
extends RefCounted
## Saved data on the device: feel tuning and player settings (user:// JSON files).


class TuningStore:
	extends RefCounted
	const PATH := "user://tuning.json"
	var defaults: Tuning
	var current: Tuning
	var _defaults_version: int

	## Saved values win, unless defaults.json has a newer defaultsVersion than the one the
	## values were saved under. Then the new defaults replace them.
	func _init(defaults_json: String) -> void:
		var d: Dictionary = PixelAssets.parse_json(defaults_json)
		defaults = Tuning.from_dict(d)
		_defaults_version = Tuning.defaults_version(d)
		current = defaults.duplicate_tuning()
		if FileAccess.file_exists(PATH):
			var saved: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(PATH))
			if int(saved.get("defaultsVersion", 1)) == _defaults_version:
				var values: Dictionary = saved.get("tuning", {})
				current = Tuning.from_dict(values, defaults)
		save()

	func save() -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		f.store_string(JSON.stringify({"defaultsVersion": _defaults_version, "tuning": current.to_dict()}))
		f.close()

	func reset() -> void:
		current.copy_from(defaults)
		save()


## The gear screen's picks and tweaks (see [Equipment]).
class EquipmentStore:
	extends RefCounted
	const PATH := "user://equipment.json"

	static func load_into(equipment: Equipment) -> void:
		if FileAccess.file_exists(PATH):
			equipment.apply_dict(PixelAssets.parse_json(FileAccess.get_file_as_string(PATH)))

	static func save(equipment: Equipment) -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		f.store_string(JSON.stringify(equipment.to_dict()))
		f.close()


class Settings:
	extends RefCounted
	const PATH := "user://settings.json"
	## Which side the attack button is on (ControlsLayout.Side).
	var attack_side: int = ControlsLayout.Side.RIGHT
	var haptics: bool = true
	## Sound effects on, and their volume (0-1).
	var sound: bool = true
	var sfx_volume: float = 0.8
	## The hero last made for a new game ([HeroView]): sex and race ids from
	## assets/characters/creation.json, and the seed that rolled the rest of the look.
	var sex: String = "male"
	var race: String = "human"
	var look_seed: int = 1
	## Extra margin (fraction of the short side) that keeps text and buttons off curved
	## screen corners, on top of the system's notch-safe area.
	var edge_margin: float = 0.03
	## The TUNE panel tab last opened (its title).
	var tune_tab: String = ""
	## The seed of the last world played (0 = none yet), and whether a new game starts in
	## that world again (REPLAY) instead of a new one.
	var world_seed: int = 0
	var same_world: bool = false
	## When the newest crash already copied from the title screen happened (unix msec).
	var crash_seen: int = 0

	func _init() -> void:
		if FileAccess.file_exists(PATH):
			var d: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(PATH))
			attack_side = ControlsLayout.Side.LEFT if str(d.get("attackSide", "RIGHT")) == "LEFT" else ControlsLayout.Side.RIGHT
			haptics = bool(d.get("haptics", true))
			sound = bool(d.get("sound", true))
			sfx_volume = float(d.get("sfxVolume", 0.8))
			sex = str(d.get("sex", "male"))
			race = str(d.get("race", "human"))
			look_seed = int(d.get("lookSeed", 1))
			edge_margin = float(d.get("edgeMargin", 0.03))
			tune_tab = str(d.get("tuneTab", ""))
			world_seed = int(d.get("worldSeed", 0))
			same_world = bool(d.get("sameWorld", false))
			crash_seen = int(d.get("crashSeen", 0))

	func save() -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		var side := "LEFT" if attack_side == ControlsLayout.Side.LEFT else "RIGHT"
		f.store_string(JSON.stringify({"attackSide": side, "haptics": haptics, "sound": sound, "sfxVolume": sfx_volume, "sex": sex, "race": race, "lookSeed": look_seed, "edgeMargin": edge_margin, "tuneTab": tune_tab, "worldSeed": world_seed, "sameWorld": same_world, "crashSeen": crash_seen}))
		f.close()
