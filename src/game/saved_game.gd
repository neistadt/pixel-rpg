class_name SavedGame
extends RefCounted
## Where the hero left off in a larger world, for CONTINUE on the title: where they stand (on
## the land or in a dungeon), hit points, arrows, stamina, level, XP and points, bosses beaten and their look. It is
## one small file in the world's folder ([LandStore]), next to the land itself. Living
## enemies and loot on the floor aren't kept: those are new after closing the game.

const FILE := "game.bin"
## Raise it when what is stored changes its meaning. Not for added entries: read those with
## [method Dictionary.get] and a fallback, so older saves still load.
const FORMAT := 1

## The world's folder, its seed, and when this was saved (unix seconds).
var folder: String = ""
var world_seed: int = 0
var saved_at: int = 0
## The hero's look: {"sex", "race", "seed"} (see [method HeroSprites.roll]), and their "name" (none: saved before they had one).
var look: Dictionary = {}
## Where the hero stands: in world px (tile * 16), or, in a dungeon, in px on its own map.
var at: Vector2 = Vector2.ZERO
var in_dungeon: bool = false
## Plan cell of that dungeon ([member DungeonSite.cell]), its entrance (tile in the world),
## and where the hero came onto its floors (see [Respawn]).
var dungeon: Vector2i = Vector2i.ZERO
var entrance: Vector2i = Vector2i.ZERO
var floors_from: Dictionary = {}
## Up in a fort: its plan cell ([member dungeon]) and which storey (0 = not).
var storey: int = 0
var aim: Vector2 = Vector2.DOWN
var facing_left: bool = false
var hp: int = Actors.Player.MAX_HP
var arrows: int = 0
var stamina: float = Stamina.MAX
var tired: bool = false
## Where they went into the water they are swimming in (world px), and their hit points then.
var swim_from: Vector2 = Vector2.ZERO
## In the water under a bridge, not on it.
var swims_under: bool = false
var swim_hp: int = Actors.Player.MAX_HP
## See [member GameWorld.beaten].
var beaten: Dictionary = {}
## See [Leveling].
var level: int = 1
var xp: int = 0
var xp_total: int = 0
## See [member HeroStats.placed].
var points: Dictionary = {}
## For which stats they were placed ([constant HeroStats.EDITION]).
var points_edition: int = HeroStats.EDITION
## What they learned ([method Skills.to_dict]; empty: nothing, or saved before there were skills).
var skills: Dictionary = {}
## What the hero has ([method Equipment.to_dict]; empty: saved before games had their own), and
## who is beaten on the first beach ([member WashedAshore.beaten]).
var gear: Dictionary = {}
var ashore: Dictionary = {}
## The tutorial ([method Tips.to_dict]).
var tips: Dictionary = {}
var mud: Dictionary = {}
## The first mission ([method Mission.to_dict]).
var mission: Dictionary = {}
## Which quest is tracked ([method QuestLog.to_dict]).
var quests: Dictionary = {}
## The keyring ([method Keyring.to_data]).
var keys: Array = []
## Food and drink ([method Provisions.to_data]).
var food: Array = []
## Killed monsters that stay dead ([method Fallen.to_data]).
var fallen: Array = []
## The waypoints awake ([method Waypoints.to_dict]) and what was found ([method Discoveries.to_dict]; empty: saved before that counted).
var waypoints: Dictionary = {}
var found: Dictionary = {}
## Their spells ([method Magic.to_dict]; empty: saved before there were any).
var magic: Dictionary = {}
## Who knows the hero's name ([method Acquaintances.to_data]).
var known_to: Array = []
## What the place is called, for the hero's card ("" = saved before there were cards).
var place: String = ""


