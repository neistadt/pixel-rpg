class_name Collisions
extends RefCounted
## Momentum-conserving bumps between two circles ([Body]).
##
## Along the line between them, the bodies trade momentum like billiard balls:
##   j = -(1 + restitution) * closing_speed / (1/massA + 1/massB)
##   A gains j / massA, B loses j / massB.
## So the heavier body barely moves and the lighter one is thrown back. If B is immovable
## (1/mass = 0), A takes all of it and rebounds; restitution sets how bouncy that is.


## Applies the bump impulse. [param n] is the unit normal pointing from [param b] to [param a].
## Returns the impulse size (0 if they were already separating).
static func resolve(a: Body, b: Body, n: Vector2, restitution: float) -> float:
	var closing := (a.vx - b.vx) * n.x + (a.vy - b.vy) * n.y
	if closing >= 0.0:
		return 0.0
	var total_inv := a.inv_mass + b.inv_mass
	if total_inv <= 0.0:
		return 0.0
	var j := -(1.0 + restitution) * closing / total_inv
	a.vx += j * a.inv_mass * n.x
	a.vy += j * a.inv_mass * n.y
	b.vx -= j * b.inv_mass * n.x
	b.vy -= j * b.inv_mass * n.y
	return j


## How much of an overlap each body should move to separate, split by inverse mass.
## x = share for a, y = share for b.
static func separation_shares(a: Body, b: Body) -> Vector2:
	var total_inv := a.inv_mass + b.inv_mass
	if total_inv <= 0.0:
		return Vector2.ZERO
	return Vector2(a.inv_mass / total_inv, b.inv_mass / total_inv)
