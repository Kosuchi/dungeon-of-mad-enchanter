extends SceneTree
## Headless test: the character sheet and the gear it wears (PLAN.md, M7).
##
## Run from the project folder:
##   godot --headless --script res://tools/sheet_check.gd
##
## It builds a party of two, puts gear in the bag, opens the sheet with C, reads
## the numbers, switches heroes with the number keys, puts a coat and a sword on
## and checks both files, then closes the sheet. Exit code 0 = pass.

const MAIN := preload("res://scenes/main.tscn")
const PARTY := "user://sheet_check_party.json"
const TOWN := "user://sheet_check_town.json"

var _failures := 0
var _started := false
var _main: Node
var _sheet: Node
var _town: Node
var _armour := ""
var _weapon := ""
var _potion := ""


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear()
	# The party: two heroes. The bag: a coat, a potion and a second sword.
	var heroes := _make_party()
	_expect(SaveGame.save_party(heroes, PARTY), "the party is written")
	_armour = PartyBuilder.armors()[0].resource_path
	_weapon = PartyBuilder.weapons()[1].resource_path
	_potion = "res://content/items/potion_of_healing.tres"
	var wallet := TownSave.new()
	wallet.purse = Purse.new(300)
	var stash: Array[String] = [_armour, _potion, _weapon]
	wallet.stash = stash
	_expect(wallet.write(TOWN), "the bag is written")

	_main = MAIN.instantiate()
	_main.get_node("%PartyView").save_path = PARTY
	_main.get_node("%PartyView").town_path = TOWN
	_main.get_node("%ExploreView").party_path = PARTY
	_main.get_node("%ExploreView").town_path = TOWN
	_main.get_node("%TownView").party_path = PARTY
	_main.get_node("%TownView").town_path = TOWN
	_main.get_node("%CombatView").party_path = PARTY
	root.add_child(_main)
	_sheet = _main.get_node("%SheetView")
	_town = _main.get_node("%TownView")
	await process_frame

	# A hero sheet carries the numbers, the skills and the talents.
	var loaded := SaveGame.new()
	loaded.load_party(PARTY)
	var hero: Character = loaded.members[0]
	var text := Sheet.text(hero)
	_expect(text.contains(hero.display_name), "the sheet names the hero")
	_expect(text.contains("Armour class"), "the sheet shows the armour class")
	_expect(text.contains("Skills"), "the sheet shows the skills")
	_expect(text.contains("Talents"), "the sheet shows the talents")
	_expect(text.contains("Abilities"), "the sheet shows the abilities")
	_expect(Sheet.text(null) == "There is no hero here.", "a missing hero has no sheet")
	_expect(Sheet.gear_text(hero).contains("Strike"), "the gear block shows the strike")

	# C opens the sheet over the game, in the town street.
	_main.set_mode(_main.Mode.TOWN)
	_main._unhandled_key_input(_key(KEY_C))
	_expect(_sheet.visible, "C opens the character sheet")
	_expect(not _town.visible, "the town hides under the sheet")
	_expect(String(_sheet.get_node("%Deck").text).contains("1 "), "the deck numbers the heroes")
	_expect(String(_sheet.get_node("%Body").text).contains(hero.display_name), "the body shows the first hero")
	_expect(String(_sheet.get_node("%CoinLabel").text).contains("3 gp"), "the sheet shows the purse")
	_expect(_equip_buttons().size() == 2, "only the two worn items offer an Equip button")

	# Keys 1 to 4 choose a hero, and a number past the party says so.
	var second: String = loaded.members[1].display_name
	_sheet._input(_key(KEY_2))
	_expect(String(_sheet.get_node("%Deck").text).contains("[2 "), "key 2 chooses the second hero")
	_expect(String(_sheet.get_node("%Body").text).contains(second), "the body shows the second hero")
	_sheet._input(_key(KEY_4))
	_expect(String(_sheet.get_node("%Note").text).contains("2 hero"), "a number past the party says why")
	_sheet._input(_key(KEY_1))
	_expect(String(_sheet.get_node("%Deck").text).contains("[1 "), "key 1 comes back to the first hero")

	# The coat: the hero wears it, and the bag loses it.
	_equip(0)
	var after_coat := SaveGame.new()
	after_coat.load_party(PARTY)
	_expect(not after_coat.members.is_empty(), "the party file is still there")
	if not after_coat.members.is_empty():
		var worn := after_coat.members[0].worn_armor
		_expect(worn != null, "the hero wears the coat")
		if worn != null:
			_expect(worn.resource_path == _armour, "the coat is the one from the bag")
	_int(_stash_size(), 2, "the bag loses the coat")
	_expect(String(_sheet.get_node("%WornLabel").text).contains(load(_armour).display_name), "the sheet shows the coat")

	# The sword: the old weapon goes back in the bag.
	_equip(0)
	var after_sword := SaveGame.new()
	after_sword.load_party(PARTY)
	if not after_sword.members.is_empty():
		var in_hand := after_sword.members[0].weapon
		_expect(in_hand != null, "the hero holds the new sword")
		if in_hand != null:
			_expect(in_hand.resource_path == _weapon, "the sword is the one from the bag")
	_int(_stash_size(), 2, "the bag keeps its size after a swap")
	_expect(_stash_has(String(hero_weapon_path())), "the old weapon is back in the bag")

	# A worn piece comes off and goes in the bag, so the party can pass it on.
	_take_off(0)
	var after_off := SaveGame.new()
	after_off.load_party(PARTY)
	_expect(after_off.members[0].weapon == null, "the hero takes the sword off")
	_expect(_stash_has(_weapon), "the sword goes back in the bag")
	_int(_stash_size(), 3, "the bag holds the sword again")

	# The second hero takes the same sword: gear passes from hero to hero.
	_sheet._input(_key(KEY_2))
	_equip(_equip_buttons().size() - 1)
	var after_hand := SaveGame.new()
	after_hand.load_party(PARTY)
	if after_hand.members.size() > 1:
		var held := after_hand.members[1].weapon
		_expect(held != null and held.resource_path == _weapon, "the second hero takes the sword")
		_expect(after_hand.members[0].weapon == null, "the first hero still has empty hands")
	_expect(not _stash_has(_weapon), "the bag loses the sword to the second hero")

	# A bag item can be left behind, and the party hears of it.
	var before_drop := _stash_size()
	var potion_path := _potion
	_drop(0)
	_int(_stash_size(), before_drop - 1, "a dropped item leaves the bag")
	_expect(not _stash_has(potion_path), "the potion is gone")
	_expect(String(_sheet.get_node("%Note").text).contains("leaves"), "the sheet says what was dropped")

	# A won fight that leaves goods opens the sheet as the loot sheet, and the sheet
	# names what the fallen left.
	_main._show_loot({"copper": 200, "items": [_armour]})
	_expect(_sheet.visible, "loot opens the sheet after a fight")
	_expect(_main._sheet_open, "the sheet holds the game while the loot is handed out")
	_expect(String(_sheet.get_node("%Title").text) == "Loot", "the loot sheet says Loot")
	var loot := String(_sheet.get_node("%Loot").text)
	_expect(loot.contains("2 gp"), "the loot line names the coin")
	_expect(loot.contains(String(load(_armour).display_name)), "the loot line names the goods")
	_expect(loot.contains("Drop"), "the loot line says how to leave a thing")
	_expect(loot.contains("Equip it"), "the loot line offers Equip for gear")
	var torch := "res://content/items/torch.tres"
	var plain := Sheet.loot_text(0, [torch])
	_expect(plain.contains(String(load(torch).display_name)), "the loot line names a torch")
	_expect(not plain.contains("Equip"), "the loot line does not offer Equip for a torch")
	_expect(plain.contains("Drop"), "the loot line still says how to leave a torch")
	var coins := Sheet.loot_text(120, [])
	_expect(coins.contains("purse"), "a drop of coins alone says the coins go to the purse")
	_expect(not coins.contains("Equip") and not coins.contains("Drop"), "coins alone offer no gear action")
	_sheet._input(_key(KEY_C))
	_expect(not _sheet.visible, "C closes the loot sheet")
	_expect(not _main._sheet_open, "the game comes back after the loot")

	# The plain sheet says Character sheet, not Loot.
	_main._unhandled_key_input(_key(KEY_C))
	_expect(String(_sheet.get_node("%Title").text) == "Character sheet", "C opens the plain sheet")
	_expect(String(_sheet.get_node("%Loot").text) == "", "the plain sheet shows no loot line")
	_main._unhandled_key_input(_key(KEY_C))

	# Escape closes the sheet, and the town comes back.
	_sheet._input(_key(KEY_ESCAPE))
	_expect(not _sheet.visible, "Escape closes the sheet")
	_expect(_town.visible, "the town comes back")
	_expect(not _main.get_node("%OptionsView").visible, "Escape did not open the options screen")

	# C closes the sheet too, and does nothing on the creation screen.
	_main._unhandled_key_input(_key(KEY_C))
	_expect(_sheet.visible, "C opens the sheet again")
	_main._unhandled_key_input(_key(KEY_C))
	_expect(not _sheet.visible, "C closes the sheet again")
	_main.set_mode(_main.Mode.PARTY)
	_main._unhandled_key_input(_key(KEY_C))
	_expect(not _sheet.visible, "C does nothing on the creation screen")

	_clear()
	print("")
	if _failures == 0:
		print("SHEET CHECK PASSED")
		quit(0)
	else:
		print("SHEET CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _equip_buttons() -> Array[Button]:
	return _buttons("%Bag", "Equip")


## Presses the Equip button of the bag row at `row` and lets the sheet redraw.
func _equip(row: int) -> void:
	var buttons := _equip_buttons()
	if row < 0 or row >= buttons.size():
		_expect(false, "the bag row %d has an Equip button" % row)
		return
	buttons[row].pressed.emit()


## Presses the Take off button at `row`, in the order the sheet lists the pieces.
func _take_off(row: int) -> void:
	var buttons := _buttons("%Worn", "Take off")
	if row < 0 or row >= buttons.size():
		_expect(false, "the worn row %d has a Take off button" % row)
		return
	buttons[row].pressed.emit()


## Presses the Drop button of the bag row at `row`.
func _drop(row: int) -> void:
	var buttons := _buttons("%Bag", "Drop")
	if row < 0 or row >= buttons.size():
		_expect(false, "the bag row %d has a Drop button" % row)
		return
	buttons[row].pressed.emit()


## Every button of `text` under the node named `where`.
func _buttons(where: String, text: String) -> Array[Button]:
	var found: Array[Button] = []
	for row in _sheet.get_node(where).get_children():
		for child in row.get_children():
			var button := child as Button
			if button != null and button.text == text:
				found.append(button)
	return found


func _stash_size() -> int:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.stash.size()


func _stash_has(path: String) -> bool:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.stash.has(path)


## The weapon of the first hero before the sheet touched it.
func hero_weapon_path() -> String:
	return PartyBuilder.weapons()[0].resource_path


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
