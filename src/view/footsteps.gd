class_name Footsteps
extends RefCounted
## When the hero's feet come down, and the sound of the ground they come down on
## ([member GroundDef.step]). In time with the drawn walk ([method PaperDoll.walk_frame]).

## What a dungeon's stone floor sounds like (it has no ground types).
const INSIDE := "stepStone"

var _frame: int = 0
var _in_air: bool = false


## The sound to play now ("" = none). [param inside]: also in dungeons.
func update(world: GameWorld, inside: bool) -> String:
	var p := world.player
	var in_air := world.ledge_hop >= 0.0
	var landed := _in_air and not in_air
	_in_air = in_air
	var walking := p.moving and not in_air and p.dash_timer <= 0.0
	var frame := PaperDoll.walk_frame(walking, world.time)
	# Frame 0 stands on both feet; the others put one forward.
	var stepped := frame != 0 and frame != _frame
	_frame = frame
	if world.swim.active or not (stepped or landed):
		return ""
	if world.hero_zone() != DungeonMap.ZONE_OUTDOORS:
		return INSIDE if inside else ""
	var ground := world.map.ground_at(floori(p.x / GridPhysics.TILE), floori(p.y / GridPhysics.TILE))
	return ground.step if ground != null else ""
