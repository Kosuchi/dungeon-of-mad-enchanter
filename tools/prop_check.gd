extends SceneTree
## Headless test of the well in the test dungeon (PLAN.md, M2).
##
## Run from the project folder:
##   godot --headless --script res://tools/prop_check.gd
##
## It checks the level data, that the well stops the party, and that the real view
## writes the well text to the message log when the player looks at it.
##
## Exit code 0 = pass, 1 = at least one wrong result.

const ViewScene := preload("res://scenes/exploration/explore_view.tscn")

var _failures := 0
var _started := false


## False keeps the tree running: the deferred talk line lands after the frame.
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var level := DungeonLevel.new()
	var well := Vector2i(9, 5)

	_expect(level.has_prop(well), "the Great Hall holds a well")
	_expect(level.prop_at(well).get("name", "") == "well", "the object is a well")
	_expect(level.prop_at(well).get("look", "") != "", "the well has a look text")
	_expect(level.blocks(well), "the well blocks the party")
	_expect(not level.is_open(Vector2i(9, 4)), "the cell north of the well is a wall")
	_expect(not level.blocks(Vector2i(9, 6)), "the floor beside the well is clear")
	_expect(level.prop_at(Vector2i(9, 6)).is_empty(), "an empty cell has no object")

	var walker := DungeonWalker.new(level, Vector2i(9, 6))
	walker.facing = DungeonWalker.Facing.NORTH
	_expect(walker.step_forward() == DungeonWalker.Step.BLOCKED, "the party cannot walk into the well")
	_expect(walker.cell == Vector2i(9, 6), "the party stays where it stands")

	# The real view: stand beside the well, look north, read what it says.
	var view := ViewScene.instantiate()
	var said: Array[String] = []
	view.message.connect(func(text: String, _kind: int) -> void: said.append(text))
	root.add_child(view)
	await process_frame
	view._walker.cell = Vector2i(9, 6)
	view._walker.facing = DungeonWalker.Facing.NORTH
	view._apply()
	said.clear()

	_expect(
		view.get_node("%Status").text.contains("A well"),
		"the status line names the well ahead",
	)
	_key(view, KEY_L)
	_expect(said.size() == 1, "looking at the well says one thing")
	_expect(
		said.size() > 0 and said[0] == level.prop_at(well)["look"],
		"the line is the well text",
	)

	# Looking at plain floor says so, and does not repeat the well text.
	said.clear()
	view._walker.facing = DungeonWalker.Facing.SOUTH
	view._apply()
	said.clear()
	_key(view, KEY_L)
	_expect(said.size() == 1 and said[0] == "Nothing here worth a closer look.", "an empty cell says so")

	print("")
	if _failures == 0:
		print("PROP CHECK PASSED")
		quit(0)
	else:
		print("PROP CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
