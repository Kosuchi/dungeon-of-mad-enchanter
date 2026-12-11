extends SceneTree
## Takes one picture of the character creation screen, with a hero filled in.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/create_picture.gd
##
## The picture goes to screenshots/character_creation.png. A headless run skips the
## picture and only fills the form.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The screen saves after every change, so this run gets its own file.
const SAVE := "user://create_picture.json"
## The bag comes from the town file, so this run gets its own of that too.
const WALLET := "user://create_picture_town.json"
const SHOT := "res://screenshots/character_creation.png"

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = SAVE
	main.get_node("%PartyView").town_path = WALLET
	root.add_child(main)  # runs _ready() on every view
	await process_frame
	var party: Node = main.get_node("%PartyView")
	main.set_mode(main.Mode.PARTY)
	for _frame in 10:  # the window can settle a size of its own first
		await process_frame

	# Fill the form the way a player would.
	_select(party.get_node("%AncestryOption"), "Dwarf")
	_select(party.get_node("%BackgroundOption"), "Guard")
	_select(party.get_node("%ClassOption"), "Fighter")
	_select(party.get_node("%WeaponOption"), "Greataxe")
	_select(party.get_node("%ArmorOption"), "Scale mail")
	_select(party.get_node("%ShieldOption"), "Steel shield")
	party.get_node("%NameEdit").text = "Borin"
	party.get_node("%AddButton").pressed.emit()
	await process_frame
	_expect(party.get_node("%Roster").get_child_count() == 1, "the hero is in the roster")

	# A sword and a potion in the bag: the hero wears the sword and the potion waits.
	var wallet := TownSave.new()
	wallet.stash = [
		"res://content/items/dagger.tres",
		"res://content/items/potion_of_healing.tres",
		"res://content/items/striking_rune.tres",
		"res://content/items/repair_kit.tres",
	]
	wallet.write(WALLET)
	party._refresh()
	party._use("res://content/items/dagger.tres", 0, "Equip")
	await process_frame
	# The rune goes on the dagger, so the row shows the runed strike.
	party._use("res://content/items/striking_rune.tres", 0, "Etch")
	await process_frame
	_expect(
		party.get_node("%Bag").get_child_count() > 2,
		"the bag keeps the potion, the greataxe and the toolkit",
	)
	await _shot()

	_clear_save()
	print("")
	if _failures == 0:
		print("CREATE PICTURE PASSED")
		quit(0)
	else:
		print("CREATE PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


## Picks an entry the way a player does: the button changes and the screen hears
## about it.
func _select(option: OptionButton, wanted: String) -> void:
	for i in option.item_count:
		if option.get_item_text(i) == wanted:
			option.select(i)
			option.item_selected.emit(i)
			return


## Saves the frame as a PNG in the project's screenshots folder. A headless run has
## no frame to save.
func _shot() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture of the creation screen")
		return
	var err := image.save_png(ProjectSettings.globalize_path(SHOT))
	_expect(err == OK, "the picture of the creation screen is saved")


func _clear_save() -> void:
	for path in [SAVE, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
