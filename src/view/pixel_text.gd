class_name PixelText
extends RefCounted
## Draws text with the 5x7 pixel font. Call from inside a CanvasItem's _draw().


## [param gap]: font pixels between letters.
static func width(font: PixelAssets.PixelFont, text: String, gap: int = 1) -> int:
	return 0 if text.is_empty() else text.length() * (font.width + gap) - gap


## [param top_left] is in the canvas item's current drawing space (y down).
## Only the parts between x [param from_x] and [param to_x] are drawn (for wipes).
static func draw(canvas: CanvasItem, font: PixelAssets.PixelFont, text: String, top_left: Vector2, scale: float, color: Color, from_x: float = -INF, to_x: float = INF, gap: int = 1) -> void:
	var upper := text.to_upper()
	for i: int in upper.length():
		var ch: String = upper[i]
		if not font.glyphs.has(ch):
			continue
		var glyph: PackedStringArray = font.glyphs[ch]
		var gx := top_left.x + i * (font.width + gap) * scale
		for row: int in glyph.size():
			var line: String = glyph[row]
			for col: int in line.length():
				var x := gx + col * scale
				if line[col] == "#" and x >= from_x and x + scale <= to_x:
					canvas.draw_rect(Rect2(x, top_left.y + row * scale, scale, scale), color)


## Splits [param text] into lines at most [param max_chars] characters wide, breaking at
## spaces (a word longer than a line is cut).
static func wrap(text: String, max_chars: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	var limit := maxi(1, max_chars)
	for piece: String in text.split(" ", false):
		var word := piece
		while word.length() > limit:
			if not line.is_empty():
				lines.append(line)
				line = ""
			lines.append(word.substr(0, limit))
			word = word.substr(limit)
		if line.is_empty():
			line = word
		elif line.length() + 1 + word.length() <= limit:
			line += " " + word
		else:
			lines.append(line)
			line = word
	if not line.is_empty():
		lines.append(line)
	return lines
