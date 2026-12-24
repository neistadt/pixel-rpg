class_name WaypointLook
extends RefCounted
## Draws waypoints and traveling between them, in whole art pixels on the game view (world x, -world y): the
## round floor with its ring of signs, the horned stone and its gem (dull and sunken asleep, floating and lit
## awake), the hero coming apart into light, and the veil in between. All light swells and fades slowly; nothing flashes.

const PARTS: Array[String] = ["floor", "runes", "stone", "marks", "gem", "gem_asleep"]
const LIGHT := Color("#73eff7")
const PALE := Color("#d4fbff")
const DULL := Color("#26303f")
const VEIL := Color("#0e2233")
## Where the middle of its tile is on the pictures, and where the gem hangs on the stone.
const FLOOR_AT := Vector2(40.0, 31.0)
const STONE_AT := Vector2(20.0, 38.0)
const GEM_LOW := Vector2(13.0, 18.0)
const GEM_HIGH := Vector2(13.0, 7.0)
const MOTES := 9
const SPARKS := 26

## The picture of the hero coming apart, and whose it is.
var _pixels: Image = null
var _pixels_of: Texture2D = null


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The floors with their signs, under everything that stands.
func draw_floors(canvas: CanvasItem, w: GameWorld, textures: Dictionary) -> void:
	for s: WaypointSites.Site in Waypoints.around(w):
		var at := Waypoints.spot(w, s)
		var corner := Vector2(at.x, -at.y).floor() - FLOOR_AT
		if textures.has("waypoint:floor"):
			canvas.draw_texture(textures["waypoint:floor"], corner)
		_signs(canvas, textures.get("waypoint:runes", null), corner, w.waypoints.glow(s.id))
		if w.waypoints.newest == s.id and w.waypoints.since < Waypoints.WAKE_TIME:
			for i: int in 2:
				var k := clampf(w.waypoints.since / Waypoints.WAKE_TIME * 1.5 - i * 0.35, 0.0, 1.0)
				if k > 0.0 and k < 1.0:
					LevelUpFx._ring(canvas, corner + FLOOR_AT, 10.0 + 62.0 * (1.0 - pow(1.0 - k, 2.0)), Color(LIGHT if i == 0 else PALE, 1.0 - k))


## They light up from the front to the back.
static func _signs(canvas: CanvasItem, tex: Texture2D, corner: Vector2, glow: float) -> void:
	if tex == null:
		return
	canvas.draw_texture(tex, corner, DULL)
	var rows := roundf(tex.get_height() * smoothstep(0.0, 0.7, glow))
	if rows > 0.0:
		var part := Rect2(0.0, tex.get_height() - rows, tex.get_width(), rows)
		canvas.draw_texture_rect_region(tex, Rect2(corner + part.position, part.size), part, Color(LIGHT, 0.78 + 0.22 * sin(_now() * 1.7)))


## The stones between [param low] and [param high] (world px, y up).
func draw_stones(canvas: CanvasItem, w: GameWorld, textures: Dictionary, low: float, high: float) -> void:
	for s: WaypointSites.Site in Waypoints.around(w):
		var at := Waypoints.spot(w, s)
		if at.y < low or at.y >= high or not textures.has("waypoint:stone"):
			continue
		var glow := w.waypoints.glow(s.id)
		var corner := Vector2(at.x, -at.y).floor() - STONE_AT
		canvas.draw_texture(textures["waypoint:stone"], corner)
		_signs(canvas, textures.get("waypoint:marks", null), corner, clampf(glow * 2.0 - 0.8, 0.0, 1.0))
		var lift := smoothstep(0.35, 1.0, glow)
		var bob := roundf(1.5 * sin(_now() * 1.7)) * lift
		var gem := (corner + GEM_LOW.lerp(GEM_HIGH, lift) + Vector2(0.0, bob)).round()
		if glow > 0.0:
			for r: int in 3:
				canvas.draw_circle(gem + Vector2(6.5, 8.5), 9.0 + r * 5.0, Color(LIGHT, (0.07 + 0.02 * sin(_now() * 1.7)) * lift))
		if lift < 1.0:
			canvas.draw_texture(textures["waypoint:gem_asleep"], gem)
		if lift > 0.0:
			canvas.draw_texture(textures["waypoint:gem"], gem, Color(1.0, 1.0, 1.0, lift))
			_motes(canvas, corner + STONE_AT, lift)


