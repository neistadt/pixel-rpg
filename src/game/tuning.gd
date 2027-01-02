class_name Tuning
extends RefCounted
## Feel-tuning values. Defaults live in assets/tuning/defaults.json (camelCase keys);
## changes made in the tuning panel are saved on the device. Distances are world px.

## JSON keys, in order. Each maps to the snake_case property of the same name.
const FIELDS: Array[String] = [
	"moveSpeed", "acceleration", "deadZone", "fullSpeedDistance", "proportionalSpeed",
	"attackCooldown", "attackRange", "attackArcDegrees", "autoAim", "hitstop", "screenShake",
	"knockback", "enemyCount", "showDebugOverlay", "steeringMode", "showJoystick", "trackpadSize", "dragSize",
	"cameraOffset", "shieldEnabled", "bumpRestitution",
	"playerMass", "aggressionSpeed", "touchAlwaysHurts", "touchKnockback", "staggerTime", "enemyCollisions", "viewTiles",
	"chargeMoveFactor", "swipeDashAttack", "steerDoubleTapDash", "dashSpeed",
	"dashTime", "dashCooldown", "burnTime", "freezeTime", "shockTime", "bleedTime",
	"spawnOnly", "shieldBlocksExplosions", "hitJumpersMidair", "armorTurnFactor",
	"bossDoorLocks", "bossMaxMinions", "bossDeathCeremony", "bossDeathTime", "shieldBlocksFist", "clingSlowFactor", "clingMaxSlow", "dashShakesClingers",
	"aoeHitsClingers", "shieldBlocksClingers", "swarmChanceFactor", "clingGripBonus",
	"chargedHitsClingers",
	"lighting", "darkness", "wallTorches", "torchSpacing", "torchRadius", "heroLight",
	"heroLightRadius", "elementLights", "lightBands", "lightGlow", "dropShadows", "wallShade",
	"staminaEnabled", "staminaBlockCost", "staminaChargeDrain", "staminaDashCost", "staminaTiredNoDash", "staminaRegenRate",
	"staminaRegenDelay", "staminaTiredDelay", "staminaTiredSpeed", "staminaTiredUntil",
	"staminaReleaseWhenEmpty", "swimming", "swimDrain", "swimDrainPerKg", "mudSlow", "mudLasts", "drunkSway",
	"quiverSize", "weaponSwapTime", "emptyQuiverSwaps", "magicMana", "manaRefill", "manaDrops", "spellCooldown", "wardHits", "wheelSlowMotion", "dropRateFactor", "dropNeedBoost",
	"pickupLifetime", "punchDamage", "armorStrength", "swapTradePlaces",
	"groundSpeeds", "slopeSpeed", "slopePull", "slopeShading", "slopeShadeStrength",
	"tallGrassHides", "sunLight", "sunWarmth", "sunShadows", "cliffStyle",
	"levelBrightness", "cliffBevel", "cliffShadows", "ledgeHop", "gapHop", "layeredEdges", "hillPieces",
	"fieldOfView", "sightRange", "sightRangeOutdoors", "sightOutdoors", "sightCliffLevels", "outdoorSize", "rememberSeen", "seenBrightness", "sightFade", "softSight", "sightBlur", "daylightIn", "seeThroughWalls", "seeThroughReach",
	"fixedStep", "stepRate", "letterbox", "bigText", "titleWipe", "bossSlowMotion", "slowMotionScale", "slowMotionTime", "zoomPunch", "eyeAdaptation", "eyeAdaptTime", "openingScene", "stormScene", "oceanWaves", "waveTime", "stepVolume", "stepsInside", "birdVolume",
	"animals", "animalsWarn", "animalCount", "monsterShare", "animalVolume",
	"warpMap", "minimap", "minimapSize", "minimapTiles", "mapTiles",
	"dungeonDifficulty", "dungeonFloors", "stairsPerFloor", "respawnOnFloor", "wakeAtWaypoint", "waypointOpens", "bossHeals", "stayDead", "stayDeadTiles",
	"worldTiles", "zoneTiles", "zoneSmallest", "zoneLargest", "riverAmount", "dangerPockets", "dungeonDensity", "mountainDungeonDensity", "fortDensity", "passTiles", "forestShare", "territoryShare", "treeAmount", "treesStopShots", "branchAmount", "branchBlows", "treeFade", "treeShadows", "beachStart", "bareStart", "homeFitsRace", "quietRoad", "talkByItself", "childLeash", "worldsKept",
	"xpFactor", "xpFirstLevel", "xpCurve", "levelUpHeals", "shyAnimalsXp", "xpNumbers", "discoveryXp",
	"pointsPerLevel", "pointStrength", "critDamage",
	"skillPointsPerLevel", "comboTime", "riposteTime", "rollingTime", "pinTime", "splitDegrees",
]

