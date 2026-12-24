class_name EnemyDef
extends RefCounted
## An enemy type defined as data (assets/content/enemies.json). Palette overrides make
## recolored variants of one sprite.
##
## Besides how it moves ([member behavior]), an enemy can have any mix of traits, each
## optional and independent, so later random enemies can combine them:
## armor (immune to hits from the front), leap (jumps onto you, past the shield),
## explode on death, a breakable shell, a fist on stone arms, shooting and bursting into
## minions. Fist, shooting and bursting can be limited to a [enum Phase]: while the shell
## holds, or once it has broken.

enum Behavior { WANDER, CHARGE, CHASE }
enum Phase { ANY, SHELLED, BARE }


## Clings to the player: once they come within [member aggro_range] it tenses for
## [member aim] seconds, then shoots at them at [member launch_speed] and sticks on. Stuck
## clingers don't hurt; each slows the player by [member slow] (a fraction of their speed).
## [member grip] is how many points of hits (or dash power) it takes to knock it off; only
## what's left after the grip is gone does damage. It refills on every new stick.
class Cling:
	extends RefCounted
	var aggro_range: float = 70.0
	var aim: float = 0.35
	var launch_speed: float = 170.0
	var cooldown: float = 1.2
	var slow: float = 0.12
	var grip: int = 1


## Spawns in groups: when picked for a random spawn, [member chance] of the time it brings
## [member min_count] to [member max_count] of its kind, clustered together.
class Swarm:
	extends RefCounted
	var chance: float = 0.5
	var min_count: int = 4
	var max_count: int = 8


## Sits like a statue until the hero is near, then rises (David, Dec 24). Until it is up nothing hurts it and it hurts nobody.
class Sits:
	extends RefCounted
	## Its pictures from sitting to nearly up, how long each lasts (as a share of rising), and how much lower its shoulders are (px).
	var sprites: Array[String] = []
	var until: Array[float] = []
	var drops: Array[float] = []
	## How near the hero comes before it stirs (px), and how long it takes to get up (s).
	var wakes: float = 96.0
	var time: float = 1.8

	## Which picture shows it [param risen] (0-1) of the way up.
	func stage(risen: float) -> int:
		for i: int in until.size():
			if risen < until[i]:
				return i
		return until.size() - 1


## A breakable shell: it takes the damage until its own hp runs out, cracking more and more
## (one sprite per stage, intact first), then bursts off. Slower while it holds.
class Shell:
	extends RefCounted
	var hp: int = 10
	var sprites: Array[String] = []
	var speed_factor: float = 0.5

	## Which stage sprite to show for [param left] shell hp: 0 while intact, then more
	## cracked as it wears down.
	func stage(left: int) -> int:
		if sprites.size() <= 1 or hp <= 0:
			return 0
		var worn := 1.0 - clampf(float(left) / hp, 0.0, 1.0)
		return mini(sprites.size() - 1, ceili(worn * (sprites.size() - 1)))


## A fist on an arm: pulls back for [member windup] seconds (the tell), then punches out to
## [member reach] past its body over [member swing_time] seconds, hurting the player once.
class Fist:
	extends RefCounted
	var reach: float = 30.0
	var windup: float = 0.6
	var swing_time: float = 0.25
	var cooldown: float = 1.5
	var damage: int = 1
	## How hard a punch throws the player (world px/s).
	var knockback: float = 200.0
	## The fist itself (world px).
	var size: float = 6.0
	var phase: Phase = Phase.ANY
	## Where the right arm is joined to the body, from its middle (sprite px, y up); the left one mirrors it.
	var shoulder: Vector2 = Vector2(12.0, 2.0)
	## How long the upper arm and the forearm each look at rest (px).
	var arm: float = 12.0
	## Outline, dark, middle and light of the arms, then moss if they have any.
	var colors: Array[Color] = [Color("#1a1c2c"), Color("#333c57"), Color("#566c86"), Color("#94b0c2")]


## Shoots balls at the player when they are within [member shot_range]. The shield stops them.
class Shooter:
	extends RefCounted
	var shot_range: float = 140.0
	var cooldown: float = 1.4
	var speed: float = 110.0
	var damage: int = 1
	var size: float = 3.0
	var phase: Phase = Phase.ANY


