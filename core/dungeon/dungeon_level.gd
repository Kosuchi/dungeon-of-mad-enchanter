class_name DungeonLevel
extends RefCounted
## The dungeon (PLAN.md, M2 and M4).
##
## Two hand-made levels of rooms and corridors on a grid, and any depth below them
## made by DungeonGen. A cell is rock, floor, a door (shut, open or secret) or the
## stairs. Everything is data plus simple carving, so a level is edited here and
## the tests can read it without a scene.

## What a cell holds. One byte per cell.
enum Cell { ROCK, FLOOR, DOOR, OPEN_DOOR, STAIRS_DOWN, STAIRS_UP, SECRET_DOOR }

## Level one: ten rooms in three rows, plus the stair room at the bottom.
## Rect2i(x, y, width, height) for each room, in grid cells.
const ROOMS := [
	Rect2i(1, 1, 6, 3),
	Rect2i(8, 1, 6, 3),
	Rect2i(15, 1, 6, 3),
	Rect2i(1, 5, 6, 3),
	Rect2i(8, 5, 6, 3),
	Rect2i(15, 5, 6, 3),
	Rect2i(1, 9, 6, 3),
	Rect2i(8, 9, 6, 3),
	Rect2i(15, 9, 6, 3),
	Rect2i(1, 13, 6, 3),
]

## Room index pairs joined by a corridor.
const LINKS := [
	Vector2i(0, 1), Vector2i(1, 2),
	Vector2i(0, 3), Vector2i(1, 4), Vector2i(2, 5),
	Vector2i(3, 4), Vector2i(4, 5),
	Vector2i(3, 6), Vector2i(4, 7), Vector2i(5, 8),
	Vector2i(6, 7), Vector2i(7, 8),
	Vector2i(6, 9),
]

## Level two: four small rooms, the way back up is not built yet.
const ROOMS_TWO := [
	Rect2i(1, 1, 5, 4),
	Rect2i(9, 1, 5, 4),
	Rect2i(1, 8, 5, 4),
	Rect2i(9, 8, 5, 4),
]
const LINKS_TWO := [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 3)]

## The room files of each level, in the order of that level's rooms (PLAN.md, M4).
## Every room reads its name and text from a file; the grids above only say where
## the walls are.
const ROOM_DIRS := [
	"res://content/dungeon/level_1",
	"res://content/dungeon/level_2",
]
const ROOM_FILES := [
	[
		ROOM_DIRS[0] + "/entry_hall.tres",
		ROOM_DIRS[0] + "/guard_room.tres",
		ROOM_DIRS[0] + "/east_vault.tres",
		ROOM_DIRS[0] + "/antechamber.tres",
		ROOM_DIRS[0] + "/great_hall.tres",
		ROOM_DIRS[0] + "/library.tres",
		ROOM_DIRS[0] + "/cellar.tres",
		ROOM_DIRS[0] + "/old_kitchen.tres",
		ROOM_DIRS[0] + "/alchemists_workroom.tres",
		ROOM_DIRS[0] + "/stair_down.tres",
	],
	[
		ROOM_DIRS[1] + "/cellar_landing.tres",
		ROOM_DIRS[1] + "/barrel_room.tres",
		ROOM_DIRS[1] + "/the_well.tres",
		ROOM_DIRS[1] + "/hidden_store.tres",
	],
]

## One entry per level, in depth order. Depth 0 is the first level.
const DATA := [
	{
		"rooms": ROOMS,
		"links": LINKS,
		"doors": [Vector2i(7, 2), Vector2i(11, 4)],
		"stairs_down": [Vector2i(4, 14)],
		# The entry stairs: the way back up to the town gate.
		"stairs_up": [Vector2i(1, 1)],
		"props": [
			{
				"cell": Vector2i(9, 5),
				"name": "well",
				"look": "A stone well, half full of black water. The rope is gone.",
			},
		],
	},
	{
		"rooms": ROOMS_TWO,
		"links": LINKS_TWO,
		"doors": [Vector2i(7, 3)],
		"stairs_down": [Vector2i(11, 9)],
		"stairs_up": [Vector2i(3, 3)],
		"props": [],
	},
]