var move_speed: float = 0.0
var acceleration: float = 0.0
var dead_zone: float = 0.0
var full_speed_distance: float = 0.0
var proportional_speed: bool = false
## The game rules advance in fixed steps of 1/[member step_rate] s, so the game plays the
## same at any frame rate (30, 60, 90 or 120 Hz screens). Off = one step per drawn frame.
var fixed_step: bool = true
## Rule steps per second when [member fixed_step] is on.
var step_rate: int = 120
var attack_cooldown: float = 0.0
var attack_range: float = 0.0
var attack_arc_degrees: float = 0.0
var auto_aim: bool = false
var hitstop: float = 0.0
var screen_shake: float = 0.0
## Big moments (boss intro): black bars slide in at the top and bottom (issue 54).
var letterbox: bool = true
## Big moments: large text for a boss's name and for entering an area.
var big_text: bool = true
## Seconds a place's name takes to wipe in, and again to wipe away (David, Dec 22: slowly).
var title_wipe: float = 1.4
## Big moments (top charged attack, boss death) zoom the view in by this many whole pixel
## steps for a moment, keeping the pixel art crisp (0 = off).
var zoom_punch: int = 1
## The larger world starts with the hero waking on the beach, like a film (see [Opening]).
var opening_scene: bool = true
## Before that, the storm at sea that wrecks the boat (see [Storm]).
var storm_scene: bool = true
## A new game starts on the beach of a larger world; off = in the old dungeon with its outdoors.
var beach_start: bool = true
## A new game there starts with nothing in hand, on a shut-in beach that teaches the moves.
var bare_start: bool = true
## Starting a new game deletes the saved worlds played longest ago until this many are left
## (0 = keeps all). David picked 5 (Dec 22).
var worlds_kept: int = 5
## The ocean draws back from its beaches and washes in again (see [ShoreWaves]), every
## [member wave_time] seconds.
var ocean_waves: bool = true
var wave_time: float = 6.5
## How loud the hero's footsteps are (0 = none; see [Footsteps]), and whether they are also
## heard inside dungeons.
var step_volume: float = 0.6
var steps_inside: bool = false
## How loud the birds outside are (0 = none; see [Birds]).
var bird_volume: float = 0.6
## Animals live in the easier zones of a larger world (see [Habitat]); off = the same monsters
## as everywhere.
var animals: bool = true
## Boars, bucks and others warn (yellow "!") and attack only up close (red "!"); backing away
## stops them. Off = they attack on sight, or when the hero stays near.
var animals_warn: bool = true
## How many of them there are in the land around the hero (about 160x160 tiles).
var animal_count: int = 70
## Open question: how much of what turns up there are slimes and other monsters after all (0-1).
var monster_share: float = 0.0
## How loud animals are (0 = off).
var animal_volume: float = 0.7
## Going through a doorway the eyes adjust: outdoors starts washed out bright, inside starts
## nearly black, then each settles over [member eye_adapt_time] seconds.
var eye_adaptation: bool = true
var eye_adapt_time: float = 1.6
## Minimap in the top right corner (tap it for the world map), and its size as a share of
## the screen's short side.
## Testing: the larger world's map shows everything, and a tap on it goes there.
var warp_map: bool = true
## Testing: the map can show whose land is whose though nobody has told the hero.
var owners_on_map: bool = false
var minimap: bool = true
var minimap_size: float = 0.24
## Tiles across the minimap, and across the screen's short side on the full world map (both
## snap to whole pixels per tile).
var minimap_tiles: int = 48
var map_tiles: int = 120
## How hard the dungeon is, 1 to 5: harder ones go deeper (assets/content/dungeons.json).
var dungeon_difficulty: int = 3
## Exactly this many floors instead (0 = by difficulty).
var dungeon_floors: int = 0
## At most this many stairs down from each floor.
var stairs_per_floor: int = 3
## The planned larger world ([WorldPlanner]): tiles per side (4096 = about 9 minutes' walk).
var world_tiles: int = 4096
## A typical zone is this many tiles across; the smallest and largest are shares of its area.
var zone_tiles: int = 400
var zone_smallest: float = 0.35
var zone_largest: float = 2.0
## How many rivers (1 = normal).
var river_amount: float = 1.0
## Chance for a zone in the half near the start to be much harder than those around it.
var danger_pockets: float = 0.12
## Share of the zones that have a dungeon (there is always one near the start).
var dungeon_density: float = 0.5
## The same for mountain dungeons, which only stand in mountains and hills.
var mountain_dungeon_density: float = WorldPlanner.MOUNTAIN_DUNGEONS
## The same for forts, which stand anywhere but in mountains.
var fort_density: float = WorldPlanner.FORTS
## Share of the zones that are forest.
var forest_share: float = WorldPlanner.FORESTS
## Share of all zones each race owns (0 = nobody owns land, and everybody starts anywhere on the coast).
var territory_share: float = WorldPlanner.TERRITORIES
## How many trees new land gets, in forests and everywhere else (1 = normal).
var tree_amount: float = 1.0
## Trunks stop arrows and shots (off = they fly past).
var trees_stop_shots: bool = true
## How many broken branches lie about in new land (1 = normal), and how many blows of a blade clear them.
var branch_amount: float = 1.0
var branch_blows: int = 2
## How much a tree stays visible in front of the hero or an attacker (1 = it hides them).
var tree_fade: float = 0.4
var tree_shadows: bool = true
## Tiles from one mountain pass to the next along a border (0 = no rock around mountains).
var pass_tiles: int = 240
## Dying on a lower floor puts you back at the stairs you came down by (off = the start).
var respawn_on_floor: bool = true
## Dying out in the open brings you to the nearest waypoint you woke (off = always to the beach).
var wake_at_waypoint: bool = true
## Open question: the list of waypoints opens when you walk up to one (off = tap the button there).
var waypoint_opens: bool = false
## When you die, a boss gets its health and shell back and its minions are gone.
var boss_heals: bool = true
## The first neighbor's home goes by their race: a human's farm, an elf's grove, an orc's camp (off =
## a farm for everybody).
var home_fits_race: bool = true
## Nothing that attacks on sight settles along the road to them.
var quiet_road: bool = true
## They speak up when the hero comes near, without a tap.
var talk_by_itself: bool = false
## How far the hero may stray from the child who leads them (tiles).
var child_leash: float = 6.0
## Killed monsters stay dead until the hero is [member stay_dead_tiles] tiles away (see [Fallen];
## off = a new one appears somewhere near after 3 s).
var stay_dead: bool = true
var stay_dead_tiles: int = 200
var knockback: float = 0.0
var enemy_count: int = 0
var show_debug_overlay: bool = false
## "point", "trackpad" or "drag". See [Steering].
var steering_mode: String = "drag"
## Trackpad radius as a fraction of the screen's short side.
var trackpad_size: float = 0.0
## Drag distance for full speed, as a fraction of the screen's short side.
var drag_size: float = 0.0
## Shifts the hero up the screen, away from the thumbs, as a fraction of screen height.
var camera_offset: float = 0.0
## A see-through joystick shows where to steer (David, Dec 24: children dragged across the whole screen).
var show_joystick: bool = true
## How much the view and the feet sway after too much to drink (0 = not at all).
var drunk_sway: float = 1.0
## Roughly how many tiles fit the screen's short side. Snaps to a whole-number pixel scale.
var view_tiles: float = 13.0
## Shield width and bounce belong to the equipped shield (assets/content/shields.json).
var shield_enabled: bool = false
## Bounciness of an ordinary body-to-body bump.
var bump_restitution: float = 0.0
var player_mass: float = 3.0
## Contact only hurts if the enemy is moving into you faster than this (world px/s).
var aggression_speed: float = 0.0
## Touching an enemy always hurts (off = only above [member aggression_speed]).
var touch_always_hurts: bool = true
## How hard touching an enemy throws the player back (world px/s; the shield cuts it).
var touch_knockback: float = 140.0
## Seconds of reduced control after being knocked back.
var stagger_time: float = 0.0
## Enemies bump into each other (momentum by mass), not just into the player.
var enemy_collisions: bool = false
## Move speed multiplier while charging.
var charge_move_factor: float = 0.5
## Swiping off the attack button dashes that way, hitting what you pass through.
var swipe_dash_attack: bool = true
## Two quick taps with the steering thumb dash where you are steering.
var steer_double_tap_dash: bool = true
var dash_speed: float = 300.0
var dash_time: float = 0.15
## Seconds after a dash before the next one.
var dash_cooldown: float = 0.4
## Seconds an elemental hit lasts: fire burns (damage every second), ice freezes,
## electric stuns.
var burn_time: float = 3.0
var freeze_time: float = 2.5
var shock_time: float = 1.0
## Seconds a piercing arrow's wound bleeds (1 damage per second).
var bleed_time: float = 3.0
## Enemy id that random spawns are limited to, for testing one type ("" = every type).
var spawn_only: String = ""
## Open question: does a raised shield stop an exploding enemy's blast?
var shield_blocks_explosions: bool = false
## Open question: can attacks hit a jumping enemy in the air (knocking it down)?
var hit_jumpers_midair: bool = false
## Scales how fast armored enemies turn to face you (1 = their data speed).
var armor_turn_factor: float = 1.0
## The boss room's door locks behind you until the boss is beaten.
var boss_door_locks: bool = true
## The most minions a boss's bursts can have alive at once; it skips bursts at the cap.
var boss_max_minions: int = 8
## A boss's death is a ceremony (room freezes, explosions, it melts, minions collapse,
## a corpse stays); off = it just shatters.
var boss_death_ceremony: bool = true
## Seconds the ceremony lasts.
var boss_death_time: float = 3.5
## A boss's death plays in slow motion for a moment (issue 54): the game runs at
## [member slow_motion_scale] speed for [member slow_motion_time] real seconds, easing back.
var boss_slow_motion: bool = true
var slow_motion_scale: float = 0.25
var slow_motion_time: float = 1.2
## Open question: does a raised shield stop a boss's fist?
var shield_blocks_fist: bool = true
## Lighting: the dungeon is dimmed and lights brighten it (off = flat, fully lit).
var lighting: bool = true
## How dark unlit places get (0 = no dimming, 1 = black).
var darkness: float = 0.4
## Flickering torches on wall faces, at least [member torch_spacing] tiles apart.
var wall_torches: bool = true
var torch_spacing: int = 7
## Torch light reach (world px).
var torch_radius: float = 72.0
## A soft lantern glow around the hero.
var hero_light: bool = true
var hero_light_radius: float = 64.0
## Elemental effects, charged blades, blasts and slime balls light up what is around them.
var element_lights: bool = true
## Pixel-art light: stepped brightness bands with dithered edges (off = smooth falloff).
var light_bands: bool = true
## Bright cores add light on top (an extra full-screen pass).
var light_glow: bool = true
## Dark shadows on the floor under the hero and every enemy.
var drop_shadows: bool = true
## Floor next to the bottom of a wall is shaded, as if the wall casts a short shadow.
var wall_shade: bool = true
## Scales how much each clinger slows the hero (1 = their data value).
var cling_slow_factor: float = 1.0
## Clingers can never slow the hero by more than this fraction.
var cling_max_slow: float = 0.6
## Open question: does a dash loosen clingers (tears off the hero's dash power in grip)?
var dash_shakes_clingers: bool = true
## Extra grip added to every clinger's data value, to feel tougher clingers.
var cling_grip_bonus: int = 0
## Open question: does a charged swing hit every clinger with its full damage (instead of
## its points going one per clinger)?
var charged_hits_clingers: bool = true
## Open question: do area attacks (shockwave, element bursts) hit every clinger?
var aoe_hits_clingers: bool = true
## Open question: does the raised shield bat away clingers flying at it?
var shield_blocks_clingers: bool = false
## Scales every swarm type's chance to spawn as a group.
var swarm_chance_factor: float = 1.0
## Stamina (out of 100; see [Stamina]): shield blocks, charging and dashes spend it, plain attacks don't.
var stamina_enabled: bool = true
## Spent by every shield block.
var stamina_block_cost: float = 20.0
## Spent per second while an attack charges (or a bow draws), so longer charges cost more.
var stamina_charge_drain: float = 25.0
## Spent by every dash. With less left the hero still dashes, and is tired after it.
var stamina_dash_cost: float = 25.0
## A tired hero can't dash.
var stamina_tired_no_dash: bool = true
## Refilled per second once the pause after spending is over.
var stamina_regen_rate: float = 25.0
## Seconds with nothing spent before stamina starts refilling.
var stamina_regen_delay: float = 0.8
## Longer pause before refilling after running dry (tired).
var stamina_tired_delay: float = 2.0
## Move speed multiplier while tired.
var stamina_tired_speed: float = 0.6
## Tired lasts until stamina is back to this share of the bar.
var stamina_tired_until: float = 1.0
## Open question: running dry mid-charge releases the move reached so far (off = it fizzles).
var stamina_release_when_empty: bool = true
## The hero can hop into deep water and swim (see [Swimming]).
var swimming: bool = true
## Stamina spent per second in the water with nothing carried, and how much each kg adds.
var swim_drain: float = 6.0
var swim_drain_per_kg: float = 0.5
## Covered in mud: walking speed multiplier, and how long until it is off by itself (s).
var mud_slow: float = 0.6
var mud_lasts: float = 14.0
## Arrows the quiver holds; a bow can't shoot without one (refilled by drops and on respawn).
var quiver_size: int = 20
## Seconds after swapping weapon sets before you can attack.
var weapon_swap_time: float = 0.25
## Open question: trying to shoot with an empty quiver swaps to the melee set.
var empty_quiver_swaps: bool = false
## Open question: spells cost mana, of which there is 100 and so much comes back per second, instead of each having a
## cooldown (times [member spell_cooldown]).
var magic_mana: bool = true
var mana_refill: float = 1.5
## How many times as often as its other drops an enemy drops a bottle of mana, for who uses it.
var mana_drops: float = 3.0
## How often an enemy that isn't a boss leaves a scroll with a spell (0 to 1).
var scroll_drops: float = 0.015
var spell_cooldown: float = 1.0
## Blows a ward takes before it shatters.
var ward_hits: int = 3
## How fast the game runs while the wheel of spells is open (1 = no slow motion).
var wheel_slow_motion: float = 0.35
## Scales every enemy's drop chance (see [Loot]).
var drop_rate_factor: float = 1.0
## How much the hero's need raises the drop chance: 1 doubles it on 1 HP or an empty quiver.
var drop_need_boost: float = 1.0
## XP and levels (see [Leveling]): scales what every enemy gives; XP the first level takes; and
## how fast it rises, as a power of the level (0 = every level the same).
var xp_factor: float = 1.0
var xp_first_level: int = 30
var xp_curve: float = 1.5
## Open questions: a new level fills health and stamina; beating animals that only run away
## gives XP.
var level_up_heals: bool = true
var shy_animals_xp: bool = true
## Points to spend for each level, how much one does (times the data's), and how much harder a
## critical hit is (see [HeroStats]).
var points_per_level: int = 2
var point_strength: float = 1.0
var crit_damage: float = 2.0
## Points for the skill trees for each level ([Skills]).
var skill_points_per_level: int = 1
## Quick swings no further apart than this are in a row (Third Strike), and how long there is to strike back after a block
## (Riposte) and to shoot after a dash (Rolling Shot), in seconds.
var combo_time: float = 1.0
var riposte_time: float = 0.8
var rolling_time: float = 1.0
## Seconds a Pinning Shot holds, and the angle between Split Shot's arrows.
var pin_time: float = 2.0
var split_degrees: float = 14.0
## "+4 XP" floats up from beaten enemies.
var xp_numbers: bool = true
## Scales the XP for finding zones, dungeons, forts and towns.
var discovery_xp: float = 1.0
## Seconds a pickup stays on the floor before fading (0 = forever).
var pickup_lifetime: float = 15.0
## Open question: how much of a hit a bare-handed punch does (fractions add up per enemy).
var punch_damage: float = 0.34
## Open question: multiplies the defense of what the hero wears.
var armor_strength: float = 1.0
## Open question: on a swap the ATK and SWAP buttons spin around each other and trade places
## (off = both flip over like coins).
var swap_trade_places: bool = true

