class_name CartIce
extends DenIce
## The ice that holds the cart on the town road ([CartStop]): like the one on the den, but it can be reached from all sides,
## and it is the carter who says what to do.


func _init() -> void:
	speaker = "carter"
	words = "carter_"
	log = "cart"


func is_there(w: GameWorld) -> bool:
	return left > 0.0 and w.mission.cart.is_here(w)


func _whole(w: GameWorld) -> Rect2:
	var cart := w.map.home.cart
	return Rect2(Vector2(cart.position - w.map.origin) * GridPhysics.TILE, Vector2(cart.size) * GridPhysics.TILE)


func target(w: GameWorld) -> Vector2:
	return _whole(w).get_center() if is_there(w) and _far(w) <= AIMS else Vector2.INF


func _least(_w: GameWorld) -> float:
	return CORE


func _asks(w: GameWorld) -> bool:
	return is_there(w) and w.mission.cart.is_asked(w) and _far(w) < NEAR


func _thought(w: GameWorld) -> String:
	_met = true
	return super(w) if w.mission.cart.is_asked(w) and not w.mission.caller.is_it("carter") else ""
