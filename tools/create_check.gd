extends SceneTree
## Headless test of the character creation screen (PLAN.md, M1).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/create_check.gd
##
## It loads the real screen, presses the real buttons and reads the roster rows.
## Exit code 0 = pass, 1 = at least one wrong result.

const Screen := preload("res://scenes/menus/char_create.tscn")
## The screen saves after every change, so this test gets its own scratch file.
const SAVE := "user://create_check.json"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear_save()
	var screen := Screen.instantiate()
	screen.save_path = SAVE
	root.add_child(screen)  # runs _ready()

	var ancestry: OptionButton = screen.get_node("%AncestryOption")
	var background: OptionButton = screen.get_node("%BackgroundOption")
	var class_option: OptionButton = screen.get_node("%ClassOption")
	var weapon: OptionButton = screen.get_node("%WeaponOption")
	var armor: OptionButton = screen.get_node("%ArmorOption")
	var shield: OptionButton = screen.get_node("%ShieldOption")
	var ancestry_boosts: HBoxContainer = screen.get_node("%AncestryBoosts")
	var free_boosts: HBoxContainer = screen.get_node("%FreeBoosts")
	var roster: VBoxContainer = screen.get_node("%Roster")
	var hint: Label = screen.get_node("%Hint")
	var name_edit: LineEdit = screen.get_node("%NameEdit")
	var add: Button = screen.get_node("%AddButton")
	var undo: Button = screen.get_node("%UndoButton")

	_expect(ancestry.item_count == 6, "six ancestries in the picker")
	_expect(background.item_count == 8, "eight backgrounds in the picker")
	_expect(class_option.item_count == 12, "twelve classes in the picker")
	_expect(weapon.item_count == 13, "thirteen weapons in the picker")
	_expect(armor.item_count == 6, "six suits of armour in the picker")
	_expect(shield.item_count == 2, "two shields in the picker")
	_expect(roster.get_child_count() == 0, "the roster starts empty")
	_expect(hint.text == "0 of 4 heroes.", "the hint starts at zero")

	# The ancestry decides how many free boosts the hero picks: a human has two,
	# a dwarf one.
	_select(ancestry, "Human")
	_expect(_boost_count(ancestry_boosts) == 2, "a human picks two ancestry boosts")
	_select(ancestry, "Dwarf")
	_expect(_boost_count(ancestry_boosts) == 1, "a dwarf picks one ancestry boost")
	_select(ancestry, "Human")
	_expect(_boost_count(free_boosts) == 4, "every hero picks four free boosts")

	# Fill the form the way a player would: pick, type, take the defaults.
	_select(background, "Soldier")
	_select(class_option, "Fighter")
	_select(weapon, "Longsword")
	_select(armor, "Leather armor")
	_select(shield, "Steel shield")
	_expect(
		screen.get_node("%ScoreLabel").text == "STR 18  DEX 14  CON 14  INT 10  WIS 12  CHA 10",
		"the ancestry, background, class and free boosts reach 18/14/14/12/10/10 (got \"%s\")"
		% screen.get_node("%ScoreLabel").text,
	)
	name_edit.text = "Anya"
	add.pressed.emit()
	_expect(roster.get_child_count() == 1, "Add hero puts one row in the roster")
	_expect(hint.text == "1 of 4 heroes.", "the hint counts one hero")
	var first := _row_text(roster, 0)
	_expect(
		first == "Anya - Human Soldier Fighter   Level 1   XP 0   AC 18   HP 20 of 20   Strike 1d8+4   Gear: Longsword, Leather armor, Steel shield   STR 18  DEX 14  CON 14  INT 10  WIS 12  CHA 10   Feats: Natural Ambition, Assurance   Trained: Acrobatics, Athletics, Intimidation, Perception",
		"the row shows the scores the rules give (got \"%s\")" % first,
	)

	# Two boosts of one step may not land on the same score: the picker goes back.
	_select_ability(free_boosts, 1, "strength")
	_expect(
		String(free_boosts.get_child(1).get_selected_metadata()) == "constitution",
		"a second free boost on Strength is refused",
	)
	_expect(
		hint.text == "Each boost must go to a different score.",
		"the screen says why the boost was refused (got \"%s\")" % hint.text,
	)
	_expect(
		screen.get_node("%ScoreLabel").text == "STR 18  DEX 14  CON 14  INT 10  WIS 12  CHA 10",
		"a refused boost leaves the scores alone",
	)

	# The ancestry's free boost stays off the ancestry's own fixed scores.
	_select(ancestry, "Dwarf")
	_select_ability(ancestry_boosts, 0, "constitution")
	_expect(
		String(ancestry_boosts.get_child(0).get_selected_metadata()) != "constitution",
		"a dwarf ancestry boost cannot land on Constitution",
	)
	_select(ancestry, "Human")

	# A different boost changes the scores before the hero is added.
	_select_ability(free_boosts, 3, "intelligence")
	_expect(
		screen.get_node("%ScoreLabel").text == "STR 18  DEX 14  CON 14  INT 12  WIS 10  CHA 10",
		"a free boost on Intelligence moves the score (got \"%s\")"
		% screen.get_node("%ScoreLabel").text,
	)

	# The name field is cleared after adding, so the next hero gets a default name.
	add.pressed.emit()
	_expect(
		_row_text(roster, 1).begins_with("Hero 2 - Human Soldier Fighter"),
		"an empty name becomes Hero 2",
	)

	add.pressed.emit()
	add.pressed.emit()
	_expect(roster.get_child_count() == 4, "four heroes fill the roster")
	_expect(hint.text == "4 of 4 heroes.", "the hint counts four heroes")

	add.pressed.emit()
	_expect(roster.get_child_count() == 4, "a fifth hero is refused")
	_expect(
		hint.text == "The party is full. Take one back first.",
		"a full party says so (got \"%s\")" % hint.text,
	)

	undo.pressed.emit()
	_expect(roster.get_child_count() == 3, "Take back drops one row")
	_expect(hint.text == "3 of 4 heroes.", "the hint counts three heroes")
	_expect(FileAccess.file_exists(SAVE), "the party is written to disk")

	# Awarding XP from the screen: the row follows the new level.
	screen.get_node("%XPSpin").value = 1000
	screen.get_node("%AwardXpButton").pressed.emit()
	var leveled_row := _row_text(roster, 0)
	_expect(
		leveled_row.contains("Level 2   XP 1000   AC 19   HP 32"),
		"after 1000 XP the row shows level 2 numbers (got \"%s\")" % leveled_row,
	)

	# A fight pays XP into the party file while this screen is out of sight. The
	# screen reads the file again when it comes back.
	var saved := SaveGame.new()
	saved.load_party(SAVE)
	saved.members[0].xp = 3000
	SaveGame.save_party(saved.members, SAVE)
	screen.visible = false
	screen.visible = true
	var from_fight := _row_text(roster, 0)
	_expect(
		from_fight.contains("Level 4   XP 3000"),
		"the screen shows the XP a fight paid (got \"%s\")" % from_fight,
	)

	# A party file that cannot be read must not be overwritten by an empty party.
	var broken := FileAccess.open(SAVE, FileAccess.WRITE)
	broken.store_string("{not json")
	broken.close()

	var warnings := []
	var blocked := Screen.instantiate()
	blocked.save_path = SAVE
	blocked.message.connect(func(text: String, _kind: int) -> void: warnings.append(text))
	root.add_child(blocked)  # runs _ready()
	_expect(warnings.size() == 1, "a damaged party file is reported once")
	_expect(
		warnings.size() > 0 and warnings[0].contains("damaged"),
		"the warning says what is wrong with the file",
	)

	var blocked_roster: VBoxContainer = blocked.get_node("%Roster")
	_expect(blocked_roster.get_child_count() == 0, "a refused file gives an empty roster")
	_expect(
		blocked.get_node("%Hint").text.contains("Not saving"),
		"the hint says the party is not being saved",
	)

	blocked.get_node("%AddButton").pressed.emit()
	_expect(blocked_roster.get_child_count() == 1, "heroes can still be added in memory")
	_expect(FileAccess.get_file_as_string(SAVE) == "{not json", "the refused file is left alone")

	_clear_save()
	print("")
	if _failures == 0:
		print("CREATE CHECK PASSED")
		quit(0)
	else:
		print("CREATE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _boost_count(box: HBoxContainer) -> int:
	var count := 0
	for child in box.get_children():
		if child is OptionButton:
			count += 1
	return count


func _row_text(roster: VBoxContainer, index: int) -> String:
	return (roster.get_child(index) as Label).text


## Picks an entry the way a player does: the button changes and the screen hears
## about it.
func _select(option: OptionButton, wanted: String) -> void:
	for i in option.item_count:
		if option.get_item_text(i) == wanted:
			option.select(i)
			option.item_selected.emit(i)
			return


## Picks an ability in one of the boost pickers.
func _select_ability(box: HBoxContainer, index: int, ability: String) -> void:
	var pickers: Array[OptionButton] = []
	for child in box.get_children():
		if child is OptionButton:
			pickers.append(child)
	if index >= pickers.size():
		return
	var option := pickers[index]
	for i in option.item_count:
		if String(option.get_item_metadata(i)) == ability:
			option.select(i)
			option.item_selected.emit(i)
			return


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
