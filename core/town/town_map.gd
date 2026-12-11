class_name TownMap
extends RefCounted
## The town of the adventure (PLAN.md, M4).
##
## A hand-laid grid of cobbled streets, one square, a harbour and fourteen
## buildings, ringed by the town wall. Building walls are solid; a building's door
## is a cobbled cell that belongs to it, so the party walks onto the door and meets
## the keeper. The data is plain, no node and no picture, and the same
## DungeonWalker walks the town as the dungeon: width, height, start, is_open,
## is_closed_door, open_door, blocks.
##
## The harbour is the open side of town. The rest of the edge is wall, and two
## gates stand in it: one to the Shadow Woods and one to the Mad Enchanter's
## mountains. The Mad Enchanter's Gate leads into the dungeon, so walking onto it
## leaves town. The Shadow Woods road is M5, so that gate only names its road.

## What a cell holds. One byte per cell.
##   WALL   a building or the town wall: the party cannot stand here
##   STREET cobbles: the party can stand here
##   DOOR   the doorstep of a building: walkable, and it names its building
##   WATER  the harbour: the party cannot stand here
##   GATE   a gate in the town wall: walkable, and it names the road beyond
enum Cell { WALL, STREET, DOOR, WATER, GATE }

## What a building offers. One of each in town.
enum Kind { SMITH, ARMOURY, GENERAL, ALCHEMIST, TEMPLE, TAVERN, INN, DOCKS, CITY_HALL, WIZARD, ENCHANTER, PAWN, MARKET, STABLE }

const WIDTH := 31
const HEIGHT := 23
## Where the party starts: the docks, on Harbour Walk beside the water and under
## the Long Quay. A new party comes ashore here.
const START := Vector2i(25, 19)
const SEED := 7

## Cobbled ground, in the order the names are looked up. The square comes first so
## the crossroads read as the square and not as one of its streets.
const STREETS := [
	[Rect2i(11, 9, 9, 5), "The Market Square"],
	[Rect2i(7, 4, 2, 6), "Temple Lane"],
	[Rect2i(7, 13, 2, 6), "Inn Lane"],
	[Rect2i(23, 4, 2, 6), "Forge Lane"],
	[Rect2i(23, 13, 2, 6), "Quay Lane"],
	[Rect2i(2, 2, 27, 2), "North Street"],
	[Rect2i(2, 10, 27, 3), "Cross Street"],
	[Rect2i(2, 19, 25, 2), "Harbour Walk"],
	[Rect2i(2, 1, 2, 20), "West Lane"],
	[Rect2i(27, 1, 2, 13), "East Lane"],
]
## The harbour. It eats the south-east corner, beside the quay.
const WATER := [Rect2i(27, 14, 4, 9)]

## The two gates in the town wall. `cell` is the cobbled cell under the arch.
const GATES := [
	{
		"cell": Vector2i(3, 1),
		"name": "The Shadow Woods Gate",
		"line": "The road runs north into the trees, where a party can make its own ground.",
	},
	{
		"cell": Vector2i(28, 12),
		"name": "The Mad Enchanter's Gate",
		"line": "The road climbs east into the mountains, toward the dungeon.",
		"dungeon": true,
	},
]

