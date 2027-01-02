extends TestCase
## What stands in front of what, and how deep a body stands in mud or water.


func _prop(at: Vector2, tall: int = 1, hangs: bool = false) -> Scenery.Prop:
	var p := Scenery.Prop.new()
	var piece := FortDef.Piece.new()
	piece.size = Vector2i(1, tall)
	piece.blocks.append(Vector2i.ZERO)
	piece.hangs = hangs
	p.def = piece
	p.at = at
	return p


func test_furniture_further_up_is_behind() -> void:
	var armor := _prop(Vector2(2, 3))
	var stool := _prop(Vector2(2, 4))
	var rug := _prop(Vector2(2, 2), 3, true)
	var hide := _prop(Vector2(2, 1), 3, true)
	var given: Array[Scenery.Prop] = [armor, hide, stool, rug]
	var wanted: Array[Scenery.Prop] = [hide, rug, stool, armor]
	eq(Scenery.back_to_front(given), wanted, "what lies flat first, as it came, then from the back to the front")


func test_mud_keeps_to_the_outline_of_who_stands_in_it() -> void:
	var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/sprites/animals/tortoise.json"))
	var shape := StatusFx.Shape.new(PixelAssets.outline(sprite), 0.0, 0.0, 1, false)
	eq(GameView._under_cover(null, 3.0, 1.0, 9.0), Vector2(1.0, 9.0), "without an outline all of it")
	var covered := 0
	for x: int in range(-2, sprite.width + 2):
		var rows := GameView._under_cover(shape, x, 0.0, 9.0)
		if rows.y <= rows.x:
			continue
		covered += 1
		var body := shape.column(x + 0.5)
		check(body != Vector2.ZERO and rows.x >= body.y and rows.y <= minf(9.0, body.x), "column %d sticks out" % x)
	check(covered > 10, "its feet are in it")
