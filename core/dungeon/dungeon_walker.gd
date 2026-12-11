class_name DungeonWalker
extends RefCounted
## Where the party stands in a level and which way it looks (PLAN.md, M2).
##
## One cell per step, 90 degrees per turn, and rock never opens. No nodes, so the
## tests can walk the whole dungeon headless.

enum Facing { NORTH, EAST, SOUTH, WEST }

## What one press of the step key did.
enum Step { MOVED, OPENED, BLOCKED }

## Grid offset for each facing. North is up the grid, which is -y.
const STEP := {
	Facing.NORTH: Vector2i(0, -1),
	Facing.EAST: Vector2i(1, 0),
	Facing.SOUTH: Vector2i(0, 1),
	Facing.WEST: Vector2i(-1, 0),
}

## A DungeonLevel or a TownMap: anything with is_closed_door, open_door and blocks.
var level
var cell: Vector2i
var facing: Facing = Facing.NORTH


func _init(level_, start: Vector2i = Vector2i.ZERO) -> void:
	level = level_
	cell = start


## The cell the party looks into.
func ahead() -> Vector2i:
	return cell + STEP[facing]


## Moves one cell forward. A closed door opens instead of moving, rock stops the
## party where it stands.
func step_forward() -> Step:
	if level == null:
		return Step.BLOCKED
	var next := ahead()
	if level.is_closed_door(next):
		level.open_door(next)
		return Step.OPENED
	if level.blocks(next):
		return Step.BLOCKED
	cell = next
	return Step.MOVED


func turn_left() -> void:
	facing = (facing + 3) % 4


func turn_right() -> void:
	facing = (facing + 1) % 4
