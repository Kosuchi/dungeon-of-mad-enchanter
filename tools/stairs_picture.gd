extends SceneTree
## Takes two pictures of the stairs between level 1 and level 2.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/stairs_picture.gd
##
## The pictures go to screenshots/stairs_down.png (level 1, the stair to level 2)
## and screenshots/stairs_up.png (level 2, the stair back to level 1).
## Exit code 0 = both stairs found and pictured, 1 = a stair was not found.

const MAIN := preload("res://scenes/main.tscn")

## The facing that looks at the stair from a cell, with the step that walks back
## from the stair to that cell.
const BACK := {
	DungeonWalker.Facing.NORTH: Vector2i(0, 1),
	DungeonWalker.Facing.EAST: Vector2i(-1, 0),
	DungeonWalker.Facing.SOUTH: Vector2i(0, -1),
	DungeonWalker.Facing.WEST: Vector2i(1, 0),
}

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var explore: Node = main.get_node("%ExploreView")
	main.set_mode(main.Mode.EXPLORE)
	for _frame in 10:  # the window can settle a size of its own first
		await process_frame

	await _picture(explore, main, 0, true, "res://screenshots/stairs_down.png")
	await _picture(explore, main, 1, false, "res://screenshots/stairs_up.png")

	print("")
	if _failures == 0:
		print("STAIRS PICTURE PASSED")
		quit(0)
	else:
		print("STAIRS PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


## Puts the party in front of the stair of a level, facing it, and saves the frame.
func _picture(explore: Node, main: Node, depth: int, down: bool, path: String) -> void:
	explore._enter(depth, false)
	await process_frame
	var stair: Vector2i = explore._level.stairs_cell(down)
	_expect(stair != Vector2i(-1, -1), "level %d holds its stair %s" % [depth + 1, "down" if down else "up"])
	if stair == Vector2i(-1, -1):
		return
	var spot := _stand(explore._level, stair)
	_expect(spot.x >= 0, "level %d has a cell beside its stair" % [depth + 1])
	if spot.x < 0:
		return
	# A room with a fight covers the view, so the stair room counts as won.
	var room: int = explore._level.room_at(stair)
	if room >= 0:
		explore._cleared["%d:%d" % [depth + 1, room]] = true
	explore._enter(depth, false, spot)
	await process_frame
	explore._walker.facing = _facing_to(spot, stair)
	explore._apply("")
	# Walk the party's eyes over the stair, so the map shows its bold mark.
	explore._reveal_around(stair)
	await process_frame
	_expect(not main._fighting, "level %d stair room is quiet" % [depth + 1])
	print(
		"level %d stair %s at %s, party at %s facing %s"
		% [depth + 1, "down" if down else "up", str(stair), str(spot), str(explore._walker.facing)]
	)
	await _shot(path)


## The cell the party stands on to look at the stair: two cells away when the room
## allows it, so the whole flight is in the picture, else one cell.
func _stand(level: DungeonLevel, stair: Vector2i) -> Vector2i:
	var near := Vector2i(-1, -1)
	for facing in BACK:
		var back: Vector2i = BACK[facing]
		if level.is_open(stair + back * 2):
			return stair + back * 2
		if near.x < 0 and level.is_open(stair + back):
			near = stair + back
	return near


## The facing that looks from `spot` at `goal`.
func _facing_to(spot: Vector2i, goal: Vector2i) -> int:
	var step := goal - spot
	var way := Vector2i(signi(step.x), signi(step.y))
	for facing in BACK:
		if BACK[facing] * -1 == way:
			return facing
	return DungeonWalker.Facing.NORTH


## Saves the frame as a PNG in the project's screenshots folder.
func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture for %s" % path)
		return
	var err := image.save_png(ProjectSettings.globalize_path(path))
	_expect(err == OK, "the picture %s is saved" % path.get_file())


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