## The deepest hand-made level: depth 0 and depth 1. Any depth below that is made
## by DungeonGen from its own seed, so the party can always go deeper.
const MAX_DEPTH := 1

## The base seed of the deep levels, and the size of each: 30 cells on a side,
## then 24, then 30 again. A module is 6 cells, so that is a 5 x 5 and a 4 x 4
## grid of modules. The seed takes the depth, so a level is the same on every
## visit.
const DEEP_SEED := 1349
const DEEP_SIZES := [30, 24]



var width: int
var height: int
## 0 for the first level, 1 for the one below it, 2 and deeper for a generated one.
var depth: int
## True when DungeonGen made this level.
var generated := false
## The seed of a generated level.
var seed := 0
## The chronicle of a generated level, oldest line first. Each line is a
## dictionary with its year, its text and the room where the party learns it.
## Empty for a hand-made level.
var _story: Array = []
var rooms: Array
## Where the stairs down and up are. Empty when a level has none.
var stairs_down: Array
var stairs_up: Array
## Fixed things the party can look at: cell, name and look text.
var props: Array
## Room index -> the RoomData of a room that lives in a content file.
var _files := {}
## Centre of the first room, where the party starts.
var start: Vector2i

var _cells := PackedByteArray()


func _init(depth_: int = 0, seed_: int = 0) -> void:
	depth = maxi(depth_, 0)
	if depth > MAX_DEPTH:
		_build_deep(seed_)
		return
	var data: Dictionary = DATA[depth]
	rooms = data["rooms"]
	stairs_down = data["stairs_down"]
	stairs_up = data["stairs_up"]
	props = data["props"]
	_files.clear()
	var files: Array = ROOM_FILES[depth]
	for index in files.size():
		var room_data := load(files[index]) as RoomData
		if room_data != null:
			_files[index] = room_data
	for room in rooms:
		width = maxi(width, room.end.x + 1)
		height = maxi(height, room.end.y + 1)
	_cells.resize(width * height)
	_cells.fill(Cell.ROCK)
	for room in rooms:
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				_cells[y * width + x] = Cell.FLOOR
	for link in data["links"]:
		_carve_link(rooms[link.x], rooms[link.y])
	for door in data["doors"]:
		_cells[door.y * width + door.x] = Cell.DOOR
	for stair in stairs_down:
		_cells[stair.y * width + stair.x] = Cell.STAIRS_DOWN
	for stair in stairs_up:
		_cells[stair.y * width + stair.x] = Cell.STAIRS_UP
	start = _centre(rooms[0])


func room_count() -> int:
	return rooms.size()


## What the cell holds. Rock beyond the edges.
func kind(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return Cell.ROCK
	return _cells[cell.y * width + cell.x]


## True for floor, stairs and open doors: a cell the party can stand in.
func is_open(cell: Vector2i) -> bool:
	var k := kind(cell)
	return k == Cell.FLOOR or k == Cell.OPEN_DOOR or k == Cell.STAIRS_DOWN or k == Cell.STAIRS_UP


## True when the party cannot enter: rock, a shut door, a secret door or a fixed
## object.
func blocks(cell: Vector2i) -> bool:
	var k := kind(cell)
	return k == Cell.ROCK or k == Cell.DOOR or k == Cell.SECRET_DOOR or has_prop(cell)


## The object on a cell, or an empty dictionary.
func prop_at(cell: Vector2i) -> Dictionary:
	for prop in props:
		if prop["cell"] == cell:
			return prop
	return {}


func has_prop(cell: Vector2i) -> bool:
	return not prop_at(cell).is_empty()


func is_closed_door(cell: Vector2i) -> bool:
	return kind(cell) == Cell.DOOR


## A secret door looks like rock until the party searches the wall.
func is_secret_door(cell: Vector2i) -> bool:
	return kind(cell) == Cell.SECRET_DOOR


func is_stairs_down(cell: Vector2i) -> bool:
	return kind(cell) == Cell.STAIRS_DOWN


func is_stairs_up(cell: Vector2i) -> bool:
	return kind(cell) == Cell.STAIRS_UP


func is_stairs(cell: Vector2i) -> bool:
	return is_stairs_down(cell) or is_stairs_up(cell)


## Where the party lands when it climbs down or up into this level.
func stairs_cell(down: bool) -> Vector2i:
	var cells: Array = stairs_down if down else stairs_up
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)


