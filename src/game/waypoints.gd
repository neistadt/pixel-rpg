class_name Waypoints
extends RefCounted
## The waypoints the hero knows (David, Dec 24). One wakes up when they come close; beside one that is awake
## they can travel to any other they woke. They are also where the hero comes to after dying out in the open
## ([Respawn]). Which ones are awake is saved with the game; where they stand is [WaypointSites].

## This close (px) a sleeping one wakes, and an awake one can be used. It is left when farther than the third.
const WAKE_REACH := 58.0
const USE_REACH := 46.0
const LEFT_REACH := 90.0
## Seconds waking takes to show, and how long the hero fades away, and comes back at the other end.
const WAKE_TIME := 1.8
const LEAVE_TIME := 1.5
const ARRIVE_TIME := 1.1
## Nothing that attacks settles this close (tiles).
const QUIET := 14.0

enum Step { NONE, LEAVING, ARRIVING }

## Id -> its tile in the world.
var awake: Dictionary[String, Vector2i] = {}
## The one that woke last, and seconds since then.
var newest: String = ""
var since: float = INF
## The hero touched one: the view shows the list and takes this back.
var asked: bool = false
var step: Step = Step.NONE
## Seconds in [member step].
var age: float = 0.0
## Where the hero is going.
var goal: String = ""
## TUNE "opens by itself": not again before they have been away from it.
var _offered: bool = true


func reset() -> void:
	awake.clear()
	newest = ""
	since = INF
	asked = false
	step = Step.NONE
	goal = ""
	_offered = true


## The middle of [param s] on the current map (px).
static func spot(w: GameWorld, s: WaypointSites.Site) -> Vector2:
	return (Vector2(s.tile - w.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE


## Those on the land around the hero.
static func around(w: GameWorld) -> Array[WaypointSites.Site]:
	return w.map.waypoints if w.map.windowed and w.below == null and w.map.fort == null else [] as Array[WaypointSites.Site]


## Too close to one for anything that attacks on sight? [param tile] is one of the world.
static func is_quiet(map: DungeonMap, tile: Vector2i) -> bool:
	for s: WaypointSites.Site in map.waypoints:
		if Vector2(tile - s.tile).length() < QUIET:
			return true
	return false


## The awake one the hero could travel from right now, or null.
func near(w: GameWorld) -> WaypointSites.Site:
	if step != Step.NONE or w.swim.active or w.ledge_hop >= 0.0 or w.player.hp <= 0 or w.is_dashing():
		return null
	for s: WaypointSites.Site in around(w):
		if awake.has(s.id) and spot(w, s).distance_to(Vector2(w.player.x, w.player.y)) < USE_REACH:
			return s if not Mission._is_danger(w) else null
	return null


## The attack button beside one: asks for the list. False: there is none.
func touch(w: GameWorld) -> bool:
	var s := near(w)
	if s == null:
		return false
	w.mission.face(w, spot(w, s))
	asked = true
	return true


## Off to the waypoint [param id]. False: not from here, or not there.
func travel(w: GameWorld, id: String) -> bool:
	var from := near(w)
	if from == null or from.id == id or not awake.has(id):
		return false
	w.mission.face(w, spot(w, from))
	goal = id
	step = Step.LEAVING
	age = 0.0
	w.sound("travel")
	w.log_event("hero travels to " + WaypointSites.name_of(w.land.atlas.plan, id))
	w.note("travel", WaypointSites.name_of(w.land.atlas.plan, id), Vector2(awake[id] - from.tile).length())
	return true


## The one nearest to [param tile] of the world that is awake ("" = none).
func nearest(tile: Vector2i) -> String:
	var best := ""
	var least := INF
	for id: String in awake:
		var far := Vector2(awake[id] - tile).length()
		if far < least:
			least = far
			best = id
	return best


## The hero is dead or gone, and comes to at [param id].
func bring(w: GameWorld, id: String) -> void:
	goal = id
	step = Step.ARRIVING
	age = 0.0
	w.land.go_to(awake[id] - Vector2i(0, WaypointSites.FLOOR))


## Moves a journey on. True while the hero is between two places: the world stands still.
func is_away(w: GameWorld, dt: float) -> bool:
	if step == Step.NONE:
		return false
	if age == 0.0 and step == Step.ARRIVING:
		w.sound("arrive")
		w.player.aim = Vector2.DOWN
		w.player.invulnerable = Respawn.SAFE_TIME
	age += dt
	if step == Step.LEAVING and age >= LEAVE_TIME:
		bring(w, goal)
	elif step == Step.ARRIVING and age >= ARRIVE_TIME:
		step = Step.NONE
		_offered = true
		w.save_wanted = true
	return true


func update(w: GameWorld, dt: float) -> void:
	since += dt
	var by := INF
	for s: WaypointSites.Site in around(w):
		var far := spot(w, s).distance_to(Vector2(w.player.x, w.player.y))
		by = minf(by, far)
		if far < WAKE_REACH and not awake.has(s.id):
			_wake(w, s)
	if by > LEFT_REACH:
		_offered = false
	elif not _offered and w.tuning().waypoint_opens and awake.size() > 1 and since > WAKE_TIME and near(w) != null:
		_offered = true
		touch(w)


func _wake(w: GameWorld, s: WaypointSites.Site) -> void:
	awake[s.id] = s.tile
	newest = s.id
	since = 0.0
	w.sound("waypoint")
	w.cue("waypoint:")
	var name := WaypointSites.name_of(w.land.atlas.plan, s.id)
	w.log_event("waypoint awake: " + name)
	w.note("waypoint", name, awake.size())
	w.save_wanted = true


## How awake [param id] looks, 0-1.
func glow(id: String) -> float:
	if not awake.has(id):
		return 0.0
	return clampf(since / WAKE_TIME, 0.0, 1.0) if id == newest else 1.0


## How much of the hero is there, 0-1.
func presence() -> float:
	match step:
		Step.LEAVING:
			return 1.0 - smoothstep(0.25, 0.75, age / LEAVE_TIME)
		Step.ARRIVING:
			return smoothstep(0.35, 0.9, age / ARRIVE_TIME)
	return 1.0


## How much the veil between the two places covers, 0-1. It never comes or goes at once, so nothing flashes.
func veil() -> float:
	match step:
		Step.LEAVING:
			return smoothstep(0.55, 1.0, age / LEAVE_TIME)
		Step.ARRIVING:
			return 1.0 - smoothstep(0.0, 0.6, age / ARRIVE_TIME)
	return 0.0


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	d.assign(awake)
	return d


func apply_dict(d: Dictionary) -> void:
	reset()
	awake.assign(d)