## Every [member every] seconds it shakes for [member shake] seconds (the tell), then bursts
## out [member min_count] to [member max_count] minions picked from [member minions] (ids).
class Burst:
	extends RefCounted
	var every: float = 7.0
	var shake: float = 1.0
	var min_count: int = 4
	var max_count: int = 6
	var minions: Array[String] = []
	var phase: Phase = Phase.ANY


## Armored front: hits from within [member arc_degrees] of where it faces only push it.
## It turns toward the player at [member turn_speed] degrees a second, so a dash or a
## quick step gets you behind it.
class Armor:
	extends RefCounted
	var arc_degrees: float = 150.0
	var turn_speed: float = 120.0


## Jumps at the player once they are within [member jump_range]: crouches for
## [member windup] seconds, flies [member air_time] seconds to where the player stood at
## takeoff, and hurts whoever is under it on landing. The shield can't stop it; a dash can.
class Leap:
	extends RefCounted
	var jump_range: float = 80.0
	var windup: float = 0.5
	var air_time: float = 0.55
	var cooldown: float = 1.5
	var damage: int = 1
	## How close to the landing spot still gets hit (world px, added to both radii).
	var land_radius: float = 4.0


## On death it doesn't vanish: it swells for [member fuse] seconds (and can still be knocked
## around), then bursts, hurting the player and other enemies within [member blast_radius].
class Explode:
	extends RefCounted
	var fuse: float = 0.8
	var blast_radius: float = 28.0
	var damage: int = 1

var id: String = ""
var display_name: String = ""
var sprite_path: String = ""
var palette_override: Dictionary = {}
var hp: int = 1
var speed: float = 0.0
var behavior: Behavior = Behavior.WANDER
var charge_speed: float = 0.0
## Spawn weight: how often this enemy appears relative to others.
var weight: int = 1
## Physical mass for collisions. Ignored when [member immovable].
var mass: float = 2.0
## Never pushed by anything; the player rebounds off it instead.
var immovable: bool = false
## Bare hands do nothing to it.
var fist_proof: bool = false
## Collision radius in world px.
var radius: float = 6.0
## Whole-number sprite scale, so big enemies look big.
var scale: int = 1
## Optional traits (null when absent).
var armor: Armor = null
## Strength of its attacks, held against the hero's defense ([method GameWorld.softened]).
var attack: float = 10.0
var leap: Leap = null
var explode: Explode = null
var shell: Shell = null
var sits: Sits = null
var cling: Cling = null
var swarm: Swarm = null
## A boss waits in the dungeon's boss room and never spawns at random.
var boss: bool = false
## Sprite left on the floor where it died (a boss's corpse); empty for none.
var corpse_path: String = ""
## Beaten, it falls to pieces that make up its corpse ([CrumbleLook]) instead of melting.
var crumbles: bool = false
## Drops (assets/content/pickups.json): each of [member drop_rolls] tries drops one pickup at
## [member drop_chance] (before the hero's need and TUNE scale it). Bigger enemies roll more.
var drop_chance: float = 0.0
var drop_rolls: int = 1
## The only pickup it drops ([member PickupDef.id]), "" = any.
var drop_only: String = ""
## Experience the hero gets for beating it (TUNE scales it, see [Leveling]).
var xp: int = 0
var fist: Fist = null
var shooter: Shooter = null
var burst: Burst = null
## An animal: how it behaves and where it lives (null = a monster).
var wild: WildDef = null


func inv_mass() -> float:
	return 0.0 if immovable else 1.0 / mass