## Opens a closed door. False when no closed door is there.
func open_door(cell: Vector2i) -> bool:
	if not is_closed_door(cell):
		return false
	_cells[cell.y * width + cell.x] = Cell.OPEN_DOOR
	return true


## Finds a secret door and stands it open. False when the cell holds no secret.
func open_secret(cell: Vector2i) -> bool:
	if not is_secret_door(cell):
		return false
	_cells[cell.y * width + cell.x] = Cell.OPEN_DOOR
	return true


## True when a deep level was made by DungeonGen.
func is_generated() -> bool:
	return generated


## The room that holds the cell, or -1 for a corridor or rock.
func room_at(cell: Vector2i) -> int:
	for i in rooms.size():
		if rooms[i].has_point(cell):
			return i
	return -1


## The content file of a room, or null when the room has none.
func room_file(index: int) -> RoomData:
	return _files.get(index)


func has_room_file(index: int) -> bool:
	return _files.has(index)


## The chronicle of a generated level, oldest line first. Empty for a hand-made
## level.
func chronicle() -> Array[String]:
	var texts: Array[String] = []
	for line in _story:
		texts.append(String((line as Dictionary)["text"]))
	return texts


## The chronicle lines the party learns in a room, oldest first. A deep level
## tells its story in pieces: the founding at the gate, a people's year at its
## shrine, the seal at the vault.
func chronicle_at(index: int) -> Array[String]:
	var texts: Array[String] = []
	for line in _story:
		if int((line as Dictionary)["place"]) == index:
			texts.append(String((line as Dictionary)["text"]))
	return texts


## What a room holds beyond its fight: "trap", "treasure", "shrine", "home",
## "workshop", "trade", "guardroom", "boss" or "".
func room_event(index: int) -> String:
	var room_data := room_file(index)
	return "" if room_data == null else room_data.event


## One level cell becomes this many board cells, so a small room still has room
## for a fight: a deep room is a 4 x 4 hall in a 6 x 6 block, and 12 x 12 board
## cells hold the court.
const SHAPE_SCALE := 2


## The room as a battle board, so a fight happens on the ground the party crossed:
## one string a row, "#" a wall, "D" a door or a stair, "." open floor. Empty
## when the index is not a room.
func room_shape(index: int) -> Array[String]:
	var rows: Array[String] = []
	if index < 0 or index >= rooms.size():
		return rows
	var rect: Rect2i = rooms[index]
	for y in rect.size.y:
		var line := ""
		for x in rect.size.x:
			# Each level cell becomes a SHAPE_SCALE x SHAPE_SCALE block. Repeating the
			# whole row would draw the room twice side by side, with its own wall between.
			line += _shape_char(rect.position + Vector2i(x, y)).repeat(SHAPE_SCALE)
		for i in SHAPE_SCALE:
			rows.append(line)
	return rows


