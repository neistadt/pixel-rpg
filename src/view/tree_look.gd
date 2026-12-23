class_name TreeLook
extends RefCounted
## Draws the trees of a larger world among whoever walks there, all from one texture so that a
## whole forest costs hardly more than one tree. A tree in front of the hero, of someone about to
## attack them or of something to pick up turns see-through.

const T := GridPhysics.TILE
## The foot of a trunk is this far below the middle of its tile (px).
const FOOT := 5
## Trees reach at most this many tiles up and to the side of the one they stand on.
const REACH := Vector2i(2, 5)
## How fast one turns see-through and back (per second).
const FADE_SPEED := 5.0


## One tree on screen.
class Shown:
	extends RefCounted
	## Its middle (world px, y up) decides who is in front.
	var y: float = 0.0
	var rect: Rect2 = Rect2()
	var region: Rect2 = Rect2()
	var alpha: float = 1.0


var _texture: ImageTexture = null
## Per kind of tree: where its looks are in the texture (Array[Rect2i]).
var _looks: Array[Array] = []
var _tall: PackedByteArray = []
## This frame's trees, the farthest first, and how many of them are drawn already.
var _shown: Array[Shown] = []
var _drawn: int = 0
## World tile -> how visible a tree is that isn't fully.
var _faded: Dictionary = {}


func _init(def: TerrainDef) -> void:
	var images := images_of(def)
	var size := Vector2i(0, 0)
	for kind: Array in images:
		var spots: Array[Rect2i] = []
		for image: Image in kind:
			spots.append(Rect2i(Vector2i(size.x, 0), image.get_size()))
			size = Vector2i(size.x + image.get_width() + 1, maxi(size.y, image.get_height()))
		_looks.append(spots)
	if size.x == 0:
		return
	var sheet := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for k: int in images.size():
		_tall.append(int(def.trees[k].tall))
		for v: int in images[k].size():
			sheet.blit_rect(images[k][v], Rect2i(Vector2i.ZERO, (_looks[k][v] as Rect2i).size), (_looks[k][v] as Rect2i).position)
	_texture = ImageTexture.create_from_image(sheet)


## Every look of every kind of tree.
static func images_of(def: TerrainDef) -> Array[Array]:
	var out: Array[Array] = []
	for t: TreeDef in def.trees:
		var looks: Array[Image] = []
		for path: String in t.sprites:
			var sprite := PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/" + path))
			if sprite == null:
				push_error("Bad tree sprite %s: %s" % [path, PixelAssets.last_error])
				looks.append(Image.create_empty(T, T, false, Image.FORMAT_RGBA8))
			else:
				looks.append(PixelAssets.make_image(sprite))
		out.append(looks)
	return out


## Which look the tree on a cell of [param map] has, of [param count], and how far off the middle of
## its tile it is drawn (px): the same through every window.
static func look_of(map: DungeonMap, tx: int, ty: int, count: int) -> Vector2i:
	var h := GroundBaker.map_hash(map, tx, ty)
	return Vector2i(h / 7 % count, h / 31 % 5 - 2)


## Finds the trees in [param view] (world px, y down). [param bodies]: who they shouldn't hide, as
## boxes (y down) that stand on their lower side; [param shaking]: see [member Woods.shaking]; [param least]: how visible a tree in front of one is.
func gather(map: DungeonMap, view: Rect2, bodies: Array[Rect2], least: float, dt: float, shaking: Dictionary = {}) -> void:
	_shown.clear()
	_drawn = 0
	if _texture == null or map.trees.is_empty():
		_faded.clear()
		return
	# From the upper storeys of a fort the land is that much lower.
	var lower := map.storey * FortPlan.STOREY
	var x0 := maxi(0, floori(view.position.x / T) - REACH.x)
	var x1 := mini(map.width - 1, floori(view.end.x / T) + REACH.x)
	var y0 := maxi(0, floori(-view.end.y / T) - REACH.y + lower)
	var y1 := mini(map.height - 1, floori(-view.position.y / T) + 1 + lower)
	var faded: Dictionary = {}
	for ty: int in range(y1, y0 - 1, -1):
		var row := ty * map.width
		for tx: int in range(x0, x1 + 1):
			var kind := int(map.trees[row + tx])
			if kind == 0:
				continue
			var looks: Array = _looks[kind - 1]
			var look := look_of(map, tx, ty, looks.size())
			var s := Shown.new()
			s.region = Rect2(looks[look.x])
			s.y = (ty - lower + 0.5) * T
			s.rect = Rect2(tx * T + T / 2 + look.y - floorf(s.region.size.x / 2.0), FOOT - s.y - s.region.size.y, s.region.size.x, s.region.size.y)
			if not shaking.is_empty() and shaking.has(Vector2i(tx, ty) + map.origin):
				s.rect.position.x += signf(sin(float(shaking[Vector2i(tx, ty) + map.origin]) * 60.0))
			if _tall[kind - 1] == 1 and least < 1.0:
				var tile := Vector2i(tx, ty) + map.origin
				var to := 1.0
				var crown := s.rect.grow_individual(-3.0, -4.0, -3.0, 0.0)
				for b: Rect2 in bodies:
					if -b.end.y > s.y - FOOT and crown.intersects(b):
						to = least
						break
				var was := float(_faded.get(tile, 1.0))
				s.alpha = move_toward(was, to, FADE_SPEED * dt)
				if s.alpha < 1.0:
					faded[tile] = s.alpha
			_shown.append(s)
	_faded = faded


## Draws the ones not drawn yet that stand at [param low] (world px, y up) or farther away.
func draw(canvas: CanvasItem, low: float) -> void:
	while _drawn < _shown.size() and _shown[_drawn].y >= low:
		var s := _shown[_drawn]
		_drawn += 1
		canvas.draw_texture_rect_region(_texture, s.rect, s.region, Color(1.0, 1.0, 1.0, s.alpha))