## Returns all enemies, or an empty array if any entry is invalid (see PixelAssets.last_error).
static func parse_all(text: String) -> Array[EnemyDef]:
	var d: Dictionary = PixelAssets.parse_json(text)
	var result: Array[EnemyDef] = []
	var entries: Array = d.get("enemies", [])
	for item: Dictionary in entries:
		var e := EnemyDef.new()
		e.id = str(item.get("id", ""))
		e.display_name = str(item.get("name", e.id))
		e.sprite_path = str(item.get("sprite", ""))
		e.palette_override = PixelAssets.parse_palette(item.get("palette", {}))
		e.hp = int(item.get("hp", 0))
		e.speed = float(item.get("speed", 0.0))
		e.behavior = _behavior(str(item.get("behavior", "wander")))
		e.charge_speed = float(item.get("chargeSpeed", 0.0))
		e.weight = int(item.get("weight", 1))
		e.mass = float(item.get("mass", 2.0))
		e.immovable = bool(item.get("immovable", false))
		e.fist_proof = bool(item.get("fistProof", false))
		e.radius = float(item.get("radius", 6.0))
		e.scale = int(item.get("scale", 1))
		e.boss = bool(item.get("boss", false))
		e.corpse_path = str(item.get("corpse", ""))
		e.crumbles = bool(item.get("crumbles", false))
		var drops: Dictionary = item.get("drops", {})
		e.drop_chance = float(drops.get("chance", 0.0))
		e.drop_rolls = int(drops.get("rolls", 1))
		e.drop_only = str(drops.get("only", ""))
		e.xp = int(item.get("xp", 0))
		e.attack = float(item.get("attack", 10.0))
		_parse_traits(e, item)
		var valid := e.hp > 0 and e.weight >= 0 and (e.immovable or e.mass > 0.0) and e.radius > 0.0 and e.scale >= 1
		if e.drop_chance < 0.0 or e.drop_chance > 1.0 or e.drop_rolls < 0 or e.xp < 0 or e.attack <= 0.0:
			valid = false
		if e.behavior == Behavior.CHARGE and e.charge_speed <= 0.0:
			valid = false
		if e.leap != null and (e.leap.jump_range <= 0.0 or e.leap.air_time <= 0.0):
			valid = false
		if e.explode != null and (e.explode.fuse < 0.0 or e.explode.blast_radius <= 0.0):
			valid = false
		if e.shell != null and (e.shell.hp <= 0 or e.shell.sprites.is_empty()):
			valid = false
		if e.sits != null and (e.sits.sprites.is_empty() or e.sits.until.size() != e.sits.sprites.size() or e.sits.drops.size() != e.sits.sprites.size() or e.sits.time <= 0.0 or e.sits.wakes <= 0.0):
			valid = false
		if e.swarm != null and (e.swarm.min_count < 1 or e.swarm.max_count < e.swarm.min_count):
			valid = false
		if e.burst != null and (e.burst.minions.is_empty() or e.burst.max_count < e.burst.min_count):
			valid = false
		if item.has("wild"):
			e.wild = WildDef.parse(item["wild"])
			if e.wild == null or (e.wild.strike != null and e.wild.strike.kind == WildDef.Attack.POUNCE and e.leap == null):
				valid = false
		if not valid:
			PixelAssets.last_error = "Enemy '%s' is invalid" % e.id
			return []
		result.append(e)
	return result


static func _behavior(name: String) -> Behavior:
	match name.to_lower():
		"charge":
			return Behavior.CHARGE
		"chase":
			return Behavior.CHASE
	return Behavior.WANDER


static func _phase(name: String) -> Phase:
	match name.to_lower():
		"shelled":
			return Phase.SHELLED
		"bare":
			return Phase.BARE
	return Phase.ANY


## Every sprite this enemy can show: its own and its shell's stages.
func all_sprites() -> Array[String]:
	var paths: Array[String] = [sprite_path]
	if shell != null:
		paths.append_array(shell.sprites)
	if sits != null:
		paths.append_array(sits.sprites)
	if corpse_path != "":
		paths.append(corpse_path)
	return paths


