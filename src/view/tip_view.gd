class_name TipView
extends MenuScreen
## A tip of the tutorial over the paused game (David, Dec 23): a little scene of real gameplay with
## the player's own hero, zoomed in, and beside it what the thumb does on the button. The scene is a
## [GameView] of its own that a [TipPlayer] plays, so it always shows the game as it is.

## [param no_more]: the player wants no further tips.
signal closed(no_more: bool)

const PAD := 8.0
## The scene and the thumb's part beside (or under) it.
const SCENE := Vector2(112.0, 80.0)
const HAND := Vector2(70.0, 80.0)
## Taps meant for the fight don't close it.
const WAIT := 0.5
## Closed sooner than this, nobody looked at it (s).
const LOOK := 1.5
## How far a swipe goes, and how long it takes.
const SWIPE := 24.0
const SWIPE_TIME := 0.18
## The button under the spell wheel, and how long a double tap is seen (s).
const WHEEL := 14.0
const TAPPED := 0.4

var c_red := Color.html("#b13e53")
var c_stamina := Color.html("#38b764")
var c_rings: Array[Color] = [Color.html("#ffcd75"), Color.html("#ef7d57"), Color.html("#73eff7")]

## The game under it, whose pictures the scene shares.
var _under: GameView
## The player asked for it: there is nothing to switch off.
var again: bool = false
var _def: TipDef = null
var _port: SubViewport = null
var _game: GameView = null
var _player: TipPlayer = null
var _thumb: Texture2D = null
var _since: float = 0.0


func _init(font: PixelAssets.PixelFont, under: GameView) -> void:
	super(font)
	_under = under
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func show_tip(def: TipDef, gear: Dictionary, tuning: Tuning, look: Dictionary, asked_for: bool = false) -> void:
	_drop_scene()
	again = asked_for
	_def = def
	_since = 0.0
	# Before the scene is made in its size.
	_unit = fitting(_game_unit, _safe.size, needs())
	if _thumb == null:
		_thumb = PixelAssets.make_texture(PixelAssets.parse_sprite(PixelAssets.read_text("res://assets/ui/thumb.json")))
	_player = TipPlayer.new(gear, tuning, look)
	_player.def = def
	_port = SubViewport.new()
	_port.disable_3d = true
	_port.size = Vector2i(SCENE * _unit)
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_game = GameView.new()
	_game.demo = _player
	_game.replay = _player.run
	_game.art_from = _under
	_game.safe_override = Rect2i(Vector2i.ZERO, _port.size)
	_port.add_child(_game)
	add_child(_port)
	_player.show(_game.world(), def)
	_open()


func close() -> void:
	_leave(false)


func _leave(no_more: bool) -> void:
	if not open:
		return
	super.close()
	_drop_scene()
	closed.emit(no_more)


func _drop_scene() -> void:
	if _port != null:
		_port.queue_free()
	_port = null
	_game = null
	_player = null


## Was it closed too soon to have been looked at?
func was_skipped() -> bool:
	return _since < LOOK


## Screenshots: the scene is past [param seconds].
func at(seconds: float) -> bool:
	return _player != null and _player.age >= seconds


func _process(delta: float) -> void:
	if open:
		_since += delta


func _choose(id: String) -> void:
	if _since < WAIT:
		return
	_leave(id == "off")


func needs() -> Vector2:
	return _box_size(_safe.size.x > _safe.size.y)


func _box_size(wide: bool) -> Vector2:
	var inner := _inner(wide)
	var body := SCENE.y if wide else SCENE.y + PAD + HAND.y
	return Vector2(inner + PAD * 2.0, PAD * 2.0 + 19.0 + body + 6.0 + _lines(inner).size() * 10.0 + 4.0 + BUTTON)


static func _inner(wide: bool) -> float:
	return SCENE.x + PAD + HAND.x if wide else maxf(SCENE.x, 140.0)


func _lines(inner: float) -> PackedStringArray:
	return PixelText.wrap(_def.text, int(inner / (_font.width + 1)))


