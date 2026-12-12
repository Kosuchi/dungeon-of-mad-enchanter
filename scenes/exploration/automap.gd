class_name Automap
extends Control
## The explored part of the level, drawn as a grid of small squares (PLAN.md, M2).
##
## Gold Box style: a cell shows once the party has been in it, and the party's own
## cell carries a bright marker with a tick towards the way it faces. The map
## follows the party, so a big level keeps its full cell size and the party never
## walks off the panel. The panel draws, the party's view decides what to reveal.

const CELL_PIXELS := 8.0
const FLOOR_COLOR := Color("6b6350")
const PARTY_COLOR := Color("e8d27a")
const BACKGROUND_COLOR := Color("101216")
const FRAME_COLOR := Color("3a4350")
## A stair stands out in bold: the whole cell is filled with a bright colour. A stair
## down also carries a dark bar across its middle, the mouth of the hole its steps
## fall into.
const STAIR_UP_COLOR := Color("7ce87c")
const STAIR_DOWN_COLOR := Color("ff8a3d")

var _seen := {}
## The stair cells, by cell: true when the steps go down.
var _stairs := {}
var _party_cell := Vector2i.ZERO
var _party_step := Vector2i.ZERO
var _level_size := Vector2i.ZERO
var _origin := Vector2.ZERO


## Marks one cell as explored. A cell already known stays known.
func reveal(cell: Vector2i) -> void:
	if _seen.has(cell):
		return
	_seen[cell] = true
	queue_redraw()


## Forgets every cell. A new level starts with a clean map.
func clear() -> void:
	_seen.clear()
	_party_cell = Vector2i.ZERO
	_party_step = Vector2i.ZERO
	_look()
	queue_redraw()


func is_seen(cell: Vector2i) -> bool:
	return _seen.has(cell)


func seen_count() -> int:
	return _seen.size()


## Tells the map how big the level is, so it can follow the party over the whole
## of it.
func set_level(level_size: Vector2i) -> void:
	_level_size = level_size
	_look()
	queue_redraw()


## Moves the party marker. `facing` is a DungeonWalker.Facing value.
func show_party(cell: Vector2i, facing: int) -> void:
	_party_cell = cell
	_party_step = DungeonWalker.STEP[facing]
	_look()
	queue_redraw()


## Tells the map where the stairs are, so each stair cell can stand out in bold.
func set_stairs(up: Array, down: Array) -> void:
	_stairs.clear()
	for cell: Vector2i in up:
		_stairs[cell] = false
	for cell: Vector2i in down:
		_stairs[cell] = true
	queue_redraw()


## True when the map holds a stair mark for `cell`.
func is_stair(cell: Vector2i) -> bool:
	return _stairs.has(cell)


## True when the stair in `cell` goes down.
func stairs_down(cell: Vector2i) -> bool:
	return bool(_stairs.get(cell, false))


## Where a cell lands in the panel. Plain maths, so a headless test can read it.
func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(_origin + Vector2(cell) * CELL_PIXELS, Vector2(CELL_PIXELS, CELL_PIXELS))


## Puts the party in the middle of the panel, or as near to it as the level allows.
func _look() -> void:
	_origin = Vector2.ZERO
	if _level_size.x <= 0 or _level_size.y <= 0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var grid := Vector2(_level_size) * CELL_PIXELS
	_origin = Vector2(
		_follow(size.x * 0.5 - (_party_cell.x + 0.5) * CELL_PIXELS, size.x, grid.x),
		_follow(size.y * 0.5 - (_party_cell.y + 0.5) * CELL_PIXELS, size.y, grid.y),
	)


## One axis of the map: centred when the level fits the panel, near the party when
## it does not, and never off the edge of the level.
func _follow(want: float, panel: float, grid: float) -> float:
	if grid <= panel:
		return (panel - grid) * 0.5
	return clampf(want, panel - grid, 0.0)


func _draw() -> void:
	_look()
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)
	draw_rect(Rect2(Vector2.ZERO, size), FRAME_COLOR, false, 1.0)
	for cell in _seen:
		draw_rect(cell_rect(cell).grow(-0.5), FLOOR_COLOR)
	for cell in _stairs:
		if not _seen.has(cell):
			continue
		var spot := cell_rect(cell)
		var down: bool = _stairs[cell]
		draw_rect(spot.grow(-0.5), STAIR_DOWN_COLOR if down else STAIR_UP_COLOR)
		if down:
			# The dark mouth of the hole the steps fall into.
			var mouth := Rect2(
				spot.position + Vector2(1.5, spot.size.y * 0.5 - 1.0),
				Vector2(spot.size.x - 3.0, 2.0),
			)
			draw_rect(mouth, BACKGROUND_COLOR)
	var party := cell_rect(_party_cell)
	draw_rect(party.grow(-1.0), PARTY_COLOR)
	var tip := party.get_center() + Vector2(_party_step) * CELL_PIXELS * 0.5
	draw_rect(Rect2(tip - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), PARTY_COLOR)