## Specks of light rising from the floor.
static func _motes(canvas: CanvasItem, middle: Vector2, strong: float) -> void:
	for i: int in MOTES:
		var t := fmod(_now() * (0.16 + 0.05 * fmod(i * 0.381, 1.0)) + i * 0.618, 1.0)
		var turn := i * 2.4
		var spot := middle + Vector2(cos(turn) * (16.0 + 15.0 * fmod(i * 0.271, 1.0)) + 2.0 * sin(t * 7.0 + i), sin(turn) * 20.0 - t * 30.0)
		canvas.draw_rect(Rect2(spot.floor(), Vector2(1.0, 2.0 if i % 3 == 0 else 1.0)), Color(PALE if i % 2 == 0 else LIGHT, strong * sin(t * PI)))


## The hero ([param tex], standing at [param feet]) going or coming: from the feet up they come apart into
## rising light, or the other way around.
func draw_traveler(canvas: CanvasItem, tex: Texture2D, feet: Vector2, mirrored: bool, points: Waypoints) -> void:
	if tex == null:
		return
	if tex != _pixels_of:
		_pixels_of = tex
		_pixels = tex.get_image()
	var there := points.presence()
	var share := points.age / (Waypoints.LEAVE_TIME if points.step == Waypoints.Step.LEAVING else Waypoints.ARRIVE_TIME)
	var glow := sin(clampf(share, 0.0, 1.0) * PI)
	var at := feet.floor()
	LevelUpFx._ring(canvas, at, 9.0 + 3.0 * glow, Color(LIGHT, glow))
	LevelUpFx._ring(canvas, at, 15.0 + 5.0 * glow, Color(PALE, glow * 0.6))
	for band: int in 3:
		var wide := 12.0 - band * 4.0
		for part: int in 7:
			canvas.draw_rect(Rect2(at.x - wide, at.y - 15.0 * (part + 1), wide * 2.0, 15.0), Color(PALE if band == 2 else LIGHT, 0.2 * glow * (1.0 - part / 7.0)))
	var size := _pixels.get_size()
	var corner := at - Vector2(floorf(size.x / 2.0), size.y)
	for y: int in size.y:
		for x: int in size.x:
			var color := _pixels.get_pixel(size.x - 1 - x if mirrored else x, y)
			if color.a < 0.5:
				continue
			# Its turn: the lower the sooner, a little ragged.
			var turn := 0.72 * (1.0 - float(y) / size.y) + 0.2 * fmod(x * 0.618 + y * 0.381, 1.0)
			var gone := clampf((1.0 - there * 1.08 - turn) / 0.16 + 1.0, 0.0, 2.2) if there < 1.0 else 0.0
			if gone >= 2.2:
				continue
			var up := floorf(gone * gone * 9.0)
			color = color.lerp(LIGHT if (x + y) % 2 == 0 else PALE, clampf(gone * 1.6, 0.0, 1.0))
			color.a = 1.0 - clampf(gone - 1.2, 0.0, 1.0)
			canvas.draw_rect(Rect2(corner + Vector2(x, y - up), Vector2.ONE), color)
	for i: int in SPARKS:
		var t := fmod(share * 1.6 + i * 0.618, 1.0)
		var spot := at + Vector2((fmod(i * 0.381, 1.0) - 0.5) * 26.0 + 2.0 * sin(t * 8.0 + i), 2.0 - t * 58.0)
		canvas.draw_rect(Rect2(spot.floor(), Vector2(1.0, 2.0 if i % 2 == 0 else 1.0)), Color(PALE if i % 3 == 0 else LIGHT, glow * (1.0 - t)))


## Between two places: deep blue with light rising through it, and where the hero is going.
func draw_veil(canvas: CanvasItem, font: PixelAssets.PixelFont, screen: Vector2, u: float, cover: float, w: GameWorld) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, screen), Color(VEIL, cover))
	for i: int in 60:
		var pace := 0.1 + 0.16 * fmod(i * 0.271, 1.0)
		var t := fmod(_now() * pace + i * 0.618, 1.0)
		var x := fmod(i * 0.381966, 1.0) * screen.x + sin(t * 6.0 + i) * 5.0 * u
		var long := u * (1.0 + i % 3)
		canvas.draw_rect(Rect2((Vector2(x, screen.y * (1.05 - 1.1 * t)) / u).floor() * u, Vector2(u, long)), Color(PALE if i % 4 == 0 else LIGHT, cover * 0.65 * sin(t * PI)))
	var name := WaypointSites.name_of(w.land.atlas.plan, w.waypoints.goal)
	var size := u * (2.0 if PixelText.width(font, name) * u * 2.0 < screen.x * 0.9 else 1.0)
	PixelText.draw(canvas, font, name, (screen / 2.0 - Vector2(PixelText.width(font, name), font.height) * size / 2.0).round(), size, Color(PALE, cover))
