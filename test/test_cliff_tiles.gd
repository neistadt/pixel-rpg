extends TestCase
## Connected cliff pieces and layered ground edges (src/view/cliff_tiles.gd).

const H := CliffTiles.Side.HIGH_GROUND
const L := CliffTiles.Side.LOW
const S := CliffTiles.Side.SAME
## Sides follow Terrain.N8 (world y up): 0 SW, 1 S, 2 SE, 3 W, 4 E, 5 NW, 6 N, 7 NE.


func _ramp() -> Array[Color]:
	return [Color(0.1, 0.1, 0.1), Color(0.3, 0.3, 0.3), Color(0.5, 0.5, 0.5), Color(0.7, 0.7, 0.7), Color(0.9, 0.9, 0.9)]


func _piece(sides: Array[int]) -> CliffTiles.Piece:
	var none: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	return CliffTiles.make_piece(sides, none, _ramp(), true, 0)


## Pixels of column [param x] (image y down) showing higher ground.
func _high_column(piece: CliffTiles.Piece, x: int) -> int:
	var n := 0
	for y: int in CliffTiles.T:
		if piece.rock.get_pixel(x, y).a < 0.5:
			n += 1
	return n


func _covered(piece: CliffTiles.Piece) -> bool:
	for y: int in CliffTiles.T:
		for x: int in CliffTiles.T:
			var shown := piece.rock.get_pixel(x, y).a > 0.5
			for i: int in piece.masks:
				shown = shown or (piece.masks[i] as Image).get_pixel(x, y).a > 0.5
			if not shown:
				return false
	return true


func test_wall_dropping_south_is_rock_from_lip_to_foot() -> void:
	var face := _piece([L, L, L, S, S, H, H, H])
	check(_covered(face), "every pixel is rock or higher ground")
	check(_high_column(face, 0) <= 2 and _high_column(face, 15) == _high_column(face, 0), "a thin even lip")
	check(face.rock.get_pixel(8, 3).get_luminance() > face.rock.get_pixel(8, 13).get_luminance(), "lit at the top, dark at the foot")


func test_mirrored_drops_are_mirrored_pieces() -> void:
	var east := _piece([L, S, S, H, L, H, S, S])
	var west := _piece([S, S, L, L, H, S, S, H])
	for y: int in CliffTiles.T:
		for x: int in CliffTiles.T:
			var a := east.rock.get_pixel(x, y).a > 0.5
			var b := west.rock.get_pixel(CliffTiles.T - 1 - x, y).a > 0.5
			if a != b:
				check(false, "shape differs at %d,%d" % [x, y])
				return
	check(_high_column(east, 0) > 2, "a side drop is a narrower strip under the higher ground")


func test_wall_and_its_outer_corner_join_without_a_seam() -> void:
	# A plateau to the north-west ends above cell A; cell B east of A turns the corner.
	var a := _piece([L, L, L, S, S, H, H, L])
	var b := _piece([L, L, L, S, L, H, L, L])
	check(_covered(a) and _covered(b), "every pixel is rock or higher ground")
	check(absi(_high_column(a, 15) - _high_column(b, 0)) <= 1, "the lip continues across the edge")
	for y: int in CliffTiles.T:
		var rock_a := a.rock.get_pixel(15, y).a > 0.5
		var rock_b := b.rock.get_pixel(0, y).a > 0.5
		if rock_a and rock_b:
			continue
		check(not rock_a and not rock_b or y <= 2, "rock meets rock at row %d" % y)


func test_grass_overhangs_dirt_and_dirt_just_ends() -> void:
	# Grass (layer 2, overhang 3) to the north of this cell.
	var layers: Array[int] = [-1, -1, -1, -1, -1, -1, 2, -1]
	var over: Array[int] = [0, 0, 0, 0, 0, 0, 3, 0]
	var edge := CliffTiles.make_edge(layers, over, 1, 0)
	check(edge.masks.has(6), "grass lies over the top of the cell")
	var mask: Image = edge.masks[6]
	check(mask.get_pixel(5, 0).a > 0.5 and mask.get_pixel(5, 8).a < 0.5, "only a thin layer")
	check(edge.shadow != null, "with a soft shadow under it")
	over[6] = 0
	check(CliffTiles.make_edge(layers, over, 1, 0).masks.is_empty(), "ground with no overhang ends at the edge")