## The game [param w] as it is now, or null while there is nowhere to come back to.
static func of(w: GameWorld) -> SavedGame:
	if w.land == null or w.land.loading or (w.below == null and not w.map.windowed):
		return null
	var g := SavedGame.new()
	var p := w.player
	var origin := Vector2(w.map.origin) * GridPhysics.TILE
	g.world_seed = w.world_seed()
	g.saved_at = int(Time.get_unix_time_from_system())
	g.look = w.look.duplicate()
	# Halfway over a ledge there is nothing to stand on: they have landed by the time they are back.
	g.at = (w._hop_to if w.ledge_hop >= 0.0 else Vector2(p.x, p.y)) + origin
	if w.below != null:
		g.in_dungeon = true
		g.dungeon = w.below.cell
		g.entrance = w.below.front()
		g.floors_from = w.respawn._entrances.duplicate()
	if w.map.fort != null:
		g.dungeon = w.map.fort.cell
		g.storey = w.map.storey
	g.aim = p.aim
	g.facing_left = p.facing_left
	g.hp = p.hp
	g.arrows = w.arrows_left
	g.stamina = w.stamina.value
	g.tired = w.stamina.tired
	g.swim_from = w.swim.entry + origin
	g.swims_under = w.is_under_bridge()
	g.swim_hp = w.swim.entry_hp
	g.beaten = w.beaten.duplicate(true)
	g.level = w.leveling.level
	g.xp = w.leveling.xp
	g.xp_total = w.leveling.total
	g.points = w.stats.placed.duplicate()
	g.points_edition = HeroStats.EDITION
	g.skills = w.skills.to_dict()
	g.gear = w.gear.to_dict() if w.gear != null else {}
	g.ashore = w.ashore.beaten.duplicate()
	g.tips = w.tips.to_dict()
	g.mud = w.mud.to_dict()
	g.mission = w.mission.to_dict()
	g.quests = w.quests.to_dict()
	g.keys = w.keyring.to_data()
	g.food = w.provisions.to_data()
	g.fallen = w.fallen.to_data()
	g.waypoints = w.waypoints.to_dict()
	g.found = w.discoveries.to_dict()
	g.magic = w.magic.to_dict()
	g.known_to = w.acquaintances.to_data()
	g.place = place_of(w)
	return g


## What the place where the hero of [param w] is is called: the dungeon, fort or town, the first neighbor's home, or the zone.
static func place_of(w: GameWorld) -> String:
	if w.townsfolk.town() != null:
		return w.townsfolk.town().story.name
	var called := w.place_name()
	if called != "":
		return called
	var home := w.map.home
	var tile := Vector2i(floori(w.player.x / GridPhysics.TILE), floori(w.player.y / GridPhysics.TILE)) + w.map.origin
	if w.below == null and home != null and home.yard_area().has_point(tile) and w.mission.known_home(w) != null:
		return w.mission.known_home(w).name
	var plan := w.land.atlas.plan
	var zone := plan.zone_at(Vector2i((Vector2(tile) / plan.cell_tiles).floor())) if w.below == null else WorldPlan.NO_ZONE
	return plan.zones[zone].name if zone != WorldPlan.NO_ZONE else ""


func hero_name() -> String:
	return str(look.get("name", ""))


## The tile in the world whose land has to be there to go on.
func tile() -> Vector2i:
	return entrance if in_dungeon else Vector2i((at / GridPhysics.TILE).floor())


## Puts the hero of [param w], who has just come to [method tile], back as they were.
func put(w: GameWorld) -> void:
	var p := w.player
	w.leveling.restore(level, xp, xp_total)
	# Placed when there were other stats: all of them are free again, once.
	w.stats.placed = points.duplicate() if points_edition == HeroStats.EDITION else {}
	w.stats.apply(w)
	w.skills.apply_dict(skills)
	w.skills.apply(w)
	p.hp = clampi(hp, 1, p.max_hp)
	p.aim = aim
	p.facing_left = facing_left
	p.invulnerable = Respawn.SAFE_TIME
	w.arrows_left = clampi(arrows, 0, w.quiver_size())
	w.stamina.value = clampf(stamina, 0.0, w.stamina.most)
	w.stamina.tired = tired
	w.mud.apply_dict(mud)
	var spot := at - Vector2(w.map.origin) * GridPhysics.TILE
	if in_dungeon:
		var site := _site(w.map)
		if site == null:
			# Gone, which shouldn't happen: they stand where its entrance was.
			return
		w.resume_below(site, spot_in(site.map, at), floors_from)
		return
	if storey > 0:
		for site: FortSite in w.map.forts:
			if site.cell == dungeon:
				w.resume_storey(site, storey, spot)
				if w.map.fort != null:
					return
	# Land made anew by an update may have rock there: then beside it, where they are now.
	# Saved astride the side of a bridge, from before those had any.
	if not swims_under and GridPhysics.overlaps(w.map, spot.x, spot.y, p.radius, p.radius, true):
		spot = ((spot / GridPhysics.TILE).floor() + Vector2(0.5, 0.5)) * GridPhysics.TILE
	if GridPhysics.overlaps(w.map, spot.x, spot.y, p.radius, p.radius, true, swims_under):
		return
	p.x = spot.x
	p.y = spot.y
	w.camera = spot
	var in_mud := w.map.is_mire(floori(spot.x / GridPhysics.TILE), floori(spot.y / GridPhysics.TILE))
	if in_mud or swims_under or w.map.is_swim(floori(spot.x / GridPhysics.TILE), floori(spot.y / GridPhysics.TILE)):
		w.swim.active = true
		w.swim.in_mud = in_mud
		w.swim.entry = swim_from - Vector2(w.map.origin) * GridPhysics.TILE
		w.swim.entry_hp = clampi(swim_hp, 1, p.max_hp)