## Every building, in reading order. `rect` is the walls, `door` is the cobbled
## cell in front of them. Two lots in the south-east block stay empty.
const HOUSES := [
	{
		"name": "The Lantern Temple",
		"kind": Kind.TEMPLE,
		"rect": Rect2i(4, 4, 3, 3),
		"door": Vector2i(7, 5),
		"keeper": "Sister Maren",
		"line": "Sister Maren keeps the lantern lit. \"Rest here, and leave your wounds at the door.\"",
	},
	{
		"name": "The Copper Kettle",
		"kind": Kind.TAVERN,
		"rect": Rect2i(4, 7, 3, 3),
		"door": Vector2i(7, 8),
		"keeper": "Odo the fat",
		"line": "Odo wipes a cup. \"Ale, news, or both?\"",
	},
	{
		"name": "Vess's Reagents",
		"kind": Kind.ALCHEMIST,
		"rect": Rect2i(9, 4, 2, 3),
		"door": Vector2i(8, 5),
		"keeper": "Vess",
		"line": "Vess sniffs a jar. \"Potions, poisons, and things that smoke.\"",
	},
	{
		"name": "Harrow's Goods",
		"kind": Kind.GENERAL,
		"rect": Rect2i(9, 7, 2, 3),
		"door": Vector2i(8, 8),
		"keeper": "Harrow",
		"line": "Harrow's shelves run from floor to beam. \"If you need it, it is here.\"",
	},
	{
		"name": "Harl's Forge",
		"kind": Kind.SMITH,
		"rect": Rect2i(20, 4, 3, 3),
		"door": Vector2i(23, 5),
		"keeper": "Harl",
		"line": "The anvil rings before the door is half open.",
	},
	{
		"name": "The Iron Ward",
		"kind": Kind.ARMOURY,
		"rect": Rect2i(20, 7, 3, 3),
		"door": Vector2i(23, 8),
		"keeper": "Bela Ironhand",
		"line": "Bela taps a breastplate. \"Steel that fits, or steel that lasts. You want both.\"",
	},
	{
		"name": "The Tower of Nine Stairs",
		"kind": Kind.WIZARD,
		"rect": Rect2i(25, 4, 2, 3),
		"door": Vector2i(24, 5),
		"keeper": "Master Yun",
		"line": "Dust drifts down nine floors. \"Scrolls are upstairs. Mind the stairs.\"",
	},
	{
		"name": "The Gleaming Rune",
		"kind": Kind.ENCHANTER,
		"rect": Rect2i(25, 7, 2, 3),
		"door": Vector2i(24, 8),
		"keeper": "Lira Quill",
		"line": "Runes turn on the wall as the door shuts. \"Magic has a price. It is written.\"",
	},
	{
		"name": "The Sleepy Griffin",
		"kind": Kind.INN,
		"rect": Rect2i(4, 13, 3, 3),
		"door": Vector2i(7, 14),
		"keeper": "Nella",
		"line": "Nella hands over a key. \"A bed, a bath, and a lock that works.\"",
	},
	{
		"name": "The Open Market",
		"kind": Kind.MARKET,
		"rect": Rect2i(4, 16, 3, 3),
		"door": Vector2i(7, 17),
		"keeper": "the stall keepers",
		"line": "Stalls crowd the lane. \"Buy, sell, or just look.\"",
	},
	{
		"name": "The City Hall",
		"kind": Kind.CITY_HALL,
		"rect": Rect2i(9, 13, 2, 3),
		"door": Vector2i(8, 14),
		"keeper": "Clerk Amber",
		"line": "Clerk Amber opens a ledger. \"Jobs, taxes, and the enchanter's bounty.\"",
	},
	{
		"name": "The Second Hand",
		"kind": Kind.PAWN,
		"rect": Rect2i(9, 16, 2, 3),
		"door": Vector2i(8, 17),
		"keeper": "Grim",
		"line": "Grim weighs a ring. \"I buy what you loot. Half price, no lies.\"",
	},
	{
		"name": "The Grey Mule",
		"kind": Kind.STABLE,
		"rect": Rect2i(20, 13, 3, 3),
		"door": Vector2i(23, 14),
		"keeper": "Tomas",
		"line": "Tomas leads out a mule. \"Fast horses, slow carts.\"",
	},
	{
		"name": "The Long Quay",
		"kind": Kind.DOCKS,
		"rect": Rect2i(25, 16, 2, 3),
		"door": Vector2i(24, 17),
		"keeper": "Captain Sela",
		"line": "Captain Sela looks at the water. \"Boats go where the roads do not.\"",
	},
]

var width := WIDTH
var height := HEIGHT
var start := START
var seed_value := SEED
## One dictionary per building, with its id, name, kind, door, rect and keeper.
var buildings: Array = []

var _cells := PackedByteArray()


