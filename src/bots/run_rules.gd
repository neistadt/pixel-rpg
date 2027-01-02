class_name RunRules
extends RefCounted
## The rules' data a run is played by ([RunRecording]'s own when it is watched again), read once
## and shared by many runs.

var tuning: Tuning
var enemies: Array[EnemyDef] = []
var weapons: Array[WeaponDef] = []
var shields: Array[ShieldDef] = []
var arrows: Array[ArrowDef] = []
var pickups: Array[PickupDef] = []
var stats: Array[StatDef] = []
var spells: Array[SpellDef] = []
var skills: SkillDef.Book
var bots: BotSkill.Book
var tips: TipDef.Book
var mission: MissionBook
## Path in assets -> text, for the recordings ([constant RunRecording.CONTENT]).
var texts: Dictionary = {}
# The larger world (journeys only).
var world: WorldDef
var terrain: TerrainDef
var scenery: SceneryDef
var forts: FortDef
var armors: Array[ArmorDef] = []
var stories: ItemStories
var homes: HomeDef
var towns: TownDef
var tales: TownTales
var foods: Array[FoodDef]
var dungeons: Array[DungeonDef] = []


## The game as it is now, with [param tweaks] (tuning keys -> values) to try out.
func _init(tweaks: Dictionary = {}) -> void:
	tuning = Tuning.from_dict(tweaks, Tuning.from_dict(PixelAssets.parse_json(PixelAssets.read_text("res://assets/tuning/defaults.json"))))
	for path: String in RunRecording.CONTENT:
		texts[path] = PixelAssets.read_text("res://assets/" + path)
	enemies = EnemyDef.parse_all(texts["content/enemies.json"])
	enemies.append_array(EnemyDef.parse_all(texts["content/animals.json"]))
	weapons = WeaponDef.parse_all(texts["content/weapons.json"])
	shields = ShieldDef.parse_all(texts["content/shields.json"])
	armors = ArmorDef.parse_all(PixelAssets.read_text("res://assets/content/armors.json"))
	stories = ItemStories.read()
	arrows = ArrowDef.parse_all(texts["content/arrows.json"])
	pickups = PickupDef.parse_all(texts["content/pickups.json"])
	stats = StatDef.parse_all(texts["content/stats.json"])
	spells = SpellDef.parse_all(texts["content/spells.json"])
	skills = SkillDef.parse(texts["content/skills.json"])
	bots = BotSkill.parse(PixelAssets.read_text("res://assets/content/bots.json"))
	tips = TipDef.parse(PixelAssets.read_text("res://assets/content/tips.json"))
	mission = MissionBook.read()
	world = WorldDef.parse(PixelAssets.read_text("res://assets/content/world.json"))
	terrain = TerrainDef.parse(PixelAssets.read_text("res://assets/content/terrain.json"))
	scenery = SceneryDef.parse(PixelAssets.read_text("res://assets/content/scenery.json"))
	forts = FortDef.parse(PixelAssets.read_text("res://assets/content/fort.json"))
	homes = HomeDef.parse(PixelAssets.read_text("res://assets/content/homes.json"), forts)
	towns = TownDef.parse(PixelAssets.read_text("res://assets/content/towns.json"), scenery, homes, terrain)
	tales = TownTales.parse(PixelAssets.read_text("res://assets/content/town_tales.json"))
	foods = FoodDef.parse_all(PixelAssets.read_text("res://assets/content/foods.json"))
	dungeons = DungeonDef.with_fort(DungeonDef.parse_all(PixelAssets.read_text("res://assets/content/dungeons.json")), forts)


func enemy(id: String) -> EnemyDef:
	for def: EnemyDef in enemies:
		if def.id == id:
			return def
	return null


## The enemies that dungeons spawn by themselves.
func common_enemies() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for def: EnemyDef in enemies:
		if def.wild == null and not def.boss and def.weight > 0:
			out.append(def)
	return out
