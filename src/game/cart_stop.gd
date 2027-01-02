class_name CartStop
extends RefCounted
## A carter on the road to the first big town, whose cart is frozen to the ground (David, Jan 1: nobody gets to town without having
## met magic, also who walks past the first mission). The hero gets a wand from them, or uses their own, and melts it.
## What is said is in the quest; here is what happens. Part of [Mission].

## The ice is gone for so long (s) before they speak, and the hero may be so far off (px) to hear it.
const PAUSE := 0.9
const HEARS := 220.0

var ice := CartIce.new()
## They thanked the hero.
var is_done: bool = false
var _calls_in: float = 0.6


func reset() -> void:
	ice.reset()
	is_done = false
	_calls_in = 0.6


func is_here(w: GameWorld) -> bool:
	return w.map.home != null and w.map.windowed and w.below == null and w.map.home.has_cart() and not w.mission.story.is_empty()


## The hero said they would melt it.
func is_asked(w: GameWorld) -> bool:
	return w.mission.quest.facts.has("carter_asked")


## Where the carter stands (px on the map), or INF.
func at(w: GameWorld) -> Vector2:
	if w.mission.caller.is_it("carter"):
		return w.mission.caller.on_map(w)
	return Mission._spot(w, w.map.home.carter) if is_here(w) else Vector2.INF


func update(w: GameWorld, dt: float) -> void:
	ice.update(w, dt)
	if not is_here(w) or w.mission.caller.is_it("carter"):
		return
	var m := w.mission
	var far := at(w).distance_to(Vector2(w.player.x, w.player.y))
	if ice.left <= 0.0:
		if is_done or ice.since_gone < PAUSE or m.talk != null or Mission._is_danger(w):
			return
		if far < HEARS:
			is_done = true
			m.face(w, at(w))
			# Then they ask for help with it ([StrayOx]).
			if w.map.home.has_ox():
				m.quest.learn(w, "ox_near")
			m.quest.open(w, "thawed")
		return
	_calls_in -= dt
	if _calls_in <= 0.0 and far < MissionChild.HAILS and m.bark_left <= 0.0 and m.talk == null and m.has_news_from(w, "carter"):
		_calls_in = Mission.BARK_EVERY
		m.bark_by("carter", m.quest.next_line(w, "carter_barks"))


func to_dict() -> Dictionary:
	return {"ice": ice.to_dict(), "done": is_done}


func apply_dict(d: Dictionary) -> void:
	reset()
	ice.apply_dict(d.get("ice", {}), false)
	is_done = bool(d.get("done", false))


func to_snapshot() -> Array:
	return [ice.to_snapshot(), _calls_in]


func apply_snapshot(s: Array) -> void:
	if s.size() == 2:
		ice.apply_snapshot(s[0])
		_calls_in = float(s[1])
