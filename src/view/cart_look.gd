class_name CartLook
extends RefCounted
## Draws the ice that holds the cart on the town road ([CartIce]).

const T := GridPhysics.TILE
## The picture is so much wider than the cart on both sides (px).
const OVER := 3.0

## From thin to thick.
var _ice: Array[ImageTexture] = []


## Where it stands among everything else (world px, y up): right in front of the cart. INF: no cart here.
func feet(w: GameWorld) -> float:
	if not w.mission.cart.is_here(w):
		return INF
	return (w.map.home.cart.position.y - w.map.origin.y + 0.5) * T


func draw(on: Node2D, w: GameWorld) -> void:
	if _ice.is_empty():
		var thick := PixelAssets.parse_frames(PixelAssets.read_text("res://assets/sprites/home/cart_ice.json"))
		for name: String in ["thin", "mid", "full"]:
			_ice.append(PixelAssets.make_texture((thick[name] as Array)[0] as PixelAssets.IndexedSprite))
	var ice := w.mission.cart.ice
	var tile := w.map.home.cart.position - w.map.origin
	var wide := float(_ice[0].get_width())
	var at := Vector2(tile.x * T + roundf((w.map.home.cart.size.x * T - wide) / 2.0), -tile.y * T)
	if ice.is_there(w):
		var jolt := 1.0 if ice.since_hit < 0.08 else 0.0
		on.draw_texture(_ice[clampi(ceili(ice.left - 0.001) - 1, 0, 2)], at + Vector2(jolt, OVER - _ice[0].get_height()))
		PetLook.draw_glints(on, w.time, Vector2(at.x, tile.y * T), wide)
	PetLook.draw_steam(on, ice, Vector2(at.x, tile.y * T), wide)
