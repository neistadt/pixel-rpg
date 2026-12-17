class_name Body
extends RefCounted
## Anything that can bump into things: a circle with a position, velocity and mass.
## World coordinates: 16 px per tile, y points up.

var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
## 1 / mass. 0 means immovable (infinite mass).
var inv_mass: float = 1.0
var radius: float = 5.0
