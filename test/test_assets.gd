extends TestCase


func test_font_covers_everything_the_ui_draws() -> void:
	var font := PixelAssets.parse_font(asset("ui/font5x7.json"))
	check(font != null, "font parses")
	var needed := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 :-./%,;'!?()&=#+"
	for i: int in needed.length():
		check(font.glyphs.has(needed[i]), "missing glyph '%s'" % needed[i])


func test_all_sprites_parse() -> void:
	for path: String in ["ui/title_sword.json", "sprites/slime.json", "sprites/slime_small.json",
			"sprites/floor.json", "sprites/wall.json", "sprites/shield.json"]:
		check(PixelAssets.parse_sprite(asset(path)) != null, "%s parses (%s)" % [path, PixelAssets.last_error])


func test_enemies_parse_and_reference_real_sprites() -> void:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	check(defs.size() >= 9, "test enemies, traits included")
	var has_charger := false
	for def: EnemyDef in defs:
		has_charger = has_charger or def.behavior == EnemyDef.Behavior.CHARGE
		check(PixelAssets.parse_sprite(asset(def.sprite_path)) != null, "%s sprite" % def.id)
	check(has_charger, "has a charging enemy")


func test_enemies_cover_the_weight_range() -> void:
	var defs := EnemyDef.parse_all(asset("content/enemies.json"))
	var immovable := false
	var light := false
	var heavy_and_big := false
	for def: EnemyDef in defs:
		immovable = immovable or def.immovable
		light = light or (not def.immovable and def.mass < 3.0)
		heavy_and_big = heavy_and_big or (not def.immovable and def.mass > 3.0 and def.scale > 1)
	check(immovable and light and heavy_and_big, "immovable, light and heavy enemies exist")


func test_rejects_pixels_without_palette_entry() -> void:
	var bad := '{"width":2,"height":1,"palette":{"1":"#000000"},"pixels":["19"]}'
	check(PixelAssets.parse_sprite(bad) == null, "rejected")


func test_parses_colors() -> void:
	check(PixelAssets.parse_color("#29366F").is_equal_approx(Color(41 / 255.0, 54 / 255.0, 111 / 255.0)), "color")


func test_outline_follows_the_sprite_shape() -> void:
	var sprite := PixelAssets.parse_sprite(asset("sprites/slime.json"))
	var o := PixelAssets.outline(sprite)
	eq(o.bounds, Rect2i(1, 5, 14, 11), "opaque bounds")
	eq(o.top[0], -1, "empty column")
	eq(o.top[6], 5, "top of the dome")
	eq(o.top[1], 10, "lower at the side")
	eq(o.bottom[3], 15, "bottom row")
