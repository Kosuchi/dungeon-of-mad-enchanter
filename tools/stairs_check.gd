extends SceneTree
## Headless test that a stair turns to the right way for the party's view.
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/stairs_check.gd
##
## The party stands one cell from the stair and looks at it, for each of the four
## facings. A stair up must hold its high end away from the party, so the steps climb
## away. A stair down must hold its high end at the party's side, at or under the
## floor line, so the steps fall away into the hole of its cell.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The view saves the party, so this run gets its own file.
const SAVE := "user://stairs_check_party.json"

## The step from the stair to the cell the party stands on, by the facing it looks.
const BACK := {
	DungeonWalker.Facing.NORTH: Vector2i(0, 1),
	DungeonWalker.Facing.EAST: Vector2i(-1, 0),
	DungeonWalker.Facing.SOUTH: Vector2i(0, -1),
	DungeonWalker.Facing.WEST: Vector2i(1, 0),
}
## The facing from the stair towards the party cell: the way the flight points.
const LOOK := {
	Vector2i(0, 1): DungeonWalker.Facing.SOUTH,
	Vector2i(0, -1): DungeonWalker.Facing.NORTH,
	Vector2i(1, 0): DungeonWalker.Facing.EAST,
	Vector2i(-1, 0): DungeonWalker.Facing.WEST,
}
const NAMES := {
	DungeonWalker.Facing.NORTH: "north",
	DungeonWalker.Facing.EAST: "east",
	DungeonWalker.Facing.SOUTH: "south",
	DungeonWalker.Facing.WEST: "west",
}
## A high point this close to the floor line still counts as "at the floor".
const FLOOR_SLACK := 0.02

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear_save()
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var explore: Node = main.get_node("%ExploreView")
	explore.party_path = SAVE
	main.set_mode(main.Mode.EXPLORE)
	for _frame in 3:
		await process_frame

	for depth in 2:  # level 1 and level 2 are the hand-made levels
		for down in [false, true]:
			await _check_stair(explore, depth, down)

	# The party can stand on the stair cell, and the flight then keeps its turn.
	explore._enter(0, false)
	await process_frame
	var stair: Vector2i = explore._level.stairs_cell(true)
	if stair != Vector2i(-1, -1):
		var kept: float = (explore._stairs[stair] as Node3D).rotation.y
		explore._enter(0, false, stair)
		explore._apply("")
		await process_frame
		_expect(explore._walker.cell == stair, "the party can stand on the stair")
		var here: Node3D = explore._stairs.get(stair, null)
		_expect(here != null, "a flight stands on the stair cell")
		if here != null:
			_expect(is_equal_approx(here.rotation.y, kept), "a party on the stair keeps its turn")

	_clear_save()
	print("")
	if _failures == 0:
		print("STAIRS CHECK PASSED")
		quit(0)
	else:
		print("STAIRS CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Checks the stair of one level from every side the party can stand on.
func _check_stair(explore: Node, depth: int, down: bool) -> void:
	explore._enter(depth, false)
	await process_frame
	var stair: Vector2i = explore._level.stairs_cell(down)
	var label := "level %d stair %s" % [depth + 1, "down" if down else "up"]
	if stair == Vector2i(-1, -1):
		_fail("%s is missing" % label)
		return
	# A room with a fight covers the view, so the stair room counts as won.
	var room: int = explore._level.room_at(stair)
	if room >= 0:
		explore._cleared["%d:%d" % [depth + 1, room]] = true

	for facing in BACK:
		var spot: Vector2i = stair + BACK[facing]
		if not explore._level.is_open(spot):
			print("  skip  %s: no open cell to the %s" % [label, NAMES[facing]])
			continue
		# The party steps to the cell and looks at the stair. The level is not built
		# again, so the check stays quick.
		explore._walker.cell = spot
		explore._walker.facing = facing
		explore._apply("")
		await process_frame
		_read(explore, stair, down, facing, label)


## Reads the flight's turn and its high end, and compares them with the party's view.
func _read(explore: Node, stair: Vector2i, down: bool, facing: int, label: String) -> void:
	var pivot: Node3D = explore._stairs.get(stair, null)
	if pivot == null:
		_fail("%s: no flight on cell %s" % [label, str(stair)])
		return
	var where := "%s seen from the %s" % [label, NAMES[facing]]

	# The flight turns to the party: a stair down faces it, a stair up turns round.
	var yaw: Dictionary = explore.get_script().get_script_constant_map()["YAW"]
	var at: int = LOOK[BACK[facing]]
	var want := wrapf(float(yaw[at]) + (0.0 if down else PI), -PI, PI)
	var got := wrapf(pivot.rotation.y, -PI, PI)
	_expect(is_equal_approx(want, got), "%s: the flight turns to the party" % where)

	# The high end sits at the far side for a stair up, and at the party's side for a
	# stair down, where the steps then fall under the floor.
	var middle := Vector2(stair.x + 0.5, stair.y + 0.5)
	var party := Vector2(explore._walker.cell.x + 0.5, explore._walker.cell.y + 0.5)
	var top := _high_point(pivot)
	var toward_party := (Vector2(top.x, top.z) - middle).dot((party - middle).normalized())
	if down:
		_expect(toward_party >= -0.001, "%s: the top tread is at the party's side" % where)
		_expect(top.y <= FLOOR_SLACK, "%s: the flight sits under the floor line" % where)
	else:
		_expect(toward_party <= 0.001, "%s: the steps climb away from the party" % where)
		_expect(top.y > FLOOR_SLACK, "%s: the flight stands above the floor" % where)


## The highest point of a flight, in world space: the top of its high end.
func _high_point(node: Node3D) -> Vector3:
	var best := Vector3(0.0, -INF, 0.0)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node.mesh == null or mesh_node.mesh.get_surface_count() == 0:
			continue
		var arrays := mesh_node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var place := mesh_node.global_transform
		for point in points:
			var world := place * point
			if world.y > best.y:
				best = world
	return best


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	_failures += 1
	printerr("  FAIL  ", label)
