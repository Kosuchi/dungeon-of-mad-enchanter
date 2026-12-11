extends SceneTree
## Puts the pictures of `screenshots/boards/` in one sheet, `screenshots/boards.png`,
## so every board shape can be compared by eye in one file. Run it after
## `tools/board_shots.gd` takes new pictures:
##
##   godot --headless --path . --script res://tools/board_sheet.gd
##
## Each picture is cut to its title and its board, then scaled to a cell of the sheet.
## Exit code 0 = the sheet is saved, 1 = no picture could be read.

const SRC := "res://screenshots/boards"
const OUT := "res://screenshots/boards.png"
## The size of one picture in the sheet, in pixels, and the gap around it.
const CELL := 560
const GAP := 12
## How many pictures stand in one row.
const COLUMNS := 3
## The colour between the pictures, and the colour of the empty part of a picture.
const PAPER := Color8(18, 19, 23)
## Only the left part of a picture is a candidate: the title and the board are there,
## and the mode buttons on the right are dropped.
const KEEP_WIDTH := 950
## The cut is found on a copy this many times smaller, so the search is quick.
const SEARCH_STEP := 4

var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var files := _pictures()
	if files.is_empty():
		printerr("BOARD SHEET FAILED: no picture in ", SRC)
		quit(1)
		return
	var tiles: Array[Image] = []
	for path in files:
		var picture := Image.load_from_file(path)
		if picture == null:
			printerr("BOARD SHEET FAILED: cannot read ", path)
			quit(1)
			return
		picture.convert(Image.FORMAT_RGB8)
		var tile := _cut(picture)
		var scale := float(CELL) / float(tile.get_width())
		tile.resize(CELL, maxi(1, roundi(float(tile.get_height()) * scale)), Image.INTERPOLATE_LANCZOS)
		tiles.append(tile)
		print("  tile  ", path.get_file())

	var rows := int(ceil(float(tiles.size()) / float(COLUMNS)))
	var tall := 0
	for tile in tiles:
		tall = maxi(tall, tile.get_height())
	var sheet := Image.create_empty(
		COLUMNS * CELL + (COLUMNS + 1) * GAP,
		rows * tall + (rows + 1) * GAP,
		false,
		Image.FORMAT_RGB8,
	)
	sheet.fill(PAPER)
	for i in tiles.size():
		var col := i % COLUMNS
		var row := floori(float(i) / float(COLUMNS))
		var at := Vector2i(GAP + col * (CELL + GAP), GAP + row * (tall + GAP))
		var tile := tiles[i]
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), at)
	sheet.save_png(OUT)
	print("BOARD SHEET SAVED: %s %dx%d" % [OUT, sheet.get_width(), sheet.get_height()])
	quit(0)


## The pictures of the folder, by file name, so the sheet keeps the room order.
func _pictures() -> Array[String]:
	var list: Array[String] = []
	var dir := DirAccess.open(SRC)
	if dir == null:
		return list
	for name in dir.get_files():
		if name.ends_with(".png"):
			list.append("%s/%s" % [SRC, name])
	list.sort()
	return list


## The picture cut to its title and its board, with a small margin. A picture with no
## board keeps the left part as it is.
func _cut(picture: Image) -> Image:
	var part := picture.get_region(
		Rect2i(0, 0, mini(KEEP_WIDTH, picture.get_width()), picture.get_height())
	)
	var small: Image = part.duplicate()
	small.resize(
		maxi(1, floori(float(part.get_width()) / float(SEARCH_STEP))),
		maxi(1, floori(float(part.get_height()) / float(SEARCH_STEP))),
		Image.INTERPOLATE_BILINEAR,
	)
	var left := small.get_width()
	var top := small.get_height()
	var right := 0
	var bottom := 0
	for y in small.get_height():
		for x in small.get_width():
			var pixel := small.get_pixel(x, y)
			var away := absf(pixel.r - PAPER.r) + absf(pixel.g - PAPER.g) + absf(pixel.b - PAPER.b)
			if away <= 0.06:
				continue
			left = mini(left, x)
			top = mini(top, y)
			right = maxi(right, x)
			bottom = maxi(bottom, y)
	if right <= left or bottom <= top:
		return part
	var pad := 8
	var step := SEARCH_STEP
	var x0 := maxi(0, left * step - pad)
	var y0 := maxi(0, top * step - pad)
	var x1 := mini(part.get_width(), (right + 1) * step + pad)
	var y1 := mini(part.get_height(), (bottom + 1) * step + pad)
	return part.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
