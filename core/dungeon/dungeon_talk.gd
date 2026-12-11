class_name DungeonTalk
extends RefCounted
## The lines the Dungeon mode writes to the message log (PLAN.md, M2).
##
## Plain data in, lines out, no nodes, so the test drives it headless. A room is
## announced when the party walks in from somewhere else, a closed door when it is
## first seen, and the stairs when the party first stands on them.

const DIRECTIONS := {
	DungeonWalker.Facing.NORTH: "north",
	DungeonWalker.Facing.EAST: "east",
	DungeonWalker.Facing.SOUTH: "south",
	DungeonWalker.Facing.WEST: "west",
}

## The room the party is in. -1 in a corridor.
var _room := -1
## Doors and stairs already announced: a cell, or "stairs".
var _told := {}
## Chronicle lines already read out, by their text. A deep level tells its story
## in pieces, so each line waits in its own room.
var _told_story := {}
## The last chronicle piece read out, so the screen can keep it in view after the
## message log has scrolled on. Empty until a deep level says one.
var _lore := ""


## Forgets everything, so a new level starts fresh.
func reset() -> void:
	_room = -1
	_told.clear()
	_told_story.clear()
	_lore = ""


## The last chronicle piece read out, or "" when the level has none so far.
func lore() -> String:
	return _lore


## What to say now that the party is in `cell`. Usually nothing. A deep level
## tells its chronicle in pieces: the founding at the gate, a people's year at its
## shrine, the seal at the vault. Each piece is said once, in its own room.
func lines(level: DungeonLevel, cell: Vector2i) -> Array[String]:
	var said: Array[String] = []
	var room := level.room_at(cell)
	if room >= 0 and room != _room:
		said.append("%s. %s" % [level.room_name(room), level.room_text(room)])
		for line in level.chronicle_at(room):
			if _told_story.has(line):
				continue
			_told_story[line] = true
			_lore = line
			said.append(line)
	_room = room

	for facing in DIRECTIONS:
		var next: Vector2i = cell + DungeonWalker.STEP[facing]
		if not level.is_closed_door(next) or _told.has(next):
			continue
		_told[next] = true
		said.append("A closed door to the %s." % DIRECTIONS[facing])

	if level.is_stairs_down(cell) and not _told.has("down"):
		_told["down"] = true
		said.append("Stairs lead down into the dark.")
	if level.is_stairs_up(cell) and not _told.has("up"):
		_told["up"] = true
		said.append("Stairs lead up into the dark.")
	return said