func _init() -> void:
	_cells.resize(WIDTH * HEIGHT)
	_cells.fill(Cell.WALL)
	for street in STREETS:
		_fill(street[0] as Rect2i, Cell.STREET)
	for bay: Rect2i in WATER:
		_fill(bay, Cell.WATER)
	for gate in GATES:
		var gate_cell: Vector2i = gate["cell"]
		_cells[gate_cell.y * WIDTH + gate_cell.x] = Cell.GATE
	buildings.clear()
	for index in HOUSES.size():
		var house: Dictionary = HOUSES[index]
		var door := house["door"] as Vector2i
		buildings.append({
			"id": index,
			"name": house["name"],
			"kind": house["kind"],
			"rect": house["rect"],
			"door": door,
			"keeper": house["keeper"],
			"line": house["line"],
		})
		_cells[door.y * WIDTH + door.x] = Cell.DOOR


## What the cell holds. A cell past the edge is a wall.
func kind(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return Cell.WALL
	return int(_cells[cell.y * width + cell.x])


## True for cobbles, doorsteps and gates: a cell the party can stand in.
func is_open(cell: Vector2i) -> bool:
	var k := kind(cell)
	return k == Cell.STREET or k == Cell.DOOR or k == Cell.GATE


## True when the party cannot enter: a wall or the harbour.
func blocks(cell: Vector2i) -> bool:
	var k := kind(cell)
	return k == Cell.WALL or k == Cell.WATER


## Town doors stand open, so the walker never stops at one. The call stays so the
## same walker drives the town and the dungeon.
func is_closed_door(_cell: Vector2i) -> bool:
	return false


func open_door(_cell: Vector2i) -> void:
	return


## The building index when the cell is a doorstep, else -1.
func door_at(cell: Vector2i) -> int:
	for i in buildings.size():
		if (buildings[i]["door"] as Vector2i) == cell:
			return i
	return -1


## The building whose walls hold the cell, else -1.
func building_at(cell: Vector2i) -> int:
	for i in buildings.size():
		if (buildings[i]["rect"] as Rect2i).has_point(cell):
			return i
	return -1


func building(index: int) -> Dictionary:
	return buildings[index]


func building_count() -> int:
	return buildings.size()


## The gate index when the cell is under a gate arch, else -1.
func gate_at(cell: Vector2i) -> int:
	for i in GATES.size():
		if (GATES[i]["cell"] as Vector2i) == cell:
			return i
	return -1


## One gate: its cell, its name and the line it says.
func gate(index: int) -> Dictionary:
	return GATES[index]


## True when the gate leads into the dungeon, so walking onto it leaves town.
func gate_leads_to_dungeon(index: int) -> bool:
	return index >= 0 and bool(GATES[index].get("dungeon", false))


## The cell of the gate that leads into the dungeon, or (-1, -1) when there is
## none. The party comes back from the dungeon here.
static func dungeon_gate_cell() -> Vector2i:
	for gate in GATES:
		if bool(gate.get("dungeon", false)):
			return gate["cell"]
	return Vector2i(-1, -1)


func gate_count() -> int:
	return GATES.size()


## The name of a street, the square, the harbour or a gate. Empty for a doorstep
## and for the inside of a building.
func street_name(cell: Vector2i) -> String:
	var k := kind(cell)
	if k == Cell.DOOR:
		return ""
	if k == Cell.GATE:
		var index := gate_at(cell)
		return "" if index < 0 else String(GATES[index]["name"])
	if k == Cell.WATER:
		return "The Harbour"
	if k == Cell.WALL:
		return ""
	for street in STREETS:
		if (street[0] as Rect2i).has_point(cell):
			return String(street[1])
	return ""


## The name the party reads where it stands: the building on its doorstep, else the
## street or the square.
func place_name(cell: Vector2i) -> String:
	var door := door_at(cell)
	if door >= 0:
		return String(buildings[door]["name"])
	return street_name(cell)


func _fill(rect: Rect2i, mark: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if x < 0 or y < 0 or x >= WIDTH or y >= HEIGHT:
				continue
			_cells[y * WIDTH + x] = mark
