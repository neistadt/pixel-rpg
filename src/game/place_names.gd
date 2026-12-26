class_name PlaceNames
extends RefCounted
## What the dungeons and forts of a world are called (David, Dec 25: like the towns, not all "The Dungeon"). Put together
## from the words of the land they are in and the patterns in world.json, out of the world's seed: nothing of it is
## stored, so worlds from before have them too.

## Plan cell -> name.
var _names: Dictionary[Vector2i, String] = {}


func _init(def: WorldDef, plan: WorldPlan) -> void:
	var used: Dictionary[String, bool] = {}
	for z: WorldPlan.Zone in plan.zones:
		used[z.name.get_slice(" ", 0)] = true
	for f: WorldPlan.Placed in plan.features:
		if f.name != "":
			_names[f.cell] = f.name
			used[f.name] = true
	for f: WorldPlan.Placed in plan.features:
		var feature := def.feature(f.feature)
		if f.name != "" or feature == null or feature.names.is_empty() or f.zone < 0 or f.zone >= plan.zones.size():
			continue
		var dice := RandomNumberGenerator.new()
		dice.seed = hash([plan.world_seed, f.cell, "name"])
		var land := def.lands[plan.zones[f.zone].land]
		var word := ""
		for _try: int in 40:
			word = land.first[dice.randi_range(0, land.first.size() - 1)] + land.second[dice.randi_range(0, land.second.size() - 1)]
			if not used.has(word):
				break
		used[word] = true
		_names[f.cell] = feature.names[dice.randi_range(0, feature.names.size() - 1)].replace("{word}", word)


## The name of whatever is planned in [param cell], or "".
func of(cell: Vector2i) -> String:
	return _names.get(cell, "")
