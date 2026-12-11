extends SceneTree
## Checks that each first-person view draws in its own 3D world.
##
## The town view and the dungeon view each hold a SubViewport. Two viewports that
## share one World3D draw each other's meshes: the dungeon floor once covered the
## town street. This check keeps the two apart.
##
## Run headless: godot --headless --path . --script res://tools/view_world_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const TOWN_SCENE := preload("res://scenes/town/town_view.tscn")
const EXPLORE_SCENE := preload("res://scenes/exploration/explore_view.tscn")
## Scratch files, so a check run never touches a real save.
const PARTY := "user://view_world_check_party.json"
const WALLET := "user://view_world_check.json"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_test_views()
	_clear()
	print("")
	if _failures == 0:
		print("VIEW WORLD CHECK PASSED")
		quit(0)
	else:
		print("VIEW WORLD CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Both views stand open at once, the way the root scene holds them, so a shared
## world would show at once.
func _test_views() -> void:
	var town := _open(TOWN_SCENE)
	var dungeon := _open(EXPLORE_SCENE)
	var town_viewport := town.get_viewport()
	var dungeon_viewport := dungeon.get_viewport()
	_expect(town_viewport is SubViewport, "the town view draws in its own viewport")
	_expect(dungeon_viewport is SubViewport, "the dungeon view draws in its own viewport")
	if not (town_viewport is SubViewport and dungeon_viewport is SubViewport):
		return
	_expect(town_viewport.own_world_3d, "the town viewport keeps its own 3D world")
	_expect(dungeon_viewport.own_world_3d, "the dungeon viewport keeps its own 3D world")
	_expect(
		town.get_world_3d() != dungeon.get_world_3d(),
		"the town and the dungeon draw in different worlds",
	)


## Opens a view on the scratch files and returns its world root.
func _open(scene: PackedScene) -> Node3D:
	var view := scene.instantiate()
	view.party_path = PARTY
	view.town_path = WALLET
	root.add_child(view)
	return view.get_node("%World")


func _clear() -> void:
	for path in [PARTY, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