## Outdoors: each ground type's speed attribute changes walking speed (sand, tall grass,
## shallow water are slower).
var ground_speeds: bool = true
## Hills: how much slower uphill and faster downhill (0 = flat feel).
var slope_speed: float = 1.0
## On slippery ground (mud) hills pull bodies downhill this hard (world px/s per tier of
## slope per tile, times the ground's slide; 0 = off). Other ground has sure footing.
var slope_pull: float = 120.0
## Slopes are lit by the sun from the upper left: facing it brighter, facing away darker.
var slope_shading: bool = true
var slope_shade_strength: float = 1.2
## Tall grass and shallow water cover the feet of whoever stands in them.
var tall_grass_hides: bool = true
## Outdoors is lit by the sun (off = the dungeon's dim lighting outdoors too).
var sun_light: bool = true
## 0 = neutral white daylight, 1 = warm late-afternoon light.
var sun_warmth: float = 0.3
## Outdoors, characters' shadows fall away from the sun (down and right).
var sun_shadows: bool = true
## How cliffs are drawn (open question): 0 rock tiles, 1 seamless rock, 2 grassy banks,
## 3 connected pieces (David, Dec 20).
var cliff_style: int = 3
## Height cues: each level up is this much brighter (lower land darker).
var level_brightness: float = 0.2
## Cliff rock is lit at the top and dark at its foot, showing which way it drops.
var cliff_bevel: bool = true
## Higher ground casts a shadow down and right onto lower ground.
var cliff_shadows: bool = true
## Pushing against a small cliff from above hops you down it (never up).
var ledge_hop: bool = true
## Pushing against a gap one tile wide (deep water, a cleft between ledges) hops you over it
## when there is ground on the same level behind it.
var gap_hop: bool = true
## Where ground types meet, the higher one overhangs as a thin layer by its "overhang"
## (grass a little, dirt not at all) instead of fraying.
var layered_edges: bool = true
## Hills as pieces (David, Dec 20): land rises in half steps with a visible bank between,
## and only banks slow you uphill or slide you on mud. Off = smooth hills everywhere.
var hill_pieces: bool = true
## Field of view (David, Dec 20): walls (and cliffs, from below) hide what is behind them, so
## you can't see far around corners. Out of sight is dark and its enemies are hidden.
var field_of_view: bool = true
## How far the hero sees, in tiles.
var sight_range: int = 14
## Outdoors in daylight you see farther.
var sight_range_outdoors: int = 30
## Field of view outdoors too (cliffs hide what's behind them from below).
var sight_outdoors: bool = true
## Outdoors a cliff hides what's behind it only when its top is this many levels above
## your eye (David, Dec 20: normal hills shouldn't hide anything).
var sight_cliff_levels: int = 3
## The outdoors is this many cells wide and tall (a new world or "New map" picks it up).
## Drawn in chunks, so it can be much bigger than the dungeon.
var outdoor_size: int = 192
## Places seen before stay visible but dim (off = out of sight is fully dark).
var remember_seen: bool = true
## How bright remembered places are (0 = black, 1 = as bright as in sight).
var seen_brightness: float = 0.35
## Seconds for cells to fade in or out as they come into or leave sight (0 = instant).
var sight_fade: float = 0.2
## Soft shadow edges (a little penumbra, as if the eye were a small disk) instead of
## crisp lines. Sight is traced per screen pixel either way (David: smooth, not tiles).
var soft_sight: bool = true
## How far the edge of what is in sight blurs far from the hero (tiles; half of it close by).
var sight_blur: float = 1.2
## Behind a wall or roof of a fort or house: this much of it stays (0 = none, David, Jan 2; 1 = all), up to so many tiles around the hero (0 = it
## only lets those behind it show a little).
var see_through_walls: float = 0.0
var see_through_reach: float = 7.0
## Daylight falls into a dungeon through its mouth, and from inside the land outside only shows
## near it, instead of as a beam.
var daylight_in: bool = true


