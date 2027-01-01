class_name Stores
extends RefCounted
## Saved data on the device: feel tuning and player settings (user:// JSON files).


class TuningStore:
	extends RefCounted
	const PATH := "user://tuning.json"
	var defaults: Tuning
	var current: Tuning
	var _dev: bool

	## Only the values changed in the panel are saved, and each wins until its own default in
	## defaults.json changes (see [method Tuning.with_overrides]).
	## Without [param dev] ([DevTools]) the game's own values count and what is saved stays as it is, for when they come back.
	func _init(defaults_json: String, dev: bool = DevTools.on()) -> void:
		defaults = Tuning.from_dict(PixelAssets.parse_json(defaults_json))
		_dev = dev
		if not _dev:
			defaults.show_debug_overlay = false
			defaults.warp_map = false
		current = defaults.duplicate_tuning()
		if _dev and FileAccess.file_exists(PATH):
			var saved: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(PATH))
			if saved.has("overrides"):
				var kept: Dictionary = saved["overrides"]
				current = Tuning.with_overrides(kept, defaults)
			elif saved.has("tuning"):
				# Files from before Dec 23 hold every value, without the defaults of the time.
				var values: Dictionary = saved["tuning"]
				current = Tuning.from_dict(values, defaults)
		save()

	func save() -> void:
		if not _dev:
			return
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		f.store_string(JSON.stringify({"overrides": current.overrides(defaults)}))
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
	## The picture shakes with big hits (how much: TUNE Juice).
	var screen_shake: bool = true
	## The hero last made for a new game ([HeroView]): sex and race ids from
	## assets/characters/creation.json, and the seed that rolled the rest of the look.
	var sex: String = "male"
	var race: String = "human"
	var look_seed: int = 1
	## And what they are called ("" = nobody was named yet).
	var hero_name: String = ""
	## Extra margin (fraction of the short side) that keeps text and buttons off curved
	## screen corners, on top of the system's notch-safe area.
	var edge_margin: float = 0.03
	## The TUNE panel tab last opened (its title).
	var tune_tab: String = ""
	## The seed of the last world played (0 = none yet), and whether a new game starts in
	## that world again (REPLAY) instead of a new one.
	var world_seed: int = 0
	var same_world: bool = false
	## The folder ([LandStore]) of the world REPLAY goes back to.
	var world_folder: String = ""
	## New games show the tutorial's tips along the way.
	var tutorial: bool = true
	## How hard the phone has to be shaken to report a bug (in g, on top of gravity; 0 = never).
	var shake_force: float = ShakeDetector.USUAL
	## When the newest crash already copied from the title screen happened (unix msec).
	var crash_seen: int = 0
	## The newest build whose changes were read on the "What's new" screen (-1 = it was never open).
	var whats_new_seen: int = -1

	func _init() -> void:
		if FileAccess.file_exists(PATH):
			var d: Dictionary = PixelAssets.parse_json(FileAccess.get_file_as_string(PATH))
			attack_side = ControlsLayout.Side.LEFT if str(d.get("attackSide", "RIGHT")) == "LEFT" else ControlsLayout.Side.RIGHT
			haptics = bool(d.get("haptics", true))
			sound = bool(d.get("sound", true))
			sfx_volume = float(d.get("sfxVolume", 0.8))
			screen_shake = bool(d.get("screenShake", true))
			sex = str(d.get("sex", "male"))
			race = str(d.get("race", "human"))
			look_seed = int(d.get("lookSeed", 1))
			hero_name = str(d.get("heroName", ""))
			edge_margin = float(d.get("edgeMargin", 0.03))
			tune_tab = str(d.get("tuneTab", ""))
			world_seed = int(d.get("worldSeed", 0))
			same_world = bool(d.get("sameWorld", false))
			world_folder = str(d.get("worldFolder", ""))
			tutorial = bool(d.get("tutorial", true))
			shake_force = float(d.get("shakeForce", ShakeDetector.USUAL))
			crash_seen = int(d.get("crashSeen", 0))
			whats_new_seen = int(d.get("whatsNewSeen", -1))

	func save() -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f == null:
			return
		var side := "LEFT" if attack_side == ControlsLayout.Side.LEFT else "RIGHT"
		f.store_string(JSON.stringify({"attackSide": side, "haptics": haptics, "sound": sound, "sfxVolume": sfx_volume, "screenShake": screen_shake, "sex": sex, "race": race, "lookSeed": look_seed, "heroName": hero_name, "edgeMargin": edge_margin, "tuneTab": tune_tab, "worldSeed": world_seed, "sameWorld": same_world, "worldFolder": world_folder, "tutorial": tutorial, "shakeForce": shake_force, "crashSeen": crash_seen, "whatsNewSeen": whats_new_seen}))
		f.close()