func _draw() -> void:
	if not open or _port == null:
		return
	_rects.clear()
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(c_outline, 0.55))
	var u := _unit
	var wide := _safe.size.x > _safe.size.y
	var lines := _lines(_inner(wide))
	var body := SCENE.y if wide else SCENE.y + PAD + HAND.y
	var size := _box_size(wide) * u
	var box := Rect2((_safe.get_center() - size / 2.0).round(), size)
	draw_rect(box, c_outline)
	draw_rect(box.grow(-u), c_gold)
	draw_rect(box.grow(-2.0 * u), Color(c_back, 1.0))
	var middle := box.get_center().x
	var y := box.position.y + PAD * u
	# A long name is written a little smaller.
	var scale := minf(u * 2.0, floorf((box.size.x - 12.0 * u) / PixelText.width(_font, _def.title)))
	_centered(_def.title, y + (u * 2.0 - scale) * 3.5, scale, c_gold, middle)
	y += 19.0 * u
	var left := box.position.x + PAD * u
	var scene := Rect2(Vector2(left if wide else roundf(middle - SCENE.x * u / 2.0), y), SCENE * u)
	draw_rect(scene.grow(u), c_dim)
	draw_texture_rect(_port.get_texture(), scene, false)
	if _def.scene.stamina:
		var bar := Rect2(scene.position + Vector2(6.0, 5.0) * u, Vector2(SCENE.x - 12.0, 5.0) * u)
		var left_over := clampf(_game.world().stamina.value / _game.world().stamina.most, 0.0, 1.0)
		draw_rect(bar.grow(u), c_outline)
		draw_rect(bar, c_dim)
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * left_over), bar.size.y)), c_stamina)
	var hand := Rect2(Vector2(scene.end.x + PAD * u, y) if wide else Vector2(roundf(middle - HAND.x * u / 2.0), scene.end.y + PAD * u), HAND * u)
	_draw_hand(hand)
	y += (body + 6.0) * u
	for line: String in lines:
		_centered(line, y, u, c_white, middle)
		y += 10.0 * u
	y += 4.0 * u
	var ok := 60.0 * u
	var off := 58.0 * u
	if again:
		_button("ok", "GOT IT", Rect2(roundf(middle - ok / 2.0), y, ok, BUTTON * u), true, c_gold)
		return
	_button("ok", "GOT IT", Rect2(box.end.x - PAD * u - ok, y, ok, BUTTON * u), true, c_gold)
	_button("off", "NO TIPS", Rect2(left, y, off, BUTTON * u), true, c_box)


## The thumb on the attack button, or steering.
func _draw_hand(area: Rect2) -> void:
	var u := _unit
	# Room for a swipe to the right.
	var middle := area.size.x / 2.0 - (10.0 * u if _def.scene.does("swipe") else 0.0)
	var at := (area.position + Vector2(middle, 30.0 * u)).round()
	var tip := at
	if _player.steers():
		var push := Vector2(_player.controls.thumb).normalized() * Vector2(1.0, -1.0)
		draw_circle(at, 22.0 * u, Color(c_dim, 0.45))
		draw_arc(at, 22.0 * u, 0.0, TAU, 48, c_muted, u)
		tip += push * 13.0 * u
		if push != Vector2.ZERO:
			_draw_arrow(at, push, 15.0, 27.0, c_gold)
			draw_circle(tip, 7.0 * u, Color(c_gold, 0.8))
		var tapped := _player.age - _player.tapped_twice_at
		if _player.tapped_twice_at >= 0.0 and tapped < TAPPED:
			# Rings go out from where it tapped.
			draw_arc(at, (10.0 + 50.0 * tapped) * u, 0.0, TAU, 48, Color(c_gold, 1.0 - tapped / TAPPED), 2.0 * u)
	elif _def.scene.does("swap"):
		tip = _draw_swap(at)
	elif _game.world().weapon.magic:
		tip = _draw_magic(at + Vector2(0.0, 2.0 * u))
	else:
		_draw_button_face(at)
		var since := _player.age - _player.swiped_at
		if _player.swiped_at >= 0.0:
			var way := _player.swipe_way * Vector2(1.0, -1.0)
			var far := clampf(since / SWIPE_TIME, 0.0, 1.0)
			_draw_arrow(at, way, 18.0, 18.0 + 14.0 * far, c_gold)
			if _player.pressing:
				tip += way * SWIPE * u * far
	# Lifted, it waits a little off the button.
	var down := _player.pressing or _player.taps_swap() or _player.controls.thumb != Vector2i.ZERO
	var size := Vector2(_thumb.get_size()) * 2.0 * u
	draw_texture_rect(_thumb, Rect2((tip + Vector2(-size.x * 0.34, (-9.0 if down else 1.0) * u)).round(), size), false, Color(1, 1, 1, 0.95))
	_centered(_player.saying, area.end.y - 10.0 * u, u, c_gold if down else c_white, area.get_center().x)


