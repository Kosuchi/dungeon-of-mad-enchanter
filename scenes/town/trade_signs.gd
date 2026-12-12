class_name TradeSigns
extends RefCounted
## The mark a trade hangs over its door (PLAN.md, M4).
##
## A trade sign in a medieval street is a picture, not a word: an anvil for the
## smith, a mug for the tavern, a loaf for the baker. The pictures here are plain
## data, a string to a row, `#` paints a pixel and `.` leaves it clear. The view
## turns one into a small texture with a nearest filter, so the marks stay square
## on the board. No picture file is needed, so the licence is the game's own.

## The pictures are square, so a row is as long as the picture is tall.
const SIZE := 12

## One colour a trade, bright on the dark wood of the board.
const TINTS := {
	TownMap.Kind.SMITH: Color("e07a3c"),
	TownMap.Kind.ARMOURY: Color("b9c8d8"),
	TownMap.Kind.GENERAL: Color("d8b26a"),
	TownMap.Kind.ALCHEMIST: Color("7cc46a"),
	TownMap.Kind.TEMPLE: Color("f2d98a"),
	TownMap.Kind.TAVERN: Color("e8a54a"),
	TownMap.Kind.INN: Color("8fb8e0"),
	TownMap.Kind.DOCKS: Color("6fc2c0"),
	TownMap.Kind.CITY_HALL: Color("e3c05a"),
	TownMap.Kind.WIZARD: Color("a68cd8"),
	TownMap.Kind.ENCHANTER: Color("e07ad0"),
	TownMap.Kind.PAWN: Color("b9b3a8"),
	TownMap.Kind.MARKET: Color("c9d06a"),
	TownMap.Kind.STABLE: Color("c08a55"),
}

## The marks are kept once made, so a street of houses makes fourteen pictures and
## no more.
static var _textures := {}


## The rows of one trade's mark. A trade the game has not drawn yet gets a plain
## square, so a new kind of building never leaves an empty board.
static func rows(kind: int) -> PackedStringArray:
	match kind:
		TownMap.Kind.SMITH:
			return PackedStringArray([
				"............",
				".#########..",
				".#########..",
				"..###.###...",
				"...#####....",
				"...#####....",
				"..#######...",
				"..#######...",
				"............",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.ARMOURY:
			return PackedStringArray([
				"............",
				"..########..",
				"..########..",
				"..##....##..",
				"..##....##..",
				"..##....##..",
				"...######...",
				"...######...",
				"....####....",
				".....##.....",
				"............",
				"............",
			])
		TownMap.Kind.GENERAL:
			return PackedStringArray([
				"............",
				"....###.....",
				"...#####....",
				"..#######...",
				".#########..",
				".#########..",
				".#########..",
				"..#######...",
				"...#####....",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.ALCHEMIST:
			return PackedStringArray([
				"......###...",
				"......###...",
				"......###...",
				".....#####..",
				"....#######.",
				"...#########",
				"...#########",
				"...#########",
				"....#######.",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.TEMPLE:
			return PackedStringArray([
				"....####....",
				"...##..##...",
				"..########..",
				"..#.####.#..",
				"..#.####.#..",
				"..#.####.#..",
				"..#.####.#..",
				"..########..",
				"...######...",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.TAVERN:
			return PackedStringArray([
				"............",
				"############",
				"#..........#",
				"#.########.#",
				"#.########.##",
				"#.########.##",
				"#.########.#",
				"#..........#",
				"############",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.INN:
			return PackedStringArray([
				".###........",
				"#...#.......",
				"#...#.......",
				".###........",
				"..#.........",
				"..#.........",
				"..####......",
				"..#..#......",
				"..####......",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.DOCKS:
			return PackedStringArray([
				".....##.....",
				"....####....",
				".....##.....",
				".....##.....",
				"..#######...",
				".....##.....",
				".#...##...#.",
				".#...##...#.",
				"..#######...",
				"...#####....",
				"............",
				"............",
			])
		TownMap.Kind.CITY_HALL:
			return PackedStringArray([
				"............",
				".#...#...#..",
				".#...#...#..",
				".##.###.##..",
				".#########..",
				".#########..",
				".#########..",
				".#########..",
				"............",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.WIZARD:
			return PackedStringArray([
				"............",
				".#########..",
				"#.........#.",
				"#.#######.#.",
				"#.........#.",
				"#.#######.#.",
				"#.........#.",
				".#########..",
				"............",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.ENCHANTER:
			return PackedStringArray([
				".....##.....",
				".....##.....",
				"..##.##.##..",
				"..#######...",
				".#########..",
				"..#######...",
				"..##.##.##..",
				".....##.....",
				".....##.....",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.PAWN:
			return PackedStringArray([
				"............",
				"...#####....",
				"..#######...",
				".###...###..",
				".##..##.##..",
				".##..##.##..",
				".###...###..",
				"..#######...",
				"...#####....",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.MARKET:
			return PackedStringArray([
				".....##.....",
				".....##.....",
				".....##.....",
				"..#######...",
				".#..#.#..#..",
				".#..###..#..",
				"....###.....",
				"....###.....",
				"............",
				"............",
				"............",
				"............",
			])
		TownMap.Kind.STABLE:
			return PackedStringArray([
				"...#####....",
				"..#######...",
				".###...###..",
				".##.....##..",
				".##.....##..",
				".##.....##..",
				".##.....##..",
				"..##...##...",
				"...##.##....",
				"............",
				"............",
				"............",
			])
	push_warning("TradeSigns has no mark for kind %d" % kind)
	return PackedStringArray([
		"............",
		"..########..",
		"..########..",
		"..########..",
		"..########..",
		"..########..",
		"..########..",
		"..########..",
		"............",
		"............",
		"............",
		"............",
	])


## The colour of one trade's mark, and a pale gold for a trade not drawn yet.
static func tint(kind: int) -> Color:
	return TINTS.get(kind, Color("d8cfa8"))


## The mark as a small picture, clear where no pixel is painted, so the board
## shows through. One picture a trade is made and kept.
static func texture(kind: int) -> ImageTexture:
	if _textures.has(kind):
		return _textures[kind]
	var picture := rows(kind)
	var colour := tint(kind)
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in picture.size():
		var line := picture[y]
		for x in mini(line.length(), SIZE):
			if line[x] == "#":
				image.set_pixel(x, y, colour)
	var made := ImageTexture.create_from_image(image)
	_textures[kind] = made
	return made
