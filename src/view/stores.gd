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


class Settings:
	extends RefCounted
	const PATH := "user://settings.json"
	## Which side the attack button is on (ControlsLayout.Side).
	var attack_side: int = ControlsLayout.Side.RIGHT
	var haptics: bool = true
	## The hero picked on the title screen: sex and race ids from
	## assets/characters/creation.json, and the seed that rolled the rest of the look.
	var sex: String = "male"
	var race: String = "human"
	var look_seed: int = 1

	func _init() -> void:
		if FileAccess.file_exists(PATH):
			var d: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(PATH))
			attack_side = ControlsLayout.Side.LEFT if str(d.get("attackSide", "RIGHT")) == "LEFT" else ControlsLayout.Side.RIGHT
			haptics = bool(d.get("haptics", true))
			sex = str(d.get("sex", "male"))
			race = str(d.get("race", "human"))
			look_seed = int(d.get("lookSeed", 1))

	func save() -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		var side := "LEFT" if attack_side == ControlsLayout.Side.LEFT else "RIGHT"
		f.store_string(JSON.stringify({"attackSide": side, "haptics": haptics, "sex": sex, "race": race, "lookSeed": look_seed}))
		f.close()