## One board character for a cell of the level.
func _shape_char(cell: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return "#"
	match int(_cells[cell.y * width + cell.x]):
		Cell.DOOR, Cell.SECRET_DOOR:
			return "D"
		Cell.FLOOR, Cell.OPEN_DOOR, Cell.STAIRS_UP, Cell.STAIRS_DOWN:
			return "."
		_:
			return "#"


## Who holds a room, from the history of a deep level. Empty for a hand-made room.
func room_holder(index: int) -> String:
	var room_data := room_file(index)
	return "" if room_data == null else room_data.holder


## The fight waiting in a room, or null for a quiet room.
func encounter_at(index: int) -> EncounterData:
	var room_data := room_file(index)
	return null if room_data == null else room_data.encounter


## The name of a room, from its content file.
func room_name(index: int) -> String:
	var room_data := room_file(index)
	return "" if room_data == null else room_data.display_name


## One line of room text, from the content file.
func room_text(index: int) -> String:
	var room_data := room_file(index)
	return "" if room_data == null else room_data.text


## One line of room text, or "" in a corridor or in rock.
func describe(cell: Vector2i) -> String:
	var index := room_at(cell)
	return "" if index < 0 else room_text(index)


## The room name at the cell. Corridors and rock get their own words.
func place_name(cell: Vector2i) -> String:
	var index := room_at(cell)
	if index >= 0:
		return room_name(index)
	return "Corridor" if is_open(cell) else "Rock"


static func _centre(room: Rect2i) -> Vector2i:
	return room.position + Vector2i(room.size.x / 2, room.size.y / 2)


## A level below the hand-made ones: DungeonGen rolls it from its seed, and each
## room takes its name, its text and its fight from its role.
func _build_deep(seed_: int) -> void:
	var base := DEEP_SEED if seed_ == 0 else seed_
	var size_: int = DEEP_SIZES[depth % DEEP_SIZES.size()]
	var plan := DungeonGen.make(base + depth * 977, size_)
	generated = true
	seed = int(plan["seed"])
	width = size_
	height = size_
	rooms.clear()
	stairs_down.clear()
	stairs_up.clear()
	props.clear()
	_files.clear()
	var cells: PackedByteArray = plan["cells"]
	_cells = PackedByteArray()
	_cells.resize(cells.size())
	for index in cells.size():
		_cells[index] = _cell_of(int(cells[index]))
	var planned: Array = plan["rooms"]
	for index in planned.size():
		var room: Dictionary = planned[index]
		rooms.append(room["rect"])
		var data := _deep_room(room)
		# The vault grows with depth: a deeper level holds the deeper court, with a
		# tougher master and more servants the deeper the party goes.
		if int(room["role"]) == DungeonGen.Role.BOSS:
			data.encounter = DungeonHistory.boss_fight_data(depth)
		_files[index] = data
	start = plan["stairs_up"]
	stairs_up.append(plan["stairs_up"])
	stairs_down.append(plan["stairs_down"])
	_story.clear()
	for line in plan["story"]:
		_story.append(line)


## A generated room from the line its history has earned: who holds it, what they
## built there, and the fight that still stands in it.
func _deep_room(room: Dictionary) -> RoomData:
	var data := RoomData.new()
	data.display_name = String(room["name"])
	data.text = String(room["text"])
	data.holder = String(room["holder"])
	data.event = String(room["event_id"])
	var fight := String(room["fight"])
	if fight != "":
		data.encounter = load(fight) as EncounterData
	return data


## DungeonGen terrain code to the cell this level walks on.
static func _cell_of(terrain: int) -> int:
	match terrain:
		DungeonGen.Terrain.FLOOR:
			return Cell.FLOOR
		DungeonGen.Terrain.DOOR:
			return Cell.DOOR
		DungeonGen.Terrain.SECRET:
			return Cell.SECRET_DOOR
		DungeonGen.Terrain.STAIRS_UP:
			return Cell.STAIRS_UP
		DungeonGen.Terrain.STAIRS_DOWN:
			return Cell.STAIRS_DOWN
		_:
			return Cell.ROCK


## A straight corridor: across first, then up or down.
func _carve_link(from_room: Rect2i, to_room: Rect2i) -> void:
	var from := _centre(from_room)
	var to := _centre(to_room)
	for x in range(mini(from.x, to.x), maxi(from.x, to.x) + 1):
		_cells[from.y * width + x] = Cell.FLOOR
	for y in range(mini(from.y, to.y), maxi(from.y, to.y) + 1):
		_cells[y * width + to.x] = Cell.FLOOR