static func _parse_traits(e: EnemyDef, item: Dictionary) -> void:
	if item.has("sits"):
		var d: Dictionary = item["sits"]
		e.sits = Sits.new()
		e.sits.sprites.assign(d.get("sprites", []))
		e.sits.until.assign(d.get("until", []))
		e.sits.drops.assign(d.get("drops", []))
		e.sits.wakes = float(d.get("wakes", 96.0))
		e.sits.time = float(d.get("time", 1.8))
	if item.has("armor"):
		var d: Dictionary = item["armor"]
		e.armor = Armor.new()
		e.armor.arc_degrees = float(d.get("arcDegrees", e.armor.arc_degrees))
		e.armor.turn_speed = float(d.get("turnSpeed", e.armor.turn_speed))
	if item.has("leap"):
		var d: Dictionary = item["leap"]
		e.leap = Leap.new()
		e.leap.jump_range = float(d.get("range", e.leap.jump_range))
		e.leap.windup = float(d.get("windup", e.leap.windup))
		e.leap.air_time = float(d.get("airTime", e.leap.air_time))
		e.leap.cooldown = float(d.get("cooldown", e.leap.cooldown))
		e.leap.damage = int(d.get("damage", e.leap.damage))
		e.leap.land_radius = float(d.get("landRadius", e.leap.land_radius))
	var on_death: Dictionary = item.get("onDeath", {})
	if on_death.has("explode"):
		var d: Dictionary = on_death["explode"]
		e.explode = Explode.new()
		e.explode.fuse = float(d.get("fuse", e.explode.fuse))
		e.explode.blast_radius = float(d.get("radius", e.explode.blast_radius))
		e.explode.damage = int(d.get("damage", e.explode.damage))
	if item.has("cling"):
		var d: Dictionary = item["cling"]
		e.cling = Cling.new()
		e.cling.aggro_range = float(d.get("range", e.cling.aggro_range))
		e.cling.aim = float(d.get("aim", e.cling.aim))
		e.cling.launch_speed = float(d.get("speed", e.cling.launch_speed))
		e.cling.cooldown = float(d.get("cooldown", e.cling.cooldown))
		e.cling.slow = float(d.get("slow", e.cling.slow))
		e.cling.grip = int(d.get("grip", e.cling.grip))
	if item.has("swarm"):
		var d: Dictionary = item["swarm"]
		e.swarm = Swarm.new()
		e.swarm.chance = float(d.get("chance", e.swarm.chance))
		e.swarm.min_count = int(d.get("min", e.swarm.min_count))
		e.swarm.max_count = int(d.get("max", e.swarm.max_count))
	if item.has("shell"):
		var d: Dictionary = item["shell"]
		e.shell = Shell.new()
		e.shell.hp = int(d.get("hp", e.shell.hp))
		e.shell.speed_factor = float(d.get("speedFactor", e.shell.speed_factor))
		for path: Variant in d.get("sprites", []):
			e.shell.sprites.append(str(path))
	if item.has("fist"):
		var d: Dictionary = item["fist"]
		e.fist = Fist.new()
		e.fist.reach = float(d.get("reach", e.fist.reach))
		e.fist.windup = float(d.get("windup", e.fist.windup))
		e.fist.swing_time = float(d.get("swingTime", e.fist.swing_time))
		e.fist.cooldown = float(d.get("cooldown", e.fist.cooldown))
		e.fist.damage = int(d.get("damage", e.fist.damage))
		e.fist.knockback = float(d.get("knockback", e.fist.knockback))
		e.fist.size = float(d.get("size", e.fist.size))
		e.fist.phase = _phase(str(d.get("phase", "any")))
		e.fist.arm = float(d.get("arm", e.fist.arm))
		var at: Array = d.get("shoulder", [])
		if at.size() == 2:
			e.fist.shoulder = Vector2(float(at[0]), float(at[1]))
		var colors: Array = d.get("colors", [])
		if colors.size() >= 4:
			e.fist.colors.assign(colors.map(func(c: Variant) -> Color: return Color(str(c))))
	if item.has("shoot"):
		var d: Dictionary = item["shoot"]
		e.shooter = Shooter.new()
		e.shooter.shot_range = float(d.get("range", e.shooter.shot_range))
		e.shooter.cooldown = float(d.get("cooldown", e.shooter.cooldown))
		e.shooter.speed = float(d.get("speed", e.shooter.speed))
		e.shooter.damage = int(d.get("damage", e.shooter.damage))
		e.shooter.size = float(d.get("size", e.shooter.size))
		e.shooter.phase = _phase(str(d.get("phase", "any")))
	if item.has("burst"):
		var d: Dictionary = item["burst"]
		e.burst = Burst.new()
		e.burst.every = float(d.get("every", e.burst.every))
		e.burst.shake = float(d.get("shake", e.burst.shake))
		e.burst.min_count = int(d.get("min", e.burst.min_count))
		e.burst.max_count = int(d.get("max", e.burst.max_count))
		for id: Variant in d.get("minions", []):
			e.burst.minions.append(str(id))
		e.burst.phase = _phase(str(d.get("phase", "any")))
