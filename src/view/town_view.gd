class_name TownView
extends RefCounted
## Shows the people of a town ([Townsfolk]), and what its signs say once the hero is near one.

## So near a sign can be read, and from where on its words come in (px).
const READS := 46.0
const FADES := 14.0
## Signposts beside a road can be read from this much further, so also in passing.
const ROADSIDE := 34.0
## The words stay clear of a hero this close to the left or right of the sign.
const BESIDE := 60.0

const C_OUTLINE := Color("1a1c2c")
const C_PAPER := Color("efe2bf")
const C_INK := Color("3b2a26")
const C_SMALL := Color("7a5a3c")

## [Townsfolk.Person] -> {"down:0" -> [ImageTexture]}. Made one after the other on another thread: each takes long enough to
## be felt, and a town has two dozen (David, Dec 25: it stuttered on the way in).
var _looks: Dictionary[Townsfolk.Person, Dictionary] = {}
var _task: int = -1
var _making: Townsfolk.Person = null
var _made: Dictionary[String, Image] = {}


## Call every frame: has the looks of the town's people ready before they are in view.
func refresh(world: GameWorld) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		close()
	var people := world.townsfolk.people
	for p: Townsfolk.Person in _looks.keys():
		if not people.has(p):
			_looks.erase(p)
	for p: Townsfolk.Person in people:
		if not _looks.has(p):
			_making = p
			_task = WorkerThreadPool.add_task(func() -> void: _made = _frames(p), false, "dress townsfolk")
			return


## Waits for the work in the background, which mustn't outlive this.
func close() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_keep(_making, _made)


static func _frames(p: Townsfolk.Person) -> Dictionary[String, Image]:
	var look := HeroSprites.roll(p.sex, p.race, p.look)
	return ChildSprites.frames(look, p.race, p.sex, p.look, true) if p.is_child() else HeroSprites.frames(look)


func _keep(p: Townsfolk.Person, images: Dictionary[String, Image]) -> void:
	var out: Dictionary[String, ImageTexture] = {}
	for key: String in images:
		out[key] = ImageTexture.create_from_image(images[key])
	_looks[p] = out


## Null while it is still being made.
func texture(p: Townsfolk.Person, direction: String, frame: int) -> Texture2D:
	return _looks[p].get("%s:%d" % [direction, frame]) if _looks.has(p) else null


## The head of who speaks, for the box with the words.
func face(p: Townsfolk.Person) -> Texture2D:
	if not _looks.has(p):
		close()
	if not _looks.has(p):
		_keep(p, _frames(p))
	var out := AtlasTexture.new()
	out.atlas = texture(p, "down", 0)
	out.region = Rect2(4, 5 if p.is_child() else 0, 16, 16)
	return out


## Who is to be drawn on this map now, the furthest first.
static func shown(world: GameWorld) -> Array[Townsfolk.Person]:
	var out: Array[Townsfolk.Person] = []
	if world.map.towns.is_empty():
		return out
	for p: Townsfolk.Person in world.townsfolk.people:
		if world.townsfolk.is_near(world, p):
			out.append(p)
	out.sort_custom(func(a: Townsfolk.Person, b: Townsfolk.Person) -> bool: return a.at.y > b.at.y)
	return out


func draw(on: CanvasItem, p: Townsfolk.Person, at: Vector2) -> void:
	var direction := PaperDoll.direction_for(p.face)
	var tex := texture(p, direction, 1 + int(p.stride / 9.0) % 2 if p.moving else 0)
	if tex == null:
		return
	var r := Rect2(roundf(at.x - tex.get_width() / 2.0), roundf(-at.y) + 7.0 - tex.get_height(), tex.get_width(), tex.get_height())
	if PaperDoll.faces_left(p.face) and direction == "side":
		r.size.x = -r.size.x
	on.draw_texture_rect(tex, r, false)


## The words of the sign nearest to the hero, above it. [param origin], [param zoom]: where the map's lower left is on
## the screen, and how large its pixels are there.
static func draw_sign(on: CanvasItem, world: GameWorld, font: PixelAssets.PixelFont, origin: Vector2, zoom: float, u: float, safe: Rect2) -> void:
	if (world.map.towns.is_empty() and world.map.road_signs.is_empty()) or world._in_fort != null or world.below != null or world.mission.talk != null:
		return
	var hero := Vector2(world.player.x, world.player.y)
	var nearest: TownSite.Sign = null
	var least := READS
	var signs := world.map.road_signs.duplicate()
	for town: TownSite in world.map.towns:
		signs.append_array(town.signs)
	for s: TownSite.Sign in signs:
		var d := hero.distance_to(spot(world, s)) - (ROADSIDE if world.map.road_signs.has(s) else 0.0)
		if d < least:
			least = d
			nearest = s
	if nearest == null:
		return
	var fade := clampf((READS - least) / FADES, 0.0, 1.0)
	var at := spot(world, nearest)
	# Not over the hero, when they stand behind it.
	if absf(hero.x - at.x) < BESIDE:
		at.y = maxf(at.y, hero.y - 4.0)
	var most := safe.size.x / u - 16.0
	var lines: Array = []
	for text: String in nearest.title.split("\n"):
		for line: String in lines_for(font, text, most):
			lines.append([line, C_INK])
	for line: String in lines_for(font, nearest.below, most) if nearest.below != "" else PackedStringArray():
		lines.append([line, C_SMALL])
	var wide := 0
	for line: Array in lines:
		wide = maxi(wide, PixelText.width(font, str(line[0])))
	var high := 3.0 + 10.0 * lines.size()
	var box := Rect2(origin + Vector2(at.x, -at.y - 34.0) * zoom - Vector2(wide / 2.0 + 6.0, high) * u, Vector2(wide + 12.0, high) * u)
	box.position.x = clampf(box.position.x, safe.position.x + 2.0 * u, maxf(safe.end.x - 2.0 * u - box.size.x, safe.position.x + 2.0 * u))
	box.position.y = maxf(box.position.y, safe.position.y + 2.0 * u)
	box.position = box.position.round()
	on.draw_rect(box, Color(C_OUTLINE, fade))
	on.draw_rect(box.grow(-u), Color(C_PAPER, fade))
	var y := box.position.y + 3.0 * u
	for line: Array in lines:
		var x := box.get_center().x - PixelText.width(font, str(line[0])) * u / 2.0
		PixelText.draw(on, font, str(line[0]), Vector2(x, y).round(), u, Color(line[1] as Color, fade))
		y += 10.0 * u


## [param text] in as many lines as it takes to stay within [param most] font px, about equally long.
static func lines_for(font: PixelAssets.PixelFont, text: String, most: float) -> PackedStringArray:
	var longest := 1
	for word: String in text.split(" "):
		longest = maxi(longest, word.length())
	var chars := maxi(1, floori((most + 1.0) / (font.width + 1)))
	var lines := PixelText.wrap(text, chars)
	# As narrow as that many lines allow.
	while chars > longest and PixelText.wrap(text, chars - 1).size() == lines.size():
		chars -= 1
		lines = PixelText.wrap(text, chars)
	return lines


## Its middle (px on the map).
static func spot(world: GameWorld, s: TownSite.Sign) -> Vector2:
	return (Vector2(s.at - world.map.origin) + Vector2(0.5, 0.5)) * GridPhysics.TILE