func _site(map: DungeonMap) -> DungeonSite:
	for s: Stairwell in map.stairs:
		if s.site != null and s.site.cell == dungeon:
			return s.site
	return null


## [param spot] on [param map] if there is room for the hero, else the bottom of the first stairs.
static func spot_in(map: DungeonMap, spot: Vector2) -> Vector2:
	return map.stairs[0].outside(true) if GridPhysics.overlaps(map, spot.x, spot.y, GameWorld.PLAYER_RADIUS, GameWorld.PLAYER_RADIUS) else spot


# ------------------------------------------------------------------ storage

func to_bytes() -> PackedByteArray:
	return var_to_bytes({
		"format": FORMAT, "seed": world_seed, "savedAt": saved_at, "look": look, "at": at,
		"inDungeon": in_dungeon, "dungeon": dungeon, "entrance": entrance, "floorsFrom": floors_from,
		"aim": aim, "facingLeft": facing_left, "hp": hp, "arrows": arrows, "stamina": stamina,
		"tired": tired, "swimFrom": swim_from, "swimsUnder": swims_under, "swimHp": swim_hp, "beaten": beaten, "storey": storey,
		"level": level, "xp": xp, "xpTotal": xp_total, "points": points, "pointsEdition": points_edition, "skills": skills, "gear": gear, "ashore": ashore, "tips": tips, "mud": mud, "mission": mission, "quests": quests, "keys": keys, "food": food,
		"fallen": fallen, "waypoints": waypoints, "found": found, "knownTo": known_to, "magic": magic, "place": place,
	})


## Null if [param bytes] isn't a saved game.
static func from_bytes(bytes: PackedByteArray) -> SavedGame:
	var stored: Variant = bytes_to_var(bytes) if bytes.size() >= 8 else null
	if not stored is Dictionary or int((stored as Dictionary).get("format", 0)) != FORMAT:
		return null
	var d: Dictionary = stored
	var g := SavedGame.new()
	g.world_seed = int(d["seed"])
	g.saved_at = int(d["savedAt"])
	g.look = d["look"]
	g.at = d["at"]
	g.in_dungeon = bool(d["inDungeon"])
	g.dungeon = d["dungeon"]
	g.entrance = d["entrance"]
	g.floors_from = d["floorsFrom"]
	g.aim = d["aim"]
	g.facing_left = bool(d["facingLeft"])
	g.hp = int(d["hp"])
	g.arrows = int(d["arrows"])
	g.stamina = float(d["stamina"])
	g.tired = bool(d["tired"])
	g.swim_from = d["swimFrom"]
	g.swims_under = bool(d.get("swimsUnder", false))
	g.swim_hp = int(d["swimHp"])
	g.beaten = d["beaten"]
	g.storey = int(d.get("storey", 0))
	g.level = int(d.get("level", 1))
	g.xp = int(d.get("xp", 0))
	g.xp_total = int(d.get("xpTotal", 0))
	g.points = d.get("points", {})
	g.points_edition = int(d.get("pointsEdition", 1))
	g.skills = d.get("skills", {})
	g.gear = d.get("gear", {})
	g.ashore = d.get("ashore", {})
	g.tips = d.get("tips", {})
	g.mud = d.get("mud", {})
	g.mission = d.get("mission", {})
	g.quests = d.get("quests", {})
	g.keys = d.get("keys", [])
	g.food = d.get("food", [])
	g.fallen = d.get("fallen", [])
	g.waypoints = d.get("waypoints", {})
	g.found = d.get("found", {})
	g.magic = d.get("magic", {})
	g.known_to = d.get("knownTo", [])
	g.place = str(d.get("place", ""))
	return g


## The game saved in the world folder [param world_folder], or null. If the newest file is
## broken, the one before it.
static func read(world_folder: String) -> SavedGame:
	if not FileAccess.file_exists(world_folder.path_join(LandStore.PLAN_FILE)):
		return null
	for file: String in [FILE, FILE + LandStore.OLD]:
		var path := world_folder.path_join(file)
		var g := from_bytes(FileAccess.get_file_as_bytes(path)) if FileAccess.file_exists(path) else null
		if g != null:
			g.folder = world_folder
			return g
	return null


## Every game that can be continued, the last one played first.
static func all(root: String = LandStore.FOLDER) -> Array[SavedGame]:
	var out: Array[SavedGame] = []
	for folder_path: String in LandStore.worlds(root):
		var g := read(folder_path)
		if g != null:
			out.append(g)
	out.sort_custom(func(a: SavedGame, b: SavedGame) -> bool: return a.saved_at > b.saved_at)
	return out
