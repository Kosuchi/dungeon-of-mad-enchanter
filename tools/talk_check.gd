extends SceneTree
## Headless test of the Dungeon narration (PLAN.md, M2).
##
## Run from the project folder:
##   godot --headless --script res://tools/talk_check.gd
##
## It walks a party through the level with DungeonTalk and reads the lines, then
## boots the real main scene and reads the message log.
##
## Exit code 0 = pass, 1 = at least one wrong result.

var _failures := 0
var _started := false


## False keeps the tree running: the last check waits for a frame, then quits.
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var level := DungeonLevel.new()
	var talk := DungeonTalk.new()

	var first := talk.lines(level, level.start)
	_int(first.size(), 1, "the Entry Hall is announced")
	_expect(first.size() > 0 and first[0].begins_with("Entry Hall. "), "the line names the room")
	_expect(
		first.size() > 0 and first[0].contains("Cracked flagstones"),
		"the line gives the room text",
	)
	_int(talk.lines(level, level.start).size(), 0, "standing still says nothing more")

	# A corridor has no room text and no door beside it.
	_int(talk.lines(level, Vector2i(4, 4)).size(), 0, "a corridor is quiet")

	var guard := talk.lines(level, Vector2i(11, 2))
	_int(guard.size(), 1, "the next room is announced once")
	_expect(guard.size() > 0 and guard[0].begins_with("Guard Room. "), "the Guard Room is named")

	# Stand in the Entry Hall beside the closed door: it is announced once, and the
	# room is not announced again because the party never left it.
	var door_talk := DungeonTalk.new()
	door_talk.lines(level, level.start)
	var door := door_talk.lines(level, Vector2i(6, 2))
	_int(door.size(), 1, "a closed door is announced")
	_expect(door.size() > 0 and door[0] == "A closed door to the east.", "the door line names the side")
	_int(door_talk.lines(level, Vector2i(6, 2)).size(), 0, "the same door is not announced twice")

	# The stairs in the last room: the room text and the stairs.
	var stair := talk.lines(level, Vector2i(4, 14))
	_int(stair.size(), 2, "the stair room says two things")
	_expect(stair.size() > 1 and stair[0].begins_with("Stair Down. "), "the stair room is named")
	_expect(stair.size() > 1 and stair[1] == "Stairs lead down into the dark.", "the stairs are named")
	_int(talk.lines(level, Vector2i(4, 14)).size(), 0, "the stairs are announced once")
	_expect(level.describe(Vector2i(4, 4)) == "", "a corridor has no room text")

	# A new level starts the talk again.
	talk.reset()
	var lower := DungeonLevel.new(1)
	var start_lower := talk.lines(lower, lower.start)
	_expect(
		start_lower.size() > 0 and start_lower[0].begins_with("Cellar Landing. "),
		"the second level announces its first room",
	)
	_expect(
		start_lower.size() > 1 and start_lower[1] == "Stairs lead up into the dark.",
		"the second level announces the stairs up",
	)

	# The real scene writes the first room into the message log.
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	# The view speaks on the frame after it is ready, so the greeting comes first.
	await process_frame
	await process_frame
	var log_lines: Array[String] = main.get_node("%MessageLog").get_lines()
	var found := false
	for line in log_lines:
		if line.begins_with("Entry Hall. "):
			found = true
	_expect(found, "the message log holds the Entry Hall line")

	print("")
	if _failures == 0:
		print("TALK CHECK PASSED")
		quit(0)
	else:
		print("TALK CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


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