## The button of a staff or wand, and the wheel around it while it is held. Returns where the thumb goes.
func _draw_magic(at: Vector2) -> Vector2:
	var u := _unit
	var w := _game.world()
	var far := 0.0
	var way := Vector2.ZERO
	if w.magic.is_wheel_up():
		var spells := w.magic.usable(w.weapon)
		var picked := spells.find(_player.pointing_at)
		if picked >= 0:
			way = Gestures.SpellFlick.ways_for(spells.size(), -1.0)[picked]
			far = clampf((_player.age - _player.swiped_at) / SWIPE_TIME, 0.0, 1.0)
		_game.draw_spell_wheel(self, at, WHEEL * u, -1.0, picked if far >= 1.0 else -1, u, _safe)
		draw_circle(at, WHEEL * 0.42 * u, c_gold)
		return at + way * WHEEL * u * far
	draw_circle(at, WHEEL * u, c_dim)
	draw_circle(at, (WHEEL - 2.0) * u, c_gold if _player.pressing else c_outline)
	_draw_icon(at, WHEEL * 1.3 * u, _game.spell_icon(w.magic.on_tap(w.weapon)))
	return at


## SWAP above the attack button, as in the game. Returns where the thumb goes.
func _draw_swap(at: Vector2) -> Vector2:
	var u := _unit
	var attack := at + Vector2(0.0, 12.0 * u)
	_draw_button_face(attack, 15.0)
	var r := 9.0 * u
	# Its arrows end where the attack button does.
	var swap := at + Vector2(15.0 - 9.0 - ControlsLayout.SWAP_ARROWS, -20.0) * u
	draw_circle(swap, r, c_dim)
	draw_circle(swap, r - u, c_gold if _player.taps_swap() else c_muted)
	_draw_icon(swap, r * 1.6, _game.swap_icon())
	_game.draw_swap_arrows(self, swap, r, 0.0, u)
	# A little off the middle, so that the thumb doesn't hide the small button.
	return swap + Vector2(5.0, 6.0) * u if _player.at_swap() else attack


func _draw_icon(at: Vector2, room: float, icon: Texture2D) -> void:
	if icon == null:
		return
	var k := maxf(1.0, floorf(room / maxf(icon.get_width(), icon.get_height())))
	var size := Vector2(icon.get_size()) * k
	draw_texture_rect(icon, Rect2((at - size / 2.0).round(), size), false)


## The attack button as in the game, with the ring that fills while it is held.
func _draw_button_face(at: Vector2, radius: float = 18.0) -> void:
	var u := _unit
	var r := radius * u
	var w := _game.world()
	draw_circle(at, r, c_dim)
	draw_circle(at, r - u * 2.0, c_gold if _player.pressing else c_red)
	_draw_icon(at, r * 1.3, _game.attack_icon())
	if w.player.holding and w.player.charge_time > GameWorld.CHARGE_SLOW_DELAY:
		var level := w.charge_level()
		var full := level >= w.charge_levels()
		var part := 1.0 if full else (level + w.charge_progress()) / maxi(1, w.charge_levels())
		draw_arc(at, r + u * 2.5, -PI / 2.0, -PI / 2.0 + TAU * part, 48, c_rings[mini(level, c_rings.size() - 1)], u * 3.0)


func _draw_arrow(from: Vector2, way: Vector2, start: float, end: float, color: Color) -> void:
	var u := _unit
	var head := from + way * end * u
	draw_line(from + way * start * u, head, color, 3.0 * u)
	var side := way.orthogonal() * 5.0 * u
	draw_colored_polygon(PackedVector2Array([head + side, head - side, head + way * 6.0 * u]), color)
