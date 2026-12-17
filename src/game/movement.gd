class_name Movement
extends RefCounted
## The steering rules, kept pure so they can be unit tested.


## Velocity the player wants, given the offset from player to the steering target (world px).
static func desired_velocity(offset: Vector2, t: Tuning) -> Vector2:
	var dist := offset.length()
	if dist <= t.dead_zone or dist == 0.0:
		return Vector2.ZERO
	var speed := t.move_speed
	if t.proportional_speed:
		var ramp := maxf(t.full_speed_distance - t.dead_zone, 1.0)
		speed = t.move_speed * clampf((dist - t.dead_zone) / ramp, 0.0, 1.0)
	return offset / dist * speed


## Moves [param current] toward [param target] by at most [param max_delta].
static func approach(current: Vector2, target: Vector2, max_delta: float) -> Vector2:
	return current.move_toward(target, max_delta)


## True if [param to] lies within [param arc_degrees] centered on direction [param dir].
static func in_arc(dir: Vector2, to: Vector2, arc_degrees: float) -> bool:
	if arc_degrees >= 360.0:
		return true
	if dir.length() == 0.0 or to.length() == 0.0:
		return true
	return rad_to_deg(absf(dir.angle_to(to))) <= arc_degrees / 2.0
