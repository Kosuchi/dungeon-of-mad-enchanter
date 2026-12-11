class_name ShadowWoods
extends TownMap
## The small outdoor ground beyond the Shadow Woods Gate (PLAN.md, M5).
##
## It is a TownMap, so the same DungeonWalker and the same town view walk it: a
## path from the gate, a clearing, a pond and a ring of trees. There are no
## buildings and no gates here. The party arrives on the path and walks back onto
## the return cell to go home.

const WOODS_WIDTH := 15
const WOODS_HEIGHT := 11
## Where the party stands when it walks in from the gate.
const WOODS_START := Vector2i(7, 8)
## The cell that leads back to town, one step south of the start.
const RETURN_CELL := Vector2i(7, 9)
## The open ground in the middle of the trees.
const CLEARING := Rect2i(4, 2, 7, 5)
## The pond in the east of the clearing.
const POND := Rect2i(10, 3, 3, 2)
## The path from the gate up to the clearing.
const PATH_X := 7
const PATH_FROM := 2
const PATH_TO := 9


func _init() -> void:
	width = WOODS_WIDTH
	height = WOODS_HEIGHT
	start = WOODS_START
	# The town's buildings and gates do not stand here.
	buildings.clear()
	_cells.resize(width * height)
	_cells.fill(Cell.WALL)
	for y in range(PATH_FROM, PATH_TO + 1):
		_cells[y * width + PATH_X] = Cell.STREET
	for y in range(CLEARING.position.y, CLEARING.end.y):
		for x in range(CLEARING.position.x, CLEARING.end.x):
			_cells[y * width + x] = Cell.STREET
	for y in range(POND.position.y, POND.end.y):
		for x in range(POND.position.x, POND.end.x):
			_cells[y * width + x] = Cell.WATER


## The cells a building stands on: the party walks round them.
var _blocked := {}


## A building stands on this cell, so the party walks round it.
func block(cell: Vector2i) -> void:
	if not is_open(cell):
		return
	_blocked[cell] = true
	_cells[cell.y * width + cell.x] = Cell.WALL


## True when a building stands on the cell.
func is_blocked(cell: Vector2i) -> bool:
	return _blocked.has(cell)


## The places of the woods, for the side panel.
static func places() -> Array[String]:
	return ["The Shadow Woods Path", "The Clearing", "The Pond", "The way back to town"]


## The woods have no gates: the way back is the return cell.
func gate_at(_cell: Vector2i) -> int:
	return -1


func gate_count() -> int:
	return 0


func gate(_index: int) -> Dictionary:
	return {}


func gate_leads_to_dungeon(_index: int) -> bool:
	return false


## The name of the ground the party stands on: the pond, the clearing or the path.
func street_name(cell: Vector2i) -> String:
	var k := kind(cell)
	if k == Cell.WATER:
		return "The Pond"
	if k == Cell.WALL:
		return ""
	if CLEARING.has_point(cell):
		return "The Clearing"
	if k == Cell.STREET:
		return "The Shadow Woods Path"
	return ""