static func property_name(key: String) -> String:
	return key.to_snake_case()


## Keys from [constant FIELDS] that [param d] does not have.
static func missing_fields(d: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	for key: String in FIELDS:
		if not d.has(key):
			missing.append(key)
	return missing


## Builds tuning from JSON-style data. Missing keys keep [param base]'s values (or the
## property defaults when there is no base).
static func from_dict(d: Dictionary, base: Tuning = null) -> Tuning:
	var t := Tuning.new()
	if base != null:
		t.copy_from(base)
	for key: String in FIELDS:
		if not d.has(key):
			continue
		var prop := property_name(key)
		var value: Variant = d[key]
		match typeof(t.get(prop)):
			TYPE_FLOAT:
				t.set(prop, float(value))
			TYPE_INT:
				t.set(prop, int(value))
			TYPE_BOOL:
				t.set(prop, bool(value))
			_:
				t.set(prop, str(value))
	return t


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for key: String in FIELDS:
		d[key] = get(property_name(key))
	return d


func copy_from(other: Tuning) -> void:
	for key: String in FIELDS:
		var prop := property_name(key)
		set(prop, other.get(prop))


func duplicate_tuning() -> Tuning:
	var t := Tuning.new()
	t.copy_from(self)
	return t


func equals(other: Tuning) -> bool:
	for key: String in FIELDS:
		var prop := property_name(key)
		if get(prop) != other.get(prop):
			return false
	return true


## The values that differ from [param defaults], each with the default it replaces, to save on
## the device: {"moveSpeed": {"value": 150.0, "default": 120.0}}.
func overrides(defaults: Tuning) -> Dictionary:
	var d: Dictionary = {}
	for key: String in FIELDS:
		var prop := property_name(key)
		if not _same(get(prop), defaults.get(prop)):
			d[key] = {"value": get(prop), "default": defaults.get(prop)}
	return d


## [param defaults] with saved [method overrides] applied. An override whose default has changed
## since is dropped, so new defaults show right away and the other overrides stay (David, Dec 23).
static func with_overrides(saved: Dictionary, defaults: Tuning) -> Tuning:
	var values: Dictionary = {}
	var replaced: Dictionary = {}
	for key: String in saved:
		var entry: Dictionary = saved[key]
		values[key] = entry["value"]
		replaced[key] = entry["default"]
	var t := from_dict(values, defaults)
	var old_defaults := from_dict(replaced, defaults)
	for key: String in FIELDS:
		var prop := property_name(key)
		if not _same(old_defaults.get(prop), defaults.get(prop)):
			t.set(prop, defaults.get(prop))
	return t


## Fractions may lose their last digits in a saved file.
static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return is_equal_approx(float(a), float(b))
	return a == b
