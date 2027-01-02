class_name GameView
extends Node2D
## The game screen: a full-screen, camera-following dungeon with two-thumb controls.
## Movement thumb: touch anywhere (except the attack button) and steer; double-tap to dash.
## Attack thumb: the attack button floating in a bottom corner, usable while moving.
## Tap to swing, hold to charge (release for the charged move), swipe off it to dash-attack.
## Everything is drawn in _draw() from the world state, at a whole-number pixel scale.

const MAP_SIZE := 96
## How high a jumping enemy flies at the top of its leap (world px, times its scale).
const LEAP_HEIGHT := 18.0
const RADII: Array[float] = [0.55, 0.8, 1.0]
const FLOOR := 1
const WALL := 2
## Solid rock around the dungeon on a one-world map: drawn as ground (the mountain).
const MOUNTAIN := 3

## Plays itself with scripted input (CI smoke test).
var smoke: bool = false
## "sex,race,seed" to use instead of the saved hero (dev screenshots).
var hero_override: String = ""
## Dev screenshots: a pretend notch-safe area, a phone-like UI scale and an open TUNE panel.
var safe_override: Rect2i = Rect2i()
var ui_scale_override: float = 0.0
var open_tune: bool = false
## Screenshots: the TUNE tab to open (its title) instead of the saved one.
var open_tune_tab: String = ""
var open_gear: bool = false
## Screenshots: "strip" shows the event log lines (even with a pose), "full" opens the
## whole log, once the smoke run has played for a moment.
var open_log: String = ""
## Dev screenshots: "swing", "charge", "spin", "wave" or "dash" stages that moment, then sets
## [member shot_ready] so the screenshot catches it.
var pose: String = ""
## Which kind of first beach and valley ("lake,rocky"; screenshots only, "" = as the world has it).
var cove_kind: String = ""
var shot_ready: bool = false
## Dev screenshots: the weapon id to equip instead of the default.
var weapon_override: String = ""
var shield_override: String = ""
var arrow_override: String = ""
## Dev screenshots: which way the hero faces ("down", "up", "left" or "right").
var face_override: String = ""
## Dev screenshots: a fixed dungeon seed (0 = random), to compare looks on the same map.
var map_seed: int = 0

# Sweetie 16 palette.
var c_outline := Color.html("#1a1c2c")
var c_muted := Color.html("#566c86")
var c_gold := Color.html("#ffcd75")
var c_mark_yellow := Color.html("#ffdf3d")
var c_turn_in := Color.html("#5fe36b")
var c_mark_red := Color.html("#ff3b3b")
var c_shadow := Color.html("#b13e53")
var c_shadow_dim := Color.html("#5d275d")
var c_white := Color.html("#f4f4f4")
var c_debug := Color.html("#73eff7")
var c_orange := Color.html("#ef7d57")
var c_xp := Color.html("#41a6f6")
var c_rope := Color.html("#b9a27c")
var c_ice := Color.html("#94d4f6")
var c_stone := Color.html("#566c86")
var c_stone_light := Color.html("#94b0c2")
var c_slime := Color.html("#38b764")
var c_slime_light := Color.html("#a7f070")
var c_arena := Color(1.0, 0.82, 0.8)
## Charge ring color per level being charged toward.
var c_levels: Array[Color] = [Color.html("#ffcd75"), Color.html("#ef7d57"), Color.html("#73eff7")]

var _store: Stores.TuningStore
var _settings: Stores.Settings
## TUNE, GEAR, LOG and the debug map are there ([DevTools]). It stays as it was when the game was opened.
var _dev: bool = DevTools.on()
var _sfx: SoundFx
var _cinematic: Cinematic
## The scene at the start of the larger world while it plays, else null.
var _opening: Opening = null
## The storm before it, while that plays.
var _storm: StormView = null
var _surf := Surf.new()
var _footsteps := Footsteps.new()
var _birds := Birds.new(PixelAssets.parse_json(PixelAssets.read_text("res://assets/audio/birds.json")))
## The map whose waves the ground layer shows, and whether it shows them.
var _shore_for: DungeonMap = null
var _shore_on: bool = false
## Seconds left of a zoom punch-in (see [method _pixel_scale]).
var _zoom_left: float = 0.0
var _world: GameWorld
var _layout: ControlsLayout = ControlsLayout.compute(1, 1, ControlsLayout.Side.RIGHT)
var _scale: float = 2.0
## Screen area clear of the notch, system bars and curved corners (see ControlsLayout).
var _safe: Rect2i = Rect2i(0, 0, 1, 1)
var _size: Vector2 = Vector2.ONE
var _cam_base: Vector2 = Vector2.ZERO
var _font: PixelAssets.PixelFont
var _defs: Array[EnemyDef] = []
var _pickup_defs: Array[PickupDef] = []
## How long the panel of things to eat stays open (ms).
## The SWAP animation: seconds since the last swap, and the button icons from before it.
const SWAP_ANIM_TIME := 0.35
var _swap_anim: float = SWAP_ANIM_TIME
var _swap_old_atk: Texture2D = null
var _swap_old_swap: Texture2D = null
var _textures: Dictionary = {}
var _hero: HeroSprites
## What they are drawn from, and the ways they were dressed so far (what is worn -> [HeroSprites]).
var _sex_race_seed: Array = []
var _dressed: Dictionary = {}
var _mud_look := MudLook.new()
var _weapon: WeaponDef = WeaponDef.basic()
var _equipment: Equipment
## Randomness for flickering effects (sparks, flames); reseeded so they jitter per frame.
var _fx_rng := RandomNumberGenerator.new()
## Recent dash positions (x, y, age) for afterimages.
var _trail: Array[Vector3] = []
## Splits frame time into fixed rule steps (see [method _step_world]).
var _stepper := FixedStep.new()
## Hill cues (x, y, age, kind): dust kicked up climbing a bank (0), mud streaks while
## sliding (1). World px, seconds.
var _hill_fx: Array[Vector4] = []
var _hill_fx_timer: float = 0.0
var _last_level: int = 0
var _white_textures: Dictionary = {}
## Sprite key -> PixelAssets.Outline, so status effects fit each enemy's shape.
var _outlines: Dictionary = {}
## Animal id -> how many pictures it has of each name (see [AnimalLook]).
var _frames: Dictionary = {}
## While somebody in the water is drawn: a bridge hides what of them is under it, or they fade away in front of it.
var _under_bridge: bool = false
var _bridge_fade: float = 1.0
## Sprite key -> its most common bright color, for the droplets of a death pop.
var _body_colors: Dictionary = {}
var _status_fx: StatusFx = StatusFx.new(self)
var _tile_kinds: PackedByteArray = PackedByteArray()
var _tile_kinds_for: DungeonMap = null
## Cell -> its part of the flight's picture (column, row from the top) and how bright it is,
## on every stairwell's flights (see [Stairwell]).
var _steps: Dictionary = {}
var _shake_rng := RandomNumberGenerator.new()
var _world_origin: Vector2 = Vector2.ZERO
## Lighting passes over the world and the HUD drawn above them (children draw after us).
var _shade: LightOverlay
var _glow: LightOverlay
var _hud: Hud
var _void_mask: VoidMask
## Darkens what the hero can't see (TUNE "Field of view").
var _sight: SightLayer
## Tiles drawn this frame (for the void mask).
var _visible_tiles: Rect2i = Rect2i()
var _torches: Array[Vector2i] = []
var _scenery: SceneryDef = null
var _torches_for: DungeonMap = null
var _torches_spacing: int = 0
## Outdoor ground types (drawn by [GroundBaker]).
var _terrain: TerrainDef = null
## Zone types with floors (assets/content/dungeons.json).
var _dungeon_defs: Array[DungeonDef] = []
## How forts look, null without any. The fort the hero is inside of (not in its yard), or null.
var _forts: FortLook = null
var _homes: HomeDef = null
var _towns: TownDef = null
var _tales: TownTales = null
var _foods: Array[FoodDef] = []
## The panel of things to eat beside the food button is open until then (ms).
var _food_open: bool = false
## The food button makes way for SWAP, from 0 to 1.
var _food_up: float = 0.0
var _town_view: TownView = TownView.new()
var _pet_look: PetLook = PetLook.new()
var _arm_look: ArmLook = ArmLook.new()
var _crumble: CrumbleLook = null
var _crumble_of: Actors.BossFall = null
var _melt: MeltLook = null
## Of which boss ([member EnemyDef.id]).
var _melt_of: String = ""
var _in_fort: FortSite = null
## How much of the land is in view since stepping out (0 to 1), see [constant LAND_OPENS].
var _land_open: float = 1.0
## How much of the flare the outdoors has seen from a dungeon is left, seen from a fort.
const FORT_FLARE := 0.35
## How far the land outside shows from in a dungeon or fort (tiles past the mouth or window), and
## right at a dungeon's mouth.
const LAND_FROM_INSIDE := 8.0
const LAND_FROM_MOUTH := 15.0
## Seconds for all of the land to come into view when stepping out.
const LAND_OPENS := 0.35
## Daylight falling in at a dungeon's mouth: how far (px), and its color.
const DAYLIGHT_REACH := 130.0
const DAYLIGHT := Color(1.1, 1.02, 0.84)
## With daylight falling in, how much of the glare outside is left.
const GLARE_LEFT := 0.45
## How much of the dungeons' darkness a fort has: it has windows and people live in it.
const FORT_DARKNESS := 0.5
## This frame's props on screen that can be seen from where the hero is.
var _near_folk: Array[Townsfolk.Person] = []
var _near_props: Array[Scenery.Prop] = []
## Those of them that show through the walls of a fort.
var _behind_forts: Dictionary[Scenery.Prop, bool] = {}
## Prop id -> the colors of its shards.
var _shard_colors: Dictionary = {}
var _trees: TreeLook = null
## Wood, bark and leaves of struck branches.
const DUST: Array[Color] = [Color("a29d94"), Color("c4beae"), Color("7f7b78"), Color("5b7f3c")]
const SPLINTERS: Array[Color] = [Color(0.82, 0.65, 0.42), Color(0.43, 0.28, 0.2), Color(0.4, 0.65, 0.27), Color(0.31, 0.19, 0.15)]
## Trees don't hide enemies this close to the hero (px).
const SHOW_FOES := 110.0
## Ground index -> its sprite's palette colors (darkest first is not guaranteed: data order),
## for blades and water drawn over feet.
var _ground_colors: Dictionary = {}
var _chunks: GroundChunks = null
## The eyes adjusting between daylight and the dark (see [EyeAdaptation]).
var _eyes := EyeAdaptation.new()
var _zones: Array[ImageTexture] = []
var _surface: DungeonMap = null
var _surface_of: DungeonMap = null
## The window on a larger world drawn last (see [method _follow_window]).
var _window: DungeonMap = null
## The map drawn last in a larger world: the window, or a dungeon under it.
var _shown_place: DungeonMap = null
var _land_look: String = ""
var _zones_for: DungeonMap = null
## The map the eyes last adjusted on.
var _eyes_map: DungeonMap = null
## Builds the whole world in the background (see [method _start_world]).
var _outdoor_builder: BackgroundMaker = null
## The dungeon as generated and where the world's parts go (null: no outdoors).
var _source: DungeonMap = null
var _world_layout: Overworld.Layout = null
var _ground: GroundLayer
var _shade_for: DungeonMap = null
## The newest hill shading, and the ground it is of, for coming back up from a dungeon.
var _shade_kept: ImageTexture = null
var _shade_kept_for: DungeonMap = null
var _shade_key: String = ""
## Dev screenshots: tuning values to use ("cliffStyle" -> "2"; numbers only), not saved.
var tuning_overrides: Dictionary = {}
## Dev screenshots: start outdoors.
var start_outdoors: bool = false
## Self-playing runs start in the old dungeon (what most poses are staged in) unless this is on.
var smoke_on_beach: bool = false
## The larger world being planned for a new game (-1 = none), where it is stored, and the plan.
var _plan_task: int = -1
var _plan_folder: String = ""
var _planned: WorldPlan = null
var _world_def: WorldDef = null
## A new game is on its way to the beach: nothing to see yet.
var _starting: bool = false
## How far the plan of a new world has come; null when it is an old world being read back.
var _progress: WorldPlanner.Progress = null
## The saved game to go on with (CONTINUE on the title), or null for a new one.
var resume: SavedGame = null
## A recorded run to watch instead of playing (see [RunPlayer]), else null. It brings its own
## rules' data, tuning, gear, hero and land, and nothing of it is saved.
var replay: RunRecording = null
## A bot that plays here and now, watched like a recorded run (then [member replay] is its [member
## RunPlayer.run]), else null.
var live_bot: LiveBot = null
var _replayer: RunPlayer = null
## The last half minute, in case the player reports a bug. Null when nobody plays.
var _recorder: PlayRecorder = null
## The little scene of a tip, which this view then shows and nothing else (see [TipView]).
var demo: TipPlayer = null
## A view that has loaded all pictures already, to share them (for [member demo]).
var art_from: GameView = null
var _replay_bar: ReplayBar = null
## Where the land of the run that is watched is unpacked.
## About how many chunks of land are made before a new game starts, for its progress bar.
const FIRST_CHUNKS := 85
const REPLAY_FOLDER := "user://replay/world"
## Back to the list of runs.
signal replay_closed
## Another game by the same live bot.
signal live_again
## A new level's cue, waiting for the moment on screen to be over.
var _level_cue: String = ""
## Seconds until the game is saved again while playing, on top of when the app is hidden or left.
const SAVE_EVERY := 10.0
var _save_in: float = SAVE_EVERY

var _move_index: int = -1
var _move_pos: Vector2 = Vector2.ZERO
var _anchor: Vector2 = Vector2.ZERO
## Where the joystick is drawn, on its way back to its corner once the thumb is off, and how clearly (0 to 1).
var _stick_at: Vector2 = Vector2.INF
var _stick_seen: float = 0.0
var _button_index: int = -1
var _swipe: Gestures.AttackSwipe = null
var _double_tap := Gestures.DoubleTap.new()

var _ui_layer: CanvasLayer
var _tune_button: Button
var _log: EventLogView
var _panel: TuningPanel
var _gear: GearPanel
## Where points are spent, the MENU's button to it, and the one on the HUD while there are
## points left (where it is, and the finger on it).
var _stats: StatsView
var _skills: SkillsView
var _hero_button: Button
## The player's own menu behind that button (points, tutorial; David, Dec 23), and the tip on screen.
## The character screen, whose tabs the four others are.
var _book: HeroBook
var _settings_panel: SettingsPanel
var _inventory: InventoryView
var _quests: QuestsView
var _spells: SpellbookView
var _magic_look := MagicLook.new()
## The thumb on the attack button with a staff or wand in hand, and where it is now.
var _flick: Gestures.SpellFlick = null
var _flick_at: Vector2 = Vector2.ZERO
## Where to travel from a waypoint, and what waypoints look like.
var _travel: TravelView
var _waypoint_look := WaypointLook.new()
var _tip: TipView
var _lesson: LessonView
## What is being said, and who the neighbor is (made when the hero first has one).
var _talk: TalkView
var _chest: ChestView
var _neighbor: HeroSprites = null
var _child_look: ChildSprites = null
var _child_for: String = ""
## How far up the picture has moved to keep both above the box (screen px).
var _talk_lift: float = 0.0
var _neighbor_for: String = ""
## The hunter and the carter, and who these looks are for.
var _rolled: Dictionary[String, HeroSprites] = {}
var _cart_look: CartLook = CartLook.new()
var _ox_look: OxLook = OxLook.new()
var _points_rect: Rect2 = Rect2()
var _skill_rect: Rect2 = Rect2()
var _points_index: int = -1
var _gear_button: Button
## The minimap and world map, and the small button left of the minimap that TUNE, GEAR and
## LOG fold into (David, Dec 22).
var _map: MapView
## The larger world's plan, full screen over TUNE (made when first opened).
var _preview: WorldPreview
var _menu_button: Button
var _menu_open: bool = false
## A finger that went down on the minimap; lifting it there opens the map.
var _map_index: int = -1

var _smoke_time: float = 0.0
var _smoke_frames: int = 0
var _smoke_pose_at: float = -1.0
## Dev screenshots: holds the staged scene still.
var _frozen: bool = false


func tuning() -> Tuning:
	return _store.current


func tuning_store() -> Stores.TuningStore:
	return _store


func settings() -> Stores.Settings:
	return _settings


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_store = Stores.TuningStore.new(PixelAssets.read_text("res://assets/tuning/defaults.json"), _dev)
	_settings = Stores.Settings.new()
	_sfx = SoundFx.new(PixelAssets.read_text("res://assets/audio/sfx.json") if demo == null else "{}")
	if demo == null:
		# The storm's first: a new game opens with it.
		var more: Dictionary = PixelAssets.parse_json(PixelAssets.read_text("res://assets/audio/storm.json"))
		more.merge(PixelAssets.parse_json(PixelAssets.read_text("res://assets/audio/animals.json")))
		_sfx.add_in_background(more)
	add_child(_sfx)
	apply_sound_settings()
	if replay != null:
		_store.current.copy_from(Tuning.from_dict(replay.tuning, _store.current))
		_store.current.show_debug_overlay = false
		_store.current.opening_scene = false
		_store.current.warp_map = false
		if not replay.tuning.has("wakeAtWaypoint"):
			# From before there were waypoints.
			_store.current.wake_at_waypoint = false
		_settings.haptics = false
	if not tuning_overrides.is_empty():
		_store.current.copy_from(Tuning.from_dict(tuning_overrides, _store.current))
	_font = PixelAssets.parse_font(PixelAssets.read_text("res://assets/ui/font5x7.json"))
	var sex := _settings.sex
	var race := _settings.race
	var look_seed := _settings.look_seed
	var called := _settings.hero_name
	if resume != null:
		sex = str(resume.look.get("sex", sex))
		race = str(resume.look.get("race", race))
		look_seed = int(resume.look.get("seed", look_seed))
		called = resume.hero_name()
	if replay != null:
		sex = str(replay.look.get("sex", sex))
		race = str(replay.look.get("race", race))
		look_seed = int(replay.look.get("seed", look_seed))
		called = str(replay.look.get("name", ""))
	if hero_override != "":
		var parts := hero_override.split(",")
		sex = parts[0]
		race = parts[1] if parts.size() > 1 else race
		look_seed = int(parts[2]) if parts.size() > 2 else look_seed
		called = parts[3] if parts.size() > 3 else ""
	_sex_race_seed = [sex, race, look_seed]
	_dress(null)
	_load_texture("floor", "res://assets/sprites/floor.json", {})
	_load_texture("wall", "res://assets/sprites/wall.json", {})
	_load_texture("torch", "res://assets/sprites/torch.json", {})
	var weapons := WeaponDef.parse_all(_content("content/weapons.json"))
	if weapons.is_empty():
		push_error("Bad weapons: " + PixelAssets.last_error)
	var shields := ShieldDef.parse_all(_content("content/shields.json"))
	if shields.is_empty():
		push_error("Bad shields: " + PixelAssets.last_error)
	var arrows := ArrowDef.parse_all(_content("content/arrows.json"))
	if arrows.is_empty():
		push_error("Bad arrows: " + PixelAssets.last_error)
	_equipment = Equipment.new(weapons, shields, arrows, ArmorDef.parse_all(PixelAssets.read_text("res://assets/content/armors.json")))
	_equipment.stories = ItemStories.read()
	if _equipment.stories == null:
		push_error("Bad item stories: " + PixelAssets.last_error)
	if replay == null:
		# What GEAR changed, like TUNE's values. And games saved without their gear had it only there.
		if _dev or (resume != null and resume.gear.is_empty()):
			Stores.EquipmentStore.load_into(_equipment)
		if resume != null and not resume.gear.is_empty():
			_equipment.apply_dict(resume.gear)
	else:
		_equipment.apply_dict(replay.gear)
	# Screenshots: "--weapon=bow" puts it in hand, "--weapon=storm_sword,willow_wand" carries just these two (the last one
	# in hand; "none" = nothing there), "--shield=none" empties the left hand.
	var wanted := weapon_override.split(",", false)
	if wanted.size() == 1:
		_equipment.take(wanted[0])
	elif wanted.size() == 2:
		_equipment.carry(wanted[0], wanted[1], true)
	if shield_override == "none":
		_equipment.shield_index = -1
	for i: int in _equipment.shields.size():
		if _equipment.shields[i].id == shield_override:
			_equipment.shield_index = i
	for i: int in _equipment.arrows.size():
		if _equipment.arrows[i].id == arrow_override:
			_equipment.arrow_index = i
	_pickup_defs = PickupDef.parse_all(_content("content/pickups.json"))
	if _pickup_defs.is_empty():
		push_error("Bad pickups: " + PixelAssets.last_error)
	for pd: PickupDef in _pickup_defs:
		_load_texture("pickup:" + pd.id, "res://assets/" + pd.sprite_path, {})
	_defs = EnemyDef.parse_all(_content("content/enemies.json"))
	_defs.append_array(EnemyDef.parse_all(_content("content/animals.json")))
	if art_from != null:
		for of: Array in [[_textures, art_from._textures], [_white_textures, art_from._white_textures], [_outlines, art_from._outlines], [_frames, art_from._frames]]:
			(of[0] as Dictionary).merge(of[1] as Dictionary)
	for def: EnemyDef in _defs if art_from == null else ([] as Array[EnemyDef]):
		_load_texture("enemy:" + def.id, "res://assets/" + def.sprite_path, def.palette_override)
		if def.wild != null:
			_load_frames(def)
		if def.shell != null:
			for i: int in def.shell.sprites.size():
				_load_texture(_shell_key(def, i), "res://assets/" + def.shell.sprites[i], def.palette_override)
		if def.sits != null:
			for i: int in def.sits.sprites.size():
				_load_texture("enemy:%s/sits%d" % [def.id, i], "res://assets/" + def.sits.sprites[i], def.palette_override)
		if def.corpse_path != "":
			_load_texture("corpse:" + def.id, "res://assets/" + def.corpse_path, def.palette_override)
	for what: String in ["person", "sign", "chest"]:
		_load_texture("do:" + what, "res://assets/sprites/home/do_%s.json" % what, {})
	_load_texture("do:waypoint", "res://assets/sprites/waypoint/do_waypoint.json", {})
	for part: String in WaypointLook.PARTS:
		_load_texture("waypoint:" + part, "res://assets/sprites/waypoint/%s.json" % part, {})
	_load_terrain()
	_scenery = SceneryDef.parse(PixelAssets.read_text("res://assets/content/scenery.json"))
	if _scenery == null:
		push_error("Bad scenery: " + PixelAssets.last_error)
	for prop: SceneryDef.PropDef in _scenery.props if _scenery != null else []:
		_load_texture("prop:" + prop.id, "res://assets/" + prop.sprite_path, {})
	var forts := FortDef.parse(PixelAssets.read_text("res://assets/content/fort.json")) if demo == null else null
	if demo != null:
		pass
	elif forts == null:
		push_error("Bad forts: " + PixelAssets.last_error)
	else:
		_forts = FortLook.new(forts)
		for id: String in forts.pieces:
			_load_texture("prop:" + id, "res://assets/" + (forts.pieces[id] as FortDef.Piece).sprite_path, {})
		_homes = HomeDef.parse(PixelAssets.read_text("res://assets/content/homes.json"), forts)
		if _homes == null:
			push_error("Bad homes: " + PixelAssets.last_error)
		else:
			_towns = TownDef.parse(PixelAssets.read_text("res://assets/content/towns.json"), _scenery, _homes, _terrain)
			_tales = TownTales.parse(PixelAssets.read_text("res://assets/content/town_tales.json"))
			_foods = FoodDef.parse_all(PixelAssets.read_text("res://assets/content/foods.json"))
			for food: FoodDef in _foods:
				_load_texture("food:" + food.id, "res://assets/" + food.sprite_path, {})
			if _towns == null or _tales == null or _foods.is_empty():
				push_error("Bad towns: " + PixelAssets.last_error)
		for id: String in _homes.pieces if _homes != null else {}:
			_load_texture("prop:" + id, "res://assets/" + (_homes.pieces[id] as FortDef.Piece).sprite_path, {})
	_dungeon_defs = DungeonDef.with_fort(DungeonDef.parse_all(PixelAssets.read_text("res://assets/content/dungeons.json")), forts)
	if _dungeon_defs.is_empty():
		push_error("Bad dungeons: " + PixelAssets.last_error)
	else:
		_load_texture("stairs", "res://assets/sprites/stairs/%s.json" % _dungeon_defs[0].stairs_look, {})
	var seed_value := resume.world_seed if resume != null else map_seed if map_seed != 0 else fresh_seed()
	if replay != null:
		seed_value = replay.world_seed
	_remember_seed(seed_value)
	var beach := resume != null or _starts_on_beach()
	var start := _waiting_room() if beach or replay != null else _make_world(seed_value)
	if demo != null:
		start = TipPlayer.beach(_terrain, (demo as TipPlayer).def.scene.mud)
	elif replay != null and live_bot == null and replay.land.is_empty():
		start = RunRecording.unpack_arena(replay.arena)
	_world = GameWorld.new(start, tuning(), _defs, seed_value)
	_world.sight.background = true
	_world.magic.book = SpellDef.parse_all(_content("content/spells.json"))
	if _world.magic.book.is_empty():
		push_error("Bad spells: " + PixelAssets.last_error)
	for spell: SpellDef in _world.magic.book:
		_load_texture("spell:" + spell.id, "res://assets/" + spell.icon_path, {})
	# Runs recorded before there were skills go on without.
	var trees := _content("content/skills.json") if replay == null or demo != null else replay.text("content/skills.json")
	if trees != "":
		_world.skills.book = SkillDef.parse(trees)
		if _world.skills.book == null:
			push_error("Bad skills: " + PixelAssets.last_error)
		_world.skills.apply(_world)
	_world.look = {"sex": sex, "race": race, "seed": look_seed, "name": called}
	if live_bot != null:
		_replayer = live_bot
		live_bot.begin(_world, tuning().step_rate)
		_plan_world(seed_value)
	elif demo != null:
		_replayer = demo
	elif replay != null:
		_replayer = RunPlayer.new(replay)
	elif beach:
		_plan_world(seed_value)
	else:
		_start_world()
	if _replayer == null and not smoke:
		_recorder = PlayRecorder.new()
		_recorder.backup = PlayBackup.new()
		_recorder.backup.facts = report_facts
		_world.play_log.on = true
	_world.pickup_defs = _pickup_defs
	_world.tips.book = TipDef.parse(PixelAssets.read_text("res://assets/content/tips.json"))
	if _world.tips.book == null:
		push_error("Bad tips: " + PixelAssets.last_error)
	_world.mission.book = MissionBook.read()
	if _world.mission.book == null:
		push_error("Bad first mission: " + PixelAssets.last_error)
	_world.stats.defs = StatDef.parse_all(_content("content/stats.json"))
	if _world.stats.defs.is_empty():
		push_error("Bad stats: " + PixelAssets.last_error)
	if start_outdoors:
		travel()
	apply_equipment(true)
	_fx_rng.seed = seed_value
	_ground = GroundLayer.new()
	add_child(_ground)
	_shade = LightOverlay.new(false)
	add_child(_shade)
	_glow = LightOverlay.new(true)
	add_child(_glow)
	_sight = SightLayer.new()
	add_child(_sight)
	_void_mask = VoidMask.new(self)
	add_child(_void_mask)
	_cinematic = Cinematic.new(PixelAssets.read_text("res://assets/ui/moments.json"), _font, c_outline)
	add_child(_cinematic)
	_hud = Hud.new(self)
	add_child(_hud)
	_build_ui()
	get_viewport().size_changed.connect(relayout)
	# Added in the middle of a frame, it is drawn once before the first [method _process]: no map of the waiting room yet.
	_hide_ui_in_opening()
	relayout()
	if replay != null and not replay.land.is_empty():
		_walk_recorded_land()


## A file of the rules' data: the recorded run's own while one is watched.
func _content(path: String) -> String:
	var recorded := replay.text(path) if replay != null else ""
	return recorded if recorded != "" else PixelAssets.read_text("res://assets/" + path)


func _walk_recorded_land() -> void:
	_world_def = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	replay.unpack_land(REPLAY_FOLDER)
	var plan := LandStore.stored_plan(REPLAY_FOLDER, _world_def)
	if plan == null:
		push_error("The recorded run has no land")
		return
	plan.begin(str(replay.look.get("race", "")))
	if replay.is_report():
		# In the middle of a game, not at its start.
		var game := SavedGame.from_bytes(replay.frames[0][2])
		walk_world(plan, _world_def, REPLAY_FOLDER, game.tile(), game)
	else:
		walk_world(plan, _world_def, REPLAY_FOLDER, plan.tile_of(plan.start))
	_world.land.punctual = true


func equipment() -> Equipment:
	return _equipment


func world() -> GameWorld:
	return _world


## Switches between the two weapons (SWAP button, Q key, gear screen).
func swap_sets() -> void:
	if not _equipment.can_swap():
		return
	_swap_old_atk = _textures.get("atk_icon", null)
	_swap_old_swap = _textures.get("swap_icon", null)
	_equipment.swap_set()
	_swap_anim = 0.0
	apply_equipment(true)
	_world.start_swap()
	_world.log_event("hero swaps to the %s" % _weapon.display_name)
	if _settings.haptics:
		Input.vibrate_handheld(15)


## A touch on the food button opens the panel to pick from, which stays until something is eaten, the button is touched
## again or the hero attacks (David, Dec 25: never eat by accident). False if the touch is somewhere else.
func _touch_food(at: Vector2) -> bool:
	var held := _world.provisions.held
	if held.is_empty():
		return false
	var s := _layout.food_scale(_unit(), held.size())
	if _is_food_open() and _layout.food_panel(held.size(), s).has_point(at):
		for i: int in held.size():
			if _layout.food_row(i, held.size(), s).has_point(at) and _world.provisions.can_eat(_world):
				_food_open = false
				_note_act(HeroControls.EAT, i)
				_world.provisions.eat(_world, held[i])
				break
		return true
	if _layout.hits_button(at) or not _layout.hits_food(at):
		return false
	_food_open = not _food_open
	return true


func _is_food_open() -> bool:
	return _food_open and not _world.provisions.held.is_empty()


## The food button above SWAP, once there is something to eat, and the panel it opens.
func _draw_food_button(u: float) -> void:
	var held := _world.provisions.held
	if held.is_empty():
		return
	var r := float(_layout.swap_radius)
	_layout.place_food(_food_up)
	var at := Vector2(_layout.food_x, _layout.food_y)
	var fill := c_muted if _world.provisions.can_eat(_world) else c_shadow_dim
	_draw_face(at, r, c_gold if _is_food_open() else fill, _textures.get("food:" + held[0].def.id, null), 1.3, 1.0, u)
	_draw_count(at, r, _world.provisions.portions(), u)
	if _is_food_open():
		_draw_food_panel(_layout.food_scale(_unit(), held.size()))


## What the hero carries to eat, a row each: picture, name, what it does and how many.
func _draw_food_panel(s: float) -> void:
	var held := _world.provisions.held
	var panel := _layout.food_panel(held.size(), s)
	_hud.draw_rect(panel.grow(2.0 * s), c_outline)
	_hud.draw_rect(panel.grow(s), c_gold)
	_hud.draw_rect(panel, _talk.c_paper)
	var seen := Color(1.0, 1.0, 1.0, 1.0 if _world.provisions.can_eat(_world) else 0.5)
	for i: int in held.size():
		var row := _layout.food_row(i, held.size(), s)
		if i > 0:
			_hud.draw_rect(Rect2(row.position, Vector2(row.size.x, s)), c_outline)
		var tex: Texture2D = _textures.get("food:" + held[i].def.id, null)
		if tex != null:
			var size := tex.get_size() * s * 1.5
			_hud.draw_texture_rect(tex, Rect2((row.position + Vector2(13.0, 17.0) * s - size / 2.0).round(), size), false, seen)
		PixelText.draw(_hud, _font, held[i].name.to_upper(), row.position + Vector2(27.0, 4.0) * s, s, c_white * seen)
		var effects := held[i].def.effects()
		for k: int in effects.size():
			PixelText.draw(_hud, _font, effects[k], row.position + Vector2(27.0, 14.0 + 9.0 * k) * s, s, c_gold * seen)
		var many := "x%d" % held[i].count
		PixelText.draw(_hud, _font, many, row.position + Vector2(row.size.x / s - PixelText.width(_font, many) - 3.0, 4.0) * s, s, c_white * seen)


func _draw_count(at: Vector2, r: float, many: int, u: float) -> void:
	if many < 2:
		return
	var spot := (at + Vector2(r * 0.45, r * 0.35)).round()
	PixelText.draw(_hud, _font, str(many), spot + Vector2(u, u), u, c_outline)
	PixelText.draw(_hud, _font, str(many), spot, u, c_white)


## Hands the equipped sword and shield to the game. Tweaks show up at once, since the world
## holds the same objects; [param reload_art] also rebuilds their sprites after a switch.
func apply_equipment(reload_art: bool) -> void:
	_weapon = _equipment.weapon()
	_dress(_equipment.looks(str(_sex_race_seed[0])))
	_equipment.give_to(_world)
	# Self-playing runs (CI, screenshots) never overwrite the gear saved on a device.
	if not smoke and replay == null and _dev:
		Stores.EquipmentStore.save(_equipment)
	if not reload_art:
		return
	# Fists have no weapon sprite.
	for key: String in ["weapon", "weapon_diag"]:
		_textures.erase(key)
		_white_textures.erase(key)
	if _weapon.sprite_path != "":
		_load_texture("weapon", "res://assets/" + _weapon.sprite_path, _weapon.palette_override)
	if _weapon.diagonal_sprite_path != "":
		_load_texture("weapon_diag", "res://assets/" + _weapon.diagonal_sprite_path, _weapon.palette_override)
	var quiver := _world.quiver
	_load_texture("arrow", "res://assets/" + ArrowDef.SPRITE, quiver.palette_override)
	_load_texture("arrow_diag", "res://assets/" + ArrowDef.DIAGONAL_SPRITE, quiver.palette_override)
	var shield := _world.shield
	if shield.sprite_path != "":
		_load_texture("shield", "res://assets/" + shield.sprite_path, shield.palette_override)
	# ATK shows the weapon in use, SWAP the other one.
	_load_icon("atk_icon", _weapon)
	_load_icon("swap_icon", _equipment.other_weapon())


## The hero in what they wear (see [method HeroSprites.roll]).
func _dress(worn: Variant) -> void:
	if art_from != null:
		_hero = art_from._hero
		return
	var key := str(worn)
	if not _dressed.has(key):
		_dressed[key] = HeroSprites.new(HeroSprites.roll(str(_sex_race_seed[0]), str(_sex_race_seed[1]), int(_sex_race_seed[2]), worn))
	_hero = _dressed[key]


## A weapon's button icon (its icon sprite, else its diagonal or upright sprite). Fists take
## the hero's own skin colors.
func _load_icon(key: String, w: WeaponDef) -> void:
	_textures.erase(key)
	if w == null:
		return
	var icon := w.icon_path
	if icon == "":
		icon = w.diagonal_sprite_path if w.diagonal_sprite_path != "" else w.sprite_path
	if icon == "":
		return
	var palette := w.palette_override
	if w.unarmed and _hero != null:
		palette = {"3": _hero.skin_light, "2": _hero.skin_shade}
	_load_texture(key, "res://assets/" + icon, palette)


func _load_texture(key: String, path: String, palette_override: Dictionary) -> void:
	var sprite := PixelAssets.parse_sprite(PixelAssets.read_text(path))
	if sprite == null:
		push_error("Bad sprite %s: %s" % [path, PixelAssets.last_error])
		return
	_textures[key] = PixelAssets.make_texture(sprite, palette_override)
	_outlines[key] = PixelAssets.outline(sprite)
	_white_textures[key] = PixelAssets.make_texture(sprite, palette_override, true)


## An animal's other pictures, as "enemy:<id>/<name>:<number>".
func _load_frames(def: EnemyDef) -> void:
	var frames := PixelAssets.parse_frames(PixelAssets.read_text("res://assets/" + def.sprite_path))
	var counts: Dictionary = {}
	for name: String in frames:
		var sprites: Array[PixelAssets.IndexedSprite] = frames[name]
		counts[name] = sprites.size()
		for i: int in sprites.size():
			var key := "enemy:%s/%s:%d" % [def.id, name, i]
			_textures[key] = PixelAssets.make_texture(sprites[i], def.palette_override)
			_outlines[key] = PixelAssets.outline(sprites[i])
			_white_textures[key] = PixelAssets.make_texture(sprites[i], def.palette_override, true)
	_frames[def.id] = counts


func _load_terrain() -> void:
	_terrain = TerrainDef.parse(PixelAssets.read_text("res://assets/content/terrain.json"))
	if _terrain == null:
		push_error("Bad terrain: " + PixelAssets.last_error)
		return
	for i: int in _terrain.grounds.size():
		var g := _terrain.grounds[i]
		var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + g.sprites[0]))
		var colors: Array[Color] = []
		if sprite != null:
			var keys: Array = sprite.palette.keys()
			keys.sort()
			for key: String in keys:
				colors.append(sprite.palette[key])
		_ground_colors[i] = colors
	_trees = TreeLook.new(_terrain)
	_load_texture("sand", "res://assets/" + _terrain.grounds[_terrain.role("beach")].sprites[0], {})
	_load_texture("shallow", "res://assets/" + _terrain.grounds[_terrain.role("shallow")].sprites[0], {})


## Screen pixels per layout unit of buttons and panels.
func button_scale() -> float:
	return ui_scale_override if ui_scale_override > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)


func _build_ui() -> void:
	var ui_scale := button_scale()
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	_map = MapView.new(_font, _terrain, _cinematic, ui_scale)
	_map.warp = warp_to
	_map.with_debug = _dev
	if replay == null:
		_map.debug_changed = _store.save
	_panel = TuningPanel.new(self, ui_scale)
	_panel.visible = false
	_ui_layer.add_child(_panel)
	_tune_button = Button.new()
	_tune_button.text = "TUNE"
	_tune_button.modulate = Color(1, 1, 1, 0.6)
	_tune_button.add_theme_font_size_override("font_size", int(16 * ui_scale))
	_tune_button.custom_minimum_size = Vector2(90, 40) * ui_scale
	_ui_layer.add_child(_tune_button)
	_tune_button.pressed.connect(_toggle_panel)
	_panel.visible = open_tune
	_gear = GearPanel.new(self, ui_scale)
	_gear.visible = open_gear
	_ui_layer.add_child(_gear)
	_gear_button = Button.new()
	_gear_button.text = "GEAR"
	_gear_button.modulate = Color(1, 1, 1, 0.6)
	_gear_button.add_theme_font_size_override("font_size", int(16 * ui_scale))
	_gear_button.custom_minimum_size = Vector2(90, 40) * ui_scale
	_ui_layer.add_child(_gear_button)
	_gear_button.pressed.connect(_toggle_gear)
	_hero_button = Button.new()
	_hero_button.icon = _hero_face()
	_hero_button.expand_icon = true
	_hero_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hero_button.modulate = Color(1, 1, 1, 0.85)
	_hero_button.custom_minimum_size = Vector2(60, 44) * ui_scale
	_ui_layer.add_child(_hero_button)
	_hero_button.pressed.connect(open_book)
	_inventory = InventoryView.new(_font)
	_inventory.item_icon = item_icon
	_inventory.key_defs = KeyDef.parse_all(_content("content/keys.json"))
	_inventory.key_icon = _key_icon
	_inventory.hero = func() -> Texture2D: return _hero.texture("down", 0)
	_skills = SkillsView.new(_font)
	_skills.dev = _dev
	_skills.spells_wanted.connect(open_book.bind("spells"))
	_spells = SpellbookView.new(_font)
	_stats = StatsView.new(_font)
	_stats.settings_wanted.connect(open_settings)
	_quests = QuestsView.new(_font)
	_quests.mark = func(kind: String) -> Texture2D: return _map.icon("quest_" + kind)
	_quests.map_wanted.connect(_show_on_map)
	var pages: Array[MenuPage] = [_inventory, _skills, _spells, _stats, _quests]
	for page: MenuPage in pages:
		page.play = play_sound
		page.video_wanted.connect(show_tip.bind(true))
	_book = HeroBook.new(_font, pages, _icon_at)
	_ui_layer.add_child(_book)
	_settings_panel = SettingsPanel.new(_settings, ui_scale)
	_settings_panel.visible = false
	_settings_panel.changed.connect(func() -> void:
		apply_sound_settings()
		relayout()
	)
	_settings_panel.volume_tried.connect(play_sound.bind("pickup"))
	_settings_panel.tips_switched.connect(func(on: bool) -> void:
		_world.tips.restart(on)
		_world.note("tip", "on" if on else "off")
	)
	_settings_panel.closed.connect(func() -> void: _settings_panel.visible = false)
	_ui_layer.add_child(_settings_panel)
	_travel = TravelView.new(_font)
	_travel.play = play_sound
	_travel.icon = _map.icon("waypoint")
	_travel.picture = func() -> Texture2D: return _map.land.picture(_world.land.atlas)
	_ui_layer.add_child(_travel)
	_tip = TipView.new(_font, self)
	_tip.closed.connect(_on_tip_closed)
	_ui_layer.add_child(_tip)
	_lesson = LessonView.new(_font)
	_lesson.play = play_sound
	_lesson.area_of_thing = _area_of_thing
	_lesson.tapped.connect(_on_lesson_tapped)
	_lesson.closed.connect(_on_lesson_closed)
	# Over all the others.
	_lesson.z_index = 10
	_ui_layer.add_child(_lesson)
	_talk = TalkView.new(_font)
	_talk.item_icon = item_icon
	_talk.answering = func(number: int) -> void: _note_act(HeroControls.TALK, number)
	_ui_layer.add_child(_talk)
	_chest = ChestView.new(_font)
	_chest.play = play_sound
	_chest.item_icon = item_icon
	_chest.key_defs = _inventory.key_defs
	_chest.key_icon = _key_icon
	_load_texture("chest", "res://assets/sprites/home/treasure_open.json", {})
	_chest.picture = _textures["chest"]
	_chest.choosing = func(choice: int) -> void: _note_act(HeroControls.TALK, choice)
	_ui_layer.add_child(_chest)
	_log = EventLogView.new(ui_scale)
	_ui_layer.add_child(_log)
	_ui_layer.add_child(_log.button)
	_log.button.pressed.connect(_on_log_toggled)
	_menu_button = Button.new()
	_menu_button.text = "MENU"
	_menu_button.modulate = Color(1, 1, 1, 0.6)
	_menu_button.add_theme_font_size_override("font_size", int(14 * ui_scale))
	_menu_button.custom_minimum_size = Vector2(60, 40) * ui_scale
	_menu_button.pressed.connect(func() -> void: _menu_open = not _menu_open)
	_ui_layer.add_child(_menu_button)
	_ui_layer.add_child(_map)
	if _replayer != null:
		_replay_bar = ReplayBar.new(_replayer, _world, _font, ui_scale)
		_replay_bar.back_pressed.connect(func() -> void: replay_closed.emit())
		_replay_bar.again_pressed.connect(func() -> void: live_again.emit())
		_ui_layer.add_child(_replay_bar)
	# Under the panels: they cover the minimap.
	_ui_layer.move_child(_map, 0)
	# The buttons stay above both panels, so either can be closed with its own button.
	_ui_layer.move_child(_tune_button, -1)
	_ui_layer.move_child(_gear_button, -1)
	_ui_layer.move_child(_log.button, -1)


## The log's own button already opened or closed it; the other screens close.
func _on_log_toggled() -> void:
	_panel.visible = false
	_gear.visible = false
	_release_controls()


## Another screen opened or closed: fingers on the controls let go, the menu folds up.
func _release_controls() -> void:
	_menu_open = false
	_move_index = -1
	_button_index = -1
	_map_index = -1
	_points_index = -1
	if _replayer == null:
		_world.cancel_charge()
	if _recorder != null:
		_recorder.pause()


## The player's settings.
func open_settings() -> void:
	_release_controls()
	_settings_panel.tips = _world.tips
	_settings_panel.rebuild()
	_settings_panel.visible = true


## The full-screen world map.
func open_map() -> void:
	_release_controls()
	_map.show_full()


## The map around a tile of the larger world, from the list of quests.
func _show_on_map(tile: Vector2i) -> void:
	_book.close()
	open_map()
	_map.look_at_tile(tile)


## Straight to a tile of the larger world (the debug map).
func warp_to(tile: Vector2i) -> void:
	if _world.land != null:
		_world.land.go_to(tile)


## TUNE Worldgen: the plan of the larger world for this world's seed.
func open_world_preview() -> void:
	if _preview == null:
		_preview = WorldPreview.new(_font, tuning(), button_scale())
		_preview.walk = walk_world
		_ui_layer.add_child(_preview)
	_preview.open(world_seed(), Rect2(_safe), _unit(), str(_world.look.get("race", "human")))


func _starts_on_beach() -> bool:
	if replay != null:
		return false
	return smoke_on_beach if smoke else tuning().beach_start


## Where the rules keep the hero until the larger world is there.
static func _waiting_room() -> DungeonMap:
	return DungeonMap.generate(32, 32, 1)


## Starts a new game in the larger world of [param seed_value]: plans it in the background,
## then [method _start_when_planned] puts the hero on its beach.
func _plan_world(seed_value: int) -> void:
	_finish_plan()
	_starting = true
	_world.cues.clear()
	_world_layout = null
	if _world_def == null:
		_world_def = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	if _world_def == null:
		push_error("Bad world: " + PixelAssets.last_error)
		_starting = false
		return
	var def := _world_def
	var options := WorldPlanner.Options.from_tuning(tuning())
	# A live bot's world is never stored.
	var folder := resume.folder if resume != null else "" if live_bot != null else LandStore.folder_for(seed_value, options)
	_plan_folder = folder
	_progress = null if folder != "" and FileAccess.file_exists(folder.path_join(LandStore.PLAN_FILE)) else WorldPlanner.Progress.new()
	var progress := _progress
	var race := str(_world.look.get("race", "human"))
	_plan_task = WorkerThreadPool.add_task(func() -> void: _planned = LandStore.plan_for(folder, def, options, seed_value, race, progress), true, "plan world")


func _finish_plan() -> void:
	if _plan_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_plan_task)
		_plan_task = -1


func _start_when_planned() -> void:
	if not _starting or pose.begins_with("loading"):
		return
	if _plan_task >= 0:
		# Self-playing runs count frames, so they don't go on without it.
		if not smoke and not WorkerThreadPool.is_task_completed(_plan_task):
			return
		_finish_plan()
		if resume == null:
			walk_world(_planned, _world_def, _plan_folder, _planned.tile_of(_planned.start), null, _settings.tutorial or smoke or live_bot != null)
			if not smoke and live_bot == null:
				LandStore.forget_worlds(tuning().worlds_kept, _plan_folder)
		else:
			walk_world(_planned, _world_def, _plan_folder, resume.tile(), resume)
			# Whatever starts from here on (TUNE New map) is a new game.
			resume = null
	elif not _world.land.loading:
		_starting = false


## Walks in the larger world [param plan], from [param tile]. Its land is made as you go and
## stored in [param folder] (see [LandStore]). With [param game] the hero goes on as saved. Without
## [param tutorial] a new game begins the same, but no tips come up along the way (David, Dec 25).
func walk_world(plan: WorldPlan, def: WorldDef, folder: String, tile: Vector2i, game: SavedGame = null, tutorial: bool = true) -> void:
	save_land()
	if _recorder != null:
		_recorder.reset()
	_window = null
	_shown_place = null
	_world_layout = null
	if _outdoor_builder != null:
		_outdoor_builder.finish()
	var stream := LandStream.new(LandStore.new(plan, def, _terrain, "" if smoke else folder))
	stream.store.scenery = _scenery
	stream.store.cove_kind = cove_kind
	stream.store.homes = _homes
	stream.store.towns = _towns
	stream.store.tales = _tales
	stream.store.foods = _foods
	stream.store.home_kind = Homestead.kind_for(str(_world.look.get("race", "human")), tuning().home_fits_race)
	stream.store.tree_amount = tuning().tree_amount
	stream.store.branch_amount = tuning().branch_amount
	if not _dungeon_defs.is_empty():
		stream.store.add_dungeons(_dungeon_defs)
		stream.store.dungeon_floors = tuning().dungeon_floors
		stream.store.most_stairs = tuning().stairs_per_floor
	stream.home = plan.tile_of(plan.start)
	_dress_land(stream)
	_cinematic.zone_names.clear()
	for z: WorldPlan.Zone in plan.zones:
		_cinematic.zone_names.append(z.name)
	if game != null:
		_world.resume(stream, game)
	else:
		_world.enter_land(stream, plan.world_seed, tile)
		_world.tips.restart(tutorial and tile == stream.home and tuning().bare_start)
	_panel.visible = false
	_end_opening()
	_save_in = SAVE_EVERY
	if game == null and tile == stream.home and replay == null and tuning().bare_start and weapon_override == "" and shield_override == "":
		_equipment.apply_dict(Equipment.NOTHING)
		apply_equipment(true)
	if game == null and tuning().opening_scene and tile == stream.home:
		play_opening()


## Plays the start of the larger world where the hero is (once the land there is ready).
func play_opening() -> void:
	if _world.land == null or not _world.land.loading and (not _world.map.windowed or _world.swim.active):
		return
	_opening = Opening.parse(PixelAssets.read_text("res://assets/ui/opening.json"))
	if _opening == null:
		push_error("Bad opening: " + PixelAssets.last_error)
		return
	_begin_storm()
	# Nothing left over from where the hero was before.
	_cinematic.stop()
	_release_controls()
	_world.cancel_charge()
	_panel.visible = false


## The storm at sea that comes before the beach (TUNE Juice).
func _begin_storm() -> void:
	_end_storm()
	if not tuning().storm_scene:
		return
	var storm := Storm.parse(PixelAssets.read_text("res://assets/ui/storm.json"))
	if storm == null:
		push_error("Bad storm: " + PixelAssets.last_error)
		return
	_storm = StormView.new(storm, HeroSprites.new(HeroSprites.roll(str(_sex_race_seed[0]), str(_sex_race_seed[1]), int(_sex_race_seed[2]))))
	_storm.visible = false
	add_child(_storm)
	# Under the black bars.
	move_child(_storm, _cinematic.get_index())


func _end_storm() -> void:
	if _storm != null:
		_storm.queue_free()
		_storm = null


func _end_opening() -> void:
	_end_storm()
	_opening = null


func _update_storm(dt: float) -> void:
	var storm := _storm.storm
	storm.advance(dt)
	for id: String in storm.take_sounds():
		_sfx.play(id)
	_storm.visible = storm.playing()
	if storm.playing():
		_storm.refresh(_size, _base_scale(), tuning().screen_shake if _settings.screen_shake else 0.0)
	elif storm.done():
		_end_storm()


## Moves the opening on. The rules leave the hero in peace until they stand.
func _update_opening(dt: float) -> void:
	if _storm != null:
		if not _world.land.loading and not _world.paused:
			_update_storm(dt)
	elif _opening != null and not _world.land.loading and not _world.paused:
		if _opening.age == 0.0:
			_world.player.aim = Vector2(0.0, -1.0)
			_surf.time_wave(_world.map, Vector2(_world.player.x, _world.player.y), _opening.first_wave, tuning().wave_time)
		_opening.advance(dt)
		if _opening.done():
			_opening = null
	_world.staged = _opening != null and _opening.playing()


## Nothing of the buttons and bars shows while the opening's black bars are in.
func _hide_ui_in_opening() -> void:
	var hidden := _opening != null and _opening.bars() > 0.0 and not _world.land.loading
	# The HUD says that the world is being made.
	hidden = hidden or pose.begins_with("land_animals") or pose == "cove=above"
	_hud.visible = _starting or not hidden and not _talk.open and not _chest.open
	_ui_layer.visible = not _starting and not hidden and _world.waypoints.step == Waypoints.Step.NONE
	if demo != null:
		_hud.visible = false
		_ui_layer.visible = false


## Has the hill shading of new land painted in the background, as TUNE has it now.
func _dress_land(stream: LandStream) -> void:
	var look := _shade_look()
	_land_look = str(look)
	stream.dresser = func(map: DungeonMap) -> Variant: return GroundBaker.shade_map(map.surface if map.surface != null else map, look[0], look[1], look[2])


## Stores the land walked so far (the app may be about to close).
func save_land() -> void:
	if _world != null:
		_world.save_land()


## Saves where the hero is every few seconds, and at once when the rules ask for it.
func _keep_game(dt: float) -> void:
	if _world.paused or replay != null:
		return
	_save_in -= dt
	if _save_in <= 0.0 or _world.save_wanted:
		_save_in = SAVE_EVERY
		_world.keep_game()


## The larger world moved on under the hero ([method GameWorld._move_window]): what is drawn
## of it moves along, so nothing has to be made again.
func _follow_window() -> void:
	var map := _world.map
	if _world.land == null or map == _shown_place or _world.land.loading:
		return
	var between := not map.windowed or (_shown_place != null and not _shown_place.windowed)
	_shown_place = map
	var climbed := _window != null and map.windowed and map.surface != null and map.surface == _window.surface
	if climbed or (between and (not map.windowed or map == _window)):
		# Down into a dungeon or back up, or on another storey of a fort: another map, with
		# what is remembered of it.
		if climbed:
			_window = map
		_sight.move_window(map, Vector2i(map.width, map.height))
		return
	if between and _window == null and _world.land.dressed is Image and _land_look == str(_shade_look()):
		# Up from the dungeon the game was continued in: this land's shading is ready.
		_shade_kept = ImageTexture.create_from_image(_world.land.dressed)
		_shade_kept_for = _ground_map()
		_shade_key = _land_look
	var old := _window
	var old_ground := old.surface if old != null and old.surface != null else old
	_window = map
	var by := map.origin - old.origin if old != null else Vector2i.ONE * LandWindow.CELLS
	if between or maxi(absi(by.x), absi(by.y)) >= LandWindow.CELLS or _shade_for != old_ground:
		_sight.move_window(map, by)
		return
	_sight.move_window(map, by)
	_chunks.move_window(_ground_map(), by / LandChunk.SIZE)
	if _land_look != str(_shade_look()):
		_dress_land(_world.land)
	elif _world.land.dressed is Image:
		_shade_kept = ImageTexture.create_from_image(_world.land.dressed)
		_ground.set_shade(_shade_kept, Vector2i(map.width, map.height), _backdrop_color())
		_shade_for = _ground_map()
		_shade_kept_for = _shade_for


## Closes the world preview or the world map if one is open (Android back). True if it was.
func close_map() -> bool:
	if _preview != null and _preview.visible:
		_preview.visible = false
		return true
	if _lesson.open:
		_lesson.close()
		return true
	if _tip.open:
		_tip.close()
		return true
	if _settings_panel.visible:
		_settings_panel.visible = false
		return true
		return true
	if _book.open:
		_book.back()
		return true
	if _chest.open:
		return _chest.back()
	if _talk.open and _talk.back():
		return true
	if _travel.open:
		_travel.close()
		return true
	var was_open := _map.open
	_map.close()
	return was_open


## TUNE, GEAR and LOG sit top right while one of their screens is open (to close it), and
## otherwise fold into the MENU button left of the minimap, dropping down from it.
func _place_buttons() -> void:
	var screen_open := _panel.visible or _gear.visible or _log.expanded
	var covered := _settings_panel.visible or _map.open or _book.open or _travel.open or _tip.open or _talk.open or _chest.open
	if _replay_bar != null:
		for b: Button in [_menu_button, _hero_button, _tune_button, _gear_button, _log.button]:
			b.visible = false
		_replay_bar.visible = not covered
		_replay_bar.refresh(Rect2(_safe), _unit())
		return
	_hero_button.visible = not screen_open and not covered
	_menu_button.visible = _dev and _hero_button.visible
	var shown := _dev and (screen_open or (_menu_open and not covered))
	# The lesson takes the taps itself.
	for b: Button in [_menu_button, _hero_button, _tune_button, _gear_button, _log.button]:
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE if _lesson.open else Control.MOUSE_FILTER_STOP
	_tune_button.visible = shown
	_gear_button.visible = shown
	_log.button.visible = _log.button.visible and shown
	var corner := Vector2(_safe.end.x, _safe.position.y)
	var gap := 8.0
	if screen_open:
		_tune_button.position = corner - Vector2(_tune_button.size.x, 0.0)
		_gear_button.position = _tune_button.position - Vector2(_gear_button.size.x + gap, 0.0)
		_log.button.position = corner + Vector2(-_log.button.size.x, _tune_button.size.y + gap)
		return
	if _map.mini_rect.has_area():
		corner.x = _map.mini_rect.position.x - gap
	_hero_button.position = corner - Vector2(_hero_button.size.x, 0.0)
	_menu_button.position = Vector2(corner.x - _menu_button.size.x, corner.y + _hero_button.size.y + gap)
	var y := _menu_button.position.y + _menu_button.size.y + gap
	for b: Button in [_tune_button, _gear_button, _log.button]:
		b.position = Vector2(corner.x - b.size.x, y)
		y += b.size.y + gap


## Screen pixels per HUD art pixel.
func _unit() -> float:
	return float(maxi(2, int(minf(_size.x, _size.y)) / 180))


## The character screen at the tab [param tab] ("" = the one it was left at).
func open_book(tab: String = "") -> void:
	_release_controls()
	_book.show_for(_world, tab)


## A picture by its path in the assets, read once.
func _icon_at(path: String) -> Texture2D:
	var key := "at:" + path
	if not _textures.has(key):
		_load_texture(key, "res://assets/" + path, {})
	return _textures.get(key, null)


## What the attack button shows, or null.
func attack_icon() -> Texture2D:
	return _textures.get("atk_icon", null)


func swap_icon() -> Texture2D:
	return _textures.get("swap_icon", null)


func spell_icon(id: String) -> Texture2D:
	return _textures.get("spell:" + id, null)


## The wheel with the spells, for a video of it.
func draw_spell_wheel(on: CanvasItem, at: Vector2, r: float, inward: float, picked: int, u: float, room: Rect2) -> void:
	_magic_look.draw_wheel(on, _world, at, r, inward, picked, u, room, _font, spell_icon)


## Which way the middle of the screen is from the attack button: -1 left, 1 right.
func _inward() -> float:
	return -1.0 if _layout.button_x * 2 > _layout.width else 1.0


## To try out magic (TUNE), until there are staffs and wands to be found: a staff in hand, a wand in the bag.
func give_magic() -> void:
	for id: String in ["oak_staff", "willow_wand"]:
		_equipment.find(_world, id)
	_equipment.take("oak_staff")
	apply_equipment(true)


## Every scroll there is (TUNE).
func give_scrolls() -> void:
	for d: SpellDef in _world.magic.book:
		_world.magic.scrolls.find(_world, d.id)
	_world.gains.clear()


## The waypoints to travel to, once the hero touched one.
func _update_travel() -> void:
	if not _world.waypoints.asked:
		return
	_world.waypoints.asked = false
	if _replayer == null and not _travel.open:
		_release_controls()
		_travel.show_for(_world)


## The picture of an item the hero can have (see [method Equipment.items]).
func item_icon(id: String) -> Texture2D:
	var key := "item:" + id
	if not _textures.has(key):
		var def := _equipment.item(id)
		if def is WeaponDef:
			_load_icon(key, def as WeaponDef)
		elif def is ShieldDef:
			_load_texture(key, "res://assets/" + (def as ShieldDef).sprite_path, (def as ShieldDef).palette_override)
		elif def is ArrowDef:
			_load_texture(key, "res://assets/" + ArrowDef.ICON, (def as ArrowDef).palette_override)
		elif def is ArmorDef:
			_load_texture(key, "res://assets/" + (def as ArmorDef).icon_path, _hero.palette)
	return _textures.get(key, null)


## The picture of a key, or of the ring for null.
func _key_icon(def: KeyDef) -> Texture2D:
	var path := def.icon_path if def != null else "sprites/keyring_icon.json"
	if not _textures.has(path):
		_load_texture(path, "res://assets/" + path, {})
	return _textures.get(path, null)


## Pauses the game for the tip [param id]. [param again]: from a play button, not because it is time for it.
func show_tip(id: String, again: bool = false) -> void:
	var def := _world.tips.book.by_id(id) if _world.tips.book != null else null
	if def == null:
		return
	_release_controls()
	_tip.show_tip(def, _equipment.to_dict(), tuning(), _world.look, again)
	if again:
		_world.note("video", def.of)


func _on_tip_closed(no_more: bool) -> void:
	if _tip.again:
		return
	if _world.tips.wanted != "" and _tip.was_skipped():
		_world.note(Tips.SKIPPED, _world.tips.wanted)
	_world.tips.read(_world)
	if no_more:
		_world.tips.on = false
		_world.note("tip", "off")


## Shows the tip that the rules ask for.
func _update_tips() -> void:
	if _starting or _world.tips.wanted == "" or _tip.open or _lesson.open or _talk.open or _chest.open or _settings_panel.visible or _book.open or _travel.open or _world.waypoints.step != Waypoints.Step.NONE or _cinematic.letterboxed():
		return
	if replay != null or (smoke and pose != ""):
		_world.tips.read(_world)
		return
	if _world.tips.wanted == Tips.GEAR:
		start_gear_lesson()
	elif _world.tips.wanted == Tips.SKILL:
		start_skill_lesson()
	else:
		show_tip(_world.tips.wanted)


## Leads the player through the inventory with something from their bag.
func start_gear_lesson() -> void:
	var id := _world.tips.about if _world.tips.about != "" else _equipment.to_try()
	if id == "":
		_world.tips.read(_world)
		return
	var item_name := str(_equipment.item(id).get("display_name"))
	var lesson := GearLesson.parse(PixelAssets.read_text(GearLesson.PATH), id, item_name, _equipment.worn(_equipment.place_of(id)) == "", _equipment.item(id) is ArmorDef, _equipment.item(id) is WeaponDef and _equipment.has_two_weapons())
	if lesson == null:
		push_error("Bad lesson: " + PixelAssets.last_error)
		_world.tips.read(_world)
		return
	_release_controls()
	_lesson.start(lesson)


## Shows the player the skill trees, and leaves them there to choose.
func start_skill_lesson() -> void:
	var lesson := GearLesson.about_skills(PixelAssets.read_text(GearLesson.SKILLS_PATH), _world.skills.missing())
	if lesson == null:
		push_error("Bad lesson: " + PixelAssets.last_error)
		_world.tips.read(_world)
		return
	_release_controls()
	_lesson.start(lesson)


## The open chest. Its first time the lesson goes along, and the player can't leave until they have everything (David, Jan 2).
func _follow_chest() -> void:
	if not _chest.follow(_world):
		return
	_release_controls()
	if not _chest._chest.must_empty or replay != null or (smoke and pose == ""):
		return
	var things := _chest.things()
	var lesson := GearLesson.about_chest(PixelAssets.read_text(GearLesson.CHEST_PATH), _chest._name_of(things[0]), things.size() > 1)
	if lesson == null:
		push_error("Bad lesson: " + PixelAssets.last_error)
		return
	_lesson.start(lesson)


## Where on the screen a thing of the lesson is.
func _area_of_thing(at: String) -> Rect2:
	if _lesson.lesson.about == Tips.CHEST:
		return _chest.area_of(at) if _chest.open else Rect2()
	if _lesson.lesson.about == Tips.SKILL and at != "hero_button":
		if at.begins_with("tab:"):
			return _book.area_of(at) if _book.open else Rect2()
		if not _skills.open:
			return Rect2()
		return _skills.area_of("tree:0").merge(_skills.area_of("tree:2")) if at == "trees" else _skills.area_of(at)
	match at:
		"hero_button":
			return _hero_button.get_global_rect() if _hero_button.visible else Rect2()
		"inventory":
			return _book.area_of("tab:inventory") if _book.open else Rect2()
		"item", "place":
			return _inventory.area_of("item:" + _lesson.lesson.item) if _inventory.open else Rect2()
	return _inventory.area_of(at) if _inventory.open else Rect2()


func _on_lesson_tapped(at: String) -> void:
	if _lesson.lesson.about == Tips.CHEST:
		_chest._choose(at)
		return
	match at:
		"hero_button":
			open_book()
		"tab:skills":
			_book.turn_to("skills")
		"inventory":
			_book.turn_to("inventory")
			_inventory.reveal(_lesson.lesson.item)
		"item":
			_inventory.look_at_item(_lesson.lesson.item)
		_:
			_inventory._choose(at)


func _on_lesson_closed(finished: bool) -> void:
	if _lesson.lesson.about == Tips.CHEST and not finished:
		# Whoever skips it may leave things behind.
		_world.tips.seen[Tips.CHEST] = true
		if _world.mission.chest != null:
			_world.mission.chest.must_empty = false
	_world.tips.read(_world)
	_world.note("tip", _lesson.lesson.about + (" learned" if finished else " skipped at " + _lesson.lesson.step().id))


## Shows what is being said. The hero's thumbs let go of the controls for it.
func _follow_talk(dt: float) -> void:
	var m := _world.mission
	if m.talk != null and not _talk.open:
		_release_controls()
	_talk.follow(_world, _face_of(m.talk.who) if m.talk != null else null, dt)
	var lift := maxf(0.0, _safe.get_center().y - _talk.top * 0.74) if _talk.open and _talk.top < INF else 0.0
	_talk_lift = lerpf(_talk_lift, lift, 1.0 - exp(-dt * 9.0)) if absf(_talk_lift - lift) > 0.5 else lift


## The looks of whoever lives at the end of the road, or null.
func neighbor() -> HeroSprites:
	var story := _world.mission.story
	if story.is_empty():
		return null
	var who := "%s,%s,%d" % [story["sex"], story["race"], story["look"]]
	if who != _neighbor_for:
		_neighbor_for = who
		var look := HeroSprites.roll(str(story["sex"]), str(story["race"]), int(story["look"]))
		# Nobody who misses a friend smiles.
		for i: int in look.parts.size():
			if look.parts[i] in ["mouth_smile", "mouth_grin", "mouth_smirk"]:
				look.parts[i] = "mouth_frown"
		_neighbor = HeroSprites.new(look)
	return _neighbor


## The looks of the "hunter" or the "carter", or null.
func _look_of(who: String) -> HeroSprites:
	var story := _world.mission.story
	if not story.has(who + "_look"):
		return null
	var id := "%s,%s,%d" % [story[who + "_sex"], story["race"], story[who + "_look"]]
	if not _rolled.has(id):
		_rolled[id] = HeroSprites.new(HeroSprites.roll(str(story[who + "_sex"]), str(story["race"]), int(story[who + "_look"])))
	return _rolled[id]


## The looks of their child, or null: after them, and glad once the pet is home.
func _child() -> ChildSprites:
	var story := _world.mission.story
	var parent := neighbor()
	if parent == null or not story.has("child"):
		return null
	var happy := _world.mission.rescue.step == Rescue.Step.HOME
	var who := "%s,%s,%d,%s" % [_neighbor_for, story["child_sex"], story["child_look"], happy]
	if who != _child_for:
		_child_for = who
		_child_look = ChildSprites.new(parent.look, str(story["race"]), str(story["child_sex"]), int(story["child_look"]), happy)
	return _child_look


## The head of who is speaking, for the box with the words; null for a sign.
func _face_of(who: String) -> Texture2D:
	var face := AtlasTexture.new()
	if who == "folk":
		return _town_view.face(_world.townsfolk.speaker)
	if who == "child" and _child() != null:
		face.atlas = _child().texture("down", 0)
		face.region = Rect2(4, 5, 16, 16)
	elif who in ["hunter", "carter"] and _look_of(who) != null:
		face.atlas = _look_of(who).texture("down", 0)
		face.region = Rect2(4, 0, 16, 16)
	elif who == "person" and neighbor() != null:
		face.atlas = neighbor().texture("down", 0)
		face.region = Rect2(4, 0, 16, 16)
	else:
		return null
	return face


## The hero's head, for the button of their menu.
func _hero_face() -> Texture2D:
	var face := AtlasTexture.new()
	face.atlas = _hero.texture("down", 0)
	face.region = Rect2(4, 1, 16, 14)
	return face


func _toggle_gear() -> void:
	_gear.visible = not _gear.visible
	_panel.visible = false
	_log.set_expanded(false)
	if _gear.visible:
		_gear.rebuild()
	_release_controls()


func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_gear.visible = false
	_log.set_expanded(false)
	_release_controls()


## Recomputes button placement and pixel scale (rotation, handedness changes).
func relayout() -> void:
	_size = get_viewport_rect().size
	var w := int(_size.x)
	var h := int(_size.y)
	var system_safe := _system_safe_area()
	# The attack button already sits well inside the corners, so it only avoids the notch.
	_layout = ControlsLayout.compute(w, h, _settings.attack_side, system_safe)
	_safe = ControlsLayout.safe_rect(w, h, system_safe, _settings.edge_margin)
	if _tune_button != null:
		_tune_button.reset_size()
		_panel.set_insets(_safe.position.x, _safe.position.y, w - _safe.end.x, h - _safe.end.y)
		_gear.set_insets(_safe.position.x, _safe.position.y, w - _safe.end.x, h - _safe.end.y)
		_settings_panel.set_insets(_safe.position.x, _safe.position.y, w - _safe.end.x, h - _safe.end.y)
		_gear_button.reset_size()
		_hero_button.reset_size()
		_log.button.reset_size()
		_menu_button.reset_size()
		_refresh_map()
	if _preview != null:
		_preview.layout(Rect2(_safe), _unit())
	_scale = _pixel_scale()
	queue_redraw()


## Shows the world on the minimap or the open map, and fits the top buttons and the log
## around it (TUNE can resize the minimap or turn it off).
func _refresh_map() -> void:
	_map.refresh(_world, tuning(), _size, Rect2(_safe), _unit())
	_book.refresh(_size, Rect2(_safe), _unit())
	_spells.inward = _inward()
	_travel.refresh(_size, Rect2(_safe), _unit())
	_tip.refresh(_size, Rect2(_safe), _unit())
	_lesson.refresh(_size, Rect2(_safe), _unit())
	_talk.refresh(_size, Rect2(_safe), _unit())
	_chest.refresh(_size, Rect2(_safe), _unit())
	_place_buttons()
	# The log's lines go below the boss bar and the minimap; the whole log below its button.
	var strip := maxf(_boss_bar_y() + _unit() * 6.0, _map.mini_rect.end.y + _unit() * 3.0)
	_log.layout(_safe, strip, _safe.position.y + _tune_button.size.y + _log.button.size.y + 12.0)


## Boss bar height on screen: below the HP readout and MENU, and below the minimap where the
## bar would run into it (portrait).
func _boss_bar_y() -> float:
	var y := float(_safe.position.y) + _unit() * 44.0
	var corner := _map.mini_rect
	if corner.has_area() and _safe.position.x + _safe.size.x * 0.85 > corner.position.x - _unit() * 3.0:
		y = maxf(y, corner.end.y + _unit() * 14.0)
	return y


## The notch-free part of the screen in viewport pixels; empty when the platform has none.
func _system_safe_area() -> Rect2i:
	if safe_override.has_area():
		return safe_override
	if not OS.has_feature("mobile"):
		return Rect2i()
	var area := DisplayServer.get_display_safe_area()
	area.position -= DisplayServer.window_get_position()
	return area


## Where the hero is drawn: the middle of the safe area, so the notch never hides it.
func _view_center() -> Vector2:
	return Vector2(_safe.get_center()) - Vector2(0.0, _talk_lift)


## Whole-number pixel scale so every art pixel is the same size, closest to the tuned
## number of tiles across the screen's short side.
## During a zoom punch-in (TUNE Juice) it is a few whole steps bigger, so the art stays crisp.
## Only the opening's camera moves smoothly, through scales in between.
func _pixel_scale() -> float:
	var base := _base_scale()
	if _opening != null:
		return base * _opening.closeness()
	return float(base + (tuning().zoom_punch if _zoom_left > 0.0 else 0))


func _base_scale() -> int:
	var short_side := minf(_size.x, _size.y)
	return maxi(2, roundi(short_side / (GridPhysics.TILE * maxf(1.0, tuning().view_tiles))))


## Starts the newest big moment the rules asked for, and plays the current one.
func _update_cinematic(dt: float) -> void:
	_zoom_left = maxf(0.0, _zoom_left - dt)
	_cinematic.place_wipe = tuning().title_wipe
	for id: String in _world.cues:
		if id.begins_with("zoom:"):
			_zoom_left = maxf(_zoom_left, float(id.trim_prefix("zoom:")))
			continue
		# The opening brings in the first zone's name itself, and nothing else.
		if _opening != null and _opening.playing():
			continue
		if id.begins_with("level:"):
			_level_cue = id
			continue
		if id.begins_with("town:"):
			# Its name, and what it is known for.
			_cinematic.start("zone:", id.trim_prefix("town:").get_slice("|", 0))
			_cinematic.subtitle = id.get_slice("|", 1)
			continue
		if id.begins_with("area:"):
			_cinematic.start(id.get_slice("|", 0), id.get_slice("|", 1) if id.contains("|") else "")
			continue
		var boss: EnemyDef = _world.def_by_id(id.trim_prefix("boss:")) if id.begins_with("boss:") else null
		_cinematic.start(id, boss.display_name if boss != null else id.trim_prefix("zone:"))
	_world.cues.clear()
	if _level_cue != "" and not _cinematic.showing():
		_cinematic.start(_level_cue, _level_cue.trim_prefix("level:"))
		var left := _world.stats.left(_world.leveling.level, tuning())
		var skills := _world.skills.any_to_learn(_world.leveling.level, tuning())
		if left > 0 and skills:
			_cinematic.subtitle = "New points and a skill!"
		elif left > 0:
			_cinematic.subtitle = "Spend your %s!" % ("%d points" % left if left > 1 else "new point")
		elif skills:
			_cinematic.subtitle = "Learn a skill!"
		_level_cue = ""
	_cinematic.bars = _opening.bars() if _opening != null else 0.0
	_cinematic.darkness = _opening.darkness() if _opening != null else _world.mission.recovery.darkness()
	if _storm != null:
		_cinematic.darkness = _storm.storm.darkness()
	if _opening != null and _opening.take_title():
		var here := _world.land.atlas.plan.zone_at(Vector2i((Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE + Vector2(_world.map.origin)) / _world.land.atlas.plan.cell_tiles))
		if here != WorldPlan.NO_ZONE:
			_cinematic.start("zone:", _world.land.atlas.plan.zones[here].name)
			_cinematic.hold = _opening.title_hold
	var tune := tuning()
	_cinematic.screen = _size
	_cinematic.unit = _base_scale()
	_cinematic.show_bars = tune.letterbox
	_cinematic.show_text = tune.big_text
	var was_filling := _cinematic.bar_fill() > 0.0
	_cinematic.advance(dt)
	if _cinematic.boss and _cinematic.showing() and not was_filling and _cinematic.bar_fill() > 0.0 and tune.big_text:
		_sfx.play("bossBar")
	_sfx.duck(_cinematic.amount() if _cinematic.letterboxed() else 0.0)


## The eyes adjust to where you are: stepping out the outdoors glares, then settles; stepping
## in the dungeon starts dark.
func _update_eyes(dt: float) -> void:
	var map := _world.map
	var outside := is_outdoors()
	var t := tuning()
	# A new world, or the effect off: the eyes are already used to where you are.
	if _eyes_map == null or (map != _eyes_map and not map.has_zones() and _world.land == null) or not t.eye_adaptation:
		_eyes.settle(outside)
	else:
		_eyes.advance(outside, dt, t.eye_adapt_time)
	_eyes_map = map


## Applies the player's "Sound effects" and "Effects volume".
func apply_sound_settings() -> void:
	_sfx.set_volume(_settings.sound, _settings.sfx_volume)


## Plays a sound effect now (for the view's own sounds; rules use [method GameWorld.sound]).
func play_sound(id: String) -> void:
	_sfx.play(id)


func enemy_defs() -> Array[EnemyDef]:
	return _defs


## TUNE enemy test: drops one enemy of that type in front of the hero.
func spawn_enemy(id: String) -> void:
	var def := _world.def_by_id(id)
	if def != null:
		_world.spawn_near_player(def)


## TUNE: jumps to just outside the boss room's door.
func go_to_boss_door() -> void:
	_world.go_to_boss_door()


func clear_enemies() -> void:
	_world.clear_enemies()


## TUNE "New map": a whole new world from a new seed. In the old one (dungeon and outdoors)
## you stay outdoors if you are.
func new_map() -> void:
	var was_outdoors := is_outdoors()
	save_land()
	_window = null
	_end_opening()
	_shown_place = null
	var seed_value := fresh_seed()
	_remember_seed(seed_value)
	if _starts_on_beach():
		if _outdoor_builder != null:
			_outdoor_builder.finish()
		# Whatever pauses the game would keep the new land from ever being ready.
		while close_map():
			pass
		_world.regenerate(_waiting_room(), seed_value)
		_plan_world(seed_value)
		return
	_world.regenerate(_make_world(seed_value), seed_value)
	_start_world()
	if was_outdoors:
		travel()


## A new world from [param seed_value]: returns the map to start on, the dungeon at its
## place in the world (see [Overworld]), and gets the whole world ready to build.
func _make_world(seed_value: int) -> DungeonMap:
	var src := _make_dungeon(seed_value)
	_source = src
	if _terrain == null:
		_world_layout = null
		return src
	var l := Overworld.layout(Vector2i(src.width, src.height), Vector2i(tuning().outdoor_size, tuning().outdoor_size))
	_world_layout = l
	if _outdoor_builder != null:
		_outdoor_builder.finish()
	var def := _terrain
	_outdoor_builder = BackgroundMaker.new(func(s: int, w: int, h: int) -> DungeonMap: return Overworld.merge(src, Terrain.generate(def, w, h, s), l))
	return Overworld.placeholder(src, l)


## The dungeon of a new world, as deep as TUNE's difficulty (or floor count) says.
func _make_dungeon(seed_value: int) -> DungeonMap:
	if _dungeon_defs.is_empty():
		return DungeonMap.generate(MAP_SIZE, MAP_SIZE, seed_value, 0.35, true, true)
	var def := _dungeon_defs[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var floors := tuning().dungeon_floors
	if floors <= 0:
		floors = def.floors_for(tuning().dungeon_difficulty, rng)
	return DungeonBuilder.build(def, MAP_SIZE, floors, tuning().stairs_per_floor, seed_value)


## Builds the whole world (the outdoors joined to the dungeon) in the background while you
## play in the dungeon; [method _join_when_ready] switches to it.
func _start_world() -> void:
	if _world_layout == null:
		return
	_world.outdoor_size = Vector2i(tuning().outdoor_size, tuning().outdoor_size)
	_world.set_dungeon(_source, _world_layout.dungeon_at)
	var size := _world.outdoor_dims()
	_outdoor_builder.start(_world.outdoor_seed(), size.x, size.y)


func _join_when_ready() -> void:
	if _world_layout != null and not _world.joined() and _outdoor_builder.ready_map() != null:
		_join_now()


## Joins the outdoors in now (waits for the background build if it isn't done).
func _join_now() -> void:
	if _world_layout == null or _world.joined():
		return
	var size := _world.outdoor_dims()
	_world.join(_outdoor_builder.take(_world.outdoor_seed(), size.x, size.y), _world_layout.dungeon_at)


func _exit_tree() -> void:
	if _forts != null:
		_forts.close()
	_town_view.close()
	_finish_plan()
	save_land()
	if _recorder != null:
		_recorder.reset()
	if _world != null:
		_world.sight.reset()
	if _outdoor_builder != null:
		_outdoor_builder.finish()
	if _chunks != null:
		_chunks.finish()


## The seed the current world was made from (TUNE World tab shows and copies it).
func world_seed() -> int:
	return _world.world_seed()


## A new world seed, short enough to read out or type (1 to 999999).
static func fresh_seed() -> int:
	return randi_range(1, 999_999)


## Saves the seed as the last world played, for the debug settings and reports (not in
## dev screenshots or the CI smoke run, which shouldn't touch the saved settings).
func _remember_seed(seed_value: int) -> void:
	if smoke or map_seed != 0 or replay != null:
		return
	_settings.world_seed = seed_value
	_settings.save()


## TUNE: goes through the door to the other area (outdoors, or back inside).
func travel() -> void:
	_join_now()
	_world.travel()


## TUNE: jumps to just inside the door to the other area.
func go_to_exit() -> void:
	_world.go_to_exit()


## TUNE: jumps to the next stairs down.
func go_to_stairs() -> void:
	_world.go_to_stairs()


func is_outdoors() -> bool:
	return _world.hero_zone() == DungeonMap.ZONE_OUTDOORS


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_swap_anim = minf(SWAP_ANIM_TIME, _swap_anim + dt)
	_food_up = move_toward(_food_up, 1.0 if _equipment.can_swap() else 0.0, dt * 3.0)
	_start_when_planned()
	_update_opening(dt)
	_scale = _pixel_scale()
	if smoke:
		_drive_smoke(dt)
	_update_camera_base()
	_update_move_target()
	# Gameplay pauses while the TUNE or GEAR screen or the world map is open.
	_update_tips()
	_world.paused = _settings_panel.visible or _map.open or _book.open or _travel.open or _tip.open or _lesson.open or _panel.visible or _gear.visible or _log.expanded or _frozen or _plan_task >= 0 or (_replay_bar != null and (_replay_bar.paused or _replayer.done()))
	_step_world(dt)
	_update_travel()
	_follow_talk(dt)
	_follow_chest()
	_keep_game(dt)
	_hide_ui_in_opening()
	_follow_window()
	_carry_effects()
	if _world.gear_changed:
		_world.gear_changed = false
		apply_equipment(true)
	_log.refresh(_world.events, tuning().show_debug_overlay)
	_update_camera_base()
	_update_ground()
	if _forts != null:
		_forts.refresh(_world)
		_see_through_forts(dt)
	_join_when_ready()
	_world.update_sight()
	_refresh_map()
	var tune := tuning()
	var eye := Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE
	_sight.blur = tune.sight_blur
	# Out in the open the whole view is there at once, equally bright; only that brightness settles.
	_land_open = move_toward(_land_open, 1.0 if is_outdoors() else 0.0, dt / LAND_OPENS)
	_sight.land_reach = lerpf(_land_from_inside(eye), float(tune.sight_range_outdoors) + 1.0, _land_open * _land_open) if tune.daylight_in and _world.map.has_zones() and _land_open < 1.0 else SightLayer.NO_LIMIT
	_sight.mouths = _mouths() if tune.daylight_in else PackedVector4Array()
	_sight.refresh(_world.map, _world.sight, eye, dt, tune.sight_fade, tune.seen_brightness * Stairwell.memory_level(_world) if tune.remember_seen else 0.0, tune.soft_sight, c_outline, is_outdoors())
	_update_camera_base()
	if not _world.paused:
		_update_trail(dt)
		_update_hill_fx(dt)
	# A buzz and a chime at each charge level, so you can feel it without looking.
	var level := _world.charge_level()
	if level > _last_level:
		_world.sound("charge")
		if _settings.haptics:
			Input.vibrate_handheld(20 + 10 * level)
	_sfx.play_all(_world.sounds)
	for id: String in _world.far_sounds:
		if tune.animal_volume > 0.0:
			_sfx.play(id, float(_world.far_sounds[id]) * tune.animal_volume)
	_world.far_sounds.clear()
	_update_surf(dt)
	_update_outside_sounds(dt)
	_update_cinematic(dt)
	_update_eyes(dt)
	_last_level = level
	queue_redraw()
	_hud.queue_redraw()
	_void_mask.queue_redraw()


## The ocean's waves come and go, with their sounds.
func _update_surf(dt: float) -> void:
	if _storm != null or _world.paused or not tuning().ocean_waves or _world.land == null or _world.land.loading:
		return
	var id := _surf.update(_world.map, Vector2(_world.player.x, _world.player.y), dt, tuning().wave_time)
	if id != "":
		_sfx.play(id, _surf.volume)


## The hero's footsteps, and birds singing outside where the surf isn't heard.
func _update_outside_sounds(dt: float) -> void:
	if _world.paused or _storm != null:
		return
	var tune := tuning()
	var step := _footsteps.update(_world, tune.steps_inside)
	if step != "" and tune.step_volume > 0.0:
		_sfx.play(step, tune.step_volume)
	var surf := _surf.volume if tune.ocean_waves and _world.land != null else 0.0
	var call_id := _birds.update(dt, is_outdoors(), 1.0 - surf)
	if call_id != "" and tune.bird_volume > 0.0:
		_sfx.play(call_id, _birds.volume * tune.bird_volume)


## Runs the game rules for a frame: in fixed steps (TUNE, on by default) or one step of the
## frame's length.
func _step_world(dt: float) -> void:
	var tune := tuning()
	if _replayer != null:
		_step_replay(dt)
		return
	if _world.paused:
		_stepper.reset()
		if _recorder != null:
			_recorder.pause(_menu_name())
		_world.update(dt)
		return
	if not tune.fixed_step:
		_stepper.reset()
		_play_own_step(dt)
		return
	for _i: int in _stepper.steps_for(dt, tune.step_rate):
		_update_move_target()
		_play_own_step(_stepper.step)


## What makes the game stand still, for a crash report.
func _menu_name() -> String:
	var menus := {"settings": _settings_panel.visible, "map": _map.open, "spells": _spells.open, "points": _stats.open, "skills": _skills.open, "bag": _inventory.open, "quests": _quests.open, "travel": _travel.open,
		"tip": _tip.open, "lesson": _lesson.open, "TUNE": _panel.visible, "gear": _gear.visible, "log": _log.expanded}
	for menu: String in menus:
		if bool(menus[menu]):
			return menu
	return "a pause"


func _play_own_step(dt: float) -> void:
	if _recorder != null:
		_recorder.step_rate = tuning().step_rate
		_recorder.before_step(_world, _equipment.second_active)
	_update_rules(dt)
	if _recorder != null:
		_recorder.after_step(dt)


func _update_rules(dt: float) -> void:
	_world.update(dt)
	if _world.swap_requested:
		_world.swap_requested = false
		if _weapon.ranged:
			swap_sets()


## The last half minute of this game to send with a bug, or null (see [PlayRecorder]).
func recent_play() -> RunRecording:
	if _recorder == null or _world.land == null:
		return null
	save_land()
	return _recorder.recording(_world, _equipment.second_active, _world.land.store.folder())


## Is there anything for [method recent_play]? Without making it.
func has_recent_play() -> bool:
	return _recorder != null and _world.land != null and not _recorder.is_empty()


## Something covers the game: fingers on the controls let go.
func let_go() -> void:
	_release_controls()


## Where the hero is and how the game is set up, for a bug report.
func report_facts() -> Dictionary:
	var tile := Vector2i((Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE).floor()) + _world.map.origin
	var tuned := _store.current.overrides(_store.defaults)
	var changed: Array[String] = []
	for key: String in tuned:
		changed.append("%s=%s" % [key, tuned[key]["value"]])
	return {
		"World": "seed %d" % _world.world_seed(), "Hero": "%s %s, level %d, %d/%d hp" % [_world.look.get("sex", ""), _world.look.get("race", ""), _world.leveling.level, _world.player.hp, _world.player.max_hp],
		"Place": "%s, tile %d,%d" % [PlayLog.place_of(_world), tile.x, tile.y], "TUNE changes": ", ".join(changed) if not changed.is_empty() else "none",
	}


## Everything about the game as it is now, to read: what would be saved, the moment as in a recording, and TUNE.
func report_state() -> Dictionary:
	var saved := SavedGame.of(_world)
	return {
		"saved": bytes_to_var(saved.to_bytes()) if saved != null else null,
		"now": WorldSnapshot.take(_world, _equipment.second_active),
		"tuning": tuning().to_dict(),
	}


## Notes what the player's thumbs do now ([member HeroControls.acts]).
func _note_act(act: int, number: int = 0) -> void:
	if _recorder != null:
		_recorder.controls.acts |= act
		if act & (HeroControls.POINT | HeroControls.TALK | HeroControls.EAT | HeroControls.CAST):
			_recorder.controls.stat = number


## The same for a swipe. Returns the direction as it is written down, so that it comes out the same.
func _note_swipe(dir: Vector2) -> Vector2:
	if _recorder == null:
		return dir
	_recorder.controls.swipe(dir)
	return _recorder.controls.swipe_dir()


## Goes to a moment of the recorded run (seconds). A live bot plays on until then.
func watch_from(seconds: float) -> void:
	if live_bot != null:
		while live_bot.step < seconds * replay.step_rate and not live_bot.done():
			_play_step(1.0 / replay.step_rate)
			if live_bot.waiting(_world):
				OS.delay_msec(1)
		return
	_replayer.jump(_world, roundi(seconds * replay.step_rate))


## The same for a recorded run: the bot's thumbs do it all again.
func _step_replay(dt: float) -> void:
	if _world.paused:
		_stepper.reset()
		return
	for _i: int in _stepper.steps_for(dt * _replay_bar.speed, replay.step_rate):
		if _replayer.done():
			return
		_play_step(_stepper.step)
	_show_thumbs()


func _play_step(dt: float) -> void:
	_replayer.before_step(_world, _equipment.second_active, swap_sets)
	_update_rules(dt)
	_replayer.after_step(_world)


## Where the bot's steering thumb is on this screen.
func _show_thumbs() -> void:
	var off := _replayer.controls.offset()
	_move_index = 0 if off != Vector2.ZERO else -1
	_anchor = Vector2(_layout.home_x, _layout.home_y)
	_move_pos = _anchor + Vector2(off.x, -off.y) / tuning().full_speed_distance * tuning().drag_size * minf(_size.x, _size.y)
	_button_index = 1 if _replayer.pressing else -1


const HILL_FX_LIFE := 0.4


## Outdoors: puffs of dust when the hero climbs a bank, streaks of mud while sliding.
func _update_hill_fx(dt: float) -> void:
	var kept: Array[Vector4] = []
	for f: Vector4 in _hill_fx:
		if f.z + dt < HILL_FX_LIFE:
			kept.append(Vector4(f.x, f.y, f.z + dt, f.w))
	_hill_fx = kept
	_hill_fx_timer -= dt
	var p := _world.player
	if not is_outdoors() or not p.moving or _hill_fx_timer > 0.0:
		return
	var tx := floori(p.x / GridPhysics.TILE)
	var ty := floori(p.y / GridPhysics.TILE)
	var feet := Vector2(p.x + randf_range(-3.0, 3.0), p.y - p.radius + randf_range(0.0, 2.0))
	if _world.slope_drift(p.x, p.y) != Vector2.ZERO:
		_hill_fx.append(Vector4(feet.x, feet.y, 0.0, 1.0))
		_hill_fx_timer = 0.08
	elif Vector2(p.vx, p.vy).dot(_world.hill_slope(tx, ty)) > 0.0:
		_hill_fx.append(Vector4(feet.x, feet.y, 0.0, 0.0))
		_hill_fx_timer = 0.12


func _draw_hill_fx() -> void:
	for f: Vector4 in _hill_fx:
		var k := f.z / HILL_FX_LIFE
		if f.w == 0.0:
			# Dust: a pale puff that rises, grows and fades.
			var size := 1.0 + floorf(k * 2.0)
			draw_rect(Rect2(floorf(f.x - size / 2.0), -(floorf(f.y + k * 4.0) + size), size, size), Color(0.93, 0.86, 0.7, 0.8 * (1.0 - k)))
		else:
			# Mud: a dark smear left behind.
			draw_rect(Rect2(floorf(f.x) - 1.0, -(floorf(f.y) + 1.0), 3.0, 1.0), Color(0.24, 0.17, 0.1, 0.7 * (1.0 - k)))


## The stairs moved the hero to another floor's copy of them: what trails behind comes along.
func _carry_effects() -> void:
	var by := _world.carried
	if by == Vector2.ZERO:
		return
	_world.carried = Vector2.ZERO
	for i: int in _trail.size():
		_trail[i] += Vector3(by.x, by.y, 0.0)
	for i: int in _hill_fx.size():
		_hill_fx[i] += Vector4(by.x, by.y, 0.0, 0.0)


func _update_trail(dt: float) -> void:
	var kept: Array[Vector3] = []
	for t: Vector3 in _trail:
		if t.z + dt < 0.15:
			kept.append(Vector3(t.x, t.y, t.z + dt))
	_trail = kept
	if _world.is_dashing():
		_trail.append(Vector3(_world.player.x, _world.player.y, 0.0))


## Camera position that puts the hero at the screen center, raised by the camera-offset tuning.
func _update_camera_base() -> void:
	_cam_base = Vector2(_world.camera.x, _world.camera.y - tuning().camera_offset * _size.y / _scale) + _world.provisions.sway(tuning().drunk_sway)


func _update_move_target() -> void:
	if _replayer != null:
		return
	if _move_index < 0:
		_world.has_move_target = false
		return
	_world.has_move_target = true
	var p := _world.player
	var t := tuning()
	var short_side := minf(_size.x, _size.y)
	match Steering.mode_of(t.steering_mode):
		Steering.POINT:
			_world.move_target = Vector2(
				_cam_base.x + (_move_pos.x - _view_center().x) / _scale,
				_cam_base.y + (_view_center().y - _move_pos.y) / _scale)
		Steering.TRACKPAD:
			var home := Vector2(_layout.home_x, _layout.home_y)
			var off := Steering.pad_offset(_move_pos, home, t.trackpad_size * short_side, t.full_speed_distance)
			_world.move_target = Vector2(p.x, p.y) + off
		_:
			var off := Steering.pad_offset(_move_pos, _anchor, t.drag_size * short_side, t.full_speed_distance)
			_world.move_target = Vector2(p.x, p.y) + off


# ------------------------------------------------------------------ input

## Multi-touch: a finger on the attack button attacks; the first finger anywhere else steers.
## Both work at the same time. Desktop: mouse steers (emulated touch), Space/J attacks (hold
## to charge), K dash-attacks, L dashes where you steer, Q swaps weapon sets, 1 to 4 cast spells, M opens the map.
func _input(event: InputEvent) -> void:
	if _starting or _settings_panel.visible or _panel.visible or _gear.visible or _log.expanded:
		return
	if _replay_bar != null and not _map.open:
		# Only the minimap; the buttons take their own taps.
		if event is InputEventScreenTouch and event.is_pressed() and _map.mini_rect.has_point((event as InputEventScreenTouch).position):
			open_map()
		return
	if _storm != null:
		# A tap goes on to the beach, another one skips that too.
		if event is InputEventScreenTouch and event.is_pressed() and _storm.storm.age > 1.0:
			_storm.storm.skip()
		return
	if _opening != null and _opening.playing():
		# A tap skips to the hero standing up (not one left over from pressing WALK).
		if event is InputEventScreenTouch and event.is_pressed() and _opening.age > 1.0:
			_opening.skip()
		return
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_M and event.is_pressed() and not event.is_echo():
		if not close_map():
			open_map()
		return
	if _lesson.open:
		_lesson.handle(event)
		return
	if _tip.open:
		_tip.handle(event)
		return
	if _talk.open:
		_talk.handle(event)
		return
	if _chest.open:
		_chest.handle(event)
		return
	if _book.open:
		_book.handle(event)
		return
	if _travel.open:
		_travel.handle(event)
		return
	if _map.open:
		_map.handle(event)
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			for b: Button in [_menu_button, _hero_button, _tune_button, _gear_button, _log.button]:
				if b.visible and b.get_global_rect().has_point(touch.position):
					return
			if _points_index < 0 and (_points_rect.has_point(touch.position) or _skill_rect.has_point(touch.position)):
				_points_index = touch.index
				return
			if _map_index < 0 and _map.mini_rect.has_point(touch.position):
				_map_index = touch.index
				return
			if _touch_food(touch.position):
				return
			if _equipment.can_swap() and _layout.hits_swap(touch.position) and not _layout.hits_button(touch.position):
				_note_act(HeroControls.SWAP)
				swap_sets()
				return
			if _layout.hits_button(touch.position) and _button_index < 0:
				_button_index = touch.index
				_flick = Gestures.SpellFlick.new(touch.position, _layout.button_radius * 0.45, _world.magic.usable(_weapon).size(), _inward()) if _weapon.magic else null
				_flick_at = touch.position
				_swipe = Gestures.AttackSwipe.new(touch.position, _layout.button_radius * 0.9)
				_press_attack()
			elif _move_index < 0:
				_steer_down(touch.index, touch.position)
		else:
			if touch.index == _move_index:
				_move_index = -1
				_double_tap.up(_now())
			if touch.index == _button_index:
				_button_index = -1
				if _flick != null and not touch.canceled:
					_cast(_flick.release(touch.position, _world.magic.held))
				_flick = null
				_note_act(HeroControls.RELEASE)
				_world.release_attack()
			if touch.index == _points_index:
				_points_index = -1
				if _points_rect.has_point(touch.position):
					open_book("stats")
				elif _skill_rect.has_point(touch.position):
					open_book("skills")
			if touch.index == _map_index:
				_map_index = -1
				if _map.mini_rect.has_point(touch.position):
					open_map()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _move_index:
			_move_pos = drag.position
		elif drag.index == _button_index and _flick != null:
			var before := _flick.pick(_flick_at)
			_flick_at = drag.position
			if _flick.pick(_flick_at) != before and _settings.haptics:
				Input.vibrate_handheld(10)
		elif drag.index == _button_index and _swipe != null and _weapon.ranged:
			# With a bow a swipe off the button aims the shot instead of dashing.
			var aim := _swipe.move(drag.position)
			if aim != Vector2.ZERO:
				_world.aim_shot(_note_swipe(Vector2(aim.x, -aim.y)))
		elif drag.index == _button_index and _swipe != null and tuning().swipe_dash_attack:
			var dir := _swipe.move(drag.position)
			if dir != Vector2.ZERO:
				_dash(Vector2(dir.x, -dir.y), true)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		if key.keycode == KEY_SPACE or key.keycode == KEY_J:
			if key.pressed:
				_press_attack()
			else:
				if _weapon.magic:
					_cast(Gestures.SpellFlick.LAST)
				_note_act(HeroControls.RELEASE)
				_world.release_attack()
		elif key.pressed and _weapon.magic and key.keycode >= KEY_1 and key.keycode < KEY_1 + _world.magic.usable(_weapon).size():
			_press_attack()
			_cast(key.keycode - KEY_1)
			_note_act(HeroControls.RELEASE)
			_world.release_attack()
		elif key.pressed and key.keycode == KEY_K:
			_dash(_world.player.aim, true)
		elif key.pressed and key.keycode == KEY_L:
			_dash(_world.player.aim, false)
		elif key.pressed and key.keycode == KEY_Q:
			_note_act(HeroControls.SWAP)
			swap_sets()
		elif key.pressed and key.keycode == KEY_E and not _world.provisions.held.is_empty():
			_food_open = not _food_open


func _steer_down(index: int, at: Vector2) -> void:
	_move_index = index
	_move_pos = at
	_anchor = at
	if _double_tap.down(_now()) and tuning().steer_double_tap_dash:
		_dash(_world.player.aim, false)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _press_attack() -> void:
	_food_open = false
	_note_act(HeroControls.PRESS)
	_world.press_attack()
	if _settings.haptics:
		Input.vibrate_handheld(12)


## Casts the spell in a slot, or the last one again ([Gestures.SpellFlick]'s answer).
func _cast(slot: int) -> void:
	var m := _world.magic
	if slot == Gestures.SpellFlick.NONE or not m.open or slot >= m.usable(_weapon).size():
		return
	var id := m.on_tap(_weapon) if slot == Gestures.SpellFlick.LAST else m.usable(_weapon)[slot]
	var number := m.book.find(m.find(id))
	if number < 0:
		return
	_note_act(HeroControls.CAST, number)
	_world.cast(number)


func _dash(dir: Vector2, strike: bool) -> void:
	if strike:
		dir = _note_swipe(dir)
	else:
		_note_act(HeroControls.DOUBLE_TAP)
	if _world.dash(dir, strike) and _settings.haptics:
		Input.vibrate_handheld(25)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if _world == null:
		draw_rect(Rect2(Vector2.ZERO, _size), c_outline)
		return
	# Outdoors the ground layer draws behind this view; past the map's edge is more rock.
	if not _world.map.outdoor:
		draw_rect(Rect2(Vector2.ZERO, _size), c_outline)
		_ground.clear()
		_shade_for = null
	_draw_world()


## World coordinates are y-up; locally we draw at (x, -y) under a scaled transform.
func _draw_world() -> void:
	var s := float(_scale)
	var shake_offset := Vector2.ZERO
	if _world.shake > 0.0 and _settings.screen_shake:
		shake_offset = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * _world.shake
	# Snap to whole screen pixels so art pixels never land between screen pixels.
	var cam := ((_cam_base + shake_offset) * s).round() / s
	var center := _view_center()
	var origin := Vector2(roundf(center.x - cam.x * s), roundf(center.y + cam.y * s))
	_world_origin = origin
	draw_set_transform(origin, 0.0, Vector2(s, s))
	_find_forts(origin, s)
	_find_trees(origin, s)
	_draw_tiles(cam, s)
	_draw_props(-INF, INF, true)
	_waypoint_look.draw_floors(self, _world, _textures)
	_draw_corpses(origin, s)
	_draw_boss_door()
	_draw_waves()
	# Under the explosions rippling across it.
	_draw_boss_fall(origin, s)
	_draw_blasts()
	_draw_drop_shadows()
	_draw_splashes()
	_draw_mud()
	_draw_splinters()
	_draw_shards()
	_draw_deaths(origin, s)
	_draw_pickups()
	_draw_entities(origin, s)
	_draw_shots()
	_draw_chunks()
	_draw_arrows()
	_magic_look.draw_bolts(self, _world.magic, _world.time)
	_draw_aim()
	_draw_slashes()
	_draw_claws()
	_draw_bite()
	_draw_gains()
	if tuning().show_debug_overlay:
		_draw_debug_overlay()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_update_lights(origin, s)
	_sight.place(origin, s, _size, float(_base_scale()))


func _draw_tiles(cam: Vector2, s: float) -> void:
	var map := _world.map
	if _tile_kinds_for != map:
		_tile_kinds = PackedByteArray()
		_tile_kinds.resize(map.width * map.height)
		var open_land := map.outdoor and (map.windowed or not map.has_zones())
		if open_land:
			_tile_kinds.fill(FLOOR)
		# Outdoors every cell is drawn (nothing is void).
		# On one world map only the dungeon's cells are tiles; the rest (and the mountain
		# rock around the dungeon) is ground.
		for i: int in map.width * map.height if not open_land else 0:
			if map.outdoor and map.zone[i] == DungeonMap.ZONE_OUTDOORS:
				_tile_kinds[i] = FLOOR
				continue
			# The rock around the lower floors is void: no mountain down there.
			_tile_kinds[i] = MOUNTAIN if map.has_zones() and i < map.ground_rows() * map.width else 0
		if open_land and not map.has_zones():
			_steps.clear()
		else:
			_mark_tiles(map)
		_tile_kinds_for = map
	var t := float(GridPhysics.TILE)
	# Covers the screen even when the view center sits off the screen's middle.
	var half := (_size / 2.0 + (_view_center() - _size / 2.0).abs()) / s
	var x0 := maxi(0, floori((cam.x - half.x) / t) - 1)
	var x1 := mini(map.width - 1, ceili((cam.x + half.x) / t) + 1)
	var y0 := maxi(0, floori((cam.y - half.y) / t) - 1)
	var y1 := mini(map.height - 1, ceili((cam.y + half.y) / t) + 1)
	_visible_tiles = Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
	# Only the hero's level: the rows past it are other floors.
	var rows := map.rows_of(_world.hero_depth())
	y0 = maxi(y0, rows.x)
	y1 = mini(y1, rows.y - 1)
	if map.outdoor:
		# From the upper storeys of a fort the land is that much lower.
		_ground.place(_world_origin + Vector2(0.0, map.storey * FortPainter.STOREY * s), float(_scale), _size)
		if _world.hero_depth() == 0 and map.storey == 0:
			_draw_ground(x0, x1, y0, y1)
		if not map.has_zones():
			return
		# Tiles only where the dungeon is.
		var d := Rect2i(_world.dungeon_at, Vector2i(_world.dungeon.width, _world.dungeon.height))
		if map.windowed:
			d = Rect2i(0, 0, map.width, map.height)
		x0 = maxi(x0, d.position.x)
		x1 = mini(x1, d.end.x - 1)
		y0 = maxi(y0, d.position.y)
		y1 = mini(y1, d.end.y - 1)
	var floor_tex: Texture2D = _textures["floor"]
	var wall_tex: Texture2D = _textures["wall"]
	var stairs_tex: Texture2D = _textures.get("stairs")
	var shade := tuning().wall_shade
	# From outside the mountain covers the dungeon (see [member DungeonMap.roof]).
	var outside := is_outdoors()
	for ty: int in range(y0, y1 + 1 if map.storey == 0 else y0):
		for tx: int in range(x0, x1 + 1):
			var kind: int = _tile_kinds[ty * map.width + tx]
			if map.has_zones() and (map.zone[ty * map.width + tx] == DungeonMap.ZONE_OUTDOORS or (outside and _covered(ty * map.width + tx))):
				continue
			if kind == FLOOR:
				# The boss arena's floor is tinted so you know where you are.
				var tint := c_arena if map.in_boss_room(tx, ty) else Color.WHITE
				var step: Vector3 = _steps.get(ty * map.width + tx, Vector3.ZERO)
				if step.z > 0.0:
					var part := Rect2(Vector2(step.x, step.y) * GridPhysics.TILE, Vector2.ONE * GridPhysics.TILE)
					draw_texture_rect_region(stairs_tex, Rect2(tx * t, -(ty * t + t), t, t), part, Color(step.z, step.z, step.z))
					continue
				draw_texture_rect(floor_tex, Rect2(tx * t, -(ty * t + t), t, t), false, tint)
				if shade and ty + 1 < map.height and _tile_kinds[(ty + 1) * map.width + tx] != FLOOR:
					_draw_wall_shade(tx, ty, t)
			elif kind == WALL:
				draw_texture_rect(wall_tex, Rect2(tx * t, -(ty * t + t), t, t), false)
	if _forts != null and _has_forts():
		_forts.draw(self, map, _in_fort, Rect2(-_world_origin / s, _size / s))
	_draw_way_out(x0, x1, y0, y1)
	_draw_torches(x0, x1, y0, y1)


## Marks the dungeon's floor and the walls around it in [member _tile_kinds], and the steps
## of its stairs: each flight gets darker toward the landing between the floors.
func _mark_tiles(map: DungeonMap) -> void:
	var floor_cells := map.floor_cells()
	if map.windowed:
		# Only the halls: the rest is ground.
		floor_cells = PackedInt32Array()
		for hall: Rect2i in map.halls:
			for ty: int in range(hall.position.y, hall.end.y):
				for tx: int in range(hall.position.x, hall.end.x):
					_tile_kinds[ty * map.width + tx] = MOUNTAIN
					if map._solid[ty * map.width + tx] == 0:
						floor_cells.append(ty * map.width + tx)
	for i: int in floor_cells:
		if map.zone_at(i % map.width, i / map.width) == DungeonMap.ZONE_OUTDOORS:
			continue
		_tile_kinds[i] = FLOOR
		for dy: int in range(maxi(0, i / map.width - 1), mini(map.height, i / map.width + 2)):
			for dx: int in range(maxi(0, i % map.width - 1), mini(map.width, i % map.width + 2)):
				var n := dy * map.width + dx
				if map._solid[n] == 1 and (map.zone.is_empty() or map.zone[n] != DungeonMap.ZONE_OUTDOORS):
					_tile_kinds[n] = WALL
	_steps.clear()
	for s: Stairwell in map.stairs:
		var steps := Stairwell.steps(s.flip)
		for on_lower: bool in [false, true]:
			for at: Vector2i in steps:
				var from_landing := absi(int(steps[at]) - Stairwell.FLIGHT - 1)
				if from_landing > 0:
					var c := s.rect(on_lower).position + at
					var right := at.x == 2 or at.x == Stairwell.SIZE.x - 2
					var row := (int(steps[at]) - 1) % (Stairwell.FLIGHT + 1)
					var above := 2.0 if int(steps[at]) > Stairwell.FLIGHT else 0.0
					_steps[c.y * map.width + c.x] = Vector3(above + (1.0 if right else 0.0), row, 0.5 + 0.5 * from_landing / Stairwell.FLIGHT)


func _draw_entities(origin: Vector2, s: float) -> void:
	var p := _world.player
	# Back to front: higher y is farther away (y points up).
	var sorted: Array[Actors.Enemy] = []
	# Whoever is far off the screen would only cost time: what stands between any two of them is looked for each time.
	var view := Rect2(-origin / s, _size / s).grow(12.0 * GridPhysics.TILE)
	sorted.assign(_world.enemies.filter(func(e: Actors.Enemy) -> bool: return view.has_point(Vector2(e.x, -e.y))))
	sorted.sort_custom(func(a: Actors.Enemy, b: Actors.Enemy) -> bool: return a.y > b.y)
	var player_drawn := false
	# Props are drawn between whoever is behind and in front of them, from here down.
	var from := INF
	for e: Actors.Enemy in sorted:
		# Clingers go just behind or in front of the hero, by which side they're crawling on.
		if e.attached():
			continue
		if not player_drawn and e.y < p.y:
			_draw_standing(p.y, from)
			_draw_trees(p.y)
			from = p.y
			_draw_clingers(true, origin, s)
			_draw_player(origin, s)
			_draw_clingers(false, origin, s)
			_cover_player()
			player_drawn = true
		_draw_standing(e.y, from)
		_draw_trees(e.y)
		from = e.y
		# Out of sight (field of view): hidden. High up: over everything (below).
		if _visible_at(e.x, e.y) and not e.aloft():
			_draw_enemy(e, origin, s)
			_cover_enemy(e)
	if not player_drawn:
		_draw_standing(p.y, from)
		_draw_trees(p.y)
		from = p.y
		_draw_clingers(true, origin, s)
		_draw_player(origin, s)
		_draw_clingers(false, origin, s)
		_cover_player()
	_draw_standing(-INF, from)
	_draw_trees(-INF)
	_pet_look.draw_mood(self, _world)
	_ox_look.draw_mood(self, _world)
	for e: Actors.Enemy in sorted:
		if e.aloft() and _visible_at(e.x, e.y):
			_draw_enemy(e, origin, s)


## This frame's trees, see-through in front of the hero, of whoever is after them and of what
## can be picked up.
func _find_trees(origin: Vector2, s: float) -> void:
	if _trees == null:
		return
	var p := _world.player
	var bodies: Array[Rect2] = [Rect2(p.x - 6.0, -p.y - 18.0, 12.0, 20.0)]
	for e: Actors.Enemy in _world.enemies:
		if absf(e.x - p.x) < SHOW_FOES and absf(e.y - p.y) < SHOW_FOES and not Wildlife.harmless(e) and not Wildlife.is_hidden(e) and _visible_at(e.x, e.y):
			bodies.append(Rect2(e.x - e.radius, -e.y - e.radius, e.radius * 2.0, e.radius * 2.0))
	for k: Actors.Pickup in _world.pickups:
		bodies.append(Rect2(k.x - 4.0, -k.y - 6.0, 8.0, 8.0))
	_trees.gather(_world.map, Rect2(-origin / s, _size / s), bodies, tuning().tree_fade, get_process_delta_time(), _world.woods.shaking)


func _draw_trees(low: float) -> void:
	if _trees != null:
		_trees.draw(self, low)


## Everything standing between [param low] and [param high] (world pixels, y up) that no enemy or hero is part of:
## props, the neighbor and what [Rescue] is about, the furthest first.
func _draw_standing(low: float, high: float) -> void:
	var top := high
	for one: Townsfolk.Person in _near_folk:
		var at := Townsfolk.on_map(_world, one.at)
		if at.y < low or at.y >= high:
			continue
		if at.y < top:
			_draw_neighbors(at.y, top)
			top = at.y
		_town_view.draw(self, one, at)
		_draw_cover(at.x, at.y - 7.0, 12.0, 18.0)
		_cover_with_fort(at.x, at.y - 7.0, 24.0, 28.0)
	_draw_neighbors(low, top)


func _draw_neighbors(low: float, high: float) -> void:
	var person := _world.mission.person_at(_world)
	var top := high
	if person != Vector2.INF:
		var cuts := _pet_look.feet(_world)
		cuts.append(person.y)
		var child := _world.mission.child_at(_world)
		cuts.append(child.y)
		var hunter := _world.mission.hunter.at(_world)
		cuts.append(hunter.y)
		var carter := _world.mission.cart.at(_world)
		cuts.append(carter.y)
		var ice := _cart_look.feet(_world)
		cuts.append(ice)
		var ox := _world.mission.ox.on_map(_world)
		cuts.append(ox.y)
		cuts.sort()
		cuts.reverse()
		for y: float in cuts:
			if y < low or y >= top:
				continue
			_draw_props(y, top, false)
			if person.y >= y and person.y < top and _shows_neighbor():
				_draw_neighbor(person)
			if child.y >= y and child.y < top:
				_draw_child(child)
			if hunter.y >= y and hunter.y < top:
				_draw_hunter(hunter)
			if carter.y >= y and carter.y < top:
				_draw_carter(carter)
			if ice >= y and ice < top:
				_cart_look.draw(self, _world)
			if ox.y >= y and ox.y < top:
				_draw_ox(ox)
			var pet := _world.mission.rescue
			_pet_look.wet = _wet_rows(pet)
			_pet_look.draw(self, _world, y, top)
			if _pet_look.shows(_world) and pet.y >= y and pet.y < top:
				_cover_pet(pet)
			top = y
	_draw_props(low, top, false)
	_draw_pack(low, high)
	_waypoint_look.draw_stones(self, _world, _textures, low, high)


## The props lying [param flat], or standing, whose middle is between [param low] and
## [param high] (world pixels, y up).
func _draw_props(low: float, high: float, flat: bool) -> void:
	const T := GridPhysics.TILE
	for prop: Scenery.Prop in _near_props:
		if prop.def.breaks and _world.pots.is_broken(Vector2i(prop.at)):
			continue
		var at := (prop.at - Vector2(_world.map.origin)) * T
		var middle := at.y + prop.def.size.y * T / 2.0
		var piece := prop.def as FortDef.Piece
		if prop.lies_flat() != flat or middle < low or middle >= high:
			continue
		var tex: Texture2D = _textures.get("prop:" + prop.def.id)
		if tex == null:
			continue
		# Centered on the tiles it stands on.
		var left := at.x + (roundf((prop.def.size.x * T - tex.get_width()) / 2.0) if not flat or piece != null else 0.0)
		draw_texture(tex, Vector2(left, -at.y - tex.get_height() - (piece.lift if piece != null else 0)).round())
		if _behind_forts.has(prop):
			_forts.cover(self, _world.map, Rect2(Vector2(left, -at.y - tex.get_height()), tex.get_size()), roundi(prop.at.y) - _world.map.origin.y, 1.0)
		if piece != null and piece.glow > 0.0:
			_draw_fire(prop, piece)
		if piece != null and piece.pillow != Vector2i.ZERO and _world.mission.recovery.in_bed and Vector2i(prop.at) == _world.map.home.house.corner + Recovery.bed(_world.map.home).at:
			var rest := "in_bed_awake" if _world.mission.recovery.age > Recovery.EYES_OPEN else "in_bed"
			draw_texture(_hero.pose(rest), Vector2(left, -at.y - tex.get_height()).round() + Vector2(piece.pillow - _hero.pose_feet(rest)))


## Not through the roof of their house.
func _shows_neighbor() -> bool:
	return not _world.mission.recovery.nursing or _in_fort != null


## They look at the hero once that one is near.
func _draw_neighbor(at: Vector2) -> void:
	var look := neighbor()
	if look == null:
		return
	var to := Vector2(_world.player.x, _world.player.y) - at
	_draw_standing_person(look, at, to if to.length() < Mission.HEAR_REACH else Vector2(0.0, -1.0))
	var feet := -at.y + 7.0
	var bob := roundf(0.5 + 0.5 * sin(Time.get_ticks_msec() / 420.0))
	var m := _world.mission
	if m.has_news(_world) and m.talk == null and m.bark_left <= 0.0:
		_draw_news(Vector2(roundf(at.x), feet - 29.0 - bob), c_turn_in if m.can_turn_in(_world) else c_gold)
	elif m.offers(_world) and m.talk == null and m.bark_left <= 0.0:
		var ask := _map.icon("quest_offer")
		draw_texture(ask, Vector2(roundf(at.x - ask.get_width() / 2.0), feet - 35.0 - bob))


func _draw_standing_person(look: HeroSprites, at: Vector2, dir: Vector2, frame: int = 0) -> void:
	var tex := look.texture(PaperDoll.direction_for(dir), frame)
	var r := Rect2(roundf(at.x - tex.get_width() / 2.0), -at.y + 7.0 - tex.get_height(), tex.get_width(), tex.get_height())
	if PaperDoll.faces_left(dir) and PaperDoll.direction_for(dir) == "side":
		r.size.x = -r.size.x
	draw_texture_rect(tex, r, false)


## The hunter on the way to the ruins, one arm in a sling. They look at the pack while the hero is to shoot.
func _draw_hunter(at: Vector2) -> void:
	var look := _look_of("hunter")
	if look == null:
		return
	var m := _world.mission
	var comes := m.caller.is_it("hunter")
	var to := (m.hunter.pack_at(_world) if m.hunter.waits else Vector2(_world.player.x, _world.player.y)) - at
	var dir := to if to.length() < Mission.HEAR_REACH else Vector2(-1.0, -0.2)
	if comes:
		dir = m.caller.face
	_draw_standing_person(look, at, dir, _step_of(m.caller) if comes else 0)
	var feet := -at.y + 7.0
	var side := PaperDoll.direction_for(dir)
	if side != "up":
		# The cloth from the shoulder, and the arm in it.
		var flip := -1.0 if side == "side" and PaperDoll.faces_left(dir) else 1.0
		for k: int in 5:
			draw_rect(Rect2(roundf(at.x) + (k - 3 if side == "down" else k - 2) * flip, feet - 9.0 + k, 1.0, 1.0), c_white)
		for k: int in 5:
			draw_rect(Rect2(roundf(at.x) + (k - 2 if side == "down" else k - 1) * flip, feet - 4.0, 1.0, 1.0), c_white)
			draw_rect(Rect2(roundf(at.x) + (k - 2 if side == "down" else k - 1) * flip, feet - 3.0, 1.0, 1.0), c_muted)
	_draw_their_news("hunter", at.x, feet)


func _draw_their_news(who: String, x: float, feet: float) -> void:
	var m := _world.mission
	if m.has_news_from(_world, who) and m.talk == null and m.bark_left <= 0.0:
		_draw_news(Vector2(roundf(x), feet - 29.0 - roundf(0.5 + 0.5 * sin(Time.get_ticks_msec() / 420.0))), c_turn_in if who == "carter" and m.errand.has_fact("ox_home") else c_gold)
	elif who == "carter" and m.carter_offers(_world) and m.talk == null and m.bark_left <= 0.0:
		var ask := _map.icon("quest_offer")
		draw_texture(ask, Vector2(roundf(x - ask.get_width() / 2.0), feet - 35.0 - roundf(0.5 + 0.5 * sin(Time.get_ticks_msec() / 420.0))))


## Which picture of walking, for somebody who comes up to the hero.
static func _step_of(one: TownCaller) -> int:
	return 1 + int(one.stride / 9.0) % 2 if one.moving else 0


## The carter beside their frozen cart, or on the way to the hero in town.
func _draw_carter(at: Vector2) -> void:
	var look := _look_of("carter")
	if look == null:
		return
	var one := _world.mission.caller
	var to := Vector2(_world.player.x, _world.player.y) - at
	var dir := one.face if one.is_it("carter") else to if to.length() < Mission.HEAR_REACH else Vector2(-1.0, 0.0)
	_draw_standing_person(look, at, dir, _step_of(one) if one.is_it("carter") else 0)
	_draw_their_news("carter", at.x, -at.y + 7.0)


## The carter's ox, in the grass and in water like any animal.
func _draw_ox(at: Vector2) -> void:
	if _world.mission.ox.is_under_bridge(_world):
		return
	var size := _ox_look.size()
	var feet := floorf(at.y - StrayOx.RADIUS)
	if _world.mission.ox.swims(_world):
		_ox_look.draw(self, _world, 0.0)
		_draw_rings(Vector2(roundf(at.x), roundf(-at.y)), true, _world.map.is_mire(floori(at.x / GridPhysics.TILE), floori(at.y / GridPhysics.TILE)), size.x * 0.4)
		return
	var row := floori((feet + 2.0) / GridPhysics.TILE)
	var g := _world.map.ground_at(floori(at.x / GridPhysics.TILE), row)
	var soft := g != null and (g.wade or g.mire)
	var wet := 0.0
	if soft:
		wet = roundf(maxf(2.0, g.hides * size.y * 0.7) * _sunk(_world.map, g, at.x - size.x / 2.0, at.x + size.x / 2.0, row))
	_ox_look.draw(self, _world, wet)
	if not soft:
		_draw_cover(at.x, feet, size.x, size.y)
	_cover_with_fort(at.x, feet, size.x + 2.0, size.y + 2.0)


## Their pack: on its rope in the tree, or on the ground below.
func _draw_pack(low: float, high: float) -> void:
	var camp := _world.mission.hunter
	if not camp.is_here(_world) or _world.mission.story.is_empty():
		return
	var at := camp.pack_at(_world)
	var tree := at.y + camp.fallen() - HunterCamp.HANGS.y
	if tree < low or tree >= high or not _textures.has("prop:sack"):
		return
	var tex: Texture2D = _textures["prop:sack"]
	var top := Vector2(roundf(at.x - tex.get_width() / 2.0), roundf(-at.y - tex.get_height() / 2.0))
	# It swings a little in the wind.
	var sway := roundf(sin(_world.time * 1.3)) if not camp.is_down else 0.0
	var from := roundf(-tree - HunterCamp.ROPE)
	var end := top.y + 2.0 if not camp.is_down else from + 4.0
	draw_rect(Rect2(roundf(at.x) - 1.0, from, 2.0, end - from), c_outline)
	draw_rect(Rect2(roundf(at.x) - 1.0, from, 1.0, end - from), c_rope)
	draw_texture(tex, top + Vector2(sway, 0.0))


## The mark over the head of somebody with something to say; green when a quest can be turned in there.
func _draw_news(top: Vector2, color: Color = c_gold) -> void:
	draw_rect(Rect2(top + Vector2(-2.0, -6.0), Vector2(4.0, 11.0)), c_outline)
	draw_rect(Rect2(top + Vector2(-1.0, -5.0), Vector2(2.0, 5.0)), color)
	draw_rect(Rect2(top + Vector2(-1.0, 2.0), Vector2(2.0, 2.0)), color)


## Their child: runs, and hops when it calls somebody.
func _draw_child(at: Vector2) -> void:
	var look := _child()
	if look == null:
		return
	var m := _world.mission
	var kid := m.child
	var runs := kid.speed.length() > 8.0
	var direction := PaperDoll.direction_for(kid.face)
	var tex := look.texture(direction, 1 + int(kid.stride / 9.0) % 2 if runs else 0)
	var feet := -at.y + 7.0
	var calls := m.bark_left > 0.0 and m.barker == "child" and m.talk == null
	var hop := roundf(absf(sin(_world.time * 11.0)) * 3.0) if calls and not runs else roundf(absf(sin(kid.stride / 9.0 * PI)) * 1.4) if runs else 0.0
	var r := Rect2(roundf(at.x - tex.get_width() / 2.0), feet - tex.get_height() - hop, tex.get_width(), tex.get_height())
	if PaperDoll.faces_left(kid.face) and direction == "side":
		r.size.x = -r.size.x
	draw_texture_rect(tex, r, false)
	if kid.step == MissionChild.Step.WAITING and m.talk == null and not calls:
		_draw_news(Vector2(roundf(at.x), feet - 24.0 - roundf(0.5 + 0.5 * sin(Time.get_ticks_msec() / 420.0))))


## What the neighbor or their child calls out, over their head.
func _draw_bark(u: float) -> void:
	var m := _world.mission
	var at := m.barker_at(_world)
	if m.bark_left <= 0.0 or m.talk != null or at == Vector2.INF or Vector2(_world.player.x, _world.player.y).distance_to(at) > (MissionChild.HAILS if m.barker in ["child", "hunter", "carter"] else Rescue.HEARD if m.barker in ["pet", "ox"] else Mission.HEAR_REACH * 1.2):
		return
	var lines := PixelText.wrap(m.bark, 26)
	var fade := clampf(m.bark_left / 0.4, 0.0, 1.0)
	var top := _world_origin + Vector2(at.x, -at.y - 20.0) * float(_scale)
	var wide := 0
	for line: String in lines:
		wide = maxi(wide, PixelText.width(_font, line))
	var box := Rect2(top - Vector2(wide / 2.0 + 4.0, lines.size() * 9.0 + 6.0) * u, Vector2(wide + 8.0, lines.size() * 9.0 + 5.0) * u)
	if m.barker == "hero":
		# Their own thoughts are at their feet: what they are about is mostly ahead.
		box.position.y = (_world_origin.y + (-at.y + 11.0) * float(_scale))
	# At the edge when they are out of sight.
	box.position.y = clampf(box.position.y, _safe.position.y + 4.0 * u, maxf(_safe.end.y - 4.0 * u - box.size.y, _safe.position.y + 4.0 * u))
	box.position.x = clampf(box.position.x, _safe.position.x + 4.0 * u, maxf(_safe.end.x - 4.0 * u - box.size.x, _safe.position.x + 4.0 * u))
	_hud.draw_rect(box, Color(c_outline, 0.8 * fade))
	for i: int in lines.size():
		var x := box.get_center().x - PixelText.width(_font, lines[i]) * u / 2.0
		PixelText.draw(_hud, _font, lines[i], Vector2(x, box.position.y + (3.0 + i * 9.0) * u).round(), u, Color(c_white, fade))


## A hearth's fire, or the flame of a candle.
func _draw_fire(prop: Scenery.Prop, piece: FortDef.Piece) -> void:
	var at := _fire_at(prop, piece)
	var phase := Torches.phase_of(Vector2i(prop.at))
	if not piece.is_hearth():
		var flick := Torches.flicker(_world.time, phase)
		_pixel(at, c_white)
		_pixel(at + Vector2(0.0, 1.0), c_gold if flick > 0.9 else c_orange)
		return
	for dx: int in range(-10, 11):
		var high := (13.0 - absf(dx) * 0.8) * (0.62 + 0.38 * sin(_world.time * 11.0 + dx * 1.9 + phase) * sin(_world.time * 6.3 + dx * 0.7))
		for k: int in maxi(1, roundi(high)):
			var frac := k / maxf(high, 1.0) + absf(dx) * 0.03
			_pixel(at + Vector2(dx, k), c_white if frac < 0.2 else (c_gold if frac < 0.55 else (c_orange if frac < 0.85 else c_shadow)))


## Where the fire of [param piece] burns (world px).
func _fire_at(prop: Scenery.Prop, piece: FortDef.Piece) -> Vector2:
	var at := (prop.at - Vector2(_world.map.origin)) * GridPhysics.TILE
	var tex: Texture2D = _textures.get("prop:" + piece.id)
	var left := roundf((piece.size.x * GridPhysics.TILE - (tex.get_width() if tex != null else 0)) / 2.0)
	return at + Vector2(left, piece.lift) + piece.fire


## Is [param area] of the map a fort's?
func _is_fort(area: Rect2i) -> bool:
	var map := _world.map
	for site: FortSite in map.forts if map.fort == null else ([map.fort] as Array[FortSite]):
		if Rect2i(site.corner - map.origin, site.plan.size).encloses(area):
			return true
	return false


func _has_forts() -> bool:
	return _world.below == null and (_world.map.fort != null or not _world.map.forts.is_empty())


## Which fort the hero is in and which props there are to draw this frame.
func _find_forts(origin: Vector2, s: float) -> void:
	const T := float(GridPhysics.TILE)
	var map := _world.map
	_in_fort = FortSite.around(_world) if _has_forts() and not is_outdoors() else null
	_near_props.clear()
	_behind_forts.clear()
	_near_folk.clear()
	_town_view.refresh(_world)
	for one: Townsfolk.Person in TownView.shown(_world):
		var spot := Townsfolk.on_map(_world, one.at)
		if Rect2(-origin / s, _size / s).grow(2.0 * T).has_point(Vector2(spot.x, -spot.y)) and _visible_at(spot.x, spot.y):
			_near_folk.append(one)
	var view := Rect2(-origin / s, _size / s)
	for prop: Scenery.Prop in map.props:
		var at := (prop.at - Vector2(map.origin)) * T
		var body := Rect2(at.x, -at.y - prop.def.size.y * T, prop.def.size.x * T, prop.def.size.y * T)
		# What lies flat has no size, however large its picture is.
		var tex: Texture2D = _textures.get("prop:" + prop.def.id)
		var seen := body.merge(Rect2(at.x, -at.y - tex.get_height(), tex.get_width(), tex.get_height())) if tex != null else body
		if not seen.grow(3.0 * T).intersects(view):
			continue
		if prop.def is FortDef.Piece and _in_fort == null:
			# Under a roof, or behind one: then it is in the fort's picture.
			if _under_roof(at.x + T / 2.0, at.y + T / 2.0):
				continue
			if _forts != null and _forts.hides(map, body.grow_individual(0.0, T, 0.0, 0.0), roundi(prop.at.y) - map.origin.y):
				if not _forts.shows(body.get_center()):
					continue
				_behind_forts[prop] = true
		_near_props.append(prop)
	_near_props.assign(Scenery.back_to_front(_near_props))


## Opens up the walls and roofs in front of the hero.
func _see_through_forts(dt: float) -> void:
	if not _has_forts() or not is_outdoors() and FortSite.around(_world) != null:
		_forts.open = 0.0
		return
	var p := _world.player
	var feet := floorf(p.y - p.radius - 1.0)
	_forts.see_through(_world.map, Rect2(p.x - 6.0, -feet - 18.0, 12.0, 18.0), floori((feet + 1.0) / GridPhysics.TILE), dt, tuning().see_through_reach, tuning().see_through_walls)


## Walls and roofs of a fort in front of someone standing with their feet at world px (x, feet).
func _cover_with_fort(x: float, feet: float, width: float, height: float) -> void:
	if _forts == null or _in_fort != null or not _has_forts():
		return
	var body := Rect2(x - width / 2.0, -feet - height, width, height)
	_forts.cover(self, _world.map, body, floori((feet + 1.0) / GridPhysics.TILE))


func _draw_clingers(behind: bool, origin: Vector2, s: float) -> void:
	var stuck: Array[Actors.Enemy] = []
	for e: Actors.Enemy in _world.enemies:
		if e.attached() and e.behind_player() == behind:
			stuck.append(e)
	# Farther ones first.
	stuck.sort_custom(func(a: Actors.Enemy, b: Actors.Enemy) -> bool: return sin(a.cling_angle) > sin(b.cling_angle))
	for e: Actors.Enemy in stuck:
		_draw_enemy(e, origin, s)


## The hero, lifted while hopping down a ledge (the shadow stays on the ground).
func _draw_player(origin: Vector2, s: float) -> void:
	var lift := roundf(_world.hop_height())
	if _in_fort != null:
		lift += FortLook.lift(_world.map, Vector2(_world.player.x, _world.player.y))
	if lift > 0.0:
		draw_set_transform(origin + Vector2(0.0, -lift * s), 0.0, Vector2(s, s))
	# The parts turn and mirror around this origin and go back to it: it has to be lifted too.
	var glow := _world.leveling.glow / Leveling.GLOW_TIME
	var feet := Vector2(_world.player.x, -(_world.player.y - _world.player.radius - 1.0))
	if glow >= 0.0:
		LevelUpFx.draw_behind(self, feet, glow)
	_magic_look.draw_ward(self, _world, true)
	_draw_player_body(origin + Vector2(0.0, -lift * s), s)
	_magic_look.draw_ward(self, _world, false)
	if glow >= 0.0:
		LevelUpFx.draw_front(self, feet, glow)
	if lift > 0.0:
		draw_set_transform(origin, 0.0, Vector2(s, s))


func _draw_player_body(origin: Vector2, s: float) -> void:
	var p := _world.player
	if _world.waypoints.step != Waypoints.Step.NONE:
		_waypoint_look.draw_traveler(self, _hero.texture(PaperDoll.direction_for(p.aim), 0), Vector2(p.x, -(p.y - p.radius - 1.0)), PaperDoll.faces_left(p.aim) and PaperDoll.direction_for(p.aim) == "side", _world.waypoints)
		return
	if _world.mission.recovery.in_bed:
		return
	if _opening != null and _opening.pose() != "":
		_draw_pose(_opening.pose(), Vector2(p.x, p.y - p.radius - 1.0), origin, s)
		return
	for t: Vector3 in _trail:
		_draw_hero(p, Vector2(t.x, t.y), origin, s, true, Color(1, 1, 1, 0.5 * (1.0 - t.z / 0.15)))
	if _world.charge_level() > 0 or (p.holding and p.charge_time > GameWorld.CHARGE_SLOW_DELAY):
		_draw_charge_ring()
	if p.invulnerable > 0.0 and int(_world.time * 12.0) % 2 == 0:
		return
	if _world.swim.active:
		_draw_swimmer(p, origin, s)
		return
	if _weapon.ranged:
		_draw_archer(p, origin, s)
		return
	if _weapon.unarmed:
		_draw_boxer(p, origin, s)
		return
	var sword := _sword_pose()
	var sword_dir := Vector2(sword.z, sword.w)
	# Each hand is in front of the body or behind it depending on the way the hero faces;
	# a sword pointing up the screen also goes behind.
	var sword_behind := _hand(true).z < 0.5 or (sword_dir.y > 0.7 and not _weapon.magic)
	if not _world.slashes.is_empty() or (_world.is_dashing() and p.dash_strike):
		sword_behind = sword_dir.y > 0.7
	var shield_behind := _hand(false).z < 0.5
	if sword_behind:
		_draw_sword(sword, origin, s)
	var shield := _world.has_shield()
	if shield and shield_behind:
		_draw_shield(origin, s)
	_draw_hero(p, Vector2(p.x, p.y - _pant()), origin, s, false, Color.WHITE)
	if shield and not shield_behind:
		_draw_shield(origin, s)
	if not sword_behind:
		_draw_sword(sword, origin, s)
	_draw_tired(p)


## The hero lying, sitting up... ([HeroPoses]), standing at [param feet] otherwise, with the
## weapon and shield dropped in the sand beside them.
func _draw_pose(id: String, feet: Vector2, origin: Vector2, s: float) -> void:
	var tex := _hero.pose(id)
	if tex == null:
		return
	var at := Vector2(floorf(feet.x), -floorf(feet.y))
	if not _weapon.unarmed and not _weapon.ranged:
		_draw_sword(Vector4(at.x - 22.0, -at.y - 6.0, 1.0, -1.0), origin, s)
	if _world.has_shield():
		_draw_sprite("shield", at.x + 24.0, -at.y + 15.0, false, false, origin, s, 1)
	draw_texture(tex, at - Vector2(_hero.pose_feet(id)))


## In deep water: head and shoulders above it, the rest a faint shape under the surface, arms
## stroking, rings spreading around. Going under: arms wave, the head sinks, bubbles come up.
func _draw_swimmer(p: Actors.Player, origin: Vector2, s: float) -> void:
	var swim := _world.swim
	var tex := _hero.texture(PaperDoll.direction_for(p.aim), 0, false)
	if tex == null:
		return
	if swim.in_mud:
		tex = _mud_look.coated(tex, 0.35)
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var bob := roundf(sin(_world.time * 3.0))
	# Rows of the sprite above the water.
	var above := 14.0 + bob
	if swim.drowning >= 0.0:
		var d := swim.drowning
		above = 13.0 + 2.0 * sin(d * 14.0) - 5.0 * minf(1.0, d / 0.7) if d < 0.7 else 8.0 - (d - 0.7) * 20.0
		above = clampf(roundf(above), 0.0, h)
	# Draw space: y down.
	var line := -floorf(p.y - 2.0)
	var x := floorf(p.x)
	_find_bridge(line)
	_draw_rings(Vector2(x, line), above > 0.0, swim.in_mud)
	var rect := Rect2(x - floorf(w / 2.0), line - above, w, above)
	var under := minf(6.0, h - above)
	var left := PaperDoll.faces_left(p.aim)
	if not swim.in_mud:
		_draw_in_water(tex, Rect2(rect.position.x, line, w, under), above, left, Color(0.45, 0.7, 1.0, 0.3))
	if above > 0.0:
		_draw_in_water(tex, rect, 0.0, left, Color.WHITE)
	if swim.drowning >= 0.0:
		if swim.drowning < 1.0:
			_draw_waving_arms(Vector2(x, line), swim.drowning)
		_draw_bubbles(Vector2(x, line), swim.drowning)
	else:
		_draw_strokes(p, Vector2(x, line))
	_under_bridge = false
	_bridge_fade = 1.0


## Before drawing somebody in the water whose waterline is at [param line] (draw space, y down): what of them a bridge hides.
## The side of it one looks at hangs down in front of the tile below it, so coming from there they are in front of it, and
## fade away as they go under.
func _find_bridge(line: float) -> void:
	const T := float(GridPhysics.TILE)
	_under_bridge = false
	_bridge_fade = 1.0
	if _world.map.decks.is_empty() or _world.swim.in_mud:
		return
	var at := Vector2i(floori(_world.player.x / T), floori(_world.player.y / T))
	var ahead := _world.map.deck_at(at.x, at.y + 1)
	if _world.map.is_deck(at.x, at.y) or not _world.map.is_deck(at.x, at.y + 1) or ahead & DungeonMap.DECK_EW == 0:
		_under_bridge = true
		return
	var before := line + (at.y + 1) * T - GroundBaker.DECK_HIGH
	_bridge_fade = clampf(before / 4.0, 0.0, 1.0)


## Is the bridge over that spot (draw space, y down)?
func _bridge_hides(at: Vector2) -> bool:
	if not _under_bridge:
		return false
	var c := Vector2i(floori(at.x / GridPhysics.TILE), floori(-(at.y + 0.5) / GridPhysics.TILE))
	if _world.map.is_deck(c.x, c.y):
		return true
	return _world.map.is_deck(c.x, c.y + 1) and _world.map.deck_at(c.x, c.y + 1) & DungeonMap.DECK_EW > 0 and at.y + (c.y + 1) * GridPhysics.TILE < GroundBaker.DECK_HIGH


## A dot or box of somebody in the water, unless a bridge hides it.
func _draw_wet(r: Rect2, color: Color) -> void:
	if not _bridge_hides(r.position):
		draw_rect(r, Color(color, color.a * _bridge_fade))


## The rows from [param from] of [param tex] at [param to] (draw space), but for what a bridge hides.
func _draw_in_water(tex: Texture2D, to: Rect2, from: float, flipped: bool, color: Color) -> void:
	const T := float(GridPhysics.TILE)
	var tint := Color(color, color.a * _bridge_fade)
	var y := to.position.y
	while y < to.end.y:
		# A piece for every tile (a dot high where the side of a bridge ends within one).
		var low := minf(to.end.y, y + 1.0) if _under_bridge else to.end.y
		var x := to.position.x
		while x < to.end.x:
			var right := minf(to.end.x, (floorf(x / T) + 1.0) * T) if _under_bridge else to.end.x
			if not _bridge_hides(Vector2(x, y)):
				var size := Vector2(right - x, low - y)
				var src := Rect2(to.end.x - right if flipped else x - to.position.x, from + y - to.position.y, size.x, size.y)
				draw_texture_rect_region(tex, Rect2(x, y, -size.x if flipped else size.x, size.y), src, tint)
			x = right
		y = low


## Two rings spreading from the waterline at [param at] (draw space), and foam along it.
func _draw_rings(at: Vector2, foam: bool, mud: bool, half: float = 6.0) -> void:
	for i: int in 2:
		var k := fmod(_world.time * 0.7 + i * 0.5, 1.0)
		_draw_ring(at, half + 2.0 + k * (4.0 if mud else 9.0), 0.55 * (1.0 - k), MudLook.LIGHT if mud else c_white)
	if mud:
		# It closes around them in a thick rim.
		_draw_wet(Rect2(at.x - half - 2.0, at.y, half * 2.0 + 4.0, 2.0), MudLook.DARK)
		_draw_wet(Rect2(at.x - half - 1.0, at.y, half * 2.0 + 2.0, 1.0), MudLook.MIDDLE)
		return
	if foam:
		for k: int in int(half * 2.0) + 1:
			if (k + int(_world.time * 6.0)) % 4 != 0:
				_draw_wet(Rect2(at.x - floorf(half) + k, at.y, 1.0, 1.0), Color(c_white, 0.75))


## A flat pixel ring on the water, [param r] wide to each side.
func _draw_ring(at: Vector2, r: float, alpha: float, color: Color = c_white) -> void:
	var steps := int(r * 5.0)
	var last := Vector2.INF
	for i: int in steps:
		var a := TAU * i / steps
		var pt := (at + Vector2(cos(a) * r, sin(a) * r * 0.45)).floor()
		if pt != last:
			_draw_wet(Rect2(pt, Vector2.ONE), Color(color, alpha))
		last = pt


## One hand after the other reaches forward over the water and pulls back under it; treading
## water they just paddle at the sides.
func _draw_strokes(p: Actors.Player, at: Vector2) -> void:
	var dir := Vector2(p.aim.x, -p.aim.y)
	var side := Vector2(-dir.y, dir.x)
	for i: int in 2:
		var k := Swimming.stroke_phase(_world.time, i, p.moving)
		var out := side * (8.0 if i == 0 else -8.0)
		out.y *= 0.5
		if not p.moving:
			_draw_hand(at + Vector2(-9.0 if i == 0 else 9.0, roundf(sin(k * TAU))), 2.0)
			continue
		if k < Swimming.HAND_IN:
			var f := k / Swimming.HAND_IN
			_draw_hand(at + out + dir * lerpf(-4.0, 9.0, f) + Vector2(0.0, -1.0 - 3.0 * sin(f * PI)), 3.0)
		elif k < 0.8:
			# The hand goes in: a few drops.
			var hit := (at + out + dir * 9.0).floor()
			for d: Vector2 in [Vector2(-2, -1), Vector2(2, -1), Vector2(0, -3)]:
				_draw_wet(Rect2(hit + d * (1.0 + (k - Swimming.HAND_IN) * 5.0), Vector2.ONE), MudLook.LIGHT if _world.swim.in_mud else Color(c_white, 0.9))


func _draw_hand(at: Vector2, size: float) -> void:
	var c := at.floor()
	_draw_wet(Rect2(c - Vector2(2.0, 2.0), Vector2(size + 2.0, 4.0)), _hero.outline)
	_draw_wet(Rect2(c - Vector2(1.0, 1.0), Vector2(size, 2.0)), _hero.skin_light)


## Both arms up out of the water, waving, sinking with the hero.
func _draw_waving_arms(at: Vector2, d: float) -> void:
	var height := roundf(11.0 * (1.0 - smoothstep(0.55, 1.0, d)))
	for i: int in 2:
		var out := -1.0 if i == 0 else 1.0
		var wave := sin(d * 16.0 + i * 2.0) * 2.0
		for pass_i: int in 2:
			for y: int in int(height):
				var x := at.x + out * 10.0 - 1.0 + roundf(wave * y / 11.0)
				if pass_i == 0:
					_draw_wet(Rect2(x - 1.0, at.y - y - 2.0, 4.0, 2.0), _hero.outline)
				else:
					_draw_wet(Rect2(x, at.y - y - 1.0, 2.0, 1.0), _hero.sleeve if y < 4 else _hero.skin_light)


## Bubbles rising over where the hero went under, each popping after a moment.
func _draw_bubbles(at: Vector2, d: float) -> void:
	for i: int in Swimming.BUBBLES.size():
		var age := d - Swimming.BUBBLES[i]
		if age < 0.0 or age > 0.5:
			continue
		var big := i % 3 == 0
		var c := (at + Vector2(1.6 * (float((i * 7) % 11) - 5.0) + sin(age * 12.0 + i), 2.0 - age * 14.0)).floor()
		if age > 0.42:
			# Popped: four specks.
			for o: Vector2 in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3)]:
				_draw_wet(Rect2(c + o, Vector2.ONE), Color(c_white, 0.8))
			continue
		var r := 2.0 if big else 1.0
		_draw_wet(Rect2(c + Vector2(-r, -r), Vector2.ONE * (r * 2.0 + 1.0)), Color(c_ice, 0.45))
		for k: int in int(r * 2.0 + 1.0) if big else 0:
			_draw_wet(Rect2(c + Vector2(-r + k, -r - 1.0), Vector2.ONE), c_white)
			_draw_wet(Rect2(c + Vector2(-r + k, r + 1.0), Vector2.ONE), c_white)
			_draw_wet(Rect2(c + Vector2(-r - 1.0, -r + k), Vector2.ONE), c_white)
			_draw_wet(Rect2(c + Vector2(r + 1.0, -r + k), Vector2.ONE), c_white)
		_draw_wet(Rect2(c + Vector2(-r, -r), Vector2.ONE), c_white)


## Hopping into the water or out of it: a ring and drops flying up.
func _draw_splashes() -> void:
	for sp: Vector3 in _world.swim.splashes:
		var k := sp.z / Swimming.SPLASH_TIME
		var at := Vector2(sp.x, -(sp.y - 2.0))
		var color := MudLook.MIDDLE if _is_mud_near(sp.x, sp.y) else c_white
		_draw_ring(at, 6.0 + k * 14.0, 0.9 * (1.0 - k), color)
		for i: int in 8:
			var out := (float(i) - 3.5) * 4.5
			var up := (14.0 - absf(out) * 0.4) * sin(PI * minf(1.0, k * 1.2))
			draw_rect(Rect2((at + Vector2(out * (0.4 + k), -up)).floor(), Vector2(1.0, 2.0)), Color(color, 1.0 - k * 0.6))


func _is_mud_near(x: float, y: float) -> bool:
	for d: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _world.map.is_mire(floori(x / GridPhysics.TILE) + d.x, floori(y / GridPhysics.TILE) + d.y):
			return true
	return false


## Mud dripping off the hero, or flying off all around when they spin.
func _draw_mud() -> void:
	var p := _world.player
	var feet := Vector2(p.x, -(p.y - p.radius - 1.0))
	if _world.mud.flung >= 0.0:
		var k := _world.mud.flung / Mud.FLING
		for i: int in 22:
			var way := Vector2.from_angle(TAU * i / 22.0 + float(i * 7 % 5) * 0.09)
			var far := (12.0 + float(i * 13 % 11) * 2.4) * (1.0 - (1.0 - k) * (1.0 - k))
			var at := feet + Vector2(0.0, -9.0) + Vector2(way.x, way.y * 0.6) * far + Vector2(0.0, 9.0 * k * k - 6.0 * sin(k * PI))
			var size := 2.0 if i % 3 != 0 else 3.0
			draw_rect(Rect2(at.floor(), Vector2(size, size)), Color([MudLook.MIDDLE, MudLook.DARK, MudLook.LIGHT][i % 3] as Color, 1.0 - k * k * k))
	elif _world.mud.coat > 0.0 and not _world.swim.active and _world.ledge_hop < 0.0:
		for i: int in 3:
			var k := fmod(_world.time * 0.9 + i * 0.37, 1.0)
			var drop := feet + Vector2(float((i * 5 + int(_world.time * 0.9 + i * 0.37) * 3) % 13) - 6.0, -12.0 + 12.0 * k * k)
			draw_rect(Rect2(drop.floor(), Vector2(1.0, 2.0 if k < 0.9 else 1.0)), MudLook.MIDDLE)


## A broken pot: its shards fly up and out, and lie there.
func _draw_shards() -> void:
	for tile: Vector2i in _world.pots.broken:
		if not _world.map.pots.has(tile):
			continue
		var id := _world.map.pots[tile].def.id
		if not _shard_colors.has(id):
			_shard_colors[id] = _shards_of(id)
		var colors: PackedColorArray = _shard_colors[id]
		var since: float = _world.time - _world.pots.broken[tile]
		var k := clampf(since / 0.45, 0.0, 1.0)
		var from := (Vector2(tile - _world.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE
		if absf(from.x - _world.player.x) > SHOW_FOES or absf(from.y - _world.player.y) > SHOW_FOES:
			continue
		for i: int in 11:
			var a := i * 2.4 + tile.x
			var out := Vector2(cos(a), sin(a) * 0.55) * (3.0 + (i % 4) * 2.6) * (0.35 + 0.65 * k)
			var at := (Vector2(from.x, -from.y + 4.0) + out - Vector2(0.0, sin(PI * k) * (6.0 + i % 3 * 4.0))).floor()
			var size := Vector2(3.0, 2.0) if i % 3 == 0 else Vector2(2.0, 2.0) if i % 3 == 1 else Vector2(2.0, 1.0)
			draw_rect(Rect2(at + Vector2(0.0, 1.0), size), Color(c_outline, 0.6))
			draw_rect(Rect2(at, size), colors[i % colors.size()])


## The colors a thing's shards have: some of its own.
func _shards_of(id: String) -> PackedColorArray:
	var out := PackedColorArray()
	var image := (_textures["prop:" + id] as Texture2D).get_image()
	for i: int in 40:
		var c := image.get_pixel((i * 7) % image.get_width(), (i * 5 + 3) % image.get_height())
		if c.a > 0.5 and c.get_luminance() > 0.25:
			out.append(c)
	return out if not out.is_empty() else PackedColorArray([c_white])


## Struck branches: bits of wood and a few leaves fly up and fall.
func _draw_splinters() -> void:
	for sp: Vector3 in _world.woods.splinters:
		var k := sp.z / Woods.SPLINTER_TIME
		for i: int in 9:
			var a := i * 2.4 + sp.x
			var out := Vector2(cos(a), sin(a) * 0.6) * (4.0 + (i % 3) * 4.0) * (0.3 + k)
			var at := (Vector2(sp.x, -sp.y) + out - Vector2(0.0, sin(PI * minf(1.0, k * 1.15)) * (7.0 + i % 4 * 2.0))).floor()
			var c: Color = SPLINTERS[i % SPLINTERS.size()]
			var fade := 1.0 - maxf(0.0, k - 0.6) / 0.4
			draw_rect(Rect2(at, Vector2(3.0, 1.0) if i % 2 == 0 else Vector2(1.0, 2.0)), Color(c, fade))


## Out of stamina the hero pants: the body dips a pixel on each quick breath.
func _pant() -> float:
	if not _world.stamina.tired:
		return 0.0
	return 1.0 if int(_world.time * 7.0) % 2 == 0 else 0.0


## Tired: sweat drops fly off the head and little breath puffs come out in front.
func _draw_tired(p: Actors.Player) -> void:
	if not _world.stamina.tired:
		return
	var head := Vector2(p.x, p.y + 15.0 - _pant())
	# Drops leave the temples and arc out and down: a pointed tip over a 2-pixel bead.
	for i: int in 4:
		var f := fmod(_world.time * 1.4 + i * 0.25, 1.0)
		if f > 0.8:
			continue
		var side := -1.0 if i % 2 == 0 else 1.0
		var spread := 7.0 + 3.0 * (i / 2)
		var at := head + Vector2(side * (6.0 + f * spread), 2.0 + f * 6.0 - f * f * 14.0)
		_pixel(at + Vector2(0.0, 1.0), c_ice)
		_pixel(at, c_ice)
		_pixel(at + Vector2(side, 0.0), c_debug)
		_pixel(at + Vector2(0.0, -1.0), c_debug)
		_pixel(at + Vector2(side, -1.0), c_ice)
	var dir := PaperDoll.direction_for(p.aim)
	if dir == "up":
		return
	var forward := Vector2(0.0, -1.0) if dir == "down" else Vector2(-1.0 if PaperDoll.faces_left(p.aim) else 1.0, 0.0)
	var mouth := head + Vector2(forward.x * 7.0, -3.0 + (-4.0 if dir == "down" else 0.0))
	if dir == "down":
		mouth.x += 4.0
	# Two puffs in flight at a time, one per quick breath, growing as they fade.
	for k: int in 2:
		var b := fmod(_world.time * 3.5 + k * 0.5, 1.0)
		var puff := mouth + Vector2(forward.x, 0.0) * b * 6.0 + Vector2(0.0, b * 3.0 - (b * 4.0 if dir == "down" else 0.0))
		var c := Color(c_white, 0.85 * (1.0 - b))
		_pixel(puff, c)
		_pixel(puff + Vector2(1.0, 0.0), c)
		if b > 0.3:
			_pixel(puff + Vector2(0.0, 1.0), c)
			_pixel(puff + Vector2(1.0, 1.0), Color(c, c.a * 0.6))


## The hero with a bow in the left hand: held point-out at the side at rest, raised toward
## the shot while drawing, the string pulled back further with each charge level.
func _draw_archer(p: Actors.Player, origin: Vector2, s: float) -> void:
	var drawing := p.holding
	var f := _world.shot_dir()
	var hand := _hand(false)
	if not drawing:
		# At rest the bow hangs point outward from the left hand, like the sword: to that
		# side facing up or down, forward facing sideways.
		f = Vector2(signf(hand.x), 0.0)
		if PaperDoll.direction_for(p.aim) == "side":
			f = Vector2(-1.0 if p.aim.x < 0.0 else 1.0, 0.0)
	# The bow turns in steps of 90 degrees so its pixels stay on the grid.
	var k := posmod(roundi(f.angle() / (PI / 2.0)), 4)
	var fc := Vector2.RIGHT.rotated(k * PI / 2.0).round()
	var pivot := Vector2(p.x + hand.x, p.y + hand.y) + fc * 2.0
	if fc.x != 0.0 and PaperDoll.direction_for(p.aim) == "side":
		# Facing sideways it's held low and forward, clear of the face.
		pivot = Vector2(p.x, p.y - 1.0) + fc * 8.0
	if drawing:
		# Held out at arm's length, clear of the face when shooting sideways.
		pivot = Vector2(p.x, p.y + 4.0) + fc * (11.0 if fc.x != 0.0 else 8.0)
	pivot = pivot.round()
	var behind := fc.y > 0.5 or (not drawing and hand.z < 0.5)
	if behind:
		_draw_bow(pivot, fc, f, k, origin, s)
	_draw_hero(p, Vector2(p.x, p.y), origin, s, false, Color.WHITE)
	if not behind:
		_draw_bow(pivot, fc, f, k, origin, s)


func _draw_bow(pivot: Vector2, fc: Vector2, f: Vector2, k: int, origin: Vector2, s: float) -> void:
	var p := _world.player
	var level := _world.charge_level()
	var full := p.holding and level >= _world.charge_levels() and level > 0
	var glint := p.holding and level > 0 and fmod(p.charge_time, _world.charge_step()) < 0.12
	var source: Dictionary = _white_textures if glint else _textures
	if source.has("weapon"):
		var tex: Texture2D = source["weapon"]
		var screen := origin + Vector2(pivot.x, -pivot.y) * s
		draw_set_transform(screen, float(1 - k) * PI / 2.0, Vector2(s, s))
		draw_texture_rect(tex, Rect2(-_weapon.grip.x, -_weapon.grip.y, tex.get_width(), tex.get_height()), false)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	# The string runs between the tips, pulled back to the nock while drawing.
	var perp := Vector2(-fc.y, fc.x)
	var tip_a := pivot - fc * 3.0 + perp * 6.0
	var tip_b := pivot - fc * 3.0 - perp * 6.0
	if not p.holding:
		_pixel_line(tip_a, tip_b, c_white)
		return
	var pull := 1.0 + 1.5 * float(level) + _world.charge_progress()
	var nock := pivot - fc * (3.0 + minf(pull, 5.0))
	_pixel_line(tip_a, nock, c_white)
	_pixel_line(tip_b, nock, c_white)
	_draw_arrow_sprite(nock, f, origin, s)
	if full and _world.quiver.element != "none":
		_draw_blade_fx(nock, f.normalized(), _world.quiver.element, 9.0)


## An arrow pointing along [param dir] with its nock at [param tail], from its upright or
## diagonal sprite turned in 90 degree steps.
func _draw_arrow_sprite(tail: Vector2, dir: Vector2, origin: Vector2, s: float) -> void:
	var k := posmod(roundi(dir.angle() / (PI / 4.0)), 8)
	var diagonal := k % 2 == 1
	var key := "arrow_diag" if diagonal else "arrow"
	if not _textures.has(key):
		return
	var tex: Texture2D = _textures[key]
	# The nock is the bottom middle of the upright sprite, the bottom left of the diagonal.
	var nock := Vector2(0.0, 6.0) if diagonal else Vector2(1.0, 8.0)
	var rot := float((1 if diagonal else 2) - k) * PI / 4.0
	var at := origin + Vector2(roundf(tail.x), -roundf(tail.y)) * s
	draw_set_transform(at, rot, Vector2(s, s))
	draw_texture_rect(tex, Rect2(-nock.x, -nock.y, tex.get_width(), tex.get_height()), false)
	draw_set_transform(origin, 0.0, Vector2(s, s))


## Arrows in flight, with their element trailing behind when they'll burst.
func _draw_arrows() -> void:
	var s := float(_scale)
	var origin := _world_origin
	for a: Actors.Arrow in _world.arrows:
		if a.spell != "":
			if a.element == "ice":
				_magic_look.draw_lance(self, a, _world.time)
			else:
				_magic_look.draw_fireball(self, a, _world.time)
			continue
		var tail := Vector2(a.x, a.y) - a.dir * 8.0
		if a.burst:
			_draw_blade_fx(tail - a.dir * 6.0, a.dir, a.element, 10.0)
		elif a.level > 0:
			for i: int in 3:
				_pixel(tail - a.dir * float(3 + i * 3), Color(c_white, 0.6 - i * 0.2))
		_draw_arrow_sprite(tail, a.dir, origin, s)


## While drawing a bow: a dotted line where the shot will fly and brackets on the enemy
## it has locked onto.
func _draw_aim() -> void:
	if not _weapon.ranged or not _world.player.holding:
		return
	var p := _world.player
	var dir := _world.shot_dir()
	var start := Vector2(p.x, p.y + 4.0)
	var target := _world.shot_target()
	var length := _world.shot_range()
	if target != null:
		length = Vector2(target.x - p.x, target.y - p.y).length() - target.radius
	var color := Color(c_white, 0.5)
	var d := 12.0
	while d < length:
		_pixel(start + dir * d, color)
		d += 5.0
	if target == null:
		return
	var r := target.radius + 3.0
	var c := Vector2(target.x, target.y).round()
	var lock := c_levels[mini(_world.charge_level(), c_levels.size() - 1)]
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := c + Vector2(sx * r, sy * r)
			_pixel(corner, lock)
			_pixel(corner - Vector2(sx, 0.0), lock)
			_pixel(corner - Vector2(0.0, sy), lock)


## The paper-doll hero, facing where the player steers, feet at the body's bottom edge.
func _draw_hero(p: Actors.Player, at: Vector2, origin: Vector2, s: float, white: bool, tint: Color, without_arm: String = "") -> void:
	var direction := PaperDoll.direction_for(p.aim)
	var tex := _hero.texture(direction, PaperDoll.walk_frame(p.moving, _world.time), white, without_arm)
	if tex == null:
		return
	if not white:
		tex = _mud_look.coated(tex, _world.mud.coat)
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var left := floorf(at.x - w / 2.0)
	var bottom := floorf(at.y - p.radius - 1.0)
	var rect := Rect2(left, -(bottom + h), w, h)
	if PaperDoll.faces_left(p.aim):
		draw_set_transform(Vector2(origin.x + 2.0 * (left + w / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
		draw_texture_rect(tex, rect, false, tint)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	else:
		draw_texture_rect(tex, rect, false, tint)


## Bare hands. While a punch is out, the punching arm is lifted out of the body sprite and
## drawn on its own, reaching from its shoulder toward the target and back: a sleeve with a
## fist at the end, behind the body when punching up the screen.
func _draw_boxer(p: Actors.Player, origin: Vector2, s: float) -> void:
	var at := Vector2(p.x, p.y - _pant())
	var punch: Actors.Slash = _world.slashes[_world.slashes.size() - 1] if not _world.slashes.is_empty() else null
	var direction := PaperDoll.direction_for(p.aim)
	var arms: Dictionary = _hero.arms.get(direction, {})
	if punch == null or arms.is_empty():
		_draw_hero(p, at, origin, s, false, Color.WHITE)
		_draw_tired(p)
		return
	# The arm on the side the punch goes (the right hand when straight ahead).
	var arm_name := "near"
	if direction == "down":
		arm_name = "left" if punch.dir.x > 0.3 else "right"
	elif direction == "up":
		arm_name = "left" if punch.dir.x < -0.3 else "right"
	var arm: PaperDoll.Arm = arms.get(arm_name, null)
	if arm == null:
		_draw_hero(p, at, origin, s, false, Color.WHITE)
		_draw_tired(p)
		return
	var dir := Vector2(punch.dir.x, -punch.dir.y)
	var behind := dir.y < -0.5
	if behind:
		_draw_punch_arm(p, at, arm, dir, punch)
	_draw_hero(p, at, origin, s, false, Color.WHITE, arm_name)
	if not behind:
		_draw_punch_arm(p, at, arm, dir, punch)
	_draw_tired(p)


## One arm punching along [param dir] (draw space, y down), out and back over the punch.
func _draw_punch_arm(p: Actors.Player, at: Vector2, arm: PaperDoll.Arm, dir: Vector2, punch: Actors.Slash) -> void:
	var w := float(_hero.width)
	var h := float(_hero.height)
	var top_left := Vector2(floorf(at.x - w / 2.0), -(floorf(at.y - p.radius - 1.0) + h))
	var sx := float(arm.shoulder.x)
	if PaperDoll.faces_left(p.aim):
		sx = w - 1.0 - sx
	var shoulder := top_left + Vector2(sx, float(arm.shoulder.y))
	var t := clampf(punch.age / punch.duration, 0.0, 1.0)
	var out := sin(PI * minf(1.0, t * 1.4))
	var rest := shoulder + Vector2(0.0, 5.0)
	var fist := rest.lerp(shoulder + dir * 11.0, out).round()
	var steps := maxi(1, ceili(shoulder.distance_to(fist)))
	for pass_i: int in 2:
		for i: int in steps + 1:
			var pt := shoulder.lerp(fist, float(i) / steps).floor()
			if pass_i == 0:
				draw_rect(Rect2(pt - Vector2(1.0, 1.0), Vector2(4.0, 4.0)), _hero.outline)
			else:
				# A short sleeve, then the bare forearm.
				draw_rect(Rect2(pt, Vector2(2.0, 2.0)), _hero.sleeve if i * 10 < steps * 4 else _hero.skin_light)
	draw_rect(Rect2(fist - Vector2(2.0, 2.0), Vector2(5.0, 5.0)), _hero.outline)
	draw_rect(Rect2(fist - Vector2(1.0, 1.0), Vector2(3.0, 3.0)), _hero.skin_light)
	draw_rect(Rect2(fist + Vector2(-1.0, 1.0), Vector2(3.0, 1.0)), _hero.skin_shade)
	# Speed lines trailing the fist while it is fast.
	if out > 0.3 and t < 0.5:
		var side := Vector2(-dir.y, dir.x)
		for k: int in [-1, 1]:
			var a := (fist - dir * 4.0 + side * 2.5 * k).floor()
			for j: int in 3:
				draw_rect(Rect2(a - dir * j, Vector2.ONE), Color(c_white, 0.6))


## Where the sword is (grip x, y) and where it points (z, w), world space: sweeping through
## a swing or spin, thrust forward in a dash attack, raised while charging, else lowered at
## the hero's side.
func _sword_pose() -> Vector4:
	var p := _world.player
	var hand := Vector2(p.x, p.y + 4.0)
	var dir := Vector2(0.0, -1.0)
	if _world.is_dashing() and p.dash_strike:
		dir = p.dash_dir
	elif not _world.slashes.is_empty():
		var sl: Actors.Slash = _world.slashes[_world.slashes.size() - 1]
		var sweep := minf(1.0, sl.age / (sl.duration * 0.7))
		var half := deg_to_rad(sl.arc_degrees / 2.0)
		# Swings run clockwise on screen, as a right hand would.
		var a := sl.dir.angle() + half - 2.0 * half * sweep
		dir = Vector2(cos(a), sin(a))
	elif p.holding and p.charge_time > GameWorld.CHARGE_SLOW_DELAY:
		# Held out in front from the sword hand, pointing where you steer.
		var r := _hand(true)
		dir = p.aim
		# A little further out to the side, so it shows even when pointing up past the head.
		return Vector4(p.x + r.x * 1.5 + dir.x * 6.0, p.y + r.y + dir.y * 5.0, dir.x, dir.y)
	elif _weapon.magic:
		# A staff stands beside the hero and goes up as they cast; a wand points up and out.
		var r := _hand(true)
		var up := 5.0 if _world.magic.since_cast < 0.2 or _world.magic.is_wheel_up() else 0.0
		if PaperDoll.direction_for(p.aim) == "side":
			# In front of them, clear of the face.
			r.x = signf(p.aim.x) * 6.0
		return Vector4(p.x + r.x * 1.3, p.y + r.y + up, 0.0 if _weapon.two_handed else signf(r.x), 1.0)
	else:
		# At rest the sword hand holds it point outward: to that side when facing up or
		# down, forward when facing sideways.
		var r := _hand(true)
		var out := signf(r.x)
		if PaperDoll.direction_for(p.aim) == "side":
			out = -1.0 if p.aim.x < 0.0 else 1.0
		return Vector4(p.x + r.x, p.y + r.y, out, 0.0)
	return Vector4(hand.x + dir.x * 6.0, hand.y + dir.y * 5.0, dir.x, dir.y)


## Draws the weapon from its upright or diagonal sprite, turned in steps of 90 degrees so
## every art pixel stays on the pixel grid, with the grip at the pose's position.
func _draw_sword(pose_value: Vector4, origin: Vector2, s: float) -> void:
	var dir := Vector2(pose_value.z, pose_value.w)
	var k := posmod(roundi(dir.angle() / (PI / 4.0)), 8)
	var diagonal := k % 2 == 1
	var key := "weapon_diag" if diagonal else "weapon"
	var p := _world.player
	# Flashes white as each charge level is reached. A plain weapon blinks when fully charged;
	# an elemental one crackles instead (see _draw_blade_fx).
	var level := _world.charge_level()
	var full := p.holding and level >= _world.charge_levels() and level > 0
	var glint := p.holding and level > 0 and fmod(p.charge_time, _world.charge_step()) < 0.12
	if _world.skills.riposte > 0.0:
		# Now: strike back.
		glint = int(_world.time * 14.0) % 2 == 0
	if full and _weapon.element == "none":
		glint = int(_world.time * 10.0) % 2 == 0
	var source: Dictionary = _white_textures if glint else _textures
	if not source.has(key):
		return
	var tex: Texture2D = source[key]
	var grip := _weapon.diagonal_grip if diagonal else _weapon.grip
	var rot := float((1 if diagonal else 2) - k) * PI / 4.0
	var pivot := origin + Vector2(roundf(pose_value.x), -roundf(pose_value.y)) * s
	draw_set_transform(pivot, rot, Vector2(s, s))
	draw_texture_rect(tex, Rect2(-grip.x, -grip.y, tex.get_width(), tex.get_height()), false)
	draw_set_transform(origin, 0.0, Vector2(s, s))
	if full and _weapon.element != "none":
		_draw_blade_fx(Vector2(roundf(pose_value.x), roundf(pose_value.y)), dir.normalized(), _weapon.element, 14.0)


## Fully charged elemental blade: lightning crawling along it, flames licking up it, or
## frost sparkling on it. Redrawn at random every frame so it flickers.
func _draw_blade_fx(grip: Vector2, dir: Vector2, element: String, length: float) -> void:
	_fx_rng.seed = int(_world.time * 30.0)
	var perp := Vector2(-dir.y, dir.x)
	var n := int(length)
	match element:
		"electric":
			var prev := grip + dir * 2.0
			for t: int in range(4, n + 1, 2):
				var next := grip + dir * float(t) + perp * _fx_rng.randf_range(-2.5, 2.5)
				_pixel_line(prev, next, c_white if t % 4 == 0 else c_debug)
				prev = next
			for _i: int in 3:
				var spark := grip + dir * _fx_rng.randf_range(length - 2.0, length + 2.0) + perp * _fx_rng.randf_range(-4.0, 4.0)
				_pixel(spark, c_white)
		"fire":
			var flame: Array[Color] = [c_gold, c_orange, c_shadow]
			for t: int in range(2, n):
				var at := grip + dir * float(t) + perp * _fx_rng.randf_range(-1.5, 1.5)
				var height := _fx_rng.randi_range(2, 9)
				for k: int in height:
					_pixel(at + Vector2(0.0, k + 1), flame[mini(k * 3 / height, 2)])
					if k < height / 2:
						_pixel(at + Vector2(1.0, k + 1), flame[mini(k * 3 / height, 2)])
		"ice":
			for _i: int in 4:
				var at := grip + dir * _fx_rng.randf_range(3.0, length - 2.0) + perp * _fx_rng.randf_range(-2.5, 2.5)
				_sparkle(at, c_white if _fx_rng.randf() < 0.5 else c_ice)


## One art pixel at a world position (y up).
func _pixel(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(floorf(at.x), -(floorf(at.y) + 1.0), 1.0, 1.0), color)


## A plus-shaped glint.
func _sparkle(at: Vector2, color: Color) -> void:
	_pixel(at, color)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_pixel(at + d, Color(color, 0.6))


## A line of whole art pixels between two world positions.
func _pixel_line(a: Vector2, b: Vector2, color: Color) -> void:
	var steps := maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps + 1:
		_pixel(a.lerp(b, float(i) / steps), color)


## Dots around the hero's feet filling up toward the next level, one pip per level reached.
func _draw_charge_ring() -> void:
	var p := _world.player
	var level := _world.charge_level()
	var top := _world.charge_levels()
	var color := c_levels[mini(level, c_levels.size() - 1)]
	var full := level >= top
	if full and int(_world.time * 10.0) % 2 == 0:
		color = c_white
	var progress := _world.charge_progress()
	var cx := p.x
	var cy := p.y + 2.0
	var radius := 12.0
	var steps := 28
	for i: int in steps:
		var lit := full or float(i) / steps < progress
		if not lit and i % 2 == 1:
			continue
		var a := PI / 2.0 - TAU * i / steps
		var c := color if lit else Color(c_outline, 0.5)
		draw_rect(Rect2(floorf(cx + cos(a) * radius), -(floorf(cy + sin(a) * radius) + 1.0), 1.0, 1.0), c)
	for i: int in level:
		var px := floorf(p.x - (level * 3 - 1) / 2.0 + i * 3)
		draw_rect(Rect2(px, -(p.y + 24.0), 2.0, 2.0), c_levels[mini(i, c_levels.size() - 1)])


## The shield in the hero's left hand. While charging it hangs lower at the side, dimmed,
## since it doesn't block then.
func _draw_shield(origin: Vector2, s: float) -> void:
	var p := _world.player
	var hand := _hand(false)
	var lowered := _world.shield_lowered()
	# Tired, it swings well out to the side and droops, so it's clear it isn't blocking.
	# Facing sideways it hangs off the hero's back instead, never out in front.
	var tired := _world.stamina.tired
	var x := p.x + hand.x + (signf(hand.x) * 2.0 if lowered else 0.0)
	var y := p.y + hand.y - (4.0 if lowered else 0.0)
	if tired:
		var dir := PaperDoll.direction_for(p.aim)
		if dir == "down" or dir == "up":
			x = p.x + hand.x + signf(hand.x) * 5.0
		else:
			x = p.x + (8.0 if PaperDoll.faces_left(p.aim) else -8.0)
		y = p.y + hand.y - 6.0 - _pant()
	var tint := Color(0.7, 0.7, 0.8) if lowered else Color.WHITE
	_draw_sprite("shield", x, y, false, p.shield_flash > 0.0, origin, s, 1, tint)


## Where a hand is relative to the body (x, y) and whether it's in front of it (z = 1) or
## behind (z = 0), for the way the hero faces. The sword is in the right hand, the shield
## in the left: facing down the right hand is on the screen's left, facing up on its right,
## and facing sideways the near hand is in front and the far hand behind.
func _hand(right: bool) -> Vector3:
	var aim := _world.player.aim
	match PaperDoll.direction_for(aim):
		"down":
			return Vector3(-6.0, 2.0, 1.0) if right else Vector3(6.0, 1.0, 1.0)
		"up":
			return Vector3(6.0, 2.0, 0.0) if right else Vector3(-6.0, 1.0, 0.0)
	var facing := -1.0 if aim.x < 0.0 else 1.0
	# Facing right the right hand is the near one; facing left, the left hand is.
	var near := right == (facing > 0.0)
	return Vector3(facing * 1.0, 2.0, 1.0) if near else Vector3(facing * 6.0, 1.0, 0.0)


func _draw_enemy(e: Actors.Enemy, origin: Vector2, s: float) -> void:
	var crouching := e.leap_state == Actors.Enemy.LeapState.CROUCH
	var aiming := e.cling_state == Actors.Enemy.ClingState.AIM
	var windup_blink := (e.state == Actors.Enemy.State.WINDUP or crouching or aiming) and int(_world.time * 16.0) % 2 == 0
	var flash := e.flash > 0.0 or windup_blink
	var tint := Color.WHITE
	var key := "enemy:" + e.def.id
	if e.shelled():
		key = _shell_key(e.def, e.def.shell.stage(e.shell_hp))
	var rising := e.sitting() and e.risen > 0.0
	if e.sitting():
		key += "/sits%d" % e.def.sits.stage(e.risen)
	if e.def.wild != null:
		if Wildlife.is_hidden(e):
			if e.def.wild.buried:
				_draw_buried(e)
			else:
				_draw_rustle(e)
			return
		var frame := AnimalLook.frame(e, _world.time, _frames[e.def.id])
		if frame != "":
			key += "/" + frame
	# Shaking before a burst: it jitters and flashes.
	var jitter := 0.0
	if e.shaking > 0.0 and not e.held:
		jitter = 1.0 if int(_world.time * 30.0) % 2 == 0 else -1.0
		flash = flash or int(_world.time * 12.0) % 3 == 0
	if rising:
		jitter = 1.0 if int(_world.time * 24.0) % 2 == 0 else 0.0
	var status := ""
	var remaining := 0.0
	if e.element_timer > 0.0 and e.element != "fire":
		status = e.element
		remaining = e.element_timer
		match e.element:
			"electric":
				# Twitching: alternates a white flash and a yellow glow.
				flash = flash or int(_world.time * 20.0) % 3 == 0
				tint = Color(1.5, 1.5, 0.6)
			"ice":
				tint = Color(0.75, 0.95, 1.5)
	if e.bleed > 0.0 and status == "":
		# A red pulse with each heartbeat.
		tint = Color.WHITE.lerp(Color(1.3, 0.8, 0.8), absf(sin(_world.time * 6.0)))
	if e.burn > 0.0:
		status = "fire"
		remaining = e.burn
		tint = Color(1.5, 0.85, 0.6)
	# Frozen in awe while a boss dies: dimmed and still.
	if e.held:
		tint = tint * Color(0.65, 0.65, 0.8)
	# Jumpers: a shadow on the ground and a marker where they'll land; crouching sits lower.
	var lift := 0.0
	if e.airborne():
		_draw_landing_marker(e)
		lift = roundf(sin(PI * e.air_progress()) * LEAP_HEIGHT * e.def.scale)
		_draw_ground_shadow(e, 1.0 - 0.5 * sin(PI * e.air_progress()))
	elif e.hopping():
		# Jumping off the hero: up in a little arc over its shadow.
		lift = roundf(e.hop_height)
		_draw_ground_shadow(e, 1.0 - 0.04 * e.hop_height)
	elif crouching:
		lift = -1.0
	elif e.def.wild != null:
		lift = roundf(e.altitude + AnimalLook.hop(e))
	# Exploders: once dead they blink faster and faster, with the blast's reach marked.
	if e.fusing():
		var left := e.fuse / maxf(0.01, e.def.explode.fuse)
		flash = int(_world.time * lerpf(6.0, 26.0, 1.0 - left)) % 2 == 0
		tint = Color(1.8, 0.7, 0.5)
		_draw_blast_reach(e.x, e.y, e.def.explode.blast_radius, 1.0 - left)
	var shape := _enemy_shape(e, key, lift)
	# Each enemy flickers on its own beat.
	var seed_value := e.get_instance_id() % 10007
	if shape != null and e.bleed > 0.0:
		_status_fx.draw_bleed_behind(shape, e.bleed, seed_value)
	if shape != null and status != "":
		_status_fx.draw_behind(status, shape, _world.time, remaining, seed_value)
	var plate_behind := e.face.y > 0.3
	if e.def.armor != null and not e.fusing() and plate_behind:
		_draw_armor_plate(e)
	var arms := e.def.fist != null and e.in_phase(e.def.fist.phase)
	if arms:
		_arm_look.draw(self, e, _world.time, true)
	var feet := AnimalLook.feet(e.def, float((_textures[key] as Texture2D).get_height()))
	var lean := ArmLook.lean(e).round() if arms else Vector2.ZERO
	_draw_sprite(key, e.x + jitter + lean.x, e.y + lift + feet + lean.y, e.facing_left, flash, origin, s, e.def.scale, tint)
	if arms:
		_arm_look.draw(self, e, _world.time, false)
	if rising:
		_draw_falling_dust(e)
	if e.def.armor != null and not e.fusing() and not plate_behind:
		_draw_armor_plate(e)
	if shape != null and status != "":
		_status_fx.draw_front(status, shape, _world.time, remaining, seed_value)
	if shape != null and e.bleed > 0.0:
		_status_fx.draw_bleed_front(shape, _world.time, e.bleed, seed_value)
	var mark := Wildlife.mark(_world, e)
	if mark != Wildlife.Mark.NONE and shape != null:
		_draw_mark(Vector2((shape.x0 + shape.x1) / 2.0, shape.y1 + 3.0), mark == Wildlife.Mark.DANGER)


## Dust and pebbles that lay on it trickle off a statue that gets up.
func _draw_falling_dust(e: Actors.Enemy) -> void:
	for i: int in 16:
		var k := fmod(e.risen * 3.0 + i * 0.37, 1.0)
		var at := Vector2(e.x + float((i * 23) % 50) - 25.0, -e.y - 8.0 + (i % 5) * 3.0 + k * k * 26.0).floor()
		var big := 2.0 if i % 4 == 0 else 1.0
		draw_rect(Rect2(at, Vector2(big, big)), Color(DUST[i % DUST.size()], (1.0 - k) * minf(1.0, (1.0 - e.risen) * 4.0)))


## Where an enemy's sprite lands (the same rounding as [method _draw_sprite]), for effects.
func _enemy_shape(e: Actors.Enemy, key: String, lift: float = 0.0) -> StatusFx.Shape:
	if not _outlines.has(key):
		return null
	var o: PixelAssets.Outline = _outlines[key]
	var w := float(o.width * e.def.scale)
	var h := float(o.height * e.def.scale)
	lift += AnimalLook.feet(e.def, h)
	return StatusFx.Shape.new(o, floorf(e.x - w / 2.0), floorf(e.y + lift - h / 2.0), e.def.scale, e.facing_left)


## An animal hiding in tall grass: now and then the blades stir.
## One in the sand: a small heap that stirs now and then, and the animal coming up out of it.
func _draw_buried(e: Actors.Enemy) -> void:
	var at := Vector2(floorf(e.x), -floorf(e.y) + 5.0)
	var dark := Color(0.35, 0.24, 0.12, 0.5)
	var light := Color.html("#e8cf95")
	var up := clampf(1.0 - e.emerge / Wildlife.EMERGE, 0.0, 1.0) if e.emerge != INF else 0.0
	var tex: Texture2D = _textures.get("enemy:" + e.def.id, null)
	if up > 0.0 and tex != null:
		var size := tex.get_size()
		var out := roundf(size.y * up)
		draw_texture_rect_region(tex, Rect2(at + Vector2(-size.x / 2.0, -out), Vector2(size.x, out)), Rect2(0.0, 0.0, size.x, out))
	var t := fmod(_world.time + e.uid * 1.7, 2.6)
	var stir := up > 0.0 or t < 0.35
	var wide := 6.0 + 3.0 * up + (1.0 if stir and int(_world.time * 14.0) % 2 == 0 else 0.0)
	draw_rect(Rect2(at + Vector2(-wide, 0.0), Vector2(wide * 2.0, 1.0)), dark)
	draw_rect(Rect2(at + Vector2(1.0 - wide, -1.0), Vector2(wide * 2.0 - 2.0, 1.0)), light)
	draw_rect(Rect2(at + Vector2(3.0 - wide, -2.0), Vector2(wide * 2.0 - 7.0, 1.0)), light)
	if up <= 0.0:
		return
	# Sand flying off it.
	for k: int in 8:
		var way := (k - 3.5) / 3.5
		var rise := sin(PI * minf(1.0, up * 1.3)) * (12.0 - 5.0 * absf(way))
		draw_rect(Rect2((at + Vector2(way * (5.0 + 9.0 * up), -rise)).round(), Vector2(1.0 + k % 2, 1.0)), light if k % 3 != 0 else dark)


func _draw_rustle(e: Actors.Enemy) -> void:
	var t := fmod(_world.time + e.uid * 1.7, 3.2)
	var cell := Vector2i(floori(e.x / GridPhysics.TILE), floori(e.y / GridPhysics.TILE))
	var colors: Array = _ground_colors.get(_world.map.ground[cell.y * _world.map.width + cell.x] if _world.map.ground_at(cell.x, cell.y) != null else -1, [])
	if t > 0.7 or colors.size() < 3:
		return
	var sway := 1.0 if int(t * 12.0) % 2 == 0 else -1.0
	for k: int in 5:
		var x := floorf(e.x) - 4.0 + 2.0 * k
		var top := floorf(e.y) + 1.0 + float(k * 3 % 4)
		draw_rect(Rect2(x, -top, 1.0, 5.0), colors[1])
		draw_rect(Rect2(x + sway, -(top + 2.0), 1.0, 2.0), colors[colors.size() - 1])


## A "!" over an animal: yellow warns the hero off, red ([param danger]) means it is about to attack
## and is a bit bigger. [param at] is its foot.
func _draw_mark(at: Vector2, danger: bool) -> void:
	var x := floorf(at.x)
	var y := floorf(at.y) + (1.0 if int(_world.time * (12.0 if danger else 6.0)) % 2 == 0 else 0.0)
	var color := c_mark_red if danger else c_mark_yellow
	var wide := 3.0 if danger else 2.0
	var tall := 6.0 if danger else 4.0
	draw_rect(Rect2(x - 1.0, -(y + tall + 4.0), wide + 2.0, tall + 5.0), c_outline)
	draw_rect(Rect2(x, -(y + tall + 3.0), wide, tall), color)
	draw_rect(Rect2(x, -(y + 2.0), wide, 2.0), color)


## Claws and hooves: three streaks side by side along the arc they swept.
func _draw_claws() -> void:
	for c: Actors.Slash in _world.claws:
		var t := c.age / c.duration
		var half := deg_to_rad(c.arc_degrees / 2.0)
		var steps := maxi(4, int(c.arc_degrees / 6.0))
		for i: int in steps + 1:
			var f := float(i) / steps
			if f > t * 1.6 or f < t * 1.6 - 0.8:
				continue
			var way := Vector2.from_angle(c.dir.angle() + half - 2.0 * half * f)
			for r: float in [0.72, 0.86, 1.0]:
				_pixel(Vector2(c.x, c.y) + way * c.attack_range * r, Color(c_white, 1.0 - t * 0.6))
				_pixel(Vector2(c.x, c.y) + way * (c.attack_range * r - 1.0), Color(c_orange, 0.7 - t * 0.5))


## The armored front: a steel plate on the side the enemy faces, sparking after a block.
func _draw_armor_plate(e: Actors.Enemy) -> void:
	var base := e.face.angle()
	var half := deg_to_rad(minf(e.def.armor.arc_degrees, 120.0) / 2.0)
	var r := e.radius + 2.0
	var steps := maxi(6, int(r * half * 2.0))
	var guard := e.guard_flash > 0.0
	for i: int in steps:
		var a := base - half + 2.0 * half * i / (steps - 1)
		var dir := Vector2(cos(a), sin(a))
		_pixel(Vector2(e.x, e.y) + dir * (r + 1.0), c_white if guard else c_outline)
		_pixel(Vector2(e.x, e.y) + dir * r, c_white if guard else (c_ice if i % 3 == 0 else c_muted))
	if guard:
		_fx_rng.seed = int(_world.time * 40.0) + int(e.x)
		for _k: int in 4:
			var a := base + _fx_rng.randf_range(-half, half)
			_sparkle(Vector2(e.x, e.y) + Vector2(cos(a), sin(a)) * (r + _fx_rng.randf_range(2.0, 5.0)), c_gold)


func _draw_ground_shadow(e: Actors.Enemy, size: float) -> void:
	var w := roundf(e.radius * 2.0 * size)
	var foot := e.y - e.radius
	draw_rect(Rect2(floorf(e.x - w / 2.0), -(floorf(foot) + 1.0), w, 2.0), Color(c_outline, 0.55))
	draw_rect(Rect2(floorf(e.x - w / 2.0) + 1.0, -(floorf(foot) + 2.0), maxf(1.0, w - 2.0), 1.0), Color(c_outline, 0.4))


## Where a jumper will come down: a red ring that tightens as it falls.
func _draw_landing_marker(e: Actors.Enemy) -> void:
	var t := e.air_progress()
	var r := (e.radius + e.def.leap.land_radius) * (1.6 - 0.6 * t)
	var steps := maxi(12, int(r * 2.0))
	for i: int in steps:
		var a := TAU * i / steps
		var at := e.leap_to + Vector2(cos(a), sin(a)) * r
		_pixel(at, Color(c_shadow, 0.6 + 0.4 * t))
		if i % 4 == 0:
			_pixel(at + Vector2(cos(a), sin(a)), Color(c_orange, 0.4 + 0.6 * t))


## A dotted ring showing how far a blast will reach, getting brighter as the fuse burns.
func _draw_blast_reach(x: float, y: float, r: float, heat: float) -> void:
	var steps := maxi(16, int(r * 4.0))
	for i: int in steps:
		# Dashes that crawl around the ring.
		if (i + int(_world.time * 20.0)) % 6 >= 3:
			continue
		var a := TAU * i / steps
		_pixel(Vector2(x + cos(a) * r, y + sin(a) * r), Color(c_orange, 0.5 + 0.5 * heat))


## Dying enemies: a white flash that stretches up, then squashes flat and fades while
## droplets of its body color pop out and fall.
func _draw_deaths(origin: Vector2, s: float) -> void:
	for d: Actors.Death in _world.deaths:
		var key := "enemy:" + d.def.id
		if not _textures.has(key):
			continue
		var t := d.age / Actors.Death.DURATION
		var tex: Texture2D = _white_textures[key] if t < 0.3 else _textures[key]
		var w := float(tex.get_width() * d.def.scale)
		var h := float(tex.get_height() * d.def.scale)
		var foot := floorf(d.y - h / 2.0 + AnimalLook.feet(d.def, h))
		# Stretch up first, then flatten into a puddle.
		var sy := lerpf(1.25, 0.25, clampf((t - 0.1) / 0.5, 0.0, 1.0)) if t > 0.1 else lerpf(1.0, 1.25, t / 0.1)
		var sx := 1.0 + maxf(0.0, 0.6 * (t - 0.1))
		var dw := roundf(w * sx)
		var dh := maxf(1.0, roundf(h * sy))
		var rect := Rect2(floorf(d.x - dw / 2.0), -(foot + dh), dw, dh)
		var fade := 1.0 - clampf((t - 0.5) / 0.5, 0.0, 1.0)
		var tint := Color(1, 1, 1, fade)
		if d.facing_left:
			draw_set_transform(Vector2(origin.x + 2.0 * (rect.position.x + dw / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
			draw_texture_rect(tex, rect, false, tint)
			draw_set_transform(origin, 0.0, Vector2(s, s))
		else:
			draw_texture_rect(tex, rect, false, tint)
		var color := _body_color(key)
		_fx_rng.seed = d.get_instance_id()
		var drops := 6 + 2 * d.def.scale
		for i: int in drops:
			var a := TAU * (i + _fx_rng.randf_range(-0.3, 0.3)) / drops
			var speed := _fx_rng.randf_range(14.0, 26.0) * d.def.scale
			var up := _fx_rng.randf_range(10.0, 22.0)
			var sec := d.age
			var at := Vector2(d.x + cos(a) * speed * sec, foot + sin(a) * speed * sec * 0.5 + maxf(0.0, up * sec - 60.0 * sec * sec))
			_pixel(at + Vector2(0, 1), Color(c_outline, fade))
			_pixel(at, Color(color, fade))


## Dead bosses' remains on the floor.
func _draw_corpses(origin: Vector2, s: float) -> void:
	for c: Actors.Corpse in _world.corpses:
		var body: Texture2D = _textures.get("enemy:" + c.def.id)
		var rest: Texture2D = _textures.get("corpse:" + c.def.id)
		# On the ground it stood on.
		var lower := (rest.get_height() - body.get_height()) * c.def.scale / 2.0 if body != null and rest != null else 0.0
		_draw_sprite("corpse:" + c.def.id, c.x, c.y + lower, c.facing_left, false, origin, s, c.def.scale)


## A dying boss: it jitters and flashes as explosions ripple across it, then melts down into its corpse ([MeltLook]) or
## falls to pieces ([CrumbleLook]).
func _draw_boss_fall(origin: Vector2, s: float) -> void:
	var bf := _world.boss_fall
	if bf == null:
		return
	var key := "enemy:" + bf.def.id
	if not _textures.has(key):
		return
	var t := bf.progress()
	var m := bf.melt()
	var corpse_key := "corpse:" + bf.def.id
	if bf.def.crumbles and _textures.has(corpse_key):
		if _crumble == null or _crumble_of != bf:
			_crumble = _make_crumble(bf)
			_crumble_of = bf
		var shiver := (1.0 if int(_world.time * 30.0) % 2 == 0 else -1.0) if m <= 0.0 else 0.0
		_crumble.draw(self, Vector2(floorf(bf.x) + shiver, -floorf(bf.y)), m, bf.flash > 0.0)
		return
	if _melt == null or _melt_of != bf.def.id:
		_melt = MeltLook.new((_textures[key] as Texture2D).get_image(), (_textures.get(corpse_key, _textures[key]) as Texture2D).get_image())
		_melt_of = bf.def.id
	# On the ground it stood on, like its corpse.
	var body: Texture2D = _textures[key]
	var foot := floorf(bf.y - body.get_height() * bf.def.scale / 2.0)
	var tex: Texture2D = _white_textures[key] if bf.flash > 0.0 and m <= 0.0 else _melt.texture(m)
	var wide := float(tex.get_width() * bf.def.scale)
	var high := float(tex.get_height() * bf.def.scale)
	var jitter := (1.0 if int(_world.time * 30.0) % 2 == 0 else -1.0) if t < Actors.BossFall.POPS_UNTIL and m <= 0.0 else 0.0
	var rect := Rect2(floorf(bf.x + jitter - wide / 2.0), -(foot + high), wide, high)
	if bf.facing_left:
		draw_set_transform(Vector2(origin.x + 2.0 * (rect.position.x + wide / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
	draw_texture_rect(tex, rect, false)
	draw_set_transform(origin, 0.0, Vector2(s, s))


## The boss as it stood, arms and all, ready to fall to pieces.
func _make_crumble(bf: Actors.BossFall) -> CrumbleLook:
	var body := (_textures["enemy:" + bf.def.id] as Texture2D).get_image()
	var rubble := (_textures["corpse:" + bf.def.id] as Texture2D).get_image()
	if bf.facing_left:
		body.flip_x()
		rubble.flip_x()
	var tall := float(body.get_height())
	var room := 48
	var all := Image.create_empty(body.get_width() + room * 2, body.get_height() + room * 2, false, Image.FORMAT_RGBA8)
	var middle := Vector2(all.get_size()) / 2.0
	body.convert(Image.FORMAT_RGBA8)
	rubble.convert(Image.FORMAT_RGBA8)
	var arms := bf.def.fist != null
	if arms:
		_arm_look.paint(all, middle, bf.body, _world.time, true)
	var lean := ArmLook.lean(bf.body).round()
	all.blend_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), Vector2i(room, room) + Vector2i(int(lean.x), -int(lean.y)))
	if arms:
		_arm_look.paint(all, middle, bf.body, _world.time, false)
	var used := all.get_used_rect()
	return CrumbleLook.new(all.get_region(used), middle - Vector2(used.position), rubble, tall)


## The most common bright color of a sprite (its body), cached per key.
func _body_color(key: String) -> Color:
	if _body_colors.has(key):
		return _body_colors[key]
	var tex: Texture2D = _textures[key]
	var img := tex.get_image()
	var counts: Dictionary = {}
	var best := c_white
	var best_n := 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5 or c.get_luminance() < 0.2:
				continue
			var n: int = int(counts.get(c, 0)) + 1
			counts[c] = n
			if n > best_n:
				best_n = n
				best = c
	_body_colors[key] = best
	return best


## Bursting enemies: a hot flash that shrinks inside a ring of flames.
func _draw_blasts() -> void:
	for b: Actors.Blast in _world.blasts:
		var t := b.age / Actors.Blast.DURATION
		var fade := 1.0 - t
		var r := b.radius * (0.6 + 0.4 * t)
		draw_circle(Vector2(b.x, -b.y), r * (1.0 - t) * 0.9, Color(c_orange, fade))
		draw_circle(Vector2(b.x, -b.y), r * (1.0 - t) * 0.6, Color(c_gold, fade))
		draw_circle(Vector2(b.x, -b.y), r * (1.0 - t) * 0.3, Color(c_white, fade))
		_fx_rng.seed = int(_world.time * 30.0) + int(b.x)
		_draw_fire_wave(b.x, b.y, r, fade)



func _draw_sprite(key: String, x: float, y: float, flip_x: bool, flash: bool, origin: Vector2, s: float, sprite_scale: int, tint: Color = Color.WHITE) -> void:
	var source: Dictionary = _white_textures if flash else _textures
	if not source.has(key):
		return
	var tex: Texture2D = source[key]
	var w := float(tex.get_width() * sprite_scale)
	var h := float(tex.get_height() * sprite_scale)
	var left := floorf(x - w / 2.0)
	var bottom := floorf(y - h / 2.0)
	var rect := Rect2(left, -(bottom + h), w, h)
	if flip_x:
		# Mirror around the sprite's center line.
		draw_set_transform(Vector2(origin.x + 2.0 * (left + w / 2.0) * s, origin.y), 0.0, Vector2(-s, s))
		draw_texture_rect(tex, rect, false, tint)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	else:
		draw_texture_rect(tex, rect, false, tint)


## The swing: chunky pixels along the arc the sword has swept so far, fading out.
func _draw_slashes() -> void:
	_draw_pins()
	# Bare hands: the punch is the arm itself (see _draw_punch_arm).
	if _weapon.unarmed:
		return
	for sl: Actors.Slash in _world.slashes:
		var t := sl.age / sl.duration
		var alpha := 1.0 - maxf(0.0, (t - 0.5) / 0.5)
		var color := Color(c_gold if sl.strong else Color.WHITE, alpha)
		var sweep := minf(1.0, sl.age / (sl.duration * 0.7))
		var base := sl.dir.angle()
		var half := deg_to_rad(sl.arc_degrees / 2.0)
		var steps := maxi(3, int(sl.arc_degrees / 8.0))
		for i: int in steps + 1:
			var f := float(i) / steps
			if f > sweep:
				break
			var a := base + half - 2.0 * half * f
			for rr: float in RADII:
				var r := sl.attack_range * rr
				var px := floorf(sl.x + cos(a) * r)
				var py := floorf(sl.y + sin(a) * r)
				draw_rect(Rect2(px, -(py + 1.0), 1.0, 1.0) if not sl.strong else Rect2(px, -(py + 1.0), 2.0, 2.0), color)


## Enemies nailed to the ground: an arrow stands in the ground through them.
func _draw_pins() -> void:
	for e: Actors.Enemy in _world.enemies:
		if e.pinned > 0.0 and _visible_at(e.x, e.y):
			_draw_arrow_sprite(Vector2(e.x, e.y + 6.0), Vector2.DOWN, _world_origin, float(_scale))
			for side: float in [-1.0, 1.0]:
				_pixel(Vector2(e.x + side * 3.0, e.y - e.radius), c_white)
				_pixel(Vector2(e.x + side * 5.0, e.y - e.radius + 1.0), c_white)


## Shockwaves: a bright ring and a fainter one behind it, fading as they reach full size.
func _draw_waves() -> void:
	for w: Actors.Wave in _world.waves:
		var t := w.age / Actors.Wave.DURATION
		var r := w.radius()
		var fade := 1.0 - t
		_fx_rng.seed = int(_world.time * 30.0) + int(w.x)
		match w.element:
			"electric":
				_draw_electric_wave(w.x, w.y, r, fade)
			"fire":
				_draw_fire_wave(w.x, w.y, r, fade)
			"ice":
				_draw_ice_wave(w.x, w.y, r, fade)
			Magic.WIND:
				_magic_look.draw_wind(self, w, r, fade)
			Magic.PULL:
				_magic_look.draw_vortex(self, w, fade)
			_:
				_draw_plain_wave(w.x, w.y, r, fade)


func _draw_plain_wave(x: float, y: float, r: float, fade: float) -> void:
	var steps := maxi(16, int(r * 0.8))
	for ring: int in 2:
		var rr := r - ring * 3.0
		if rr <= 1.0:
			continue
		var color := Color(c_debug if ring == 0 else c_white, fade * (1.0 if ring == 0 else 0.5))
		var size := 2.0 if ring == 0 else 1.0
		for i: int in steps:
			var a := TAU * i / steps
			draw_rect(Rect2(floorf(x + cos(a) * rr), -(floorf(y + sin(a) * rr) + size), size, size), color)


## A jagged ring of lightning with bolts forking out from the hero.
func _draw_electric_wave(x: float, y: float, r: float, fade: float) -> void:
	var center := Vector2(x, y)
	var steps := maxi(12, int(r * 0.5))
	var prev := center + Vector2(r, 0.0)
	for i: int in range(1, steps + 1):
		var a := TAU * i / steps
		var next := center + Vector2(cos(a), sin(a)) * (r + _fx_rng.randf_range(-3.0, 3.0))
		_pixel_line(prev, next, Color(c_debug if i % 3 != 0 else c_white, fade))
		prev = next
	for b: int in 5:
		var a := _fx_rng.randf() * TAU
		var out := Vector2(cos(a), sin(a))
		var p := center + out * r * 0.3
		for _k: int in 4:
			var q := p + out * r * 0.17 + Vector2(-out.y, out.x) * _fx_rng.randf_range(-4.0, 4.0)
			_pixel_line(p, q, Color(c_white, fade * 0.8))
			p = q


## A ring of big flickering flames, licking upward, with embers above.
func _draw_fire_wave(x: float, y: float, r: float, fade: float) -> void:
	var steps := maxi(28, int(r * 1.4))
	# Stays bright longer than the plain ring before it fades.
	fade = sqrt(maxf(0.0, fade))
	var colors: Array[Color] = [c_white, c_gold, c_gold, c_orange, c_orange, c_orange, c_shadow, c_shadow, c_shadow_dim]
	for i: int in steps:
		var a := TAU * i / steps
		var base := Vector2(floorf(x + cos(a) * r), floorf(y + sin(a) * r))
		var height := _fx_rng.randi_range(6, 15)
		for k: int in height:
			# Three pixels wide at the root, narrowing to a tip, hottest at the bottom.
			var c := Color(colors[mini(k * colors.size() / height, colors.size() - 1)], fade)
			var sway := roundf(sin(k * 0.6 + _world.time * 12.0 + i) * k / 6.0)
			_pixel(base + Vector2(sway, k), c)
			if k < height - 2:
				_pixel(base + Vector2(sway + 1.0, k), c)
			if k < height / 2:
				_pixel(base + Vector2(sway - 1.0, k), Color(c, fade * 0.7))
		if i % 3 == 0:
			_pixel(base + Vector2(_fx_rng.randf_range(-2.0, 2.0), height + _fx_rng.randi_range(2, 6)), Color(c_gold, fade * 0.8))
	for i: int in steps / 2:
		var a := TAU * i / (steps / 2)
		_pixel(Vector2(x + cos(a) * (r - 4.0), y + sin(a) * (r - 4.0)), Color(c_shadow_dim, fade * 0.7))


## A ring of frost crystals with a pale trail behind it.
func _draw_ice_wave(x: float, y: float, r: float, fade: float) -> void:
	var steps := maxi(10, int(r * 0.35))
	for i: int in steps:
		var a := TAU * i / steps
		_sparkle(Vector2(x + cos(a) * r, y + sin(a) * r), Color(c_white if i % 2 == 0 else c_ice, fade))
	var trail := maxi(16, int(r * 0.7))
	for i: int in trail:
		var a := TAU * i / trail + 0.1
		_pixel(Vector2(x + cos(a) * (r - 3.0), y + sin(a) * (r - 3.0)), Color(c_ice, fade * 0.5))


## Shows the math: steering line, dead zone, attack reach, shield arc, enemy sizes.
func _draw_debug_overlay() -> void:
	var p := _world.player
	var t := tuning()
	var pos := Vector2(p.x, -p.y)
	if _world.has_move_target:
		draw_line(pos, Vector2(_world.move_target.x, -_world.move_target.y), c_debug, -1.0)
	draw_arc(pos, t.dead_zone, 0.0, TAU, 24, c_debug, -1.0)
	draw_arc(pos, t.attack_range, 0.0, TAU, 24, c_shadow, -1.0)
	if _world.has_shield():
		var base := p.aim.angle()
		var half := deg_to_rad(_world.shield_arc() / 2.0)
		for edge: float in [base - half, base + half]:
			draw_line(pos, Vector2(p.x + cos(edge) * 14.0, -(p.y + sin(edge) * 14.0)), c_gold, -1.0)
	for e: Actors.Enemy in _world.enemies:
		if not _visible_at(e.x, e.y):
			continue
		draw_arc(Vector2(e.x, -e.y), e.radius, 0.0, TAU, 16, c_muted, -1.0)


## How far a new world has come: about half of the time goes into its plan, the rest into the land
## around the start.
func _draw_progress(middle: Vector2, u: float) -> void:
	var share := _progress.share * 0.5
	if _world.land != null:
		share += 0.5 * minf(1.0, float(_world.land.store.made) / FIRST_CHUNKS)
	var bar := Rect2((middle - Vector2(60.0, 0.0) * u).round(), Vector2(120.0, 7.0) * u)
	_hud.draw_rect(bar, c_gold)
	_hud.draw_rect(bar.grow(-u), Color.BLACK)
	_hud.draw_rect(Rect2(bar.position + Vector2.ONE * 2.0 * u, Vector2(floorf(116.0 * clampf(share, 0.0, 1.0)), 3.0) * u), c_gold)


func _draw_ui() -> void:
	var u := _unit()
	if not _starting and _world.waypoints.step == Waypoints.Step.ARRIVING and _world.land.loading:
		_waypoint_look.draw_veil(_hud, _font, _size, u, 1.0, _world)
		return
	if _starting or (_world.land != null and _world.land.loading):
		# The opening fades in from black.
		_hud.draw_rect(Rect2(Vector2.ZERO, _size), Color.BLACK if _starting else c_outline)
		var text := "FINDING THE WAY..." if not _starting else "RETURNING TO FAETHORNE..." if _progress == null else "GENERATING FAETHORNE..."
		PixelText.draw(_hud, _font, text, (_size / 2.0 - Vector2(PixelText.width(_font, text) * u / 2.0, 0.0)).round(), u, c_gold)
		if _starting and _progress != null:
			_draw_progress(_size / 2.0 + Vector2(0.0, 16.0 * u), u)
		return
	var bpos := Vector2(_layout.button_x, _layout.button_y)
	var r := float(_layout.button_radius)
	var fill := c_shadow
	if _button_index >= 0:
		fill = c_gold
	elif _world.player.cooldown > 0.0 or _world.swim.active:
		fill = c_shadow_dim
	var spos := Vector2(_layout.swap_x, _layout.swap_y)
	var sr := float(_layout.swap_radius)
	var swap_fill := c_shadow_dim if _world.player.cooldown > 0.0 else c_muted
	if _swap_anim < SWAP_ANIM_TIME:
		_draw_swap_anim(bpos, r, fill, spos, sr, swap_fill, u)
		_draw_food_button(u)
		if replay == null:
			_draw_joystick(u)
		_draw_vitals(u)
		_draw_boss_bar(u)
		return
	if _weapon.magic and _world.magic.is_wheel_up():
		# Nothing else near the thumb while the wheel is open.
		var picked := _flick.pick(_flick_at) if _flick != null else -1
		_magic_look.draw_wheel(_hud, _world, bpos, r, _inward(), picked, u, Rect2(_safe), _font, spell_icon)
		_draw_face(bpos, r * MagicLook.button_size(_world.magic), fill if picked < 0 else c_shadow_dim, _textures.get("atk_icon", null), 1.3, 1.0, u)
		_draw_vitals(u)
		_draw_boss_bar(u)
		if replay == null:
			_draw_joystick(u)
		return
	var p_hold := _world.player
	if p_hold.holding and p_hold.charge_time > GameWorld.CHARGE_SLOW_DELAY:
		var level := _world.charge_level()
		var total := float(maxi(1, _world.charge_levels()))
		var frac := minf(1.0, (level + _world.charge_progress()) / total)
		if level >= _world.charge_levels():
			frac = 1.0
		var ring_color := c_levels[mini(level, c_levels.size() - 1)]
		_hud.draw_arc(bpos, r + u * 2.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, ring_color, u * 2.0)
	_draw_bark(maxf(2.0, u - 1.0))
	TownView.draw_sign(_hud, _world, _font, _world_origin, float(_scale), maxf(2.0, u - 1.0), _safe)
	# The weapon in use, or "ATK" if it has no icon; beside a neighbor, a sign or a chest a picture of what it does there.
	var near := _world.mission.near(_world)
	if near != "":
		if near == "child" and _world.mission.child.step == MissionChild.Step.WAITING:
			# The first thing to do with it that isn't a fight: rings go out from the button.
			var wave := fmod(Time.get_ticks_msec() / 900.0, 1.0)
			_hud.draw_arc(bpos, r + u * (1.0 + 11.0 * wave), 0.0, TAU, 48, Color(c_gold, 1.0 - wave), u * 2.0)
		_draw_face(bpos, r, c_gold, _textures.get("do:" + ("person" if near in ["child", "folk", "hunter", "carter"] else near), null), 1.3, 1.0, u)
	elif _world.waypoints.near(_world) != null:
		_draw_face(bpos, r, c_gold, _textures.get("do:waypoint", null), 1.3, 1.0, u)
	elif _weapon.magic:
		# What a tap casts, and how long until it can.
		var next := _world.magic.on_tap(_weapon)
		var shake := Vector2(sin(_world.magic.refused * 60.0) * u * 1.5, 0.0) if _world.magic.refused > 0.0 else Vector2.ZERO
		var ready := _world.magic.is_ready(next, tuning())
		var look := spell_icon(next) if ready else _magic_look.grey(spell_icon(next))
		_draw_face(bpos + shake, r, MagicLook.GREY_LIT if not ready else c_gold if _button_index >= 0 else c_shadow, look, 1.25, 1.0, u)
		MagicLook.draw_recharge(_hud, bpos + shake, r - u * 2.0, _world.magic.recharge(next, tuning()))
	else:
		_draw_face(bpos, r, fill, _textures.get("atk_icon", null), 1.3, 1.0, u)
	_draw_swap_button(u)
	_draw_food_button(u)
	_draw_vitals(u)
	_draw_boss_bar(u)
	if replay != null:
		_draw_bot_thumb(u)
	else:
		_draw_joystick(u)
		if tuning().show_debug_overlay:
			_draw_steering_guide()
	if _world.waypoints.veil() > 0.0:
		_waypoint_look.draw_veil(_hud, _font, _size, u, _world.waypoints.veil(), _world)


## The joystick: a faint ring in its corner while nobody steers, around the spot where the thumb came down while
## somebody does. The knob follows the thumb and stops at the rim, where the hero runs at full speed.
func _draw_joystick(u: float) -> void:
	var t := tuning()
	var mode := Steering.mode_of(t.steering_mode)
	if not t.show_joystick or mode == Steering.POINT:
		return
	var home := Vector2(_layout.home_x, _layout.home_y)
	var held := _move_index >= 0
	var reach := (t.trackpad_size if mode == Steering.TRACKPAD else t.drag_size) * minf(_size.x, _size.y)
	var step := minf(1.0, get_process_delta_time() * 10.0)
	if held:
		_stick_at = home if mode == Steering.TRACKPAD else _anchor
	else:
		_stick_at = home if _stick_at == Vector2.INF else _stick_at.lerp(home, step)
	_stick_seen = lerpf(_stick_seen, 1.0 if held else 0.0, step)
	var knob := Steering.knob(_move_pos, _stick_at, reach) if held else _stick_at
	var knob_r := reach * 0.5
	var rim := reach + knob_r * 0.6
	_hud.draw_circle(_stick_at, rim, Color(c_outline, lerpf(0.28, 0.34, _stick_seen)))
	_hud.draw_arc(_stick_at, rim, 0.0, TAU, 48, Color(c_white, lerpf(0.5, 0.65, _stick_seen)), u)
	# Little arrows on the rim: it goes every way.
	for d: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var tip := _stick_at + d * (rim - u * 2.0)
		var side := d.orthogonal() * u * 2.5
		_hud.draw_colored_polygon(PackedVector2Array([tip, tip - d * u * 3.0 + side, tip - d * u * 3.0 - side]), Color(c_white, lerpf(0.55, 0.7, _stick_seen)))
	_hud.draw_circle(knob, knob_r, Color(c_white, lerpf(0.42, 0.6, _stick_seen)))


## A watched run: the bot's steering thumb, and how far it can go.
func _draw_bot_thumb(u: float) -> void:
	var reach := tuning().drag_size * minf(_size.x, _size.y)
	var center := Vector2(_layout.home_x, _layout.home_y)
	_hud.draw_circle(center, reach, Color(c_outline, 0.35))
	_hud.draw_arc(center, reach, 0.0, TAU, 48, Color(c_white, 0.6), u)
	if _move_index >= 0:
		_hud.draw_circle(_move_pos, reach * 0.45, Color(c_gold, 0.85))


## Debug only: shows the trackpad or drag circle so you can learn where full speed is.
func _draw_steering_guide() -> void:
	var t := tuning()
	var mode := Steering.mode_of(t.steering_mode)
	if mode == Steering.POINT:
		return
	var short_side := minf(_size.x, _size.y)
	var center: Vector2
	var radius: float
	if mode == Steering.TRACKPAD:
		center = Vector2(_layout.home_x, _layout.home_y)
		radius = t.trackpad_size * short_side
	else:
		if _move_index < 0:
			return
		center = _anchor
		radius = t.drag_size * short_side
	_hud.draw_arc(center, radius, 0.0, TAU, 48, c_debug, 2.0)
	_hud.draw_circle(center, 4.0, c_debug)
	if _move_index >= 0:
		_hud.draw_line(center, _move_pos, c_debug, 2.0)


# ------------------------------------------------------------------ CI smoke test

## Steers in circles and cycles through every attack (tap, charge to each level, dash
## attack, dash), opens the tuning panel and regenerates the map, so every code path runs in
## CI. Prints SMOKE OK when done.
func _drive_smoke(dt: float) -> void:
	_smoke_time += dt
	_smoke_frames += 1
	if pose != "":
		_drive_pose()
		return
	if smoke_on_beach:
		_drive_beach()
		return
	_move_index = 0
	_anchor = Vector2(_size.x * 0.3, _size.y * 0.7)
	_move_pos = _anchor + Vector2(cos(_smoke_time), sin(_smoke_time)) * 80.0
	match _smoke_frames % 120:
		0:
			_press_attack()
		10:
			_world.release_attack()
		20:
			_press_attack()
		90:
			_world.release_attack()
		100:
			_dash(_world.player.aim, true)
		115:
			_dash(_world.player.aim, false)
	if _smoke_frames == 200:
		_toggle_panel()
	if _smoke_frames == 210:
		_toggle_panel()
	if _smoke_frames == 220:
		_log.toggle()
	if _smoke_frames == 230:
		_log.toggle()
		_move_index = 0
	if _smoke_frames == 250:
		_toggle_gear()
		_equipment.cycle_weapon(1)
		_equipment.adjust_weapon("element", 1)
		_equipment.cycle_shield(1)
		_equipment.adjust_shield("arc_degrees", 1)
		apply_equipment(true)
		_gear.rebuild()
	if _smoke_frames == 260:
		_toggle_gear()
		_move_index = 0
	if _smoke_frames == 270:
		open_map()
	if _smoke_frames == 275:
		_map.pan(Vector2(200, -300))
	if _smoke_frames == 280:
		close_map()
		_move_index = 0
	# Down the stairs, a look at the map from there, and back up on the new map.
	if _smoke_frames == 285:
		go_to_stairs()
	if _smoke_frames == 288 and not _world.map.stairs.is_empty():
		var below := _world.map.stairs[0].inside(true).get_center()
		_world.player.x = below.x
		_world.player.y = below.y
	if _smoke_frames == 292:
		open_map()
		_map.show_level(MapView.SURFACE)
	if _smoke_frames == 295:
		close_map()
		_move_index = 0
	if _smoke_frames == 300:
		new_map()
	# Every enemy type from the TUNE spawner, with one exploder set off.
	if _smoke_frames == 320:
		for def: EnemyDef in _defs:
			spawn_enemy(def.id)
		for e: Actors.Enemy in _world.enemies:
			if e.def.explode != null:
				e.hp = 0
				break
	# A boss's death ceremony (it was spawned just above).
	if _smoke_frames == 330:
		for e: Actors.Enemy in _world.enemies:
			if e.def.boss:
				e.shell_hp = 0
				e.hp = 0
	# Bow with each kind of arrow, swipe-aimed, then the longsword.
	if _smoke_frames == 360:
		_equipment.take("bow")
		_equipment.cycle_arrows(1)
		_equipment.adjust_arrows("pierce", 1)
		apply_equipment(true)
	if _smoke_frames == 370:
		_world.aim_shot(Vector2.LEFT)
	# Weapon set swaps both ways, an empty quiver, and a big drop popping out and collected.
	if _smoke_frames == 400:
		swap_sets()
		swap_sets()
		_world.arrows_left = 0
		_world.press_attack()
		_world.release_attack()
		_world.player.hp = 2
		var brute := _world.def_by_id("brute")
		if brute != null:
			_world.drop_loot(brute, Vector2(_world.player.x, _world.player.y))
	if _smoke_frames == 480:
		_equipment.take("longsword")
		apply_equipment(true)
	# A staff: every spell, the wheel, and the screen for them.
	if _smoke_frames == 485:
		_equipment.take("oak_staff")
		apply_equipment(true)
		_learn_spells()
	if _smoke_frames > 485 and _smoke_frames < 498 and _smoke_frames % 3 == 0:
		_world.player.cooldown = 0.0
		_world.press_attack()
		_cast(_smoke_frames / 3 % Magic.SLOTS)
	if _smoke_frames == 498:
		for d: SpellDef in _world.magic.book:
			_world.magic.scrolls.find(_world, d.id)
		open_book("spells")
	if _smoke_frames == 499:
		for id: String in ["slot:2", "spell:fire_bolt", "scroll:vortex", "close", "learn:ice_lance"]:
			_spells._choose(id)
		if not _world.magic.scrolls.learned.has("ice_lance"):
			push_error("SCRIPT ERROR: a scroll wasn't learned")
		close_map()
		# The skill trees: a level set, a skill learned and undone, all cleared.
		open_book("skills")
		for id: String in ["level:10", "tree:2", "skill:ward", "learn", "undo", "learn", "clear"]:
			_skills._choose(id)
		for tab: String in HeroBook.TABS:
			_book.turn_to(tab)
		_book.close()
	# Empty hands: no shield, no bow, punching.
	if _smoke_frames == 500:
		_equipment.carry("")
		_equipment.shield_index = -1
		apply_equipment(true)
	if _smoke_frames > 500 and _smoke_frames < 560 and _smoke_frames % 10 == 0:
		_world.queue_attack()
	# Out through the door, a walk in the hills, a new outdoor map and back inside.
	if _smoke_frames == 565:
		_world.go_to_exit()
		travel()
	if _smoke_frames == 575:
		new_map()
	if _smoke_frames == 590:
		travel()
	if _smoke_frames == 600:
		print("SMOKE OK frames=%d enemies=%d hp=%d" % [_smoke_frames, _world.enemies.size(), _world.player.hp])


## The way a real game starts: planned, the opening, a walk, the map, and another new world.
func _drive_beach() -> void:
	if _starting:
		_smoke_frames -= 1
		return
	_anchor = Vector2(_size.x * 0.3, _size.y * 0.7)
	_move_pos = _anchor + Vector2(cos(_smoke_time), sin(_smoke_time)) * 80.0
	match _smoke_frames:
		60, 310:
			if _opening == null or not _opening.playing():
				push_error("SCRIPT ERROR: no opening on the beach")
			if _storm == null or not _storm.storm.playing():
				push_error("SCRIPT ERROR: no storm before the beach")
			_end_storm()
			_opening.skip()
		70, 320:
			_move_index = 0
		200:
			open_map()
		210:
			close_map()
		245:
			# Starting over with a tip on the screen.
			close_map()
			_world.tips.wanted = "sword"
		250:
			if not _tip.open:
				push_error("SCRIPT ERROR: no tip before starting over")
			new_map()
		330:
			_world.tips.wanted = "sword"
		370:
			if not _tip.open or not _tip.at(0.1):
				push_error("SCRIPT ERROR: no tip on the beach")
			close_map()
		375:
			open_book()
		380:
			close_map()
			open_book("inventory")
		385:
			close_map()
		400:
			print("SMOKE OK beach frames=%d tile=%s hp=%d" % [_smoke_frames, _world.map.origin, _world.player.hp])
			get_tree().quit()


## Screenshots: one enemy of each kind around the hero, burning, frozen, shocked or bleeding, so
## every effect shows on small and big enemies.
func _drive_status_pose() -> void:
	var p := _world.player
	if _smoke_frames == 60:
		var elements: Array[String] = ["fire", "ice", "electric", "bleed"]
		var by_kind: Dictionary = {}
		for e: Actors.Enemy in _world.enemies:
			e.x = p.x + 1000.0
			if not by_kind.has(e.def.id):
				by_kind[e.def.id] = e
		var rows: Array[float] = [140.0, 95.0, 50.0, -40.0, -110.0]
		var row := 0
		for id: String in ["pip", "slime", "red_slime", "brute", "stone_slime"]:
			if not by_kind.has(id):
				continue
			var first: Actors.Enemy = by_kind[id]
			var spacing := 30.0 if first.def.scale == 1 else 44.0
			for k: int in 4:
				var e := first
				if k > 0:
					e = Actors.Enemy.new(e.def, 0.0, 0.0)
					_world.enemies.append(e)
				e.x = p.x + (k - 1.5) * spacing
				e.y = p.y + rows[row]
				e.facing_left = k == 2
				if elements[k] == "bleed":
					_world.apply_bleed(e)
				else:
					_world.apply_element(e, elements[k])
				e.hp = 99
			row += 1
		_smoke_pose_at = _smoke_time + 0.35
	elif _smoke_pose_at > 0.0 and _smoke_time >= _smoke_pose_at:
		shot_ready = true
	for e: Actors.Enemy in _world.enemies:
		e.state = Actors.Enemy.State.IDLE
		e.vx = 0.0
		e.vy = 0.0


## Screenshots: gathers a few enemies around the hero, then stages the pose.
func _drive_pose() -> void:
	if pose == "enemies":
		_stage_enemies()
		return
	if pose == "swarm":
		_stage_swarm()
		return
	if pose == "fight" or pose == "fight_zoom":
		# fight_zoom: the same scene during a zoom punch-in.
		if pose == "fight_zoom":
			_zoom_left = 1.0
		_stage_fight()
		return
	if pose == "unstick":
		_stage_unstick()
		return
	if pose.begins_with("stairs"):
		_stage_stairs()
		return
	if pose.begins_with("worldgen"):
		_stage_worldgen()
		return
	if pose.begins_with("loading"):
		_stage_loading()
		return
	if pose.begins_with("land"):
		_stage_land()
		return
	if pose.begins_with("opening"):
		_stage_opening()
		return
	if pose.begins_with("spells"):
		_stage_spells()
	if pose.begins_with("inventory"):
		_stage_inventory()
		return
	if pose.begins_with("skill_lesson"):
		_stage_skill_lesson()
		return
	if pose.begins_with("lesson"):
		_stage_lesson()
		return
	if pose.begins_with("tip") or pose in ["hero_menu", "settings"]:
		_stage_tip()
		return
	if pose.begins_with("home"):
		_stage_home()
		return
	if pose.begins_with("cove"):
		_stage_cove()
		return
	if pose.begins_with("map"):
		_stage_map()
		return
	if pose.begins_with("moment_"):
		_stage_moment(pose.begins_with("moment_boss"), pose.ends_with("_out"))
		return
	if pose == "boss" or pose == "boss_bare":
		_stage_boss(pose == "boss_bare")
		return
	if pose == "points":
		# The screen to spend them on: some kept from before, two placed just now.
		if _smoke_frames == 60:
			_world.leveling.restore(6, 100, 0)
			for id: String in ["health", "melee", "melee", "mana"]:
				_world.stats.place(_world, id)
			open_book("stats")
			for id: String in ["crit", "magic", "melee"]:
				_world.stats.place(_world, id)
		shot_ready = _smoke_frames > 65
		return
	if pose.begins_with("level_"):
		_stage_level_up()
		return
	if pose == "tired":
		_stage_tired()
		return
	if pose == "hills":
		_stage_hills()
		return
	if pose == "door":
		_stage_door()
		return
	if pose.begins_with("swim"):
		_stage_swim()
		return
	if pose == "ledge" or pose.begins_with("gap"):
		_stage_ledge(60)
		return
	if pose.begins_with("swap_"):
		# swap_flip_30 / swap_trade_50: that share of the swap animation.
		var parts := pose.split("_")
		tuning().show_debug_overlay = false
		tuning().swap_trade_places = parts[1] == "trade"
		if _smoke_frames == 60:
			swap_sets()
		elif _smoke_frames > 60:
			_swap_anim = SWAP_ANIM_TIME * int(parts[2]) / 100.0
			if _smoke_frames == 66:
				_frozen = true
				shot_ready = true
		return
	if pose.begins_with("skills"):
		_stage_skills(pose.get_slice("=", 1).split(","))
		return
	if pose.begins_with("skill_"):
		_stage_skill(pose.trim_prefix("skill_"))
		return
	if pose.begins_with("magic"):
		_stage_magic(pose.trim_prefix("magic").trim_prefix("_"))
		return
	if pose.begins_with("punch"):
		_stage_punch()
		return
	if pose == "drops" or pose == "drops_landed":
		_stage_drops(0.2 if pose == "drops" else 1.6)
		return
	if pose == "boss_death" or pose == "boss_melt" or pose == "boss_corpse":
		_stage_boss_death({"boss_death": 0.3, "boss_melt": 0.8, "boss_corpse": 2.0}[pose])
		return
	var p := _world.player
	tuning().show_debug_overlay = false
	# World y points up, so facing down the screen is (0, -1).
	var faces: Dictionary = {"down": Vector2(0, -1), "up": Vector2(0, 1), "left": Vector2.LEFT, "right": Vector2.RIGHT}
	if faces.has(face_override):
		p.aim = faces[face_override]
	# Nobody moves or bumps the hero mid-pose.
	for e: Actors.Enemy in _world.enemies:
		e.stun = maxf(e.stun, 0.5)
		e.state = Actors.Enemy.State.IDLE
	if pose == "status":
		_drive_status_pose()
		return
	if _smoke_frames == 60:
		var spots: Array[Vector2] = [Vector2(22, 6), Vector2(-20, 12), Vector2(8, -22), Vector2(-26, -14), Vector2(40, -8)]
		var n := 0
		for e: Actors.Enemy in _world.enemies:
			if n >= spots.size():
				break
			if e.def.scale > 1:
				continue
			e.x = p.x + spots[n].x
			e.y = p.y + spots[n].y
			e.vx = 0.0
			e.vy = 0.0
			# Held still so nobody bumps the hero mid-pose.
			e.stun = 3.0
			n += 1
	if _smoke_frames < 70:
		return
	if _smoke_frames == 70:
		_smoke_pose_at = -1.0
		if pose == "dash":
			_dash(Vector2(1, 0.3), true)
		elif pose == "idle":
			_smoke_pose_at = _smoke_time + 0.3
		else:
			_press_attack()
		if pose == "swing":
			_world.release_attack()
		return
	var level := _world.charge_level()
	# Waits in game time, since a virtual display can run at any frame rate.
	if _smoke_pose_at < 0.0 and pose != "idle":
		match pose:
			"charge":
				if level >= 2 and _world.charge_progress() > 0.5:
					_smoke_pose_at = _smoke_time
			"spin":
				if level >= 2:
					_world.release_attack()
					_smoke_pose_at = _smoke_time + 0.1
			"full":
				if level >= _world.charge_levels():
					_smoke_pose_at = _smoke_time + 0.3
			"wave":
				if level >= _world.charge_levels():
					_world.release_attack()
					_smoke_pose_at = _smoke_time + 0.22
			"shot":
				if level >= _world.charge_levels():
					_world.release_attack()
					_smoke_pose_at = _smoke_time + 0.04
			_:
				_smoke_pose_at = _smoke_time + 0.06
	elif _smoke_time >= _smoke_pose_at:
		shot_ready = true


## Screenshots of a tired hero: out of stamina after blocking, one hit down, sweating and
## panting with the shield swung out to the side.
func _stage_tired() -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var faces: Dictionary = {"down": Vector2(0, -1), "up": Vector2(0, 1), "left": Vector2.LEFT, "right": Vector2.RIGHT}
		p.aim = faces.get(face_override, Vector2(0, -1))
		p.hp = Actors.Player.MAX_HP - 2
		_world.spend_stamina(Stamina.MAX, "pose")
		_smoke_pose_at = _smoke_time + 0.4
	elif _smoke_frames > 60:
		# Partway refilled, so the orange tired bar shows.
		_world.stamina.pause = 0.0
		_world.stamina.value = Stamina.MAX * 0.35
		if _smoke_pose_at > 0.0 and _smoke_time >= _smoke_pose_at:
			shot_ready = true


## Screenshots of a new level: the hero just beat a slime ("level_up_40": 40% into the light),
## or is partway there ("level_gain").
func _stage_level_up() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		_world.player.aim = Vector2(0, -1)
		var up := pose.begins_with("level_up")
		_cinematic.stop()
		_world.leveling.restore(4, Leveling.cost(4, tuning()) - 2 if up else roundi(Leveling.cost(4, tuning()) * 0.6), 0)
		var at := Vector2(_world.player.x + 24.0, _world.player.y + 6.0)
		var slime := Actors.Enemy.new(_world.def_by_id("slime"), at.x, at.y)
		slime.hp = 0
		_world.enemies.append(slime)
		_smoke_pose_at = _smoke_time + (Leveling.GLOW_TIME * int(pose.get_slice("_", 2)) / 100.0 if up else 0.3)
	elif _smoke_frames > 60 and _smoke_time >= _smoke_pose_at:
		_frozen = true
		if _cinematic.showing():
			_cinematic.age = maxf(_cinematic.age, _cinematic.fade_in)
		shot_ready = true


## Screenshots of drops: a brute just beaten (squashing) with three pickups popping out of it,
## a heart and an arrow bundle already waiting on the floor, a "+4" from one just collected.
## Hurt, with few arrows; with the bow equipped the quiver is empty and blinking.
## [param after]: seconds after the kill (0.2 mid-air, 1.6 landed).
func _stage_drops(after: float) -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		p.aim = Vector2(0, -1)
		p.hp = 2
		_world.arrows_left = 0 if _weapon.ranged else 3
		_world.magic.mana = 15.0
		var slime := Actors.Enemy.new(_world.def_by_id("slime"), p.x + 22.0, p.y - 40.0)
		slime.stun = 10.0
		_world.enemies.append(slime)
		var brute := _world.def_by_id("brute")
		var at := Vector2(p.x - 30.0, p.y + 12.0)
		_world.deaths.append(Actors.Death.new(at.x, at.y, brute, true))
		var chance := brute.drop_chance
		brute.drop_chance = 1.0
		_world.drop_loot(brute, at)
		brute.drop_chance = chance
		for spot: Array in [[0, Vector2(-34.0, -30.0)], [2 if _world.uses_mana() else 1, Vector2(20.0, -22.0)]]:
			var k := Actors.Pickup.new(_pickup_defs[int(spot[0])], p.x + (spot[1] as Vector2).x, p.y + (spot[1] as Vector2).y, Vector2.ZERO, 0.0, 0.0)
			k.landed = true
			k.age = 1.0
			_world.pickups.append(k)
		var gain := Actors.Gain.new(p.x, p.y + 10.0, "+4", Actors.Gain.Kind.ARROWS)
		gain.age = 0.25
		_world.gains.append(gain)
		_smoke_pose_at = _smoke_time + after
	elif _smoke_frames > 60 and not _frozen:
		if _weapon.ranged:
			_world.quiver_flash = 0.5
		for g: Actors.Gain in _world.gains:
			g.age = minf(g.age, 0.3)
		if _smoke_time >= _smoke_pose_at:
			_frozen = true
			shot_ready = true


## Screenshots of a punch: bare hands, facing --face, a slime there, the fist partway out
## (--pose=punch_40: 40% into the punch).
func _stage_punch() -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	var faces: Dictionary = {"down": Vector2(0, -1), "up": Vector2(0, 1), "left": Vector2.LEFT, "right": Vector2.RIGHT}
	var face: Vector2 = faces.get(face_override, Vector2(0, -1))
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		p.aim = face
		var e := Actors.Enemy.new(_world.def_by_id("slime"), p.x + face.x * 18.0, p.y + face.y * 18.0)
		e.stun = 10.0
		_world.enemies.append(e)
		_world.queue_attack()
	elif _smoke_frames > 60 and not _frozen:
		p.aim = face
		var share := int(pose.trim_prefix("punch_")) / 100.0 if pose.begins_with("punch_") else 0.4
		if not _world.slashes.is_empty():
			var sl := _world.slashes[_world.slashes.size() - 1]
			if sl.age >= sl.duration * share:
				sl.age = sl.duration * share
				_frozen = true
				shot_ready = true


## Screenshots of the enemy traits: an armored grunt sparking off a hit, a hopper mid-jump
## over its landing ring, another crouching, a boomling about to burst and a blast.
func _stage_enemies() -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		p.aim = Vector2.RIGHT
		var grunt := _world.spawn_near_player(_world.def_by_id("shield_grunt"))
		var hopper := _world.spawn_near_player(_world.def_by_id("hopper"))
		var crouch := _world.spawn_near_player(_world.def_by_id("pop_hopper"))
		var bomb := _world.spawn_near_player(_world.def_by_id("boomling"))
		if grunt == null or hopper == null or crouch == null or bomb == null:
			return
		_place(grunt, p, Vector2(22, 4))
		grunt.face = Vector2.LEFT
		grunt.facing_left = true
		grunt.guard_flash = 10.0
		_place(hopper, p, Vector2(-22, 10))
		hopper.leap_state = Actors.Enemy.LeapState.AIR
		hopper.leap_from = Vector2(p.x - 46, p.y + 22)
		hopper.leap_to = Vector2(p.x - 4, p.y + 2)
		hopper.leap_time = hopper.def.leap.air_time * 0.5
		_place(crouch, p, Vector2(-40, -26))
		crouch.leap_state = Actors.Enemy.LeapState.CROUCH
		_place(bomb, p, Vector2(14, -30))
		bomb.hp = 0
		bomb.fuse = 0.25
		# Sizes for comparison: a regular slime and a pip.
		for pair: Array in [["slime", Vector2(-56, -4)], ["pip", Vector2(48, 30)]]:
			var extra := _world.spawn_near_player(_world.def_by_id(str(pair[0])))
			if extra != null:
				_place(extra, p, pair[1])
				extra.stun = 99.0
		_world.blasts.append(Actors.Blast.new(p.x + 56, p.y - 30, 26.0))
		_world.blasts[0].age = 0.08
		_frozen = true
		_smoke_pose_at = _smoke_time + 0.2
	elif _smoke_frames > 60 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


func _place(e: Actors.Enemy, p: Actors.Player, offset: Vector2) -> void:
	e.x = p.x + offset.x
	e.y = p.y + offset.y
	e.vx = 0.0
	e.vy = 0.0


func _shell_key(def: EnemyDef, stage: int) -> String:
	return "enemy:%s:shell%d" % [def.id, stage]


## Enemy shots: green slime balls with a wobbling highlight.
func _draw_shots() -> void:
	for b: Actors.Shot in _world.shots:
		var c := Vector2(floorf(b.x) + 0.5, -floorf(b.y) - 0.5)
		if b.harmless:
			# Thrown in a bow over its shadow.
			var gone := b.speed * b.age / maxf(1.0, b.speed * b.age + b.range_left)
			draw_rect(Rect2(c - Vector2(2.0, 0.0), Vector2(4.0, 1.0)), Color(c_outline, 0.4))
			c.y -= roundf(4.0 + 26.0 * gone * (1.0 - gone))
			draw_circle(c, 3.5, c_outline)
			draw_circle(c, 2.5, Color.html("#c98a4b"))
			draw_rect(Rect2(c + Vector2(-1.0, -2.0), Vector2.ONE), Color.html("#f1d6a0"))
			continue
		var wob := 0.5 * sin(b.age * 25.0)
		draw_circle(c, b.size + 1.0, c_outline)
		draw_circle(c, b.size + wob * 0.5, c_slime)
		draw_rect(Rect2(floorf(c.x - b.size * 0.5), floorf(c.y - b.size * 0.5), 1.0, 1.0), c_slime_light)


## Pieces of a broken shell: they fly up, fall back, and fade.
func _draw_chunks() -> void:
	for ch: Actors.Chunk in _world.chunks:
		var fade := 1.0 - maxf(0.0, (ch.age / Actors.Chunk.DURATION - 0.6) / 0.4)
		var sz := float(ch.size)
		draw_rect(Rect2(floorf(ch.x - sz / 2.0), -floorf(ch.y) - 1.0, sz, 1.0), Color(c_outline, 0.4 * fade))
		var top := floorf(ch.y + ch.z)
		draw_rect(Rect2(floorf(ch.x - sz / 2.0) - 1.0, -(top + sz) - 1.0, sz + 2.0, sz + 2.0), Color(c_outline, fade))
		draw_rect(Rect2(floorf(ch.x - sz / 2.0), -(top + sz), sz, sz), Color(c_stone, fade))
		draw_rect(Rect2(floorf(ch.x - sz / 2.0), -(top + sz), 1.0, 1.0), Color(c_stone_light, fade))


## The boss room door: stone posts on both sides and, once it locks, iron bars across it.
func _draw_boss_door() -> void:
	var map := _world.map
	if not map.has_boss_room() or map.door_cells.is_empty():
		return
	var t := float(GridPhysics.TILE)
	var first: int = map.door_cells[0]
	var last: int = map.door_cells[map.door_cells.size() - 1]
	var x0 := (first % map.width) * t
	var x1 := (last % map.width + 1) * t
	var y := (first / map.width) * t
	for px: float in [x0 - 3.0, x1]:
		draw_rect(Rect2(px - 1.0, -(y + t + 4.0) - 1.0, 5.0, t + 6.0), c_outline)
		draw_rect(Rect2(px, -(y + t + 4.0), 3.0, t + 4.0), c_stone_light)
	draw_rect(Rect2(x0 - 4.0, -(y + t + 6.0), x1 - x0 + 8.0, 3.0), c_outline)
	draw_rect(Rect2(x0 - 3.0, -(y + t + 5.0), x1 - x0 + 6.0, 1.0), c_gold)
	if not map.door_locked:
		return
	var bx := x0 + 2.0
	while bx < x1 - 1.0:
		draw_rect(Rect2(bx - 1.0, -(y + t), 3.0, t), c_outline)
		draw_rect(Rect2(bx, -(y + t), 1.0, t), c_muted)
		bx += 4.0
	draw_rect(Rect2(x0, -(y + t * 0.6), x1 - x0, 2.0), c_outline)


## The boss's health across the top of the screen while you fight it: grey for the shell,
## green for the slime inside.
## Top left: the health bar with "HP 3/5" inside it, with a staff or wand in hand the blue mana bar, and the stamina bar.
## Tired, the stamina bar turns orange and blinks while it waits to refill.
func _draw_vitals(u: float) -> void:
	var p := _world.player
	var x := float(_safe.position.x) + u * 3.0
	var y := float(_safe.position.y) + u * 3.0
	var w := u * 64.0
	var hp_h := u * 9.0
	var hp_frac := clampf(float(p.hp) / p.max_hp, 0.0, 1.0)
	var hp_fill := c_shadow
	if p.hp <= 1 and int(_world.time * 4.0) % 2 == 0:
		hp_fill = c_orange
	# Eating lights up its frame.
	_draw_meter(Rect2(x, y, w, hp_h), hp_frac, hp_fill, u, c_slime_light if _world.provisions.ate < 0.6 else c_outline)
	var label := "HP %d/%d" % [maxi(p.hp, 0), p.max_hp]
	var tx := floorf(x + (w - PixelText.width(_font, label) * u) / 2.0)
	var ty := y + u
	PixelText.draw(_hud, _font, label, Vector2(tx + u, ty + u), u, c_outline)
	PixelText.draw(_hud, _font, label, Vector2(tx, ty), u, c_white)
	var below := y + hp_h + u * 3.0
	if tuning().magic_mana and _weapon.magic:
		# Right under the health (David), blue. Its frame lights up when there is too little for a spell.
		_draw_meter(Rect2(x, below, w, u * 4.0), _world.magic.mana / _world.magic.most_mana, MagicLook.MANA, u, c_white if _world.magic.refused > 0.0 else c_outline)
		below += u * 7.0
	if tuning().stamina_enabled:
		_draw_stamina(x, below, w, u)
		below += u * 7.0
	_draw_level(x, below, w, u)
	below += u * 10.0
	# Only with a bow, in hand or behind SWAP.
	if _equipment.has_bow():
		_draw_quiver(x, below, u)
		below += u * 11.0
	_draw_points_button(x, below, u)


## The hero's level, and a thin bar filling up toward the next one. It flashes as XP comes in.
func _draw_level(x: float, y: float, w: float, u: float) -> void:
	var lv := _world.leveling
	var label := "LV %d" % lv.level
	PixelText.draw(_hud, _font, label, Vector2(x + u, y + u), u, c_outline)
	PixelText.draw(_hud, _font, label, Vector2(x, y), u, c_gold if lv.glow >= 0.0 else c_white)
	var bar := x + (PixelText.width(_font, label) + 4) * u
	var fill := c_white if lv.since_gain < 0.12 else c_xp
	_draw_meter(Rect2(bar, y + u * 2.0, x + w - bar, u * 3.0), lv.fraction(tuning()), fill, u)


## Points left to spend: a gold button that opens the screen for it.
func _draw_points_button(x: float, y: float, u: float) -> void:
	_points_rect = Rect2()
	_skill_rect = Rect2()
	var left := _world.stats.left(_world.leveling.level, tuning())
	# Not in a boss fight: its health bar is there.
	if replay != null or _world.map.door_locked:
		return
	if left > 0 and not _world.stats.defs.is_empty():
		_points_rect = _gold_button("SPEND %d %s!" % [left, "POINT" if left == 1 else "POINTS"], x, y, u)
		y += u * 18.0
	# Saving up for a dear one is fine, so it only comes back with new points.
	var level := _world.leveling.level
	if not _world.tips.waits_for_skills(_world) and _world.skills.left(level, tuning()) > _world.skills.seen and _world.skills.any_to_learn(level, tuning()):
		_skill_rect = _gold_button("LEARN A SKILL!", x, y, u)


## Returns where a touch on it counts.
func _gold_button(label: String, x: float, y: float, u: float) -> Rect2:
	var r := Rect2(x - u, y, (PixelText.width(_font, label) + 8) * u, u * 13.0)
	_hud.draw_rect(r, c_outline)
	_hud.draw_rect(r.grow(-u), c_gold.lightened(0.25 + 0.25 * sin(_world.time * 4.0)))
	PixelText.draw(_hud, _font, label, r.position + Vector2(4.0, 3.0) * u, u, c_outline)
	# Bigger than drawn, for thumbs.
	return r.grow_individual(u * 4.0, u * 2.5, u * 4.0, u * 2.5)


func _draw_stamina(x: float, y: float, w: float, u: float) -> void:
	var st := _world.stamina
	var st_fill := c_slime
	if st.tired:
		st_fill = c_orange
		if st.pause > 0.0 and int(_world.time * 6.0) % 2 == 0:
			st_fill = c_shadow
	# Empty and tired: the frame blinks orange too, so the bar never just looks blank.
	var frame := c_orange if st.tired and st.fraction() <= 0.0 and int(_world.time * 6.0) % 2 == 0 else c_outline
	_draw_meter(Rect2(x, y, w, u * 4.0), st.fraction(), st_fill, u, frame)


## Arrows left in the quiver, under the bars: a little arrow and the count. Blinks orange when
## empty and you try to shoot.
func _draw_quiver(x: float, y: float, u: float) -> void:
	var left := _world.arrows_left
	var color := c_white
	if left <= 0:
		color = c_orange if _world.quiver_flash <= 0.0 or int(_world.time * 10.0) % 2 == 0 else c_shadow
	elif _world.quiver_flash > 0.0 and int(_world.time * 10.0) % 2 == 0:
		color = c_orange
	# The arrow, pointing right: fletching, shaft, head; outlined like the text.
	var ay := y + u * 3.0
	for pass_i: int in 2:
		var o := Vector2(u, u) if pass_i == 0 else Vector2.ZERO
		var shaft := c_outline if pass_i == 0 else c_orange
		var tip := c_outline if pass_i == 0 else c_stone_light
		var feather := c_outline if pass_i == 0 else c_white
		_hud.draw_rect(Rect2(Vector2(x, ay - u) + o, Vector2(u, u)), feather)
		_hud.draw_rect(Rect2(Vector2(x, ay + u) + o, Vector2(u, u)), feather)
		_hud.draw_rect(Rect2(Vector2(x + u, ay) + o, Vector2(u * 7.0, u)), shaft)
		_hud.draw_rect(Rect2(Vector2(x + u * 7.0, ay - u * 2.0) + o, Vector2(u, u * 5.0)), tip)
		_hud.draw_rect(Rect2(Vector2(x + u * 8.0, ay - u) + o, Vector2(u, u * 3.0)), tip)
		_hud.draw_rect(Rect2(Vector2(x + u * 9.0, ay) + o, Vector2(u, u)), tip)
	var label := "%d/%d" % [left, _world.quiver_size()] if _world.arrows_equipped else "NONE"
	if not _world.arrows_equipped:
		color = c_orange
	var tx := x + u * 12.0
	PixelText.draw(_hud, _font, label, Vector2(tx + u, y + u), u, c_outline)
	PixelText.draw(_hud, _font, label, Vector2(tx, y), u, color)


## The SWAP button above ATK, showing the other weapon. Dimmed while a swap or an
## attack cooldown runs.
func _draw_swap_button(u: float) -> void:
	if not _equipment.can_swap() or not _textures.has("swap_icon"):
		return
	var at := Vector2(_layout.swap_x, _layout.swap_y)
	var r := float(_layout.swap_radius)
	var fill := c_shadow_dim if _world.player.cooldown > 0.0 else c_muted
	_draw_face(at, r, fill, _textures["swap_icon"], 1.6, 1.0, u)
	draw_swap_arrows(_hud, at, r, 0.0, u)


## A round button: dark rim, [param fill], and an icon [param share] of its radius wide.
## [param squash] narrows it sideways (1 = round), for the flip animation.
func _draw_face(at: Vector2, r: float, fill: Color, tex: Texture2D, share: float, squash: float, u: float, label: String = "ATK") -> void:
	_hud.draw_set_transform(at, 0.0, Vector2(maxf(0.04, squash), 1.0))
	_hud.draw_circle(Vector2.ZERO, r, Color(c_outline, 0.55))
	_hud.draw_circle(Vector2.ZERO, r - u * 2.0, Color(fill, 0.7))
	if tex != null:
		var k := maxf(1.0, floorf(r * share / maxf(tex.get_width(), tex.get_height())))
		var size := Vector2(tex.get_width(), tex.get_height()) * k
		_hud.draw_texture_rect(tex, Rect2((-size / 2.0).floor(), size), false)
	else:
		var label_scale := maxf(2.0, floorf(r / (10.0 if label.length() < 4 else 13.0)))
		PixelText.draw(_hud, _font, label,
			Vector2(-PixelText.width(_font, label) * label_scale / 2.0, -_font.height * label_scale / 2.0),
			label_scale, c_outline if _button_index >= 0 or fill == c_gold else c_white)
	_hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Swapping weapons: either both buttons flip over like coins, showing the new weapon on their
## back, or (TUNE) the two buttons spin around each other and trade places. The swap arrows
## turn meanwhile.
func _draw_swap_anim(bpos: Vector2, r: float, fill: Color, spos: Vector2, sr: float, swap_fill: Color, u: float) -> void:
	var t := clampf(_swap_anim / SWAP_ANIM_TIME, 0.0, 1.0)
	var ease := t * t * (3.0 - 2.0 * t)
	if tuning().swap_trade_places:
		var mid := (bpos + spos) / 2.0
		var turn := PI * ease
		# The old ATK face shrinks on its way up, the old SWAP face grows on its way down.
		# A narrow oval path, so the one passing on the outside stays on screen.
		var squeeze := Vector2(0.45, 1.0)
		var up := mid + (bpos - mid).rotated(turn) * squeeze
		var down := mid + (spos - mid).rotated(turn) * squeeze
		_draw_face(down, lerpf(sr, r, ease), swap_fill.lerp(fill, ease), _swap_old_swap, lerpf(1.6, 1.3, ease), 1.0, u)
		_draw_face(up, lerpf(r, sr, ease), fill.lerp(swap_fill, ease), _swap_old_atk, lerpf(1.3, 1.6, ease), 1.0, u)
		return
	var squash := absf(cos(PI * ease))
	var back := ease >= 0.5
	var atk_tex: Texture2D = _textures.get("atk_icon", null) if back else _swap_old_atk
	var swap_tex: Texture2D = _textures.get("swap_icon", null) if back else _swap_old_swap
	_draw_face(bpos, r, fill, atk_tex, 1.3, squash, u)
	if _equipment.can_swap():
		_draw_face(spos, sr, swap_fill, swap_tex, 1.6, squash, u)
		draw_swap_arrows(_hud, spos, sr, PI * ease, u)


## Two bold arrows chasing each other round the SWAP button's rim, turned by [param spin].
func draw_swap_arrows(on: CanvasItem, at: Vector2, r: float, spin: float, u: float) -> void:
	var ring := r + u * 3.5
	for start0: float in [PI * 0.95, -PI * 0.05]:
		var start := start0 + spin
		var end := start + PI * 0.62
		on.draw_arc(at, ring, start, end, 16, c_outline, u * 4.5)
		on.draw_arc(at, ring, start, end, 16, c_white, u * 2.5)
		# Arrowhead at the end, pointing along the circle (clockwise on screen).
		var tip_dir := Vector2.from_angle(end + PI / 2.0)
		var side := Vector2.from_angle(end)
		var base := at + side * ring
		var head := PackedVector2Array([base + tip_dir * u * 5.0, base + side * u * 4.5, base - side * u * 4.5])
		var outline := PackedVector2Array([base + tip_dir * u * 6.5, base + side * u * 6.0 - tip_dir * u, base - side * u * 6.0 - tip_dir * u])
		on.draw_colored_polygon(outline, c_outline)
		on.draw_colored_polygon(head, c_white)


## Hearts and arrow bundles on the floor (world space): a shadow under each, the pickup above
## it at its height while it pops out and bounces, then bobbing gently and glinting. Blinks in
## its last 3 seconds before fading.
func _draw_pickups() -> void:
	var life := tuning().pickup_lifetime
	for k: Actors.Pickup in _world.pickups:
		if life > 0.0 and k.age > life - 3.0 and int(k.age * 8.0) % 2 == 0:
			continue
		var key := "pickup:" + k.def.id
		if not _textures.has(key):
			continue
		var tex: Texture2D = _textures[key]
		var w := float(tex.get_width())
		var h := float(tex.get_height())
		var bob := 0.0
		if k.landed:
			bob = 1.0 if sin(k.age * 5.0) > 0.0 else 0.0
		var lift := roundf(k.z + bob)
		var ground := floorf(k.y)
		var sw := maxf(3.0, w - 2.0 - floorf(k.z / 4.0))
		draw_rect(Rect2(floorf(k.x - sw / 2.0), -(ground + 1.0), sw, 2.0), Color(c_outline, 0.5))
		var left := floorf(k.x - w / 2.0)
		var bottom := ground + 1.0 + lift
		_draw_sprite(key, left + w / 2.0, bottom + h / 2.0, false, false, _world_origin, float(_scale), 1)
		# A glint sweeps over it now and then once it has settled.
		if k.def.weapon != "" or k.def.scroll != "":
			_draw_gleam(Vector2(k.x, ground + 1.0 + lift), k.age)
		elif k.landed and fmod(k.age, 1.6) < 0.12:
			_pixel(Vector2(left + 2.0, bottom + h - 2.0), c_white)


## A weapon lying there catches the light: a star that opens and closes at its tip, and sparks
## around it, so that it is seen from afar. [param at] is the middle of its foot.
func _draw_gleam(at: Vector2, age: float) -> void:
	var t := fmod(age, 1.8)
	var tip := (at + Vector2(3.0, 8.0)).floor()
	if t < 0.6:
		var arm := roundi(sin(PI * t / 0.6) * 5.0)
		for k: int in range(1, arm + 1):
			var c := c_white if k < 3 else c_gold
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_pixel(tip + d * k, c)
		_pixel(tip, c_white)
	for i: int in 3:
		var u := fmod(age * 0.7 + i / 3.0, 1.0)
		if u < 0.7:
			_pixel((at + Vector2(-7.0 + i * 7.0, 1.0 + u * 14.0)).floor(), Color(c_gold, 1.0 - u))


## "+1" numbers floating up where something was picked up: red for health, gold for arrows;
## light blue for XP from a beaten enemy, orange for a critical hit.
## What the hero just ate goes up to their mouth, and pluses rise around them for as long as it shows what it did.
func _draw_bite() -> void:
	var food := _world.provisions
	if food.last == null or food.ate >= Provisions.SHOWS:
		return
	var feet := Vector2(_world.player.x, -_world.player.y)
	var tex: Texture2D = _textures.get("food:" + food.last.id, null)
	if tex != null and food.ate < 0.5:
		var size := tex.get_size() * (1.0 - 0.6 * food.ate / 0.5)
		draw_texture_rect(tex, Rect2((feet + Vector2(0.0, -4.0 - 12.0 * minf(1.0, food.ate / 0.3)) - size / 2.0).round(), size.round()), false)
	for i: int in 8:
		var t := (food.ate - 0.3 - 0.08 * i) / 0.7
		if t <= 0.0 or t >= 1.0:
			continue
		var at := (feet + Vector2(sin(i * 2.4) * 13.0, 4.0 - (i % 3) * 5.0 - 18.0 * t)).round()
		var color := Color(c_slime_light if i % 2 == 0 else c_white, 1.0 - t * t)
		draw_rect(Rect2(at - Vector2(2.0, 0.0), Vector2(5.0, 1.0)), color)
		draw_rect(Rect2(at - Vector2(0.0, 2.0), Vector2(1.0, 5.0)), color)


func _draw_gains() -> void:
	for g: Actors.Gain in _world.gains:
		var t := g.age / g.lasts
		var rise := roundf(10.0 * sqrt(t))
		var fade := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
		var color: Color = {Actors.Gain.Kind.HEAL: c_shadow, Actors.Gain.Kind.XP: c_debug, Actors.Gain.Kind.CRIT: c_orange, Actors.Gain.Kind.GOOD: c_slime_light, Actors.Gain.Kind.MANA: MagicLook.MANA}.get(g.kind, c_gold)
		var pos := Vector2(floorf(g.x - PixelText.width(_font, g.text) / 2.0), -(g.y + rise + _font.height))
		PixelText.draw(self, _font, g.text, pos + Vector2(1, 1), 1.0, Color(c_outline, fade))
		PixelText.draw(self, _font, g.text, pos, 1.0, Color(color, fade))


## An outlined bar filled to [param frac], with a lighter top edge on the fill.
func _draw_meter(r: Rect2, frac: float, fill: Color, u: float, frame: Color = c_outline) -> void:
	_hud.draw_rect(Rect2(r.position - Vector2(u, u), r.size + Vector2(u * 2.0, u * 2.0)), frame)
	_hud.draw_rect(r, Color.html("#333c57"))
	var fw := floorf(r.size.x * frac / u) * u
	if fw <= 0.0:
		return
	_hud.draw_rect(Rect2(r.position, Vector2(fw, r.size.y)), fill)
	_hud.draw_rect(Rect2(r.position, Vector2(fw, u)), fill.lightened(0.35))
	_hud.draw_rect(Rect2(r.position + Vector2(0.0, r.size.y - u), Vector2(fw, u)), fill.darkened(0.3))


func _draw_boss_bar(u: float) -> void:
	var boss: Actors.Enemy = null
	for e: Actors.Enemy in _world.enemies:
		if e.def.boss and e.hp > 0 and (e.woken or not e.sitting()):
			boss = e
	if boss == null:
		return
	var intro := _cinematic.boss and _cinematic.showing() and tuning().big_text
	var near := Vector2(boss.x - _world.player.x, boss.y - _world.player.y).length() < 200.0
	if not near and not _world.map.door_locked and not intro:
		return
	var w := float(_safe.size.x) * 0.7
	var h := u * 3.0
	var x := float(_safe.position.x) + (_safe.size.x - w) / 2.0
	var y := _boss_bar_y()
	var fill := 1.0
	if intro:
		# The boss intro: the bar starts big under the title, fills up, then flies up to its
		# place here as the title wipes away.
		var big := Rect2(_size.x * 0.15, _cinematic.title_bottom + u * 4.0, _size.x * 0.7, u * 5.0)
		var k := _cinematic.bar_move()
		var r := Rect2(big.position.lerp(Vector2(x, y), k), big.size.lerp(Vector2(w, h), k))
		x = roundf(r.position.x)
		y = roundf(r.position.y)
		w = roundf(r.size.x)
		h = roundf(r.size.y)
		fill = _cinematic.bar_fill()
	else:
		var name := boss.def.display_name.to_upper()
		PixelText.draw(_hud, _font, name, Vector2(x + w / 2.0 - PixelText.width(_font, name) * u / 2.0, y - u * 10.0), u, c_white)
	_hud.draw_rect(Rect2(x - u, y - u, w + u * 2.0, h + u * 2.0), c_outline)
	# The empty part shows, so the bar can be seen filling up.
	_hud.draw_rect(Rect2(x, y, w, h), c_outline.lightened(0.18))
	var total := float(boss.def.hp + (boss.def.shell.hp if boss.def.shell != null else 0))
	var core_w := w * maxf(0.0, boss.hp) / total * fill
	_hud.draw_rect(Rect2(x, y, core_w, h), c_slime)
	if boss.shelled():
		_hud.draw_rect(Rect2(x + core_w, y, w * boss.shell_hp / total * fill, h), c_stone_light)


## Screenshots of the boss fight: inside the arena with the door locked behind, the Stone
## Slime cracked and punching, or (bare) shooting with minions bursting out.
## Screenshots of the map after exploring part of the dungeon, the boss room and some of the
## outdoors: "map" full screen, "map_beaten" with the boss beaten, "map_mini" the minimap in
## play, "map_menu" the same with MENU open, "map_surface" and "map_mini_surface" from outside.
func _stage_map() -> void:
	var p := _world.player
	if _smoke_frames == 60:
		_join_now()
		var home := Vector2(p.x, p.y)
		var map := _world.map
		var stops: Array[Vector2] = [map.inside_arrival, map.arrival]
		for z: int in map.zones():
			var cells := map.zone_floor(z)
			for k: int in 14:
				var i := cells[cells.size() * (10 + k) / 24]
				stops.append(Vector2(i % map.width + 0.5, i / map.width + 0.5) * GridPhysics.TILE)
		stops.append((Vector2(map.boss_room.position) + Vector2(10.0, 4.0)) * GridPhysics.TILE)
		stops.append(home)
		for at: Vector2 in stops:
			p.x = at.x
			p.y = at.y
			_world.update_sight()
		if pose == "map_beaten":
			for m: WorldChart.BossMark in _world.chart.bosses:
				m.beaten = true
	elif _smoke_frames == 90:
		_menu_open = pose == "map_menu"
		if pose.ends_with("_surface"):
			_place_hero(_world.map.arrival / GridPhysics.TILE)
		if pose == "map" or pose == "map_surface" or pose == "map_beaten" or pose == "map_below":
			open_map()
		if pose == "map_below":
			_map.show_level(1)
	elif _smoke_frames == 96:
		shot_ready = true


## Screenshots of the world preview (TUNE Worldgen) with the start zone picked: "worldgen" by
## land, "worldgen_danger" by difficulty, "worldgen_owners" by whose it is.
func _stage_worldgen() -> void:
	if _smoke_frames == 60:
		_panel.visible = true
		open_world_preview()
		_preview.finish()
		_preview.show_view(WorldPreview.DANGER if pose == "worldgen_danger" else WorldPreview.OWNERS if pose == "worldgen_owners" else WorldPreview.LAND)
		_preview.pick(_preview.plan.start_zone())
	elif _smoke_frames == 70:
		shot_ready = true


## Screenshots of what shows while a world is made ("loading_new") or comes back ("loading_old").
func _stage_loading() -> void:
	if _smoke_frames == 60:
		_starting = true
		_progress = WorldPlanner.Progress.new() if pose == "loading_new" else null
		if _progress != null:
			_progress.share = 0.8
	shot_ready = _smoke_frames >= 60


## Screenshots of the larger world (with --seed): "land" at the start, "land=3" in the
## middle of zone 3, "land_pass=2" in the third mountain pass, "land_forest=1" in the second forest, "land_map" its map,
## "land_map_zoom" closer, "land_map_owners" whose land is whose, "land_map_towns" the towns there, "land_map_ask" after a tap on a zone with a dungeon.
func _stage_land() -> void:
	if _smoke_frames == 30:
		tuning().opening_scene = false
		open_world_preview()
		_preview.finish()
		if pose.begins_with("land="):
			_preview.pick(int(pose.get_slice("=", 1)))
		_preview.start_walk()
	elif pose == "land_ledge" or pose.begins_with("land_gap"):
		_stage_ledge(200)
	elif pose.begins_with("land_waypoint"):
		_stage_waypoint(pose.get_slice("=", 1))
	elif pose.begins_with("land_dungeon"):
		_stage_land_dungeon()
	elif pose.begins_with("land_mountain"):
		_stage_land_mountain()
	elif pose.begins_with("land_animals"):
		_stage_animals()
	elif pose.begins_with("land_town="):
		_stage_town()
	elif pose.begins_with("land_fort"):
		_stage_land_fort()
	elif pose.begins_with("land_forest") and _smoke_frames == 60:
		var plan := _world.land.store.plan
		var forests: Array[WorldPlan.Zone] = []
		for z: WorldPlan.Zone in plan.zones:
			if _world.land.store.world.lands[z.land].id == "forest":
				forests.append(z)
		if not forests.is_empty():
			warp_to(plan.tile_of(forests[int(pose.get_slice("=", 1)) % forests.size()].center))
	elif pose.begins_with("land_branches"):
		_stage_branches()
	elif pose.begins_with("land_road") and _smoke_frames == 60:
		tuning().enemy_count = 0
		var plan := _world.land.store.plan
		var town := plan.first_town(plan.people)
		var road := plan.road_to(town)
		var what := pose.get_slice("=", 1)
		if what.begins_with("slope"):
			# The first (second...) place a road goes up or down a level.
			var tiles: Array[Vector2i] = []
			var store := _world.land.store
			for r: PackedVector2Array in store.roads():
				var last := -1
				for spot: Vector2 in r:
					var tile := Vector2i(spot.floor())
					var chunk := store.chunk(LandChunk.of_tile(tile))
					var tier: int = chunk.tiers[posmod(tile.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(tile.x, LandChunk.SIZE)]
					if last >= 0 and tier != last:
						tiles.append(tile)
					last = tier
				if tiles.size() > int(what):
					break
			warp_to(tiles[int(what) % tiles.size()])
			return
		if not what.is_valid_int():
			# In the middle of a stretch of that ground.
			var wear := _world.land.store.road_wear()
			var spots: Array[Vector2i] = []
			for r: PackedInt32Array in plan.roads:
				for i: int in r:
					var here := plan.tile_of(plan.cell_at(i))
					if wear.ground_at(here) == what and wear.ground_at(here + Vector2i(3, 3)) == what:
						spots.append(here)
			warp_to(spots[spots.size() / 2])
			return
		var at := int(what)
		warp_to(plan.tile_of(plan.cell_at(road[at])) if at < road.size() else plan.site_of(town).get_center())
	elif pose.begins_with("land_bridge_swim="):
		_stage_under_bridge(pose.get_slice("=", 1).split_floats(","))
	elif pose.begins_with("land_bridge") and _smoke_frames == 60:
		tuning().enemy_count = 0
		var over := _world.land.store.bridges()
		if pose.contains(","):
			var wear := _world.land.store.road_wear()
			var state: int = ["whole", "battered", "broken", "ruined"].find(pose.get_slice(",", 1))
			var stone := pose.get_slice(",", 2) == "stone"
			over = over.filter(func(b: LandMaker.Bridge) -> bool: return wear.state_of(b) == state and wear.is_stone(b) == stone)
		warp_to(over[int(pose.get_slice("=", 1)) % over.size()].deck.get_center())
	elif pose.begins_with("land_sign") and _smoke_frames == 60:
		tuning().enemy_count = 0
		var store := _world.land.store
		var post := store.road_signs().all[int(pose.get_slice("=", 1)) % store.road_signs().all.size()]
		store.road_signs_in(Rect2i(post.spots[0] - Vector2i.ONE * RoadSigns.SPREAD, Vector2i.ONE * RoadSigns.SPREAD * 2))
		warp_to(post.tile + Vector2i(1, -2))
	elif pose.begins_with("land_pass") and _smoke_frames == 60:
		tuning().enemy_count = 0
		var plan := _world.land.store.plan
		var through := plan.passes[int(pose.get_slice("=", 1)) % plan.passes.size()]
		warp_to(plan.pass_tile(through))
	elif _smoke_frames == 100 and pose.begins_with("land_map"):
		if pose == "land_map_ask":
			# A tap on the first dungeon's zone, near the dungeon.
			open_map()
			_refresh_map()
			_map.zoom_at(_size / 2.0, 3.0)
			_map.tap_tile(_world.land.store.plan.tile_of(_world.land.store.plan.features[0].cell) + Vector2i(40, 30))
		elif pose == "land_map_towns":
			tuning().warp_map = false
			_explore(640)
			for f: WorldPlan.Placed in _world.land.store.plan.features:
				if _world.land.atlas.has_seen(_world.land.store.plan.tile_of(f.cell)):
					_world.land.atlas.note_town(_world.land.store.plan.tile_of(f.cell))
					if WaypointSites.is_town(f):
						_world.waypoints.awake[WaypointSites.town_id(f)] = _world.land.store.plan.tile_of(f.cell)
			open_map()
		elif pose == "land_map_owners":
			tuning().warp_map = false
			tuning().owners_on_map = true
			_explore(640)
			open_map()
			_map.land.show_owners(true)
		elif pose == "land_map_zoom":
			# Pinched out to three times as large around the hero.
			open_map()
			_refresh_map()
			_map.zoom_at(_size / 2.0, 3.0)
		else:
			open_map()
	elif _smoke_frames == 100:
		tuning().show_debug_overlay = false
	# The land itself without the zone's name across it.
	elif _smoke_frames > (105 if pose.begins_with("land_map") else 400) and not _world.land.loading:
		shot_ready = true


## As if the hero had been everywhere this near the start (tiles).
func _explore(near: int) -> void:
	var store := _world.land.store
	var atlas := _world.land.atlas
	var middle := store.plan.tile_of(store.plan.start)
	for i: int in atlas.spots.size():
		var tile := atlas.tile_of(i)
		if atlas.spots[i] != 0 or Vector2(tile).distance_to(middle) > near or store.plan.zone_at(tile / store.plan.cell_tiles) == WorldPlan.NO_ZONE:
			continue
		var c := store.chunk(LandChunk.of_tile(tile))
		var k := posmod(tile.y, LandChunk.SIZE) * LandChunk.SIZE + posmod(tile.x, LandChunk.SIZE)
		atlas.spots[i] = 1 + mini(WorldAtlas.WOODS - 1, store.terrain.grounds[c.ground[k]].on_map) * 8 + mini(7, c.tiers[k])
		atlas.news.append(i)
		atlas._know(i)
		atlas.visited[store.plan.zone_at(tile / store.plan.cell_tiles)] = true


## Screenshots of a waypoint: "land_waypoint=asleep", "waking_50" (half awake), "awake", "town" (in the middle of one), "alone" (the list
## with nowhere to go), "list" (as if many were found), "map", "leave_50", "arrive_50" (halfway through), "veil" (in between).
func _stage_waypoint(what: String) -> void:
	tuning().show_debug_overlay = false
	tuning().enemy_count = 0
	tuning().animal_count = 0
	tuning().warp_map = false
	var land := _world.land
	if _starting or land == null or land.loading or not _world.map.windowed or _smoke_frames < 60:
		return
	_world.tips.on = false
	var points := _world.waypoints
	if _smoke_pose_at < 0.0:
		_smoke_pose_at = 0.0
		land.finish()
		land.store.waypoints_in(Rect2i(_world.map.origin, Vector2i.ONE))
		var plan := land.store.plan
		var site: WaypointSites.Site = null
		for s: WaypointSites.Site in land.store._waypoints.all:
			if site == null and (s.is_town() if what == "town" else s.id == "zone:%d" % plan.start_zone()):
				site = s
		if site.tile == WaypointSites.NOWHERE:
			land.store.waypoints_in(Rect2i(site.tries[0], Vector2i.ONE))
		_smoke_frames = 60
		warp_to(site.tile - Vector2i(0, 5))
		return
	_cinematic.stop()
	var here := _world.map.waypoints[0]
	if _smoke_frames == 70:
		points.reset()
		_place_hero(Vector2(here.tile - _world.map.origin) + (Vector2(-1.5, -5.0) if what == "asleep" else Vector2(-1.0, -1.7)))
		if what in ["list", "map", "veil"] or what.begins_with("leave") or what.begins_with("arrive"):
			_find_waypoints(what in ["list", "map"])
	var share := what.get_slice("_", 1).to_float() / 100.0
	if _smoke_frames > 74 and what.begins_with("waking"):
		_frozen = points.since >= share * Waypoints.WAKE_TIME
		shot_ready = _frozen
		return
	if _smoke_frames == 75:
		points.since = Waypoints.WAKE_TIME
	if _smoke_frames == 80:
		if what in ["list", "alone"]:
			points.touch(_world)
		elif what == "map":
			open_map()
		elif what.begins_with("leave") or what == "veil":
			points.travel(_world, TravelView.others(points.awake, here.id)[0])
		elif what.begins_with("arrive"):
			points.goal = here.id
			points.step = Waypoints.Step.ARRIVING
	if _smoke_frames > 80 and (what.begins_with("leave") or what.begins_with("arrive")):
		_frozen = points.age >= share * (Waypoints.LEAVE_TIME if what.begins_with("leave") else Waypoints.ARRIVE_TIME)
		shot_ready = _frozen
	elif what == "veil":
		_frozen = points.veil() > 0.97
		shot_ready = _frozen
	else:
		shot_ready = _smoke_frames > 200


## As if the hero had woken the waypoints around the start and, with [param seen], walked all over that land.
func _find_waypoints(seen: bool) -> void:
	var middle := _world.map.waypoints[0].tile
	for s: WaypointSites.Site in _world.land.store._waypoints.all:
		var to := s.tile if s.tile != WaypointSites.NOWHERE else s.tries[0] if not s.tries.is_empty() else middle
		if Vector2(to).distance_to(middle) < 1900.0:
			_world.waypoints.awake[s.id] = to
	if seen:
		_world.land.finish()
		_explore(600)


## Screenshots of the larger world's opening (with --seed): "opening=6.5" 6.5 seconds in,
## "opening_storm=6.5" as far into the
## storm before it; "opening_both" plays one after the other.
func _stage_opening() -> void:
	var to := pose.get_slice("=", 1).to_float()
	tuning().show_debug_overlay = false
	if pose.begins_with("opening_storm"):
		if not _starting and _storm != null and _storm.storm.age >= to:
			_frozen = true
			shot_ready = true
		return
	if not pose.begins_with("opening_both"):
		_end_storm()
	if not _starting and (_opening == null or _opening.age >= to):
		_frozen = true
		shot_ready = true


## Screenshots of the inventory: "inventory" with the tunic on, "inventory=off" without it,
## "inventory=empty" at the very start, "bare" with everything taken off, "inventory=full" with many things, "look" and "look_bow" a closer look at one, "compare" one held against what is worn,
## "pair" a sword and a wand carried (the other weapons in the bag), "pair_shield" a closer look at the shield then, "pair_room" a third weapon to equip, "pair_vs" and "pair_vs2" one held against each,
## "keys" the keyring with the key to the den, "ring" the screen with it, "keys_none" and "keys_many" without and with more,
## "drag" one carried by the finger, "scroll" the bag scrolled on.
func _stage_inventory() -> void:
	tuning().show_debug_overlay = false
	var what := pose.get_slice("=", 1)
	if _smoke_frames == 3:
		_equipment.apply_dict(Equipment.NOTHING)
		if what in ["full", "scroll", "drag", "look_bow"]:
			for id: String in ["storm_sword", "longsword", "flame_sword", "frost_sword", "bow"]:
				_equipment.take(id)
			_equipment.take_shield("buckler")
			_equipment.take_shield("tower_shield")
			for a: ArrowDef in _equipment.arrows:
				_equipment.found.append(a.id)
		if what != "empty":
			_equipment.take("short_sword")
			_equipment.take_shield(Mission.SHIELD)
			_equipment.take_armor(Rescue.TUNIC)
		apply_equipment(true)
		_world.stats.apply(_world)
		_world.player.hp = _world.player.max_hp
		if what == "bare":
			_equipment.wear(_world, "ragged_leggings", false)
		if what in ["off", "bare"]:
			_equipment.wear(_world, Rescue.TUNIC, false)
		if what in ["keys", "ring", "keys_many"]:
			for i: int in 5 if what == "keys_many" else 1:
				_world.keyring._add(Rescue.KEY, {"ruins": ["the Leaning Pillars", "Old Tollgate", "the Broken Hall"][i % 3]}, i % 2 == 1)
		if what.begins_with("pair"):
			_equipment.find(_world, "longsword")
			_equipment.carry("short_sword", "willow_wand" if what == "pair" else "bow")
			for id: String in ["willow_wand", "bow", "oak_staff", "longsword"]:
				if not _equipment.items().has(id):
					_equipment.found.append(id)
			apply_equipment(true)
			_world.gains.clear()
		if what == "compare":
			_equipment.wear(_world, "ragged_shirt", true)
		open_book("inventory")
	if _smoke_frames == 6:
		if what == "look" or what == "look_bow":
			_inventory.look_at_item(Rescue.TUNIC if what == "look" else "bow")
		elif what.begins_with("keys"):
			_inventory._choose("keys")
		elif what == "compare":
			_inventory.look_at_item(Rescue.TUNIC)
			_inventory._choose("compare")
		elif what.begins_with("pair_"):
			_inventory.look_at_item(Mission.SHIELD if what == "pair_shield" else "longsword")
			for press: String in {"pair_room": ["wear"], "pair_vs": ["compare"], "pair_vs2": ["compare", "compare"]}.get(what, []):
				_inventory._choose(press)
		elif what in ["drag", "scroll"]:
			if what == "scroll":
				_equipment.put_in(_world, "longsword", 50)
			_inventory.stage(what)
	shot_ready = _smoke_frames > 40


## Screenshots of the Spells tab: "spells" with a staff, "spells=wand", "spells=new" (only Fire Bolt, no scrolls), "spells=all" (every spell known),
## "spells=look" a closer look at a scroll.
func _stage_spells() -> void:
	tuning().show_debug_overlay = false
	var what := pose.get_slice("=", 1)
	if _smoke_frames == 3:
		_world.leveling.jump_to(_world, 20 if what == "all" else 8)
		if what != "new":
			for id: String in ["lightning", "ward", "far_reach", "frost_ring", "gale"]:
				_world.skills.learn(_world, id)
			give_scrolls()
			for d: SpellDef in _world.magic.book:
				if what == "all" or d.id == "ice_lance":
					_world.magic.scrolls.learn(_world, d.id)
		_equipment.carry("short_sword", "willow_wand" if what == "wand" else "oak_staff")
		apply_equipment(true)
		open_book("spells")
	if _smoke_frames == 6:
		_spells._choose("slot:1")
		if what == "look":
			_spells._choose("scroll:vortex")
	shot_ready = _smoke_frames > 40


## Screenshots of the lesson about the skills: "skill_lesson=2" at its third step; "skill_lesson_late=3" without having used magic.
func _stage_skill_lesson() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames == 3:
		_world.leveling.jump_to(_world, 2)
		for way: String in ["sword", "bow"] if pose.begins_with("skill_lesson_late") else Skills.WAYS.keys():
			_world.skills.use(_world, way)
		_equipment.carry("short_sword", "willow_wand")
		apply_equipment(true)
		start_skill_lesson()
	var past := _smoke_frames - 30
	if past >= 0 and past % 30 == 0 and past / 30 < int(pose.get_slice("=", 1)):
		_lesson._choose("thing" if _lesson.lesson.step().tap else "next")
	shot_ready = past / 30 > int(pose.get_slice("=", 1))


## Screenshots of the lesson about the inventory: "lesson=3" at its fourth step, "lesson_bare=4" with no shirt on, "lesson_sword=5" about a third weapon.
func _stage_lesson() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames == 3:
		_equipment.apply_dict(Equipment.NOTHING)
		_equipment.take("short_sword")
		_equipment.take_shield(Mission.SHIELD)
		if pose.begins_with("lesson_bare"):
			_equipment.wear(_world, "ragged_shirt", false)
		if pose.begins_with("lesson_sword"):
			_equipment.take("bow")
		_equipment.found.append("longsword" if pose.begins_with("lesson_sword") else Rescue.TUNIC)
		apply_equipment(true)
		start_gear_lesson()
	var past := _smoke_frames - 30
	if past >= 0 and past % 30 == 0 and past / 30 < int(pose.get_slice("=", 1)):
		_lesson._choose("thing" if _lesson.lesson.step().tap else "next")
	shot_ready = past / 30 > int(pose.get_slice("=", 1))


## Screenshots of the tutorial: "tip=spin=1.8" shows that tip, so many seconds into its scene;
## "hero_menu" the character screen as it opens, "settings" the settings.
func _stage_tip() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames == 3 and pose.begins_with("tip"):
		show_tip(pose.get_slice("=", 1))
	elif _smoke_frames == 3:
		_world.tips.on = true
		for id: String in ["swing", "dash", "spin"]:
			_world.tips.seen[id] = true
		_world.leveling.restore(4, 100, 400)
		open_book()
		if pose == "settings":
			_stats._choose("settings")
	shot_ready = _smoke_frames > 5 and (not _tip.open or _tip.at(pose.get_slice("=", 2).to_float()))


## "kid_hail" (it runs up), "kid_ask" (it waits to be spoken to), "kid_met", "kid_lead", "kid_call" (the hero strayed), "kid_play" (with the pet), "kid_home" (beside
## the neighbor).
func _pose_child(what: String, home: Homestead) -> void:
	var m := _world.mission
	var kid := m.child
	var p := _world.player
	if what in ["kid_play", "kid_home"]:
		if _smoke_frames == 20:
			m.quest.stage = "done" if what == "kid_play" else "search"
			m.rescue.step = Rescue.Step.HOME if what == "kid_play" else Rescue.Step.GUARDED
			if what == "kid_play":
				p.x -= 74.0
				p.y -= 10.0
			_world.camera = Vector2(p.x, p.y)
		shot_ready = _smoke_frames > 60 and (what == "kid_home" or kid._round >= 1 and (kid._rest > 0.9 if face_override == "up" else kid._round_time > 0.5 and kid._round_time < 1.2))
		_frozen = shot_ready
		return
	if what == "kid_hail":
		shot_ready = kid.at.distance_to(kid._point(0.0)) > 20.0
		_frozen = shot_ready
		return
	if _smoke_frames < 20:
		return
	if kid.step == MissionChild.Step.WAITING and kid.is_asking(_world) and what == "kid_ask":
		shot_ready = m.bark_left > 0.0 and m.bark_left < 3.0
		_frozen = shot_ready
		return
	if kid.step == MissionChild.Step.WAITING and m.talk == null and kid.is_asking(_world):
		m.start(_world)
	if kid.step == MissionChild.Step.WAITING and m.talk != null:
		if what == "kid_met":
			_talk.hurry()
			while not m.talk.is_last():
				m.next(_world)
			shot_ready = _smoke_frames > 70
			return
		while m.talk != null and what != "kid_ask":
			if m.talk.is_last() and not m.talk.ids.is_empty():
				m.choose(_world, 0)
			else:
				m.next(_world)
	if kid.step == MissionChild.Step.LEADING and not _frozen:
		var to := kid.on_map(_world) - Vector2(p.x, p.y)
		if what == "kid_call" and kid._along > 60.0:
			to = Vector2(60.0, -20.0)
		if to.length() > 40.0 and not kid.is_calling:
			p.x += to.normalized().x * 1.6
			p.y += to.normalized().y * 1.6
			p.aim = to.normalized()
		shot_ready = kid._call_time > MissionChild.TURNS + 0.1 if what == "kid_call" else kid._along > 260.0
		_frozen = shot_ready


const RESCUE_POSES: Array[String] = ["warn", "charge", "dazed", "sniff", "friend", "follow"]


func _pose_rescue(what: String, home: Homestead) -> void:
	var r := _world.mission.rescue
	var p := _world.player
	var hero := Vector2(p.x, p.y)
	_world.player.aim = Vector2.UP
	if what == "guardian":
		for e: Actors.Enemy in _world.enemies:
			if e.def.id == Rescue.GUARDIAN and _smoke_frames == 20:
				e.x = p.x + 40.0
				e.y = p.y - 2.0
				e.fist_state = Actors.Enemy.FistState.SWING
				e.fist_time = e.def.fist.swing_time * 0.4
				e.fist_dir = Vector2.LEFT
				e.facing_left = true
				p.aim = Vector2.RIGHT
				_frozen = true
		return
	if what == "sits" or what.begins_with("rise_"):
		# Sitting there, or that many hundredths of the way up.
		for e: Actors.Enemy in _world.enemies:
			if e.def.id == Rescue.GUARDIAN:
				e.woken = what != "sits"
				e.risen = 0.0 if what == "sits" else int(what.get_slice("_", 1)) / 100.0
				e.x = p.x + 40.0
				e.y = p.y + 6.0
				if _smoke_frames > 20:
					_frozen = true
		return
	if what == "pots":
		# Two of them just struck.
		if not _world.map.pots.is_empty() and _world.pots.broken.is_empty():
			var there := _world.map.pots.keys()
			there.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).distance_to(home.arena()) < Vector2(b).distance_to(home.arena()))
			p.hp = 1
			r.step = Rescue.Step.UNLOCKED
			_world.enemies.clear()
			for tile: Vector2i in [there[0], there[1]]:
				_world.pots.smash(_world, tile)
			var at := Mission._spot(_world, there[0])
			p.x = at.x + 20.0
			p.y = at.y - 4.0
			_world.camera = Vector2(p.x, p.y)
		for tile: Vector2i in _world.pots.broken:
			# The shards still about, the heart up.
			shot_ready = shot_ready or _world.time - float(_world.pots.broken[tile]) > 0.25
		_frozen = shot_ready
		return
	if what.begins_with("fall_"):
		# The guardian that many hundredths of the way through falling apart; from 100 on the chest flying out.
		var part := int(what.get_slice("_", 1)) / 100.0
		if _smoke_frames == 20:
			for e: Actors.Enemy in _world.enemies.duplicate():
				if e.def.id == Rescue.GUARDIAN:
					e.x = p.x + 34.0
					e.y = p.y + 8.0
					_world.enemies.erase(e)
					_world.mission.rescue.beaten(_world, e)
					_world._start_boss_fall(e)
		elif _smoke_frames > 20:
			if (_world.boss_fall != null and _world.boss_fall.progress() >= part) or r._flown >= part - 1.0 and _world.boss_fall == null:
				_frozen = true
				shot_ready = true
		return
	if what.begins_with("pet_"):
		# The pet beside the hero where this ground is: "pet_shallow", "pet_deep", "pet_tall_grass"...
		if _smoke_frames == 26:
			var map := _world.map
			var spot := Vector2i((hero / GridPhysics.TILE).floor())
			var least := INF
			for i: int in map.width * map.height:
				var at := Vector2i(i % map.width, i / map.width)
				var far := Vector2(at - Vector2i((hero / GridPhysics.TILE).floor())).length()
				if far < least and map.ground_at(at.x, at.y) != null and map.ground_at(at.x, at.y).id == what.trim_prefix("pet_"):
					least = far
					spot = at
			r.step = Rescue.Step.FRIEND
			r.mood = Rescue.Mood.WITH_HERO
			r._placed = true
			r._put((Vector2(spot) + Vector2(0.5, 0.5)) * GridPhysics.TILE)
			r.vx = 60.0
			r.stride = 9.0
			_world.camera = Vector2(r.x, r.y)
			p.x = r.x - 26.0
			p.y = r.y
			_frozen = true
			shot_ready = true
		return
	if _smoke_frames == 20:
		if not what.begins_with("chest"):
			_equipment.take_shield(Mission.SHIELD)
			_equipment.take_armor(Rescue.TUNIC)
			apply_equipment(true)
		_world.enemies.clear()
		r.step = Rescue.Step.BEATEN
		r.chest = home.arena() + Vector2i(1, -2)
		if what.begins_with("chest"):
			_world.corpses.append(Actors.Corpse.new(p.x - 34.0, p.y + 44.0, _world.def_by_id(Rescue.GUARDIAN), false))
	if _smoke_frames < 20 or what == "chest":
		return
	if what.begins_with("chest_"):
		# The same with "chest_look" (closer, at its number: "chest_look1"); "chest_lesson2" the tutorial at its third step.
		if _smoke_frames == 24:
			_world.tips.restart(what.begins_with("chest_lesson"))
			_world.mission.start(_world)
		var number := int(what.right(1))
		if _smoke_frames == 30 and what.begins_with("chest_look"):
			_chest.look_at_thing(number)
		var past := _smoke_frames - 40
		if _lesson.open and past >= 0 and past % 30 == 0 and past / 30 < number:
			_lesson._choose("thing" if _lesson.lesson.step().tap else "next")
		shot_ready = _smoke_frames > 50 + 30 * number
		return
	if what.begins_with("ice"):
		_pose_ice(what, home)
		return
	r.step = Rescue.Step.BEATEN if what == "gate" else Rescue.Step.UNLOCKED
	r._placed = true
	if what == "gate":
		shot_ready = _smoke_frames > 60 and r.called > 0.3 and r.called < 1.5
		_frozen = shot_ready
	var moods: Dictionary = {"warn": Rescue.Mood.WARNING, "charge": Rescue.Mood.CHARGING, "dazed": Rescue.Mood.DAZED, "sniff": Rescue.Mood.SNIFFING, "friend": Rescue.Mood.HAPPY, "follow": Rescue.Mood.WITH_HERO}
	if what == "reunion":
		r.step = Rescue.Step.HOME
		if _smoke_frames == 24:
			_world.mission.quest.stage = "search"
			_world.mission.start(_world)
		if _talk.open:
			_talk.hurry()
	elif what != "gate" and _smoke_frames == 26:
		var off: Dictionary = {"warn": 48.0, "charge": 34.0, "dazed": 26.0, "sniff": 19.0, "friend": 20.0, "follow": 24.0}
		p.aim = Vector2.RIGHT
		p.facing_left = false
		r._put(hero + Vector2(float(off[what]), 0.0))
		r.faces_left = true
		r.mood = moods[what]
		r.mood_time = 1.35
		r.vx = -Rescue.CHARGE_SPEED if what == "charge" else 0.0
		r.stride = 9.0
		if what == "friend":
			r.step = Rescue.Step.FRIEND
		if what == "dazed":
			p.shield_flash = 0.1
		_frozen = true
		shot_ready = true


## The frozen gate: "ice" (just seen), "ice_chip" (a sword), "ice_cast" (the bolt flies), "ice_mid", "ice_thin", "ice_gone".
func _pose_ice(what: String, home: Homestead) -> void:
	var r := _world.mission.rescue
	var ice := r.ice
	if _smoke_frames == 20:
		r.step = Rescue.Step.BEATEN if what in ["ice", "ice_chip"] else Rescue.Step.OPENED
		_equipment.carry("short_sword" if what in ["ice", "ice_chip"] else Rescue.WAND, "bow")
		apply_equipment(true)
		_world.player.aim = Vector2(0, 1)
		var at := Mission._spot(_world, home.den.doorstep().position) + Vector2(8.0, 10.0 if what == "ice_chip" else -44.0 if what == "ice_cast" else -12.0)
		_world.player.x = at.x
		_world.player.y = at.y
		r._calls_in = 99.0
		ice.left = {"ice_mid": 2.0, "ice_thin": 1.0, "ice_gone": 1.0}.get(what, DenIce.THICK)
	elif _smoke_frames == 40 and what in ["ice_chip", "ice_cast", "ice_gone"]:
		_world.mission.bark_left = 0.0
		_world.queue_attack()
	var arrows := _world.arrows
	shot_ready = _world.mission.bark_left > 0.0 and _smoke_frames > 60 if what in ["ice", "ice_mid", "ice_thin"] else ice.since_hit < INF and ice.since_hit > 0.05 if what == "ice_chip" else ice.since_gone < INF and ice.since_gone > 0.3 if what == "ice_gone" else not arrows.is_empty() and arrows[0].range_left < 145.0
	_frozen = shot_ready


## "camp" (the hunter has something to say), "camp_talk", "camp_shoot" (an arrow flies), "camp_fall", "camp_down".
func _pose_camp(what: String) -> void:
	var m := _world.mission
	var p := _world.player
	m.bark_left = 0.0
	if what == "camp_talk":
		if _smoke_frames == 24:
			m.quest.stage = "search"
			_world.mission.start(_world)
		for _i: int in 2 if _smoke_frames == 30 else 0:
			m.quest.next(_world)
		if _talk.open:
			_talk.hurry()
		shot_ready = _smoke_frames > 60
		return
	if what != "camp" and _smoke_frames == 24:
		m.hunter.ask(_world)
		p.aim = Vector2.UP
		_world.press_attack()
		_world.release_attack()
	var done := m.hunter.since
	shot_ready = (_smoke_frames > 60) if what == "camp" else (not _world.arrows.is_empty() and _world.arrows[0].range_left < 150.0) if what == "camp_shoot" else m.hunter.is_down and (done > 0.2 if what == "camp_fall" else m.talk != null)
	_frozen = shot_ready and what != "camp_down"


func _pose_ox(what: String, home: Homestead) -> void:
	var m := _world.mission
	var p := _world.player
	if _smoke_frames == 20:
		m.cart.ice.left = 0.0
		m.cart.is_done = true
		if what in ["ask", "home"]:
			m.carter_offers(_world)
		if what == "ask":
			m.errand.open(_world, "carter")
			_world.mission.next(_world)
			return
		m.carter_offers(_world)
		m.errand.mark(_world, "ox")
		m.errand.mark(_world, "cart")
		m.errand.stage = "going"
	if _smoke_frames == 24 and what in ["free", "walk", "home"]:
		for i: int in home.ox_foes.size():
			m.ox.beaten.append(i)
		_world.enemies.clear()
	if what == "home" and _smoke_frames == 26:
		m.ox.step = StrayOx.Step.HOME
		m.ox.at = Vector2.ZERO
	if what == "walk" and _smoke_frames == 26:
		m.ox.step = StrayOx.Step.FREE
		m.ox.mood = StrayOx.Mood.WALKING
	if what == "walk" and _smoke_frames > 26:
		p.x += 1.2
	if _talk.open:
		_talk.hurry()
	shot_ready = _smoke_frames > (100 if what in ["fight", "home"] else 70)
	_frozen = shot_ready


## On the way to town: "road_camp" (the hunter there), "road_cart" (the carter), "road_ask" (what they say), "road_cast",
## "road_free" and "road_come" (the hunter walks up to the hero in town); "road_ox_ask" (the carter asks), "road_ox" (slimes around the ox),
## "road_ox_fight", "road_ox_free", "road_ox_walk" and "road_ox_home".
func _pose_road(what: String) -> void:
	var m := _world.mission
	var home := _world.land.store.start_home()
	m.hunter.by_road = what == "road_camp"
	if what.begins_with("road_ox"):
		_pose_ox(what.trim_prefix("road_ox").trim_prefix("_"), home)
		return
	if _smoke_frames == 20 and what in ["road_ask", "road_cast", "road_free"]:
		if what == "road_ask":
			m.start(_world)
		else:
			_equipment.carry(Rescue.WAND, "short_sword")
			apply_equipment(true)
			m.quest.facts.append("carter_asked")
			m.cart.ice.left = 1.0 if what == "road_free" else DenIce.THICK
	elif _smoke_frames == 30 and what in ["road_cast", "road_free"]:
		m.bark_left = 0.0
		_world.queue_attack()
	elif _smoke_frames == 30 and what == "road_ask":
		m.quest.next(_world)
	if _talk.open:
		_talk.hurry()
	var arrows := _world.arrows
	match what:
		"road_cast":
			shot_ready = not arrows.is_empty() and arrows[0].range_left < 165.0
		"road_free":
			shot_ready = m.cart.ice.since_gone < INF and m.cart.ice.since_gone > 0.3
		"road_come":
			shot_ready = m.caller.who != "" and m.bark_left > 0.0 and m.caller.at.distance_to(Vector2(_world.player.x, _world.player.y) + Vector2(_world.map.origin * GridPhysics.TILE)) < 45.0
		_:
			shot_ready = _smoke_frames > 90
	_frozen = shot_ready


## Screenshots of the first neighbor (with --seed and --hero): "home=sign", "sign_read", "yard", "hello", "storm"
## and "loss" (what they say), "offer" (the answers), "lesson", "again", "map", "mini", "ruins", "quests";
## "map_back", "mini_back", "quests_back" the same with the pet on the way home, "quests_done" after that,
## "yard_news" when it can be turned in, "mini_near" a little way from the ruins;
## "guardian", "sits", "rise_NN", "pots", "chest", "chest_read", "gate", "charge", "dazed", "sniff", "friend", "follow", "reunion" for [Rescue]; "ice_..." for [method _pose_ice]; "wake", "wake_talk", "wake_up" for [Recovery]; "trip", "trip_talk", "trip_map", "trip_mini", "trip_quests", "trip_show" (its SHOW MAP) for the way to town; "kid_..." for [method _pose_child]; "camp_..." for [method _pose_camp]; "road_..." for [method _pose_road].
func _stage_home() -> void:
	tuning().opening_scene = false
	tuning().show_debug_overlay = false
	tuning().animal_count = 0
	tuning().enemy_count = 0
	tuning().warp_map = false
	_end_opening()
	if _starting or _world.land.loading:
		_smoke_frames = 2
		return
	_cinematic.stop()
	var what := pose.get_slice("=", 1)
	var back := what.ends_with("_back")
	var near := what.ends_with("_near")
	var over := what.ends_with("_done")
	var news := what.ends_with("_news")
	what = what.trim_suffix("_back").trim_suffix("_near").trim_suffix("_done").trim_suffix("_news")
	var m := _world.mission
	var home := _world.land.store.start_home()
	if home == null:
		push_error("SCRIPT ERROR: no home in this world")
		get_tree().quit()
		return
	if _smoke_pose_at < 0.0:
		_smoke_pose_at = 0.0
		_equipment.take("short_sword")
		if what in ["camp_shoot", "camp_fall", "camp_down"]:
			_equipment.carry("bow", "short_sword")
			_equipment.arrow_index = 0
		apply_equipment(true)
		var town := _world.land.store.plan.first_town(_world.land.store.plan.people)
		var on_road: Dictionary[String, Vector2i] = {"road_camp": home.road_hunter + Vector2i(2, -2), "road_ox_ask": home.carter + Vector2i(0, -2), "road_ox_home": home.carter + Vector2i(1, -3), "road_ox": home.ox + Vector2i(-5, -1), "road_ox_fight": home.ox + Vector2i(-3, -2), "road_ox_free": home.ox + Vector2i(-3, -1), "road_ox_walk": home.ox + Vector2i(-4, -2), "road_cart": home.carter + Vector2i(0, -3), "road_ask": home.carter + Vector2i(0, -2), "road_cast": home.cart.position + Vector2i(1, -4), "road_free": home.cart.position + Vector2i(1, -3)}
		var to := on_road[what] if on_road.has(what) else _world.land.store.plan.site_of(town).position + Vector2i(TownSite.SQUARE.floor()) + Vector2i(0, -5) if what == "road_come" else home.hunter + (Vector2i(2, -1) if what != "camp_talk" else Vector2i(0, -2)) if what.begins_with("camp") else home.road[0] if what in ["kid_hail", "kid_ask", "kid_met", "kid_lead", "kid_call"] else home.post + Vector2i(1, -1) if what.begins_with("sign") else home.arena() + Vector2i(0, 1) if what in ["guardian", "sits"] or what.begins_with("fall_") or what.begins_with("rise_") else home.arena() + Vector2i(0, -3) if what in ["ruins", "pots"] or what.begins_with("chest") else home.den.doorstep().position if what == "gate" or what.begins_with("ice") else home.den.corner + Vector2i(7, 3) if what in RESCUE_POSES else home.person + Vector2i(0, -2) if what == "reunion" else home.house.hearth_side() if what == "inside" else home.house.doorstep().position if what == "door" else home.person + (Vector2i(3, -1) if what == "yard" else Vector2i(0, -2))
		_smoke_frames = 2
		warp_to(to)
		return
	_world.tips.on = false
	if what.begins_with("kid"):
		_pose_child(what, home)
		return
	if what.begins_with("camp"):
		_pose_camp(what)
		return
	if what.begins_with("road"):
		_pose_road(what)
		return
	if m.child.step == MissionChild.Step.WAITING:
		# Not what these are about.
		m.child.reset()
		m.child.step = MissionChild.Step.HOME
	var up_to: int = {"hello": 0, "answers": 0, "met": 0, "storm": 1, "loss": 2, "offer": 2}.get(what, 9)
	if what in RESCUE_POSES or what.begins_with("fall_") or what.begins_with("rise_") or what.begins_with("pet_") or what in ["guardian", "sits", "pots", "gate", "reunion"] or what.begins_with("chest") or what.begins_with("ice"):
		_pose_rescue(what, home)
		return
	if what.begins_with("gift"):
		# What a talk gives: "gift" the neighbor's shield, "gift_look" closer, "gift_bow" two things.
		if _smoke_frames == 20:
			_equipment.apply_dict(Equipment.NOTHING)
			var got: Array[String] = ["bow", "arrows"]
			m.quest._say(_world, "hunter_town" if what == "gift_bow" else "person", "bow" if what == "gift_bow" else "accepted", got if what == "gift_bow" else ([] as Array[String]))
			m.talk.page = m.talk.gifts_page
		if _talk.open:
			_talk.hurry()
			if what == "gift_look" and _smoke_frames == 40:
				_talk._choose("gift:" + Mission.SHIELD)
		shot_ready = _smoke_frames > 60
		return
	if what.begins_with("trip"):
		# The quest to the first big town: offered ("trip", "trip_talk"), and taken on ("trip_map", "trip_mini", "trip_quests", "trip_show").
		if _smoke_frames == 20:
			m.child.step = MissionChild.Step.HOME
			m.rescue.step = Rescue.Step.HOME
			m.quest.stage = "done"
			m.quest.marked.assign(["home", "ruins"])
		m.bark_left = 0.0
		if _smoke_frames == 30 and what != "trip":
			m.start(_world)
			for k: int in 3 if what != "trip_talk" else 0:
				m.next(_world)
				m.choose(_world, 0)
		if _talk.open:
			_talk.hurry()
		if _smoke_frames == 45 and what == "trip_map":
			open_map()
		if _smoke_frames == 45 and what in ["trip_quests", "trip_show"]:
			open_book("quests")
		if _smoke_frames == 50 and what == "trip_show":
			_quests._choose("map")
		shot_ready = _smoke_frames > 80
		return
	if what in ["wake", "wake_talk", "wake_up"]:
		if m.quest.stage == "new" and _smoke_frames == 20:
			m.quest.stage = "search"
			m.quest.marked.assign(["home", "ruins"])
			_world.respawn.died(_world)
		var bed := m.recovery
		if what == "wake_up" and _talk.open:
			m.next(_world)
		if _talk.open:
			_talk.hurry()
		shot_ready = bed.in_bed and bed.age > Recovery.DARK.y if what == "wake" else m.talk != null and _smoke_frames > 60 and bed.age >= Recovery.SLEEPS and _talk.top < INF if what == "wake_talk" else bed.nursing and not bed.in_bed and _smoke_frames > 200
		_frozen = shot_ready and what == "wake"
		return
	if _smoke_frames == 20 and what not in ["yard", "ruins", "sign", "inside", "door"]:
		m.start(_world)
		if what in ["lesson", "map", "mini", "again", "quests"]:
			for k: int in 40:
				if m.talk == null:
					break
				if m.talk.is_last() and not m.talk.ids.is_empty():
					m.choose(_world, 0)
				else:
					m.next(_world)
		elif what != "sign_read":
			var done := 0
			while m.talk != null and done < up_to:
				if not m.talk.is_last():
					m.next(_world)
				else:
					m.choose(_world, 0)
					done += 1
			while what != "hello" and m.talk != null and not m.talk.is_last():
				m.next(_world)
			if what == "met":
				# The hero says who they are (--hero=female,elf,7,Aria).
				m.choose(_world, m.talk.ids.find("name"))
	if what in ["map", "mini", "again", "quests"]:
		m.lesson = false
	if back and _smoke_frames == 24:
		m.rescue.step = Rescue.Step.FRIEND
		_place_hero(Vector2(home.arena() + Vector2i(0, -4) - _world.map.origin))
	if near and _smoke_frames == 24:
		_place_hero(Vector2(home.arena() + Vector2i(9, -12) - _world.map.origin))
	if news and _smoke_frames == 24:
		m.rescue.step = Rescue.Step.HOME
		m.quest.stage = "search"
		m.quest.marked.assign(["home", "ruins"])
	if over and _smoke_frames == 24:
		m.rescue.step = Rescue.Step.HOME
		m.quest.stage = "done"
	if what == "quests" and _smoke_frames == 40:
		open_book("quests")
	if what == "again" and _smoke_frames == 30:
		m.start(_world)
	if what == "map" and _smoke_frames == 34:
		# As if they had walked here.
		var chart := _world.chart
		for tile: Vector2i in home.road:
			for k: int in 15 * 15:
				var d := Vector2i(k % 15 - 7, k / 15 - 7)
				var c := tile + d - _world.map.origin
				var i := c.y * _world.map.width + c.x
				if d.length() < 7.5 and Rect2i(0, 0, _world.map.width, _world.map.height).has_point(c) and chart.state[i] != WorldChart.SEEN:
					chart.state[i] = WorldChart.SEEN
					chart.found.append(i)
	if what == "map" and _smoke_frames == 40:
		open_map()
	if _talk.open and _smoke_frames > 24:
		_talk.hurry()
	if what == "lesson":
		# From the side, where the shield shows.
		if _smoke_frames == 21:
			_world.player.x += 40.0
			_world.player.y = m.person_at(_world).y
			_world.player.aim = Vector2.LEFT
			_world.player.facing_left = true
		shot_ready = shot_ready or m.blocked > 0 and not _world.shots.is_empty() and _world.shots[0].range_left < 62.0
		_frozen = shot_ready
		return
	if news:
		# Nobody talks over the picture.
		m.bark_left = 0.0
	shot_ready = _smoke_frames > (150 if news else 70)


## Screenshots of the first beach (with --seed): "cove=sword" by the sword, "cove=armed" just after taking it,
## a piece of the way out ("cove=gate", "cove=crabs", "cove=mud"...), "cove=reef" by the rocks in the sea, or "cove=ambush", "cove=closing": the crabs
## coming out of the sand and closing in.
func _stage_cove() -> void:
	tuning().opening_scene = false
	tuning().show_debug_overlay = false
	_end_opening()
	if _starting or _world.land.loading:
		_smoke_frames = 0
		return
	_cinematic.stop()
	var what := pose.get_slice("=", 1)
	var cove := _world.map.cove
	if _smoke_frames == 5 and cove != null:
		var off := Vector2(_world.map.origin)
		if what == "sword" or what == "armed":
			_place_hero(_world.land.store.start_scene().loot_at - off + (Vector2.ZERO if what == "armed" else Vector2(1.7, -0.7)))
		else:
			what = "hollow" if what == "ambush" or what == "closing" else "bank" if what == "muddy" else what
			_equipment.take("short_sword")
			apply_equipment(true)
			var middle := Vector2.ZERO
			var n := 0
			if what == "reef":
				# By the first of its boulders.
				for prop: Scenery.Prop in _world.map.props:
					if prop.def.id.begins_with("reef_boulder"):
						middle = prop.at + Vector2(0.5, 0.5)
						break
				var near := Vector2.INF
				for i: int in cove.cells.size():
					var at := Vector2(cove.corner + Vector2i(i % cove.size.x, i / cove.size.x)) + Vector2(0.5, 0.5)
					var cell := Vector2i((at - off).floor())
					if cove.cells[i] == Cove.BEACH and not _world.map.is_solid(cell.x, cell.y) and at.distance_to(middle) < near.distance_to(middle):
						near = at
				middle = near
				n = 1
			for y: int in cove.size.y:
				for x: int in cove.size.x:
					if cove.piece_at(cove.corner + Vector2i(x, y)) == what:
						middle += Vector2(cove.corner) + Vector2(x + 0.5, y + 0.5)
						n += 1
			middle /= maxi(1, n)
			if what == "above":
				# Between the beach and the way out, to see it all (2400x2400 with --set=viewTiles=76 --set=sightOutdoors=0).
				middle = (Vector2(_world.land.store.start_scene().center) + Vector2(cove.exit)) / 2.0
			if what == "gate":
				# On the beach in front of it.
				for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					if cove.piece_at(Vector2i((middle + d * 3.0).floor())) == "beach":
						middle += d * 2.6
						break
			_place_hero(middle - off)
			if pose.ends_with("muddy"):
				_world.mud.coat = 1.0
				_world.swim.reset()
	_frozen = _smoke_frames > (28 if what == "ambush" else 110 if what == "closing" else 60)
	# Long enough for the zone's name to be gone.
	shot_ready = _frozen and _smoke_frames > 64


## Screenshots of the world's first dungeon: "land_dungeon" in front of its hill,
## "land_dungeon_mouth" just inside, "land_dungeon_hall" in the hall, "land_dungeon_below" at
## the foot of the stairs, "land_dungeon_back" outside again, "land_dungeon_map" and
## "land_dungeon_map_surface" the full map opened on B1, "land_dungeon_hall_map" in the hall.
## "land_mountain" = the first mountain dungeon, "land_mountain=1" its second cave (and so on),
## "land_mountain_mouth=1" and "land_mountain_in=1" just inside and further in,
## "land_mountain_in_map" the full map there.
func _stage_land_dungeon() -> void:
	if _world.land == null:
		return
	tuning().show_debug_overlay = false
	tuning().enemy_count = 0
	var in_hall := pose.ends_with("_hall") or pose.ends_with("_hall_map")
	var on_map := pose.ends_with("_map") or pose.ends_with("_map_surface")
	var below := pose.ends_with("_below") or on_map and not in_hall
	var plan := _world.land.store.plan
	if _smoke_frames == 60:
		warp_to(plan.tile_of(plan.features[0].cell))
	if _smoke_frames < 200 or _world.land.loading:
		return
	_world.clear_enemies()
	if _smoke_frames == 200 and not _world.map.stairs.is_empty():
		var s := _world.map.stairs[0]
		var to := Vector2(s.site.front() - _world.map.origin) + Vector2(1.0, -0.5)
		var path: Array[Vector2] = [to]
		if pose != "land_dungeon":
			path.append(to + Vector2(0.1, 5.2))
		if in_hall or below or pose.ends_with("_back"):
			path.append(Vector2(s.outside(false) / GridPhysics.TILE))
		for at: Vector2 in path:
			_place_hero(at)
			_world.update_sight()
		if below or pose.ends_with("_back"):
			var middle := Vector2(s.rect(false).position) + Vector2(Stairwell.SIZE.x / 2.0, Stairwell.LANDING_ROW + 1.0)
			_place_hero(middle + Vector2(-0.5 if s.flip else 0.5, 0.0))
			Stairwell.update(_world)
	elif _smoke_frames == 210 and below:
		_place_hero(_world.map.stairs[0].outside(true) / GridPhysics.TILE + Vector2(0.0, 0.5))
	elif _smoke_frames == 210 and pose.ends_with("_back"):
		var up := _world.map.stairs[0]
		var middle := Vector2(up.rect(true).position) + Vector2(Stairwell.SIZE.x / 2.0, Stairwell.LANDING_ROW + 1.0)
		_place_hero(middle - Vector2(-0.5 if up.flip else 0.5, 0.0))
		Stairwell.update(_world)
	elif _smoke_frames == 220 and pose.ends_with("_back"):
		_place_hero(Vector2(_world.map.stairs[0].site.front() - _world.map.origin) + Vector2(1.0, -0.5))
	elif _smoke_frames == 300 and on_map:
		open_map()
		if pose.ends_with("_surface"):
			_map.show_level(MapView.SURFACE)
	shot_ready = _smoke_frames > 480


## Screenshots of a town, "land_town=<people>,<where>" (or "<people>:<n>", their nth town from 0): square, edge (half of its circle off a narrow screen), sign, shop, south, or a
## role with a storey ("inn1") or with whoever is there talking ("inn_talk"). A third word "food" or "drunk": what the hero carries.
func _stage_town() -> void:
	if _world.land == null:
		return
	tuning().show_debug_overlay = false
	tuning().enemy_count = 0
	tuning().animal_count = 0
	_world.tips.on = false
	var parts := pose.trim_prefix("land_town=").split(",")
	var where := parts[1] if parts.size() > 1 else "square"
	var store := _world.land.store
	if _smoke_frames == 60:
		var who := parts[0].get_slice(":", 0)
		var theirs := store.plan.features.filter(func(f: WorldPlan.Placed) -> bool: return f.people == who and f.site == store.towns.size)
		var nth := int(parts[0].get_slice(":", 1)) if ":" in parts[0] else 0
		var chosen: WorldPlan.Placed = theirs[mini(nth, theirs.size() - 1)]
		warp_to(store.plan.site_of(chosen).position + Vector2i(36, 30))
	if _smoke_frames < 200 or _world.land.loading:
		return
	_world.clear_enemies()
	var town := _world.map.towns[0]
	if _smoke_frames == 200:
		var to := Vector2(town.heart) + Vector2(0.5, -1.0)
		var storey := 0
		if where == "sign":
			to = Vector2(town.signs[-1].at) + Vector2(0.5, -1.0)
		elif where == "edge":
			to = Vector2(town.heart) + Vector2(9.5, -3.5)
		elif where == "south":
			to = Vector2(town.corner) + Vector2(36.0, 7.0)
		elif where == "behind":
			var home := town.houses[0] as HomeSite
			to = Vector2(home.corner) + Vector2(home.plan.size.x / 2.0, home.plan.size.y + 0.5)
		elif where == "shop":
			to = Vector2(town.signs[1].at) + Vector2(0.5, -1.0)
		elif where != "square" and where != "all":
			storey = int(where.right(1)) if where.right(1).is_valid_int() else 0
			var role := where.trim_suffix("1").trim_suffix("_talk")
			var house := town.houses.filter(func(h: HomeSite) -> bool: return h.role == role and h.plan.levels() > storey)[0] as HomeSite
			to = Vector2(house.hearth_side()) + Vector2(0.5, 0.5)
			if where.ends_with("_talk"):
				to = Vector2(house.corner + house.plan.people[0].at) + Vector2(0.5, -1.5)
			if storey > 0:
				var f := house.plan.flights[0]
				_place_hero(Vector2(house.corner + f.foot().position - _world.map.origin) + Vector2(1.0, 0.5))
				_world.update(0.0)
				_world.resume_storey(house, storey, (Vector2(house.corner + f.top().position - _world.map.origin) + Vector2(1.0, 0.5)) * GridPhysics.TILE)
		if storey == 0:
			_place_hero(to - Vector2(_world.map.origin))
	if parts.size() > 2 and parts[2] == "steer":
		# The thumb far off its joystick.
		if _smoke_frames >= 235:
			_move_index = 0
			_anchor = Vector2(_layout.home_x, _layout.home_y) + Vector2(60.0, -50.0)
			_move_pos = _anchor + Vector2(400.0, -260.0)
	elif _smoke_frames == 220 and parts.size() > 2:
		# "food": something of everything, in its panel ("pouch": closed, "swap": closed, with a bow as well); "drunk": after three drinks, "bite": tea just drunk.
		for food: FoodDef in _foods:
			_world.provisions.add(_world, food, _tales.food_name(town.story, food))
		_world.gains.clear()
		if parts[2] == "swap":
			_equipment.carry("storm_sword", "bow")
			apply_equipment(true)
		_food_open = parts[2] not in ["pouch", "swap", "bite"]
		_world.provisions.tipsy = 3.0 if parts[2] == "drunk" else 0.0
	if _smoke_frames == 235 and parts.size() > 2 and parts[2] == "bite":
		_world.player.hp = 2
		_world.provisions.eat(_world, _world.provisions.held[2])
	if _smoke_frames == 230 and where.ends_with("_talk"):
		_world.mission.start(_world)
	if _smoke_frames > 240 and _talk.open:
		_talk.hurry()
	if _smoke_frames == 210 and where != "square":
		_cinematic.stop()
		_world.cues.clear()
	shot_ready = _smoke_frames > 262


## Screenshots of a fort, "land_fort=<where>": front, yard, behind (the front building hides the hero), passage, or a kind of room
## ("hall", or "hall2" for the second).
func _stage_land_fort() -> void:
	if _world.land == null:
		return
	tuning().show_debug_overlay = false
	tuning().enemy_count = 0
	if _smoke_frames == 60:
		for f: WorldPlan.Placed in _world.land.store.plan.features:
			if f.feature == FortSite.SHAPE:
				warp_to(_world.land.store.plan.tile_of(f.cell))
				break
	if _smoke_frames < 200 or _world.land.loading:
		return
	_world.clear_enemies()
	if _smoke_frames == 200 and not _world.map.forts.is_empty():
		var site := _world.map.forts[0]
		var plan := site.plan
		var where := pose.get_slice("=", 1)
		print("SCREENSHOT fort %s, %d storeys" % [plan.size, plan.levels()])
		var corner := Vector2(site.corner - _world.map.origin)
		var at := Vector2(plan.gate + 1, -3.0)
		var storey := 0
		if where == "passage":
			at.y = 4.0
		elif where == "yard":
			at.y = plan.size.y * 0.4
		elif where == "behind":
			# In the yard, right behind the front building.
			at.y = range(1, plan.size.y).filter(func(y: int) -> bool: return plan.at(Vector2i(plan.gate + 1, y), 0) == FortPlan.OPEN)[0] + 0.5
		else:
			var nth := where.right(1).to_int() if where.right(1).is_valid_int() else 1
			for room: FortPlan.Room in plan.rooms:
				if room.kind == where.rstrip("0123456789"):
					nth -= 1
					if nth == 0:
						storey = room.level
						at = Vector2(room.rect.position) + Vector2(room.rect.size.x / 2.0, 1.5)
						break
		for f: FortFlight in plan.flights:
			if storey > 0 and f.level == storey - 1:
				_place_hero(corner + Vector2(f.rect.position) + Vector2(f.rect.size) / 2.0)
				_world.climb(site, f, storey)
				break
		_place_hero(corner + at)
		_world.update_sight()
	shot_ready = _smoke_frames > 300


func _stage_land_mountain() -> void:
	if _world.land == null:
		return
	tuning().show_debug_overlay = false
	tuning().enemy_count = 0
	if _smoke_frames == 60:
		for f: WorldPlan.Placed in _world.land.store.plan.features:
			if f.feature == MountainSite.SHAPE + "_dungeon":
				warp_to(_world.land.store.plan.tile_of(f.cell))
				break
	if _smoke_frames < 200 or _world.land.loading:
		return
	_world.clear_enemies()
	if _smoke_frames == 200:
		for s: Stairwell in _world.map.stairs:
			if not s.site is MountainSite:
				continue
			var mouth := s.site.mouths()[int(pose.get_slice("=", 1)) % s.site.mouths().size() if pose.contains("=") else 0]
			print("SCREENSHOT caves: %d, this one %s into %s" % [s.site.mouths().size(), mouth.door, mouth.into])
			var door := mouth.middle() + Vector2(s.site.corner - _world.map.origin)
			_place_hero(door - Vector2(mouth.into) * 3.0)
			for deep: int in 0 if not pose.contains("_mouth") and not pose.contains("_in") and not pose.contains("_step_") else (5 if pose.contains("_in") else 2):
				_place_hero(door + Vector2(mouth.into) * deep)
				_world.update_sight()
			break
	elif _smoke_frames == 300 and pose.contains("_map"):
		open_map()
	if pose.contains("_step_"):
		# Just out of the mouth, with the eyes that many percent used to the light.
		if _smoke_frames == 480:
			for s: Stairwell in _world.map.stairs:
				if s.site is MountainSite:
					var mouth := s.site.mouths()[0]
					_place_hero(mouth.middle() + Vector2(s.site.corner - _world.map.origin) - Vector2(mouth.into) * 2.0)
					break
		shot_ready = _smoke_frames > 482 and _eyes.level * 100.0 >= pose.get_slice("=", 0).get_slice("_step_", 1).to_float()
		return
	shot_ready = _smoke_frames > 480


## "land_branches=2": beside the third lot of broken branches across a way near the start;
## "land_branches_cut=2": in the middle of clearing it.
func _stage_branches() -> void:
	tuning().enemy_count = 0
	if _smoke_frames == 60:
		var store := _world.land.store
		var left := int(pose.get_slice("=", 1))
		var first := LandChunk.of_tile(store.plan.tile_of(store.plan.start))
		for r: int in 14:
			for c: Vector2i in FortPlan._of(Rect2i(first - Vector2i(r, r), Vector2i(r * 2 + 1, r * 2 + 1))):
				if maxi(absi(c.x - first.x), absi(c.y - first.y)) != r:
					continue
				var chunk := store.chunk(c)
				for i: int in LandChunk.CELLS:
					if chunk.trees[i] == 0 or not _terrain.trees[chunk.trees[i] - 1].across:
						continue
					if left == 0:
						print("SCREENSHOT branches at %s" % (c * LandChunk.SIZE + Vector2i(i % LandChunk.SIZE, i / LandChunk.SIZE)))
						warp_to(c * LandChunk.SIZE + Vector2i(i % LandChunk.SIZE, i / LandChunk.SIZE))
						return
					left -= 1
					break
	elif _smoke_frames == 120 and pose.contains("cut"):
		for tile: Vector2i in _near_branches():
			_world.player.aim = (Vector2(tile) + Vector2(0.5, 0.5) - Vector2(_world.player.x, _world.player.y) / GridPhysics.TILE).normalized()
			# The first blow long ago, the second now.
			_world.woods._blows[tile + _world.map.origin] = tuning().branch_blows - 1
			_world.press_attack()
			_world.release_attack()
			break
	elif pose.contains("cut") and not _world.woods.splinters.is_empty() and _world.woods.splinters[0].z > 0.1:
		shot_ready = true


func _near_branches() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var at := Vector2i(floori(_world.player.x / GridPhysics.TILE), floori(_world.player.y / GridPhysics.TILE))
	for d: Vector2i in Woods.AROUND:
		if _world.map.branches_at(at.x + d.x, at.y + d.y):
			out.append(at + d)
	return out


## Screenshots of the hero swimming by a bridge, "land_bridge_swim=0,-6": the first one, 6 px before its side (from the west
## or from below; 0 = at the side, more = under it). One more number, 1: of those that lead north and south.
func _stage_under_bridge(at: PackedFloat64Array) -> void:
	tuning().enemy_count = 0
	tuning().show_debug_overlay = false
	if _smoke_frames < 60 or _world.land == null or _world.land.store == null:
		return
	shot_ready = _smoke_frames > 400 and not _world.land.loading
	var whole := _world.land.store.bridges().filter(func(b: LandMaker.Bridge) -> bool: return _world.land.store.road_wear().state_of(b) == RoadWear.WHOLE and b.ew == (at.size() < 3))
	var bridge: LandMaker.Bridge = whole[int(at[0]) % whole.size()]
	if _smoke_frames == 60:
		warp_to(bridge.deck.get_center())
	elif _smoke_frames > 60 and _world.map.windowed and not _world.land.loading:
		var t := float(GridPhysics.TILE)
		var side := Vector2(bridge.deck.position - _world.map.origin) * t
		var half := Vector2(bridge.deck.size) * t / 2.0
		var p := _world.player
		p.x = side.x + (half.x if bridge.ew else at[1])
		p.y = side.y + (at[1] if bridge.ew else half.y)
		p.aim = Vector2(0.0, 1.0) if bridge.ew else Vector2(1.0, 0.0)
		p.invulnerable = 0.0
		_world.swim.active = true
		_world.stamina.value = 100.0
		_world.enemies.clear()


## Screenshots of animals around the hero at the start of the larger world, "land_animals=<who>":
## "calm" (the shy ones), "wary" (warning the hero off), "fierce" (attacking), "marks" (yellow "!" on the right, red on the left) or "run" (all the
## four-legged ones at a run, each a bit further on in its stride).
func _stage_animals() -> void:
	if _world.land == null or _smoke_frames < 200 or _world.land.loading:
		return
	tuning().show_debug_overlay = false
	if _smoke_frames == 200:
		tuning().enemy_count = 0
		_world.clear_enemies()
		_place_hero(_open_spot(9))
		_world.update_sight()
	elif _smoke_frames == 300:
		var calm := Actors.Enemy.Mood.CALM
		var warn := Actors.Enemy.Mood.WARN
		var angry := Actors.Enemy.Mood.ANGRY
		var tucked := Actors.Enemy.Mood.TUCKED
		# Who, where from the hero (px), mood, speed.
		var staged: Dictionary = {
			"calm": [["rabbit", -34, 22, calm, 0], ["rabbit", -62, 2, calm, 120], ["field_mouse", 24, 22, calm, 0], ["field_mouse", 40, 14, calm, 90],
				["deer", 52, 46, calm, 0], ["deer", 82, 20, calm, 140], ["grouse", -28, -30, calm, 0], ["shore_crab", 30, -28, calm, 0], ["frog", 62, -34, calm, 0],
				["buck", -70, 52, calm, 0], ["wild_horse", -72, -52, calm, 0], ["goose", 2, 52, calm, 0], ["hawk", 34, 30, calm, 60]],
			"wary": [["buck", -48, 30, warn, 0], ["mountain_goat", 52, 34, warn, 0], ["badger", 40, -4, warn, 0], ["goose", -40, -12, warn, 0],
				["wild_horse", 58, -44, calm, 0], ["bee_nest", 4, 54, calm, 0], ["bee", 20, 40, angry, 60], ["bee", 26, 52, angry, 60], ["bee", -14, 42, angry, 60], ["snake", -48, -46, warn, 0]],
			"fierce": [["wild_boar", -44, 6, angry, 200], ["wolf", 50, 38, angry, 110], ["wolf", 68, 4, angry, 110], ["wolf", 40, -34, warn, 0],
				["bear", -56, 52, angry, 0], ["mountain_lion", -58, -40, angry, 0], ["snake", 4, -34, warn, 0], ["hawk", 24, 20, angry, 60]],
			"marks": [["wild_boar", 40, 24, warn, 0], ["buck", 46, -26, warn, 0], ["wild_boar", -36, 24, warn, 0], ["buck", -40, -26, warn, 0], ["goose", 4, 46, warn, 0]],
			"slow": [["giant_snail", -58, 34, calm, 5], ["giant_snail", 50, -44, tucked, 0], ["old_toad", 46, 40, calm, 0], ["old_toad", -30, -34, calm, 46],
				["tortoise", 62, 0, calm, 7], ["tortoise", -66, -8, tucked, 0], ["hedgehog", 4, 34, calm, 12], ["hedgehog", 8, -40, tucked, 0]],
			"run": [["deer", -60, 74, calm, 140], ["buck", 0, 74, calm, 140], ["mountain_goat", 58, 74, calm, 140], ["wild_horse", -60, 30, calm, 140], ["wild_boar", 60, 34, calm, 140],
				["wolf", -56, -14, calm, 140], ["mountain_lion", 56, -10, calm, 140], ["bear", -50, -58, calm, 140], ["badger", 10, -40, calm, 140], ["rabbit", 60, -48, calm, 140]],
		}
		var p := _world.player
		var k := 0
		for one: Array in staged.get(pose.get_slice("=", 1), []):
			var e := Actors.Enemy.new(_world.def_by_id(str(one[0])), p.x + float(one[1]), p.y + float(one[2]))
			e.mood = one[3]
			e.vx = float(one[4]) * (1.0 if float(one[1]) < 0.0 or pose.ends_with("run") else -1.0)
			e.facing_left = e.vx < 0.0 or e.vx == 0.0 and float(one[1]) > 0.0
			e.stride = AnimalLook.RUN * k / 8.0
			e.altitude = e.def.wild.flies if not e.def.wild.perches else 0.0
			if pose.ends_with("marks") and float(one[1]) < 0.0:
				e.roused = 0.1
			if pose.ends_with("fierce") and one[0] in ["bear", "mountain_lion"]:
				e.state = Actors.Enemy.State.WINDUP
			_world.enemies.append(e)
			k += 1
		p.aim = Vector2.DOWN
		_frozen = true
	shot_ready = _smoke_frames > 420


## The cell nearest the hero with nothing solid and one level of ground [param r] cells around.
func _open_spot(r: int) -> Vector2:
	var map := _world.map
	var here := Vector2i(_world.player.x, _world.player.y) / GridPhysics.TILE
	var best := here
	var best_open := -1
	for y: int in range(maxi(r, here.y - 60), mini(map.height - r, here.y + 60), 3):
		for x: int in range(maxi(r, here.x - 60), mini(map.width - r, here.x + 60), 3):
			var open := 0
			for dy: int in range(-r, r + 1):
				for dx: int in range(-r, r + 1):
					var g := map.ground_at(x + dx, y + dy)
					if g != null and g.id in ["grass", "short_grass"] and not map.is_solid(x + dx, y + dy) and map.tiers[(y + dy) * map.width + x + dx] == map.tiers[y * map.width + x]:
						open += 1
			if open > best_open:
				best_open = open
				best = Vector2i(x, y)
	return Vector2(best) + Vector2(0.5, 0.5)


## Puts the hero at [param at] (cells of the map).
func _place_hero(at: Vector2) -> void:
	_world.player.x = at.x * GridPhysics.TILE
	_world.player.y = at.y * GridPhysics.TILE
	_world.camera = at * GridPhysics.TILE


## Screenshots of the first stairs down, after walking the hero through them: "stairs_down"
## at the top, "stairs_first" on the first flight, "stairs_middle" and "stairs_middle_below" the
## same spot of the landing just before and just after the floors change, "stairs_second" on the
## second flight, "stairs_up" at the bottom.
func _stage_stairs() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames != 60 or _world.map.stairs.is_empty():
		shot_ready = _smoke_frames == 100
		return
	_world.clear_enemies()
	tuning().enemy_count = 0
	var s := _world.map.stairs[0]
	var spots: Dictionary = {"stairs_down": -1.0, "stairs_first": 2.0, "stairs_second": 13.0, "stairs_up": 16.0}
	# Steps down the stairwell, in cells: 1 per row, then along the landing.
	var to: float = spots.get(pose, 7.85)
	var p := _world.player
	_world.go_to_stairs()
	var walked := -1.0
	while walked < to:
		walked = minf(to, walked + 0.1)
		var x := clampf(walked - 4.5, 0.0, 6.0) + 2.0
		var y := 11.5 - minf(walked + 1.0, 5.5) - maxf(0.0, walked - 10.5)
		if s.flip:
			x = Stairwell.SIZE.x - x
		var at := (Vector2(s.rect(_world.hero_depth() == 1).position) + Vector2(x, y)) * GridPhysics.TILE
		p.x = at.x
		p.y = at.y
		if pose != "stairs_middle":
			Stairwell.update(_world)
		_world.update_sight()
	if pose.begins_with("stairs_middle"):
		# Right on the line, where neither copy hands over to the other.
		p.x -= 8.0 if not s.flip else -8.0
	_world.camera = Vector2(p.x, p.y)
	_world.cues.clear()
	_world._zone = _world.hero_zone()
	p.aim = Vector2(0, -1)


## Screenshots: a big moment held fully in (boss intro over the boss pose, or the outdoors
## title), or halfway through wiping away ([param leaving]).
func _stage_moment(boss: bool, leaving: bool) -> void:
	if boss:
		_stage_boss(false)
	if _smoke_frames >= 60:
		var def := _world.boss_def()
		if not _cinematic.showing():
			_cinematic.start("boss:" + def.id if boss else ("area:dungeon/1" if pose == "moment_floor" else "area:outdoors"), def.display_name)
		_cinematic.age = _cinematic.fade_in + Cinematic.BAR_FILL_TIME * 0.6
		if leaving:
			_cinematic.age = _cinematic.fade_in + _cinematic.hold + _cinematic.fade_out * 0.5


func _stage_boss(bare: bool) -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var room := _world.map.boss_room
		p.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
		p.y = (room.position.y + 4) * GridPhysics.TILE
		p.aim = Vector2(0, 1)
		_world.camera = Vector2(p.x, p.y + 30)
		_world.map.door_locked = true
		var boss := Actors.Enemy.new(_world.boss_def(), p.x + 6, p.y + 58)
		_world.enemies.append(boss)
		if bare:
			boss.shell_hp = 0
			boss.hp = boss.def.hp - 7
			boss.shaking = 0.4
			for dir: Vector2 in [Vector2(-0.5, -1).normalized(), Vector2(0.6, -1).normalized()]:
				var shot := Actors.Shot.new(boss.x + dir.x * (boss.radius + 14), boss.y + dir.y * (boss.radius + 14), dir, 0.0, 100.0)
				shot.size = boss.def.shooter.size
				_world.shots.append(shot)
			var spots: Array[Vector2] = [Vector2(-50, 8), Vector2(52, 18), Vector2(-34, 44), Vector2(40, 52)]
			var ids: Array[String] = ["slime_tall", "slime_puddle", "pip", "red_slime"]
			for i: int in spots.size():
				_world.enemies.append(Actors.Enemy.new(_world.def_by_id(ids[i]), boss.x + spots[i].x, boss.y + spots[i].y))
		else:
			boss.shell_hp = boss.def.shell.hp / 2 - 1
			boss.fist_state = Actors.Enemy.FistState.SWING
			boss.fist_time = boss.def.fist.swing_time * 0.45
			boss.fist_dir = Vector2(-0.35, -1).normalized()
			_world._scatter_chunks(boss, 5, 0.6)
		_frozen = true
		_smoke_pose_at = _smoke_time + 0.25
	elif _smoke_frames > 60 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## The boss's death ceremony with minions around, shot [param at] of the way through
## (above 1: after it, with the corpse left).
func _stage_boss_death(at: float) -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var room := _world.map.boss_room
		p.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
		p.y = (room.position.y + 4) * GridPhysics.TILE
		p.aim = Vector2(0, 1)
		_world.camera = Vector2(p.x, p.y + 30)
		_world.map.door_locked = true
		var boss := Actors.Enemy.new(_world.boss_def(), p.x + 6, p.y + 58)
		_world.enemies.append(boss)
		boss.shell_hp = 0
		boss.hp = 0
		var spots: Array[Vector2] = [Vector2(-50, 8), Vector2(52, 18), Vector2(-34, 44), Vector2(40, 52), Vector2(-60, -30), Vector2(30, -26)]
		var ids: Array[String] = ["slime_tall", "slime_puddle", "pip", "red_slime", "slime", "pip"]
		for i: int in spots.size():
			var m := Actors.Enemy.new(_world.def_by_id(ids[i]), boss.x + spots[i].x, boss.y + spots[i].y)
			m.summoner = boss.uid
			_world.enemies.append(m)
	elif _smoke_frames > 60 and not _frozen:
		var bf := _world.boss_fall
		if (bf != null and bf.progress() >= at) or (bf == null and not _world.corpses.is_empty()):
			_frozen = true
			_smoke_pose_at = _smoke_time + 0.25
	elif _frozen and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## A short live fight for event log screenshots: enemies around the hero, a few swings and
## a charge, then the shot (with --log=strip or --log=full).
func _stage_fight() -> void:
	var p := _world.player
	if _smoke_frames == 20:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var spots: Array[Vector2] = [Vector2(14, 0), Vector2(-16, 6), Vector2(4, -16), Vector2(-6, 18)]
		var ids: Array[String] = ["slime", "red_slime", "pip", "brute"]
		for i: int in spots.size():
			_world.enemies.append(Actors.Enemy.new(_world.def_by_id(ids[i]), p.x + spots[i].x, p.y + spots[i].y))
	elif _smoke_frames > 20 and _smoke_frames < 200:
		match _smoke_frames % 40:
			0:
				_press_attack()
			8:
				_world.release_attack()
	if _smoke_frames == 210:
		tuning().show_debug_overlay = true
		_log.set_expanded(open_log == "full")
	elif _smoke_frames == 214:
		shot_ready = true


# ------------------------------------------------------------------ lighting and shadows

## Draws the HUD above the lighting passes (children draw after the game view).
class Hud:
	extends Node2D
	var _view: GameView

	func _init(view: GameView) -> void:
		_view = view

	func _draw() -> void:
		if _view._world != null:
			_view._draw_ui()


## Covers the solid rock behind walls again after lighting, so light never shows through walls.
class VoidMask:
	extends Node2D
	var _view: GameView

	func _init(view: GameView) -> void:
		_view = view

	func _draw() -> void:
		if _view._world != null and _view.tuning().lighting:
			_view._draw_void(self)


func _draw_void(canvas: CanvasItem) -> void:
	var map := _world.map
	if _tile_kinds_for != map:
		return
	var t := float(GridPhysics.TILE)
	canvas.draw_set_transform(_world_origin, 0.0, Vector2(_scale, _scale))
	# In the dungeon the rows past the hero's floor are void too.
	var rows := map.rows_of(_world.hero_depth()) if not is_outdoors() else Vector2i(0, map.height)
	for ty: int in range(_visible_tiles.position.y, _visible_tiles.end.y):
		var run_start := -1
		var elsewhere := ty < rows.x or ty >= rows.y
		for tx: int in range(_visible_tiles.position.x, _visible_tiles.end.x + 1):
			var is_void := tx < _visible_tiles.end.x and (elsewhere or _tile_kinds[ty * map.width + tx] == 0)
			if is_void and run_start < 0:
				run_start = tx
			elif not is_void and run_start >= 0:
				canvas.draw_rect(Rect2(run_start * t, -(ty * t + t), (tx - run_start) * t, t), c_outline)
				run_start = -1


## True if the hero can see world point (x, y): in sight and not under the mountain.
func _visible_at(x: float, y: float) -> bool:
	return _world.in_sight(x, y) and not _under_roof(x, y)


## True if world point (x, y) is covered by the mountain from where the hero stands.
func _under_roof(x: float, y: float) -> bool:
	var map := _world.map
	if not map.has_zones() or not is_outdoors():
		return false
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori(y / GridPhysics.TILE)
	return tx >= 0 and ty >= 0 and tx < map.width and ty < map.height and _covered(ty * map.width + tx)


func _torch_tiles() -> Array[Vector2i]:
	if _world.map.outdoor and not _world.map.has_zones():
		return []
	var spacing := tuning().torch_spacing
	if _torches_for != _world.map or _torches_spacing != spacing:
		_torches = Torches.place(_world.map, spacing)
		# One world map: only the dungeon's walls carry torches.
		if _world.map.has_zones():
			var inside: Array[Vector2i] = []
			for tile: Vector2i in _torches:
				if _world.map.zone_at(tile.x, tile.y) != DungeonMap.ZONE_OUTDOORS:
					inside.append(tile)
			_torches = inside
		_torches_for = _world.map
		_torches_spacing = spacing
	return _torches


## True if the torch on [param tile] is inside the mountain, seen from outside.
func _torch_hidden(tile: Vector2i) -> bool:
	return _under_roof((tile.x + 0.5) * GridPhysics.TILE, (tile.y + 0.5) * GridPhysics.TILE)


## Where a torch's flame sits (world px, y up): just above its cup.
func _torch_flame(tile: Vector2i) -> Vector2:
	var t := float(GridPhysics.TILE)
	return Vector2(tile.x * t + 8.0, tile.y * t + 11.0)


## Every torch flickers in its own rhythm, but the same one on both copies of a stairwell.
func _torch_phase(tile: Vector2i) -> float:
	return Torches.phase_of(tile + _world.map.plan_shift(_world.map.depth_at(tile.y)))


## Torches in the boss arena burn slime green.
func _torch_in_arena(tile: Vector2i) -> bool:
	return _world.map.in_boss_room(tile.x, tile.y - 1)


## Wall torches in the visible tile range: an iron cup on the wall face, a flickering flame
## and embers drifting up.
func _draw_torches(x0: int, x1: int, y0: int, y1: int) -> void:
	if not tuning().wall_torches or not _textures.has("torch"):
		return
	var tex: Texture2D = _textures["torch"]
	var t := float(GridPhysics.TILE)
	for tile: Vector2i in _torch_tiles():
		if tile.x < x0 or tile.x > x1 or tile.y < y0 or tile.y > y1 or _torch_hidden(tile):
			continue
		var bottom := tile.y * t + 3.0
		draw_texture_rect(tex, Rect2(tile.x * t + 5.0, -(bottom + 8.0), 7.0, 8.0), false)
		_draw_flame(_torch_flame(tile), _torch_phase(tile), _torch_in_arena(tile))


func _draw_flame(base: Vector2, phase: float, arena: bool) -> void:
	var time := _world.time
	var f := Torches.flicker(time, phase)
	var hot := c_slime_light if arena else c_gold
	var mid := c_slime if arena else c_orange
	var tip := Color.html("#257179") if arena else c_shadow
	var height := 4 + int((f - 0.75) * 12.0) + int(time * 10.0 + phase * 7.0) % 2
	for k: int in height:
		var frac := float(k) / height
		var sway := roundf(sin(time * 9.0 + phase) * frac * 1.4)
		var core := c_white if frac < 0.3 else (hot if frac < 0.65 else mid)
		_pixel(base + Vector2(sway, k), core)
		if frac < 0.55:
			var side := hot if frac < 0.3 else mid
			_pixel(base + Vector2(sway - 1.0, k), side)
			_pixel(base + Vector2(sway + 1.0, k), side)
		elif k == height - 1:
			_pixel(base + Vector2(sway, k + 1), tip)
	for i: int in 2:
		var u := fmod(time * 0.7 + phase * 0.13 + i * 0.5, 1.0)
		var at := base + Vector2(roundf(sin(u * 6.0 + phase + i) * 2.0), 5.0 + u * 14.0)
		_pixel(at, Color(hot if u < 0.5 else mid, 1.0 - u))


## A soft dark oval on the floor at a character's feet.
func _draw_drop_shadow(x: float, feet: float, width: float) -> void:
	var w := maxf(4.0, roundf(width))
	var left := floorf(x - w / 2.0)
	# In the sun (from the upper left) shadows fall down and to the right, a bit longer.
	if _sunlit() and tuning().sun_shadows:
		left += 2.0
		feet -= 1.0
		w += 2.0
	var c := Color(c_outline, 0.45)
	draw_rect(Rect2(left + 2.0, -(feet - 1.0), w - 4.0, 1.0), c)
	draw_rect(Rect2(left, -(feet + 1.0), w, 2.0), c)
	draw_rect(Rect2(left + 1.0, -(feet + 2.0), w - 2.0, 1.0), c)


## Every grounded character's shadow, drawn before any of them so none covers a sprite.
func _draw_drop_shadows() -> void:
	if not tuning().drop_shadows:
		return
	var p := _world.player
	if not _world.swim.active and not _world.mission.recovery.in_bed and (_opening == null or _opening.pose() == "") and _world.waypoints.presence() > 0.5:
		_draw_drop_shadow(p.x, floorf(p.y - p.radius - 1.0), 12.0)
	var person := _world.mission.person_at(_world)
	if person != Vector2.INF:
		if _shows_neighbor():
			_draw_drop_shadow(person.x, floorf(person.y - 7.0), 12.0)
		var child := _world.mission.child_at(_world)
		_draw_drop_shadow(child.x, floorf(child.y - 7.0), 9.0)
		for at: Vector2 in [_world.mission.hunter.at(_world), _world.mission.cart.at(_world)]:
			if at != Vector2.INF:
				_draw_drop_shadow(at.x, floorf(at.y - 7.0), 12.0)
		var ox := _world.mission.ox.on_map(_world)
		if ox != Vector2.INF and not _world.mission.ox.swims(_world) and not _world.mission.ox.is_under_bridge(_world):
			_draw_drop_shadow(ox.x, floorf(ox.y - StrayOx.RADIUS), 32.0)
		if _pet_look.shows(_world) and not _world.mission.rescue.swims(_world):
			_draw_drop_shadow(_world.mission.rescue.x, floorf(_world.mission.rescue.y - Rescue.RADIUS), 14.0)
	for one: Townsfolk.Person in _near_folk:
		var at := Townsfolk.on_map(_world, one.at)
		_draw_drop_shadow(at.x, floorf(at.y - 7.0), 9.0 if one.is_child() else 12.0)
	for e: Actors.Enemy in _world.enemies:
		if e.airborne() or e.hopping() or Wildlife.is_hidden(e) or not _visible_at(e.x, e.y):
			continue
		if e.altitude > 0.0:
			# Smaller the higher it flies.
			_draw_drop_shadow(e.x, floorf(e.y - e.radius), e.radius * (2.4 - e.altitude * 0.015))
			continue
		var key := "enemy:" + e.def.id
		if e.shelled():
			key = _shell_key(e.def, e.def.shell.stage(e.shell_hp))
		var shape := _enemy_shape(e, key)
		if shape != null:
			_draw_drop_shadow((shape.x0 + shape.x1) / 2.0, shape.y0, (shape.x1 - shape.x0) * 0.85)


## The floor just below a wall gets a short shadow, as if the wall stands in the light.
func _draw_wall_shade(tx: int, ty: int, t: float) -> void:
	var top := -(ty * t + t)
	draw_rect(Rect2(tx * t, top, t, 1.0), Color(c_outline, 0.4))
	draw_rect(Rect2(tx * t, top + 1.0, t, 1.0), Color(c_outline, 0.25))
	draw_rect(Rect2(tx * t, top + 2.0, t, 1.0), Color(c_outline, 0.12))


## Light color per element (added to the ambient light, so above 1 glows).
func _element_light(element: String) -> Color:
	match element:
		"fire":
			return Color(1.2, 0.6, 0.25)
		"electric":
			return Color(0.75, 1.0, 1.15)
		"ice":
			return Color(0.45, 0.75, 1.15)
		Magic.WIND:
			return Color(0.3, 0.5, 0.42)
		Magic.PULL:
			return Color(0.45, 0.35, 0.8)
		"slime":
			return Color(0.3, 0.85, 0.4)
		"blast":
			return Color(1.4, 0.8, 0.35)
	return Color(0.7, 0.9, 1.0)


func _add_light(lights: Array[LightOverlay.Light], world: Vector2, radius: float, color: Color, origin: Vector2, s: float, daylight: bool = false) -> void:
	var at := origin + Vector2(world.x, -world.y) * s
	var r := radius * s
	if at.x < -r or at.y < -r or at.x > _size.x + r or at.y > _size.y + r:
		return
	var light := LightOverlay.Light.new(at, r, color)
	light.daylight = daylight
	lights.append(light)


## Gathers this frame's lights (screen space) and hands them to the lighting passes.
func _update_lights(origin: Vector2, s: float) -> void:
	var t := tuning()
	_shade.visible = t.lighting
	_glow.visible = t.lighting and t.light_glow
	if not t.lighting:
		return
	var lights: Array[LightOverlay.Light] = []
	var p := _world.player
	var zoned := _world.map.has_zones()
	if not zoned:
		_shade.set_zones(null, Vector2.ONE, Color.WHITE, 1.0, 1.0)
		_glow.set_zones(null, Vector2.ONE, Color.WHITE, 1.0, 1.0)
	if _sunlit() and not zoned:
		if t.element_lights:
			_add_element_lights(lights, origin, s)
		var w := t.sun_warmth
		var sun := Color(1.0, 1.0 - 0.07 * w, 1.0 - 0.2 * w)
		_shade.set_lights(_size, origin, s, sun, 0.0, lights)
		_glow.set_lights(_size, origin, s, sun, 0.0, lights)
		return
	for i: int in _world.map.exit_cells:
		var at := Vector2((i % _world.map.width + 0.5) * GridPhysics.TILE, (i / _world.map.width) * GridPhysics.TILE)
		_add_light(lights, at, 64.0, Color(0.9, 0.85, 0.6), origin, s)
	if t.wall_torches:
		for tile: Vector2i in _torch_tiles():
			if _torch_hidden(tile):
				continue
			var f := Torches.flicker(_world.time, _torch_phase(tile))
			var warm := Color(0.45, 1.0, 0.5) if _torch_in_arena(tile) else Color(1.05, 0.7, 0.35)
			_add_light(lights, _torch_flame(tile) - Vector2(0.0, 10.0), t.torch_radius * (0.9 + 0.1 * f), warm * f, origin, s)
	for prop: Scenery.Prop in _near_props:
		var piece := prop.def as FortDef.Piece
		if piece != null and piece.glow > 0.0:
			var at := _fire_at(prop, piece)
			if _visible_at(at.x, at.y - (GridPhysics.TILE if piece.hangs else 0)):
				var f := Torches.flicker(_world.time, Torches.phase_of(Vector2i(prop.at)))
				_add_light(lights, at - Vector2(0.0, 10.0 if piece.hangs else 0.0), piece.glow * (0.92 + 0.08 * f), (Color(0.95, 0.58, 0.28) if piece.is_hearth() else Color(0.75, 0.55, 0.3)) * f, origin, s)
	if t.hero_light and not is_outdoors():
		_add_light(lights, Vector2(p.x, p.y), t.hero_light_radius, Color(0.55, 0.5, 0.42), origin, s)
	if t.daylight_in and zoned:
		# Stronger the more the eyes are used to the dark; from outside the mouth stays dark.
		var strong := DAYLIGHT * (1.0 - _eyes.level)
		for mouth: Vector4 in _mouths():
			_add_light(lights, Vector2(mouth.x, mouth.y) * GridPhysics.TILE, DAYLIGHT_REACH, strong, origin, s, true)
	if t.element_lights:
		_add_element_lights(lights, origin, s)
	# Too many: keep the ones nearest the hero.
	if lights.size() > LightOverlay.MAX_LIGHTS:
		var hero := origin + Vector2(p.x, -p.y) * s
		lights.sort_custom(func(a: LightOverlay.Light, b: LightOverlay.Light) -> bool:
			return a.at.distance_squared_to(hero) < b.at.distance_squared_to(hero))
	var d := t.darkness * (FORT_DARKNESS if _in_fort != null else 1.0)
	var a := 1.0 - d
	# Unlit places go a little cool, so warm torchlight stands out.
	var ambient := Color(a * (1.0 - 0.15 * d), a * (1.0 - 0.08 * d), minf(1.0, a * (1.0 + 0.2 * d)))
	var bands := 6.0 if t.light_bands else 0.0
	if zoned:
		# One world map: the outdoors in sunlight, the dungeon dim, each as bright as the eyes
		# (used to where the hero is) see it.
		var w := t.sun_warmth
		var sun := Color(1.0, 1.0 - 0.07 * w, 1.0 - 0.2 * w) if t.sun_light else ambient
		var out_gain := _eyes.outdoor_gain() if t.sun_light else 1.0
		if t.daylight_in and _in_fort == null:
			out_gain = lerpf(1.0, out_gain, GLARE_LEFT)
		if _in_fort != null:
			# Not so blinding that nothing can be made out through a window.
			out_gain = lerpf(1.0, out_gain, FORT_FLARE)
		var in_gain := _eyes.indoor_gain() if t.sun_light else 1.0
		var zones := _zone_texture(is_outdoors())
		var cells := Vector2(_world.map.width, _world.map.height)
		_shade.set_zones(zones, cells, sun, out_gain, in_gain)
		_glow.set_zones(zones, cells, sun, out_gain, in_gain)
	_shade.set_lights(_size, origin, s, ambient, bands, lights)
	_glow.set_lights(_size, origin, s, ambient, bands, lights)


## How far the land outside shows to eyes used to the dark: more the nearer the way out is.
func _land_from_inside(eye: Vector2) -> float:
	var nearest := INF
	for mouth: Vector4 in _mouths():
		nearest = minf(nearest, eye.distance_to(Vector2(mouth.x, mouth.y)))
	return lerpf(LAND_FROM_MOUTH, LAND_FROM_INSIDE, smoothstep(1.0, 8.0, nearest))


## The mouths of the dungeons around: the middle, and the way in (tiles).
func _mouths() -> PackedVector4Array:
	var out := PackedVector4Array()
	var map := _world.map
	for well: Stairwell in map.stairs:
		if well.site != null and not well.site is FortSite:
			for mouth: DungeonSite.Mouth in well.site.mouths():
				var at := mouth.middle() + Vector2(well.site.corner - map.origin)
				out.append(Vector4(at.x, at.y, mouth.into.x, mouth.into.y))
	if not map.exit_cells.is_empty() and map.zone_at(map.exit_cells[0] % map.width, map.exit_cells[0] / map.width) != DungeonMap.ZONE_OUTDOORS:
		out.append(Vector4(map.exit_cells[0] % map.width + 1.0, map.exit_cells[0] / map.width + 0.5, 0.0, 1.0))
	return out


## The dungeon's cells (white) on a one-world map, for the lighting (see [LightOverlay]).
## Seen from [param outside] only the cave mouth is dungeon; the rest is mountain in the sun.
func _zone_texture(outside: bool) -> ImageTexture:
	var map := _world.map
	var terraced := _terraced()
	if _zones_for != map:
		_zones_for = map
		_zones = []
		for from_outside: bool in [false, true]:
			var bytes := PackedByteArray()
			bytes.resize(map.width * map.height)
			var areas: Array[Rect2i] = map.halls if map.windowed else ([Rect2i(0, 0, map.width, map.height)] as Array[Rect2i])
			for area: Rect2i in areas:
				for ty: int in range(area.position.y, area.end.y):
					var row := (map.height - 1 - ty) * map.width
					for tx: int in range(area.position.x, area.end.x):
						var i := ty * map.width + tx
						if map.zone[i] == DungeonMap.ZONE_OUTDOORS:
							continue
						# Seen from outside, the mountain over the dungeon is in the sun. From inside,
						# the rock behind the walls stays dark too, or its sunlight bleeds onto the
						# walls' outer edges (the zone map is smoothed between cells).
						if from_outside and (map.roof[i] == 1 or terraced or not map.touches_floor(tx, ty)):
							continue
						bytes[row + tx] = 255
				if map.windowed and not from_outside and not _is_fort(area):
					# A hall's walls are one cell thick: the rock around them stays dark for the
					# same reason (not in front of the mouth, nor the land beside a mountain).
					for ty: int in range(area.position.y, mini(map.height, area.end.y + 1)):
						for tx: int in range(maxi(0, area.position.x - 1), mini(map.width, area.end.x + 1)):
							if map.cover_ground[ty * map.width + tx] == DungeonMap.NO_COVER:
								continue
							bytes[(map.height - 1 - ty) * map.width + tx] = 255
			var image := Image.create_from_data(map.width, map.height, false, Image.FORMAT_L8, bytes)
			if not from_outside and _has_forts():
				# Finer, for the light falling in through the windows.
				const FINE := 4
				image.resize(map.width * FINE, map.height * FINE, Image.INTERPOLATE_NEAREST)
				var spots := image.get_data()
				for site: FortSite in map.forts if map.fort == null else ([map.fort] as Array[FortSite]):
					FortLook.add_beams(map, site, spots, FINE)
				image = Image.create_from_data(map.width * FINE, map.height * FINE, false, Image.FORMAT_L8, spots)
			_zones.append(ImageTexture.create_from_image(image))
	return _zones[1 if outside else 0]


func _add_element_lights(lights: Array[LightOverlay.Light], origin: Vector2, s: float) -> void:
	var p := _world.player
	var flick := 0.85 + 0.15 * sin(_world.time * 23.0)
	if _world.leveling.glow >= 0.0:
		var left := 1.0 - _world.leveling.glow / Leveling.GLOW_TIME
		_add_light(lights, Vector2(p.x, p.y), 90.0, Color(1.0, 0.8, 0.45) * left, origin, s)
	for site: WaypointSites.Site in Waypoints.around(_world):
		var strong := _world.waypoints.glow(site.id)
		if strong > 0.0:
			_add_light(lights, Waypoints.spot(_world, site) + Vector2(0.0, 18.0), 60.0, Color(0.1, 0.25, 0.28) * strong, origin, s)
	for w: Actors.Wave in _world.waves:
		# Like the fire ring itself, stays bright before it fades.
		var fade := sqrt(maxf(0.0, 1.0 - w.age / Actors.Wave.DURATION))
		_add_light(lights, Vector2(w.x, w.y), w.radius() * 1.5 + 12.0, _element_light(w.element) * 1.2 * fade, origin, s)
	for b: Actors.Bolt in _world.magic.bolts:
		for i: int in range(1, b.way.size()):
			_add_light(lights, b.way[i], 44.0, _element_light("electric") * (1.0 - b.age / Actors.Bolt.DURATION), origin, s)
			_add_light(lights, (b.way[i] + b.way[i - 1]) / 2.0, 34.0, _element_light("electric") * (1.0 - b.age / Actors.Bolt.DURATION), origin, s)
	if _world.magic.ward > 0:
		_add_light(lights, MagicLook.heart(p), 34.0, Color(0.5, 0.42, 0.85) * (1.2 if _world.magic.glint > 0.0 else 0.6), origin, s)
	for b: Actors.Blast in _world.blasts:
		_add_light(lights, Vector2(b.x, b.y), b.radius * 1.8, _element_light("blast") * (b.light * (1.0 - b.age / Actors.Blast.DURATION)), origin, s)
	for sh: Actors.Shot in _world.shots:
		_add_light(lights, Vector2(sh.x, sh.y), 16.0 + sh.size * 2.0, _element_light("slime") * 0.8, origin, s)
	for k: Actors.Pickup in _world.pickups:
		var glow := Color(0.5, 0.18, 0.2) if k.def.heal > 0 else Color(0.15, 0.32, 0.6) if k.def.mana > 0 else Color(0.45, 0.38, 0.22)
		_add_light(lights, Vector2(k.x, k.y + k.z + 3.0), 14.0, glow, origin, s)
	for ar: Actors.Arrow in _world.arrows:
		if ar.element != "none":
			_add_light(lights, Vector2(ar.x, ar.y), 20.0, _element_light(ar.element) * 0.7, origin, s)
	for e: Actors.Enemy in _world.enemies:
		var at := Vector2(e.x, e.y)
		var size := float(e.def.scale)
		if e.burn > 0.0:
			_add_light(lights, at, 26.0 * size, _element_light("fire") * flick, origin, s)
		elif e.element_timer > 0.0 and e.element == "electric":
			_add_light(lights, at, 22.0 * size, _element_light("electric") * 0.7 * flick, origin, s)
		elif e.element_timer > 0.0 and e.element == "ice":
			_add_light(lights, at, 18.0 * size, _element_light("ice") * 0.4, origin, s)
		if e.fusing():
			var left := e.fuse / maxf(0.01, e.def.explode.fuse)
			var pulse := 0.5 + 0.5 * sin(_world.time * lerpf(10.0, 40.0, 1.0 - left))
			_add_light(lights, at, e.def.explode.blast_radius, _element_light("blast") * 0.6 * pulse, origin, s)
	# A charging weapon glows brighter with each level; elemental ones in their color.
	var level := _world.charge_level()
	if level > 0:
		var element := _world.quiver.element if _weapon.ranged else _weapon.element
		var amount := float(level) / maxf(1.0, _world.charge_levels())
		var color := Color(0.6, 0.55, 0.35) if element == "none" else _element_light(element)
		_add_light(lights, Vector2(p.x, p.y + 4.0), 24.0 + 12.0 * amount, color * (0.3 + 0.5 * amount) * flick, origin, s)


## Screenshots of the skill trees: the tree, what is picked in it, a basic too ("spin", and "spin,video": its video), "dev" for the dev tools; "new" first: a hero of level 2.
func _stage_skills(how: PackedStringArray) -> void:
	if _smoke_frames == 60:
		tuning().show_debug_overlay = false
		_world.leveling.jump_to(_world, 2 if how.has("new") else 12)
		if not how.has("new"):
			for id: String in ["third_strike", "riposte", "heavy_hands", "blade_rush", "lightning", "ward"]:
				_world.skills.learn(_world, id)
		open_book("skills")
		for d: String in how:
			var def := _world.skills.book.find(d)
			def = def if def != null else _world.skills.book.basic(d)
			if def != null:
				_skills.turn_to(def.tree, d)
			else:
				_skills.turn_to(d)
		if how.has("legend"):
			_skills.turn_to("melee", "legend")
		if how.has("dev"):
			_skills.show_dev()
		if how.has("video"):
			_skills._choose("video:" + _world.tips.book.showing(_skills._pick()).id)
	shot_ready = _smoke_frames > 65 and (not _tip.open or _tip.at(1.8))


## Screenshots of skills in a fight: third, riposte, split, pin.
func _stage_skill(what: String) -> void:
	if _smoke_frames <= 60:
		_stage_magic("")
		return
	var p := _world.player
	if _smoke_frames == 61:
		_world.skills.learned = {"third_strike": 1, "riposte": 1, "split_shot": 1, "pinning_shot": 1}
		if what in ["split", "pin"]:
			if not _world.gear.weapon().ranged:
				swap_sets()
	for e: Actors.Enemy in _world.enemies:
		e.stun = maxf(e.stun, 0.5)
		e.state = Actors.Enemy.State.IDLE
	if _smoke_frames == 90:
		match what:
			"third", "riposte":
				p.aim = Vector2(1.0, 0.0)
				_world.enemies[0].x = p.x + 24.0
				if what == "third":
					_world.skills.combo = 2
					_world.skills.since_swing = 0.1
				else:
					_world.skills.riposte = 0.5
				_world.press_attack()
				_world.release_attack()
				_smoke_pose_at = INF
			"split":
				_world.press_attack()
				_smoke_pose_at = INF
			_:
				for e: Actors.Enemy in _world.enemies:
					_world.pin(e)
				_smoke_pose_at = _smoke_time + 0.2
	if what == "split" and p.holding and p.charge_time > _world.charge_step() * 1.2:
		_world.release_attack()
	if _smoke_pose_at == INF and (not _world.slashes.is_empty() and _world.slashes[0].age > 0.04 or not _world.arrows.is_empty() and absf(_world.arrows[0].x - p.x) > 30.0):
		_smoke_pose_at = _smoke_time
	if _smoke_frames > 90 and _smoke_time >= _smoke_pose_at:
		_frozen = true
		shot_ready = true


func _learn_spells() -> void:
	_world.leveling.jump_to(_world, 8)
	for id: String in ["lightning", "ward", "far_reach", "frost_ring", "gale"]:
		_world.skills.learn(_world, id)
	_world.magic.scrolls.learned.assign(_world.magic.book.filter(func(d: SpellDef) -> bool: return d.from_scroll).map(func(d: SpellDef) -> String: return d.id))


## Screenshots of magic (--weapon=oak_staff or willow_wand): "magic" (at rest), "magic_wheel" and "magic_wheel0" (one
## picked), a spell in flight ("magic_fire_bolt"), "magic_burst", "magic_shattered", "magic_ice_lance" and the other spells by their ids.
func _stage_magic(what: String) -> void:
	var p := _world.player
	var m := _world.magic
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		_learn_spells()
		# No buttons over the picture.
		_world.leveling.level = 1
		tuning().enemy_count = 0
		tuning().big_text = false
		p.aim = Vector2(1.0, -0.2)
		if not is_outdoors():
			var room := _world.map.boss_room
			p.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
			p.y = (room.position.y + room.size.y / 2) * GridPhysics.TILE
			_world.camera = Vector2(p.x, p.y)
		for at: Vector2 in [Vector2(62.0, 4.0), Vector2(92.0, 34.0), Vector2(104.0, -22.0), Vector2(-44.0, 26.0), Vector2(-30.0, -36.0)]:
			var e := Actors.Enemy.new(_world.def_by_id("red_slime" if at.x < 0.0 else "slime"), p.x + at.x, p.y + at.y)
			_world.enemies.append(e)
	for e: Actors.Enemy in _world.enemies:
		e.stun = maxf(e.stun, 0.5)
		e.state = Actors.Enemy.State.IDLE
	if _smoke_frames == 70:
		if what.begins_with("wheel"):
			var at := Vector2(_layout.button_x, _layout.button_y)
			_button_index = 1
			_flick = Gestures.SpellFlick.new(at, _layout.button_radius * 0.45, _world.magic.usable(_weapon).size(), _inward())
			_flick_at = at + (_flick.ways[int(what.right(1))] * _layout.button_radius if what != "wheel" else Vector2.ZERO)
			m.cooling = {"frost_ring": 3.0}
			_world.press_attack()
			_smoke_pose_at = _smoke_time + 0.3
		elif what != "":
			var id := {"burst": "fire_bolt", "shattered": "ward"}.get(what, what) as String
			m.cast(_world, id)
			if what == "shattered":
				m.ward = 1
				m.absorb(_world, "pose")
			_smoke_pose_at = _smoke_time + float({"burst": 0.36, "gale": 0.1, "ice_lance": 0.09, "flame_ring": 0.14, "static_field": 0.14, "vortex": 0.1, "fire_bolt": 0.09, "lightning": 0.06, "frost_ring": 0.12, "ward": 0.5, "shattered": 0.16}.get(what, 0.2))
	if _smoke_frames > 75 and (_smoke_pose_at <= 0.0 or _smoke_time >= _smoke_pose_at):
		_frozen = true
		shot_ready = true


## Screenshots of a pip swarm: five stuck on the hero, one flying in, one tensing, and a
## cluster on its way.
func _stage_swarm() -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		p.aim = Vector2.RIGHT
		# The open boss arena makes a clear backdrop.
		var room := _world.map.boss_room
		p.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
		p.y = (room.position.y + room.size.y / 2) * GridPhysics.TILE
		_world.camera = Vector2(p.x, p.y)
		var pip := _world.def_by_id("pip")
		for i: int in 5:
			var e := Actors.Enemy.new(pip, p.x, p.y)
			e.cling_state = Actors.Enemy.ClingState.ATTACHED
			e.cling_angle = 0.4 + i * 1.25
			e.cling_height = [-2.0, 5.0, 1.0, 6.0, -1.0][i]
			_world.enemies.append(e)
		var flyer := Actors.Enemy.new(pip, p.x - 22, p.y + 12)
		flyer.cling_state = Actors.Enemy.ClingState.FLY
		_world.enemies.append(flyer)
		var aimer := Actors.Enemy.new(pip, p.x + 30, p.y - 26)
		aimer.cling_state = Actors.Enemy.ClingState.AIM
		_world.enemies.append(aimer)
		for i: int in 7:
			var a := i * 0.9
			_world.enemies.append(Actors.Enemy.new(pip, p.x + 52 + cos(a) * (6 + i * 2), p.y + 30 + sin(a) * (6 + i * 2)))
		_world.update(0.0)
		_frozen = true
		_smoke_pose_at = _smoke_time + 0.25
	elif _smoke_frames > 60 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## Screenshots: clingers jumping off the hero (grip gone) and enemies popping as they die.
func _stage_unstick() -> void:
	var p := _world.player
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		p.aim = Vector2.RIGHT
		var room := _world.map.boss_room
		p.x = (room.position.x + room.size.x / 2) * GridPhysics.TILE
		p.y = (room.position.y + room.size.y / 2) * GridPhysics.TILE
		_world.camera = Vector2(p.x, p.y)
		var pip := _world.def_by_id("pip")
		for i: int in 3:
			var e := Actors.Enemy.new(pip, p.x, p.y)
			e.cling_state = Actors.Enemy.ClingState.ATTACHED
			e.cling_angle = 0.4 + i * 2.1
			e.cling_height = [-2.0, 5.0, 1.0][i]
			_world.enemies.append(e)
		var hops: Array[Vector3] = [Vector3(16, 6, 0.5), Vector3(-18, -4, 0.3), Vector3(6, -16, 0.75)]
		for h: Vector3 in hops:
			var e := Actors.Enemy.new(pip, p.x + h.x, p.y + h.y)
			e.cling_state = Actors.Enemy.ClingState.HOP
			e.hop_height = sin(PI * h.z) * Clingers.HOP_HEIGHT
			e.facing_left = h.x < 0.0
			_world.enemies.append(e)
		var pops: Array[Vector3] = [Vector3(34, 14, 0.06), Vector3(-34, 10, 0.16), Vector3(28, -24, 0.26), Vector3(-30, -22, 0.36)]
		var ids: Array[String] = ["pip", "slime", "pip", "red_slime"]
		for i: int in pops.size():
			var d := Actors.Death.new(p.x + pops[i].x, p.y + pops[i].y, _world.def_by_id(ids[i]), i % 2 == 0)
			d.age = pops[i].z
			_world.deaths.append(d)
		_frozen = true
		_smoke_pose_at = _smoke_time + 0.25
	elif _smoke_frames > 60 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## Keeps the outdoor ground's chunks around the camera baked (see [GroundChunks]) and its
## hill shading current. Runs before drawing, so new chunks show the same frame.
func _update_ground() -> void:
	var map := _ground_map()
	# On the dungeon's lower floors no ground is in view.
	if not map.outdoor or _terrain == null or _world.hero_depth() > 0:
		if _chunks != null:
			_chunks.pump()
		return
	var tune := tuning()
	if _chunks == null:
		_chunks = GroundChunks.new(_terrain)
	var shading := _shade_look()
	var shade_key := str(shading)
	# Back from the dungeon (which cleared the ground layer): show the kept chunks again.
	var reshow := _shade_for != map
	if _shade_for != map or _shade_key != shade_key:
		if _shade_kept_for != map or _shade_key != shade_key:
			_shade_kept = ImageTexture.create_from_image(GroundBaker.shade_map(map, shading[0], shading[1], shading[2]))
			_shade_kept_for = map
		_ground.set_shade(_shade_kept, Vector2i(map.width, map.height), _backdrop_color())
		_shade_for = map
		_shade_key = shade_key
	if _shore_for != map or _shore_on != tune.ocean_waves:
		_ground.set_shore(map, _textures.get("sand"), _textures.get("shallow"), tune.ocean_waves)
		_shore_for = map
		_shore_on = tune.ocean_waves
		reshow = true
	_ground.set_waves(_surf.waves)
	var look: Array = [tune.wall_shade, tune.cliff_style, tune.cliff_bevel, tune.cliff_shadows, tune.layered_edges, tune.hill_pieces, tune.tree_shadows]
	var t := float(GridPhysics.TILE)
	var s := float(_scale)
	var half := (_size / 2.0 + (_view_center() - _size / 2.0).abs()) / s
	var x0 := floori((_cam_base.x - half.x) / t) - 1
	var y0 := floori((_cam_base.y - half.y) / t) - 1
	var x1 := ceili((_cam_base.x + half.x) / t) + 1
	var y1 := ceili((_cam_base.y + half.y) / t) + 1
	y0 += _world.map.storey * FortPlan.STOREY
	y1 += _world.map.storey * FortPlan.STOREY
	var view := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1).intersection(Rect2i(0, 0, map.width, map.height))
	# In the dungeon the ground only shows through the doorway: bake it without waiting.
	if _chunks.update(map, str(look), look, view, is_outdoors()) or reshow:
		_ground.set_chunks(_chunks.textures)


## TUNE's hill shading, as [method GroundBaker.shade_map] takes it.
func _shade_look() -> Array:
	var tune := tuning()
	return [tune.slope_shade_strength if tune.slope_shading else 0.0, tune.level_brightness, tune.hill_pieces]


func _backdrop_color() -> Color:
	var rock: Array = _ground_colors.get(_terrain.role("top"), [])
	return rock[0] if not rock.is_empty() else c_outline


## The map the ground is drawn from: on one world map, the mountain covers the dungeon
## (see [method Overworld.surface]).
func _ground_map() -> DungeonMap:
	var map := _world.map
	if not map.has_zones():
		return map
	if _surface_of != map:
		_surface_of = map
		_surface = map.surface if map.surface != null else Overworld.surface(map)
	return _surface


## True if the mountain covers cell [param i] from where the hero stands: the roofed
## dungeon, or with the stepped mountain all of it, the way in too (its arched mouth is
## drawn in the rock).
func _covered(i: int) -> bool:
	var map := _world.map
	if not map.has_zones() or not is_outdoors():
		return false
	return map.roof[i] == 1 or (_terraced() and map.zone[i] != DungeonMap.ZONE_OUTDOORS)


func _terraced() -> bool:
	return not _world.map.cover_ground.is_empty()


## Outdoors under the sun (TUNE "Sun light"), rather than the dungeon's dim lighting.
func _sunlit() -> bool:
	return is_outdoors() and tuning().sun_light


## Outdoor ground: the baked chunks ([method _update_ground]) drawn by the ground layer
## behind this view, shaded by hills; then glints on visible water.
func _draw_ground(x0: int, x1: int, y0: int, y1: int) -> void:
	var map := _world.map
	for ty: int in range(y0, y1 + 1):
		for tx: int in range(x0, x1 + 1):
			var g := map.ground_at(tx, ty)
			if (g.wade or (not g.walkable and not g.blocks_shots)) and _wave_depth(tx * 16.0 + 8.0, ty * 16.0 + 8.0) > 0.3:
				_draw_water_glint(tx, ty)
			elif g.mire:
				_draw_mud_bubble(tx, ty)
	_draw_hill_fx()


## How deep (tiles in from the water's edge) that spot is in the ocean's waves now, negative
## where they have drawn back. INF away from ocean beaches.
func _wave_depth(x: float, y: float) -> float:
	return ShoreWaves.depth(_world.map, x, y, _surf.waves) if tuning().ocean_waves else INF


## Water sparkles: a light dash that comes and goes in each cell, out of step.
func _draw_water_glint(tx: int, ty: int) -> void:
	var h := GroundBaker.map_hash(_world.map, tx, ty)
	var phase := float(h % 97) * 0.37
	if sin(_world.time * 1.7 + phase) < 0.55:
		return
	var x := tx * 16 + h % 12 + 2
	var y := ty * 16 + (h / 16) % 13 + 2
	draw_rect(Rect2(x, -(y + 1), 3.0, 1.0), Color(c_white, 0.55))


## Deep mud: here and there a slow bubble swells and pops.
func _draw_mud_bubble(tx: int, ty: int) -> void:
	var h := GroundBaker.map_hash(_world.map, tx, ty)
	var k := fmod(_world.time * 0.35 + float(h % 97) * 0.21, 3.0)
	if k >= 1.0:
		return
	var at := Vector2(tx * 16 + h % 10 + 3, -(ty * 16 + (h / 16) % 10 + 3))
	var r := floorf(1.0 + k * 2.4)
	if k > 0.92:
		_draw_ring(at, 4.0, 0.8, MudLook.LIGHT)
		return
	draw_rect(Rect2(at - Vector2(r, r - 1.0), Vector2(r * 2.0 + 1.0, r * 2.0 - 1.0)), MudLook.MIDDLE)
	draw_rect(Rect2(at - Vector2(r - 1.0, r), Vector2(r * 2.0 - 1.0, r * 2.0 + 1.0)), MudLook.MIDDLE)
	draw_rect(Rect2(at - Vector2(r - 1.0, r - 1.0), Vector2(1.0, 1.0)), MudLook.LIGHT)


## The dungeon's door outdoors: daylight floods the doorway in the bottom wall.
func _draw_way_out(x0: int, x1: int, y0: int, y1: int) -> void:
	var map := _world.map
	var t := float(GridPhysics.TILE)
	var day := Color.html("#ffe9a8")
	for i: int in map.exit_cells:
		var tx := i % map.width
		var ty := i / map.width
		if tx < x0 or tx > x1 or ty < y0 - 1 or ty > y1 + 1:
			continue
		# The opening in the wall below, then light spilling onto the floor above it.
		draw_rect(Rect2(tx * t, -(ty * t), t, t), Color.html("#c9e8a0"))
		draw_rect(Rect2(tx * t, -(ty * t) - 4.0, t, 4.0), Color.html("#7fc25a"))
		for k: int in 4:
			draw_rect(Rect2(tx * t, -(ty * t + (k + 1) * 6.0), t, 6.0), Color(day, 0.5 - 0.12 * k))


## With less of it than this over mud or shallow water a wide body doesn't sink in (see [method _sunk]).
const SINKS_FROM := 0.5


## Tall grass or shallow water covers the hero's feet.
func _cover_player() -> void:
	var p := _world.player
	if _world.hop_height() > 0.0 or _world.swim.active:
		return
	if p.invulnerable > 0.0 and int(_world.time * 12.0) % 2 == 0:
		return
	_draw_cover(p.x, floorf(p.y - p.radius - 1.0), 12.0, 18.0)
	_cover_with_fort(p.x, floorf(p.y - p.radius - 1.0), 24.0, 28.0)


## How many rows of the pet are under shallow water or mud.
func _wet_rows(pet: Rescue) -> float:
	var feet := pet.y - Rescue.RADIUS - 1.0
	var g := _world.map.ground_at(floori(pet.x / GridPhysics.TILE), floori((feet + 2.0) / GridPhysics.TILE))
	if g == null or not (g.wade or g.mire) or pet.swims(_world) or _wave_depth(pet.x, feet) < 0.0:
		return 0.0
	_pet_look.in_mud = g.mire
	return maxf(2.0, roundf(g.hides * _pet_look.size(_world).y))


## The neighbor's pet: in the grass and shallow water like any animal, with rings around it where it swims.
func _cover_pet(pet: Rescue) -> void:
	if pet.is_under_bridge(_world):
		return
	var size := _pet_look.size(_world)
	if pet.swims(_world):
		var mud := _world.map.is_mire(floori(pet.x / GridPhysics.TILE), floori(pet.y / GridPhysics.TILE))
		_draw_rings(Vector2(roundf(pet.x), roundf(-pet.y)), true, mud, size.x * 0.4)
		return
	var feet := floorf(pet.y - Rescue.RADIUS - 1.0)
	if _pet_look.wet > 0.0:
		var ripple := int(_world.time * 6.0) % 3
		for k: int in int(size.x) - 4:
			if (k + ripple) % 3 != 0:
				draw_rect(Rect2(roundf(pet.x - size.x / 2.0) + 2.0 + k, -(feet + _pet_look.wet), 1.0, 1.0), MudLook.LIGHT if _pet_look.in_mud else Color(c_white, 0.6))
	else:
		_draw_cover(pet.x, feet, size.x, size.y)
	_cover_with_fort(pet.x, feet, size.x + 2.0, size.y + 2.0)


func _cover_enemy(e: Actors.Enemy) -> void:
	if e.attached() or e.airborne() or e.hopping() or e.altitude > 0.0 or Wildlife.is_hidden(e):
		return
	var key := "enemy:" + e.def.id
	if e.shelled():
		key = _shell_key(e.def, e.def.shell.stage(e.shell_hp))
	elif e.def.wild != null:
		var frame := AnimalLook.frame(e, _world.time, _frames[e.def.id])
		if frame != "":
			key += "/" + frame
	var shape := _enemy_shape(e, key)
	if shape != null:
		_draw_cover((shape.x0 + shape.x1) / 2.0, shape.y0, shape.x1 - shape.x0, shape.y1 - shape.y0, shape)
		_cover_with_fort((shape.x0 + shape.x1) / 2.0, shape.y0, shape.x1 - shape.x0 + 2.0, shape.y1 - shape.y0 + 2.0)


## Draws the ground a body stands in over its lower part: blades of grass in front of the
## feet, or water or mud with a ripple line. How much is the ground's "hides" attribute.
## Water and mud follow the outline of [param shape], if there is one.
func _draw_cover(x: float, feet: float, width: float, body: float, shape: StatusFx.Shape = null) -> void:
	if not tuning().tall_grass_hides or _world.map.tiers.is_empty():
		return
	var map := _world.map
	var tx := floori(x / GridPhysics.TILE)
	var ty := floori((feet + 2.0) / GridPhysics.TILE)
	var g := map.ground_at(tx, ty)
	if g == null or g.hides <= 0.0:
		return
	# The waves have drawn back from under them.
	if g.wade and _wave_depth(x, feet) < 0.0:
		return
	var colors: Array[Color] = []
	colors.assign(_ground_colors.get(map.ground[ty * map.width + tx], []))
	if colors.size() < 3:
		return
	var cover := maxf(2.0, roundf(g.hides * body))
	var left := floorf(x - width / 2.0) - 1.0
	var w := int(roundf(width)) + 2
	var bottom := floorf(feet) - 1.0
	if g.mire or g.wade:
		if shape != null:
			cover = roundf(cover * _sunk(map, g, left + 1.0, left + w - 1.0, ty))
		var ripple := int(_world.time * 6.0) % 3
		for k: int in w:
			var rows := _under_cover(shape, left + k, bottom, bottom + cover)
			if rows.y <= rows.x:
				continue
			draw_rect(Rect2(left + k, -rows.y, 1.0, rows.y - rows.x), MudLook.DARK if g.mire else Color(colors[0], 0.75))
			if g.mire:
				draw_rect(Rect2(left + k, -rows.y, 1.0, 1.0), MudLook.LIGHT)
			elif (k + ripple) % 3 != 0:
				draw_rect(Rect2(left + k, -(rows.y + 1.0), 1.0, 1.0), Color(colors[2], 0.9))
		return
	# Wide bodies (animals): a ragged row, and only where the grass really stands.
	var wide := w > 26
	for k: int in w:
		if wide:
			var there := map.ground_at(floori((left + k) / GridPhysics.TILE), ty)
			if there == null or there.hides <= 0.0:
				continue
			var roll := hash(int(left) + k) % 7
			draw_rect(Rect2(left + k, -(bottom + cover - roll), 1.0, cover - roll), colors[roll % (colors.size() - 1)])
			if roll % 2 == 0:
				draw_rect(Rect2(left + k, -(bottom + cover - roll), 1.0, 1.0), colors[colors.size() - 1])
			continue
		var hgt := cover - float((k * 5 + int(x)) % 3)
		var tip := colors[colors.size() - 1]
		var blade := colors[1 + k % 2] if colors.size() > 3 else colors[1]
		draw_rect(Rect2(left + k, -(bottom + hgt), 1.0, hgt - 1.0), blade)
		draw_rect(Rect2(left + k, -(bottom + hgt), 1.0, 1.0), tip)


## How far (0 to 1) a body from [param x0] to [param x1] (world px) sinks into [param g] in row [param ty]: it stays on top
## while much of it is on other ground.
static func _sunk(map: DungeonMap, g: GroundDef, x0: float, x1: float, ty: int) -> float:
	var inside := 0
	var all := maxi(1, int(x1 - x0))
	for k: int in all:
		var there := map.ground_at(floori((x0 + k) / GridPhysics.TILE), ty)
		if there != null and there.mire == g.mire and there.wade == g.wade:
			inside += 1
	return clampf((float(inside) / all - SINKS_FROM) / (1.0 - SINKS_FROM), 0.0, 1.0)


## From where to where (world px, y up) a body is under water or mud that reaches from [param low] to [param high], at the
## column [param x]: all of it without a [param shape], else only where that has a body.
static func _under_cover(shape: StatusFx.Shape, x: float, low: float, high: float) -> Vector2:
	if shape == null:
		return Vector2(low, high)
	var body := shape.column(x + 0.5)
	return Vector2(maxf(low, body.y), minf(high, body.x)) if body != Vector2.ZERO else Vector2.ZERO


## Screenshots outdoors: the hero in tall grass near stairs up a cliff, a slime wading in
## shallow water and another in the grass. Needs --outdoors.
func _stage_hills() -> void:
	var map := _world.map
	tuning().show_debug_overlay = false
	if not map.outdoor:
		return
	for e: Actors.Enemy in _world.enemies:
		e.stun = maxf(e.stun, 0.5)
		e.state = Actors.Enemy.State.IDLE
	if _smoke_frames == 60:
		_world.clear_enemies()
		var start := Vector2i(map.start_x, map.start_y)
		var ramp := _nearest_ground(start, "ramp_ns")
		var spot := _nearest_ground(ramp - Vector2i(0, 3), "tall_grass")
		var p := _world.player
		p.x = (spot.x + 0.5) * GridPhysics.TILE
		p.y = (spot.y + 0.5) * GridPhysics.TILE
		p.aim = Vector2(0, -1)
		p.invulnerable = 0.0
		var slime := _world.def_by_id("slime")
		if slime != null:
			var wet := _nearest_ground(spot, "shallow_water")
			for at: Vector2i in [wet, _nearest_ground(spot + Vector2i(3, 1), "tall_grass")]:
				var e := Actors.Enemy.new(slime, (at.x + 0.5) * GridPhysics.TILE, (at.y + 0.5) * GridPhysics.TILE)
				e.stun = 1.0
				_world.enemies.append(e)
		_world.camera = Vector2(p.x, p.y)
		_smoke_pose_at = _smoke_time + 0.4
	elif _smoke_pose_at > 0.0 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## The reachable cell of ground [param id] nearest [param from] (or [param from] itself).
func _nearest_ground(from: Vector2i, id: String) -> Vector2i:
	var map := _world.map
	var best := from
	var best_d := INF
	for i: int in map.floor_cells():
		var at := Vector2i(i % map.width, i / map.width)
		var d := Vector2(at - from).length()
		if d < best_d and map.ground_at(at.x, at.y).id == id:
			best = at
			best_d = d
	return best


## Screenshots of the door between the areas: the hero just inside it (the dungeon's
## daylit way out, or the cave mouth outdoors with --outdoors).
func _stage_door() -> void:
	tuning().show_debug_overlay = false
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		_world.go_to_exit()
		_world.player.invulnerable = 0.0
		_world.player.aim = Vector2(0, 1) if _world.map.outdoor else Vector2(0, -1)
		_smoke_pose_at = _smoke_time + 0.5
	elif _smoke_pose_at > 0.0 and _smoke_time >= _smoke_pose_at:
		shot_ready = true


## Screenshots in deep water: "swim" (swimming, --face picks the way), "swim_hop" (hopping in),
## "swim_60" (going under, that many hundredths of a second in). Needs --outdoors.
func _stage_swim() -> void:
	var map := _world.map
	tuning().show_debug_overlay = false
	if not map.outdoor:
		return
	var p := _world.player
	var faces: Dictionary = {"down": Vector2(0, -1), "up": Vector2(0, 1), "left": Vector2.LEFT, "right": Vector2.RIGHT}
	var dir: Vector2 = faces.get(face_override, Vector2(0, -1))
	if _smoke_frames == 60:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var best := INF
		for i: int in map.floor_cells():
			var at := (Vector2(i % map.width, i / map.width) + Vector2(0.5, 0.5)) * GridPhysics.TILE
			var away := Vector2(i % map.width - map.start_x, i / map.width - map.start_y).length()
			# Room to swim: three more cells of deep water ahead.
			var ahead := Vector2i(i % map.width, i / map.width) + Vector2i(dir) * 4
			if away < best and map.is_swim(ahead.x, ahead.y) and Swimming.hop_spot(map, at, dir * 90.0, p.radius, true) != Vector2.INF:
				best = away
				p.x = at.x
				p.y = at.y
		p.invulnerable = 0.0
		p.aim = dir
		_world.camera = Vector2(p.x, p.y)
		_world.swim.entry = Vector2(p.x, p.y)
		_world.swim.entry_hp = p.hp
		_world.hop_to(Swimming.hop_spot(map, Vector2(p.x, p.y), dir * 90.0, p.radius, true))
		return
	if _smoke_frames < 60 or _frozen:
		return
	p.aim = dir
	var ready := false
	match pose:
		"swim_hop":
			ready = _world.ledge_hop >= GameWorld.LEDGE_HOP_TIME * 0.45
		"swim":
			ready = _world.swim.active and _world.stamina.value < 90.0
			if ready:
				p.x += dir.x * 32.0
				p.y += dir.y * 32.0
				p.moving = true
				_world.camera = Vector2(p.x, p.y)
		_:
			if _world.swim.active and _world.swim.drowning < 0.0:
				_world.stamina.value = 0.0
			ready = _world.swim.drowning >= int(pose.get_slice("_", 1)) / 100.0
	if ready:
		_frozen = true
		shot_ready = true


func _staged_hop(at: Vector2, way: Vector2) -> Vector2:
	if not pose.contains("gap"):
		return _world.ledge_drop(at.x, at.y, way * 90.0)
	var gap := Vector2i((at / GridPhysics.TILE).floor()) + Vector2i(way)
	if _world.map.is_swim(gap.x, gap.y) == pose.ends_with("rock"):
		return Vector2.INF
	return _world.gap_landing(at.x, at.y, way * 90.0)


## Screenshots of a hop down a ledge, caught near the top of the jump. Needs --outdoors.
## Mid-hop down the nearest ledge, going the way --face says (down). From frame [param at].
## With a "gap" pose it is a hop over the nearest one-tile gap: "gap_water" or "gap_rock".
func _stage_ledge(at_frame: int) -> void:
	var map := _world.map
	tuning().show_debug_overlay = false
	if not map.outdoor:
		return
	var ways: Dictionary = {"up": Vector2(0, 1), "left": Vector2.LEFT, "right": Vector2.RIGHT}
	var way: Vector2 = ways.get(face_override, Vector2(0, -1))
	if _smoke_frames == at_frame:
		_world.clear_enemies()
		tuning().enemy_count = 0
		var start := Vector2i(map.start_x, map.start_y)
		var p := _world.player
		var best := INF
		for i: int in map.floor_cells():
			var at := Vector2((i % map.width + 0.5) * GridPhysics.TILE, (i / map.width + 0.5) * GridPhysics.TILE)
			var land := _staged_hop(at, way)
			var d := Vector2(i % map.width - start.x, i / map.width - start.y).length()
			if land != Vector2.INF and d < best:
				best = d
				p.x = at.x
				p.y = at.y
		p.invulnerable = 0.0
		p.aim = way
		_world.camera = Vector2(p.x, p.y)
		if best == INF:
			push_error("No such hop near here; try another --seed or --face")
			return
		_world.hop_to(_staged_hop(Vector2(p.x, p.y), way))
	elif _smoke_frames > at_frame and not _frozen and _world.ledge_hop >= GameWorld.LEDGE_HOP_TIME * 0.45:
		_frozen = true
		shot_ready = true
