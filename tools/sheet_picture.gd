extends SceneTree
## Takes two pictures of the sheet (PLAN.md, M7).
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/sheet_picture.gd
##
## One picture is the plain character sheet with a hero chosen: the body, the worn
## piece and its Take off button, and the bag with Equip and Drop. The other is the
## loot sheet a won fight opens when the fallen leave goods.
## The pictures go to screenshots/sheet.png and screenshots/loot_sheet.png. A
## headless run skips the pictures.
## Exit code 0 = pass, 1 = a picture failed.

const MAIN := preload("res://scenes/main.tscn")
const PARTY := "user://sheet_picture_party.json"
const TOWN := "user://sheet_picture_town.json"
const PLAIN := "res://screenshots/sheet.png"
const LOOT := "res://screenshots/loot_sheet.png"
const POTION := "res://content/items/potion_of_healing.tres"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var heroes := _make_party()
	_info(SaveGame.save_party(heroes, PARTY), "the party is written")
	var wallet := TownSave.new()
	wallet.purse = Purse.new(1280)
	var coat := PartyBuilder.armors()[0].resource_path
	var sword := PartyBuilder.weapons()[1].resource_path
	var stash: Array[String] = [coat, POTION, sword]
	wallet.stash = stash
	_info(wallet.write(TOWN), "the bag is written")

	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = PARTY
	main.get_node("%PartyView").town_path = TOWN
	main.get_node("%ExploreView").party_path = PARTY
	main.get_node("%ExploreView").town_path = TOWN
	main.get_node("%TownView").party_path = PARTY
	main.get_node("%TownView").town_path = TOWN
	main.get_node("%CombatView").party_path = PARTY
	root.add_child(main)
	await process_frame
	main.set_mode(main.Mode.TOWN)
	for _frame in 10:  # the window can settle a size of its own first
		await process_frame

	main._unhandled_key_input(_key(KEY_C))
	await process_frame
	await _shot(PLAIN)
	main._unhandled_key_input(_key(KEY_C))
	await process_frame

	main._show_loot({"copper": 340, "items": [coat, POTION]})
	await process_frame
	await _shot(LOOT)

	_clear()
	print("")
	if _failures == 0:
		print("SHEET PICTURE PASSED")
		quit(0)
	else:
		print("SHEET PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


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
	_info(err == OK, "the picture %s is saved" % path.get_file())


func _make_party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	var weapon := PartyBuilder.weapons()[0]
	var heroes: Array[Character] = []
	heroes.append(builder.add(ancestry, null, job, "Runa", weapon))
	heroes.append(builder.add(ancestry, null, job, "Bel", weapon))
	return heroes


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _clear() -> void:
	for path in [PARTY, TOWN]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _info(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
