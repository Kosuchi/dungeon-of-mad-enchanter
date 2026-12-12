extends SceneTree
## Headless test of the test dungeon and the walker (PLAN.md, M2).
##
## Run from the project folder:
##   godot --headless --script res://tools/dungeon_check.gd
##
## Exit code 0 = pass, 1 = at least one wrong result.

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var level := DungeonLevel.new()
	_int(level.room_count(), 10, "the test dungeon has ten rooms")
	_expect(level.is_open(level.start), "the start cell is open")

	for room in DungeonLevel.ROOMS:
		var centre: Vector2i = DungeonLevel._centre(room)
		_expect(level.is_open(centre), "room centre %d,%d is open" % [centre.x, centre.y])

	_expect(not level.is_open(Vector2i(0, 0)), "the border is rock")
	_expect(not level.is_open(Vector2i(level.width, 5)), "past the east edge is rock")
	_expect(not level.is_open(Vector2i(5, level.height)), "past the south edge is rock")

	var walker := DungeonWalker.new(level, level.start)
	_expect(walker.ahead() == level.start + Vector2i(0, -1), "north is up the grid")

	# The start cell is the middle row of a three-deep room, so one step north fits.
	_expect(walker.step_forward() == DungeonWalker.Step.MOVED, "one step north is open")
	var stopped_at := walker.cell
	_expect(walker.step_forward() == DungeonWalker.Step.BLOCKED, "rock above the room stops the party")
	_expect(walker.cell == stopped_at, "a blocked step does not move the party")

	walker.turn_right()
	_expect(walker.facing == DungeonWalker.Facing.EAST, "a right turn from north is east")
	walker.turn_left()
	_expect(walker.facing == DungeonWalker.Facing.NORTH, "a left turn undoes a right turn")
	walker.turn_left()
	_expect(walker.facing == DungeonWalker.Facing.WEST, "a left turn from north is west")
	walker.turn_left()
	walker.turn_left()
	walker.turn_left()
	_expect(walker.facing == DungeonWalker.Facing.NORTH, "four left turns are north again")

	# Walk east from the start: room 1, a door, room 2, a door, room 3.
	var runner := DungeonWalker.new(level, level.start)
	runner.turn_right()
	var steps := 0
	var doors := 0
	while steps < 60:
		var result := runner.step_forward()
		if result == DungeonWalker.Step.BLOCKED:
			break
		if result == DungeonWalker.Step.OPENED:
			doors += 1
		else:
			steps += 1
	_expect(runner.cell == Vector2i(20, 2), "the east corridor runs to the last cell of room 3")
	_int(steps, 16, "the walk east takes 16 steps")
	_int(doors, 1, "one door stands on the way east")

	# Every room of every level comes from a content file (M4).
	_rooms_have_files(level, "level 1")
	_reachable(level, "level 1")
	_expect(level.room_name(1) == "Guard Room", "room 2 is named by its file")
	_expect(level.room_name(9) == "Stair Down", "room 10 is named by its file")

	# Room names, so the view can tell the player where the party stands.
	_int(level.room_at(level.start), 0, "the start cell is in room 1")
	_expect(level.place_name(level.start) == "Entry Hall", "room 1 is the Entry Hall")
	_expect(level.place_name(Vector2i(7, 2)) == "Corridor", "a passage cell has no room name")
	_expect(level.place_name(Vector2i(0, 0)) == "Rock", "a rock cell is not a place")

	# The automap fills in by cell and draws each cell from cell_rect.
	var map := Automap.new()
	_expect(not map.is_seen(level.start), "the automap starts empty")
	map.reveal(level.start)
	map.reveal(level.start)
	_int(map.seen_count(), 1, "a cell is shown once")
	map.reveal(Vector2i(7, 2))
	_int(map.seen_count(), 2, "a second cell is added")
	_expect(map.cell_rect(Vector2i(3, 2)) == Rect2(24, 16, 8, 8), "cell 3,2 lands at 24,16")
	map.show_party(level.start, DungeonWalker.Facing.EAST)
	# A stair cell carries a bold mark, and the mark knows which way it goes.
	map.set_stairs(level.stairs_up, level.stairs_down)
	var up_cell: Vector2i = level.stairs_cell(false)
	var down_cell: Vector2i = level.stairs_cell(true)
	_expect(map.is_stair(up_cell), "the stairs up carry a mark on the map")
	_expect(map.is_stair(down_cell), "the stairs down carry a mark on the map")
	_expect(not map.stairs_down(up_cell), "the mark of the stairs up goes up")
	_expect(map.stairs_down(down_cell), "the mark of the stairs down goes down")
	_expect(not map.is_stair(Vector2i(0, 0)), "a rock cell carries no stair mark")
	map.free()

	# The map follows the party over a deep level, so the party never walks off it.
	var follow := Automap.new()
	follow.size = Vector2(176, 136)
	follow.set_level(Vector2i(30, 30))
	follow.show_party(Vector2i(29, 29), DungeonWalker.Facing.EAST)
	var far := follow.cell_rect(Vector2i(29, 29))
	_expect(
		far.position.x >= 0.0 and far.position.y >= 0.0 and far.end.x <= 176.0 and far.end.y <= 136.0,
		"the map follows the party to the far corner of a 30 x 30 level",
	)
	_expect(far.size.x == Automap.CELL_PIXELS, "a deep cell keeps the full cell size")
	follow.set_level(Vector2i(10, 10))
	follow.show_party(Vector2i(0, 0), DungeonWalker.Facing.EAST)
	_expect(
		follow.cell_rect(Vector2i(0, 0)) == Rect2(48, 28, 8, 8),
		"a small level sits in the middle of the panel",
	)
	follow.free()

	# A closed door blocks the party until it is opened.
	var door_level := DungeonLevel.new()
	var door_cell := Vector2i(7, 2)
	_expect(door_level.is_closed_door(door_cell), "a door stands between the Entry Hall and the Guard Room")
	_expect(door_level.blocks(door_cell), "a closed door blocks the party")
	var opener := DungeonWalker.new(door_level, Vector2i(6, 2))
	opener.turn_right()
	_expect(opener.step_forward() == DungeonWalker.Step.OPENED, "walking into the door opens it")
	_expect(opener.cell == Vector2i(6, 2), "opening a door does not move the party")
	_expect(not door_level.blocks(door_cell), "an open door lets the party through")
	_expect(opener.step_forward() == DungeonWalker.Step.MOVED, "the next press walks through")
	_expect(opener.cell == door_cell, "the party stands in the doorway")
	_expect(not door_level.open_door(door_cell), "an open door cannot be opened again")

	# The stairs down, and the second level they lead to.
	var stair_cell := Vector2i(4, 14)
	_expect(level.is_stairs(stair_cell), "the last room of level 1 holds the stairs down")
	_expect(not level.blocks(stair_cell), "the party can stand on the stairs")
	_int(DungeonLevel.MAX_DEPTH, 1, "the test dungeon has two levels")
	var lower := DungeonLevel.new(1)
	_int(lower.depth, 1, "the second level knows its depth")
	_int(lower.room_count(), 4, "the second level has four rooms")
	_expect(lower.is_open(lower.start), "the second level starts on open floor")
	_expect(lower.place_name(lower.start) == "Cellar Landing", "the second level starts in the Cellar Landing")
	_rooms_have_files(lower, "level 2")
	_reachable(lower, "level 2")
	_expect(lower.room_name(1) == "Barrel Room", "level 2 room 2 is named by its file")
	_expect(lower.room_name(3) == "Hidden Store", "level 2 room 4 is named by its file")
	_expect(lower.is_closed_door(Vector2i(7, 3)), "the second level has a door too")
	_expect(not lower.is_stairs_down(lower.start), "the second level starts without stairs down")
	_expect(lower.is_stairs_down(Vector2i(11, 9)), "the Hidden Store holds the stairs to the deep")
	_expect(lower.is_stairs_up(lower.start), "the second level has stairs up")
	_expect(level.stairs_cell(true) == stair_cell, "level 1 points to its stairs down")
	_expect(lower.stairs_cell(false) == lower.start, "level 2 points to its stairs up")
	_expect(level.stairs_cell(false) == Vector2i(1, 1), "level 1 has the entry stairs up")
	_expect(level.is_stairs_up(Vector2i(1, 1)), "the entry stairs are in the Entry Hall")
	_expect(level.start != level.stairs_cell(false), "the party does not start on the way out")

	# Below the two hand-made levels every step down is a generated level.
	var deep := DungeonLevel.new(2)
	_expect(deep.is_generated(), "depth 3 is a generated level")
	_expect(not level.is_generated(), "the hand-made level is not generated")
	_expect(deep.is_stairs_up(deep.start), "a deep level starts on its stairs up")
	_expect(deep.room_count() >= DungeonGen.MIN_ROOMS, "a deep level has rooms")
	_expect(deep.room_name(0) != "" and deep.room_text(0) != "", "a deep room has a name and a text")
	_expect(DungeonLevel.new(3).is_generated(), "one level deeper is generated too")
	_reachable(deep, "the deep level")

	print("")
	if _failures == 0:
		print("DUNGEON CHECK PASSED")
		quit(0)
	else:
		print("DUNGEON CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Every room centre can be walked to from the start. A closed door counts as a way
## through, because a door opens when the party walks into it.
func _reachable(level: DungeonLevel, label: String) -> void:
	var seen := {level.start: true}
	var queue: Array[Vector2i] = [level.start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if seen.has(next):
				continue
			if not level.is_open(next) and not level.is_closed_door(next) and not level.is_secret_door(next):
				continue
			seen[next] = true
			queue.append(next)
	var lost: Array[String] = []
	for i in level.room_count():
		if not seen.has(DungeonLevel._centre(level.rooms[i])):
			lost.append(level.room_name(i))
	_expect(lost.is_empty(), "%s: every room can be walked to (%s)" % [label, ", ".join(lost)])


## Every room of a level has a content file with a name and a text, and the grid
## names each room at its centre the same way.
func _rooms_have_files(level: DungeonLevel, label: String) -> void:
	_int(
		DungeonLevel.ROOM_FILES[level.depth].size(),
		level.room_count(),
		"%s has a file for every room" % label,
	)
	var missing: Array[String] = []
	var bare: Array[String] = []
	var wrong: Array[String] = []
	for i in level.room_count():
		if not level.has_room_file(i):
			missing.append(str(i))
			continue
		if level.room_name(i) == "" or level.room_text(i) == "":
			bare.append(str(i))
		var centre: Vector2i = DungeonLevel._centre(level.rooms[i])
		if level.place_name(centre) != level.room_name(i):
			wrong.append(level.room_name(i))
	_expect(missing.is_empty(), "%s: no room is missing its file (%s)" % [label, ", ".join(missing)])
	_expect(bare.is_empty(), "%s: every room file has a name and a text (%s)" % [label, ", ".join(bare)])
	_expect(wrong.is_empty(), "%s: every room is named at its centre (%s)" % [label, ", ".join(wrong)])


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
