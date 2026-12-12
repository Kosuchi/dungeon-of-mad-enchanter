extends SceneTree
## Headless test: the options screen and the saved game (PLAN.md, 6.5).
##
## Run from the project folder:
##   godot --headless --script res://tools/options_check.gd
##
## It opens the screen in the Entry Hall, rests, saves, walks away, loads the save
## back, changes the sound and the window, opens it in the woods, and loads a game
## from the creation screen. Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const PARTY := "user://options_check_party.json"
const TOWN := "user://options_check_town.json"
const GAME := "user://options_check_game.json"
## An item file the bag can hold, so the save and the load have one to keep.
const ITEM := "res://content/items/acid_flask.tres"

var _failures := 0
var _started := false
var _main: Node
var _explore: Node
var _town: Node
var _party: Node
var _options: Node


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear()
	var heroes := _make_party()
	_expect(SaveGame.save_party(heroes, PARTY), "the party is written")
	var wallet := TownSave.new()
	wallet.purse = Purse.new(5000)
	wallet.write(TOWN)
	_expect(GameSave.save_game({"mode": "town"}, GAME), "a saved game can be written")
	GameSave.clear(GAME)
	var missing := GameSave.new()
	missing.load_game(GAME)
	_expect(missing.status == GameSave.Status.MISSING, "a missing saved game is reported")
	_expect(missing.reason() != "", "the missing saved game says why")

	_main = MAIN.instantiate()
	_main.get_node("%PartyView").save_path = PARTY
	_main.get_node("%PartyView").town_path = TOWN
	_main.get_node("%PartyView").game_path = GAME
	_main.game_path = GAME
	_main.get_node("%ExploreView").party_path = PARTY
	_main.get_node("%ExploreView").town_path = TOWN
	_main.get_node("%TownView").party_path = PARTY
	_main.get_node("%TownView").town_path = TOWN
	_main.get_node("%CombatView").party_path = PARTY
	root.add_child(_main)
	_explore = _main.get_node("%ExploreView")
	_town = _main.get_node("%TownView")
	_party = _main.get_node("%PartyView")
	_options = _main.get_node("%OptionsView")
	await process_frame

	# The screen opens in the Entry Hall, where the party can sleep.
	_main.set_mode(_main.Mode.EXPLORE)
	_explore._enter(0, false)
	_expect(_explore.can_rest(), "the Entry Hall is a safe place to rest")
	_main._open_options()
	expect_options(true, "the options screen opens in the dungeon")
	expect_hidden(true, "the dungeon hides under the screen")
	_expect(_options.get_node("%RestButton").visible, "the screen offers a rest")

	# Rest on the screen: the wounds go and the note says so.
	_damage(6)
	_options.get_node("%RestButton").pressed.emit()
	_int(_damage_now(), 0, "the screen rest heals the party")
	_expect(String(_options.get_node("%Note").text).contains("rests"), "the screen says the party rests")

	# Sound and window settings change and say what they are.
	var sound_before := AudioServer.is_bus_mute(0)
	_options.get_node("%SoundButton").pressed.emit()
	_expect(AudioServer.is_bus_mute(0) != sound_before, "the sound button mutes the game")
	_expect(String(_options.get_node("%SoundButton").text).contains("Sound:"), "the sound button says its state")
	var window_before := String(_options.get_node("%WindowButton").text)
	_options.get_node("%WindowButton").pressed.emit()
	_expect(String(_options.get_node("%WindowButton").text) != window_before, "the window button steps the size")
	_options.get_node("%FullButton").pressed.emit()
	_expect(String(_options.get_node("%FullButton").text).contains("Fullscreen:"), "the fullscreen button says its state")
	_options.get_node("%SoundButton").pressed.emit()

	# The party and the town as the save must hold them.
	_write_party(500, 3)
	_write_wallet(1234, [ITEM], ["palisade"], 3)

	# Save from the screen: the file holds the dungeon, the depth, the cell and what
	# the party has done there.
	_explore._cleared["0:1"] = true
	_explore._searched["0:1"] = true
	var cell: Vector2i = _explore._walker.cell
	_options.get_node("%SaveButton").pressed.emit()
	_expect(GameSave.exists(GAME), "the screen writes the saved game")
	var save := GameSave.new()
	save.load_game(GAME)
	_expect(save.status == GameSave.Status.OK, "the saved game is accepted")
	_expect(String(save.state.get("mode", "")) == "dungeon", "the saved game knows the dungeon")
	_int(int(save.state.get("depth", -1)), 0, "the saved game holds the depth")
	var saved_cell = save.state.get("cell", [])
	_expect(
		typeof(saved_cell) == TYPE_ARRAY and Vector2i(int(saved_cell[0]), int(saved_cell[1])) == cell,
		"the saved game holds the cell",
	)

	# Close the screen: the dungeon comes back.
	_options.get_node("%CloseButton").pressed.emit()
	expect_options(false, "the screen closes")
	expect_hidden(false, "the dungeon comes back")

	# Walk away, then load the save: the party stands where it saved.
	_explore._enter(0, false, _explore._level.stairs_cell(true))
	_expect(_explore._walker.cell != cell, "the party walked away")
	_explore._cleared.clear()
	_explore._searched.clear()
	_main._open_options()
	_options.get_node("%LoadButton").pressed.emit()
	_expect(_explore._walker.cell == cell, "the load puts the party back on its cell")
	_expect(_main.mode == _main.Mode.EXPLORE, "the load opens the dungeon")
	expect_options(false, "the load closes the screen")
	_expect(_explore._cleared.has("0:1"), "the load brings the cleared rooms back")
	_expect(_explore._searched.has("0:1"), "the load brings the searched rooms back")

	# The files changed after the save, on the screen and on the way. The load must
	# bring the party back as it saved, not as the files look now.
	_write_party(900, 1)
	_write_wallet(7, [], [], 0)
	_main._open_options()
	_options.get_node("%LoadButton").pressed.emit()
	var party := SaveGame.new()
	party.load_party(PARTY)
	_expect(not party.members.is_empty(), "the party file is back")
	if not party.members.is_empty():
		_int(party.members[0].xp, 500, "the load brings the party's experience back")
		_int(party.members[0].damage_taken, 3, "the load brings the party's wounds back")
	var purse := TownSave.new()
	purse.load_town(TOWN)
	_int(purse.purse.copper, 1234, "the load brings the purse back")
	_expect(purse.stash.size() == 1 and purse.stash[0] == ITEM, "the load brings the bag back")
	_expect(purse.built == ["palisade"], "the load brings the frontier back")
	_int(purse.followers, 2, "the load brings the settlers back")
	_expect(purse.deed, "the load brings the deed back")
	_int(purse.day, 3, "the load brings the days of work back")
	_int(int(purse.stock.get("timber", 0)), 5, "the load brings the store back")
	_int(int(purse.cart.get("stone", 0)), 2, "the load brings the cart back")
	_options.get_node("%CloseButton").pressed.emit()

	# A bad save must not write over the party and the town the player has now.
	var bad := {
		"mode": "dungeon",
		"depth": DungeonLevel.MAX_DEPTH + 1,
		"cell": [0, 0],
		"party": _party_data(),
		"town": _town_data(),
	}
	_expect(GameSave.save_game(bad, GAME), "the bad saved game is written")
	_main._open_options()
	_options.get_node("%LoadButton").pressed.emit()
	expect_options(true, "the screen stays open after a bad place")
	_int(_party_xp(), 500, "the bad place keeps the party's experience")
	_int(_copper(), 1234, "the bad place keeps the purse")
	_expect(String(_options.get_node("%Note").text).contains("kept"), "the screen says the game is kept")

	# A save with no party is refused the same way.
	GameSave.save_game({"mode": "dungeon", "depth": 0, "cell": [0, 0]}, GAME)
	_options.get_node("%LoadButton").pressed.emit()
	expect_options(true, "the screen stays open when the save has no party")
	_int(_party_xp(), 500, "a save with no party keeps the party")
	_int(_copper(), 1234, "a save with no party keeps the purse")
	_options.get_node("%CloseButton").pressed.emit()
	_options.get_node("%CloseButton").pressed.emit()

	# The screen in the woods: no rest there, but save and the settings work.
	_main.set_mode(_main.Mode.TOWN)
	_town._enter_woods()
	_main._open_options()
	expect_options(true, "the options screen opens in the clearing")
	_expect(not _options.get_node("%RestButton").visible, "the clearing screen has no rest button")
	_options.get_node("%SaveButton").pressed.emit()
	_options.get_node("%CloseButton").pressed.emit()

	# Escape opens the screen from the town street too, where the party cannot rest.
	_town._enter_town()
	_main._unhandled_key_input(_key_event(KEY_ESCAPE))
	expect_options(true, "Escape opens the screen in the town street")
	_expect(not _options.get_node("%RestButton").visible, "the town street offers no rest")
	_options._input(_key_event(KEY_ESCAPE))
	expect_options(false, "Escape closes the screen")
	_main._unhandled_key_input(_key_event(KEY_C))
	expect_options(false, "C no longer opens the options screen")
	_expect(_main.get_node("%SheetView").visible, "C opens the character sheet instead")
	_main._unhandled_key_input(_key_event(KEY_C))
	_expect(not _main.get_node("%SheetView").visible, "C closes the character sheet")

	# Escape on the creation screen: the settings are there, save and load are not.
	_main.set_mode(_main.Mode.PARTY)
	_main._unhandled_key_input(_key_event(KEY_ESCAPE))
	expect_options(true, "Escape opens the screen on the creation screen")
	_expect(_options.get_node("%SaveButton").disabled, "the creation screen offers no save")
	_expect(_options.get_node("%LoadButton").disabled, "the creation screen offers no load")
	_expect(not _options.get_node("%RestButton").visible, "the creation screen offers no rest")
	_options._input(_key_event(KEY_ESCAPE))
	expect_options(false, "Escape closes the screen on the creation screen")

	# The creation screen loads the saved game.
	_main.set_mode(_main.Mode.PARTY)
	_party._refresh()
	_expect(not _party.get_node("%LoadButton").disabled, "the start screen offers the saved game")
	_party.get_node("%LoadButton").pressed.emit()
	_expect(_main.mode == _main.Mode.TOWN, "the start screen opens the saved town")
	_expect(_town._woods_mode, "the saved woods open again")

	# A pair write that fails changes neither file: the two stay in step.
	var party_text := FileAccess.get_file_as_string(PARTY)
	var town_text := FileAccess.get_file_as_string(TOWN)
	_expect(
		not GameSave.write_files(
			SaveGame.data_text(SaveGame.from_data(_party_data())),
			_town_data_text(),
			PARTY,
			"user://options_check_nowhere/town.json",
		),
		"a pair write with a bad town path fails",
	)
	_expect(FileAccess.get_file_as_string(PARTY) == party_text, "a failed pair write keeps the party file")
	_expect(FileAccess.get_file_as_string(TOWN) == town_text, "a failed pair write keeps the town file")
	_expect(not FileAccess.file_exists(PARTY + GameSave.SUFFIX_NEW), "a failed pair write leaves no new party file")

	# A pair write that a crash stopped is finished by the next start.
	var waiting := TownSave.new()
	waiting.load_town(TOWN)
	waiting.purse = Purse.new(4321)
	_write_text(PARTY + GameSave.SUFFIX_NEW, party_text)
	_write_text(TOWN + GameSave.SUFFIX_NEW, waiting.text())
	_write_text(PARTY + GameSave.SUFFIX_MARK, "1")
	GameSave.repair(PARTY, TOWN)
	_expect(FileAccess.get_file_as_string(PARTY) == party_text, "the repair puts the waiting party file in place")
	_int(_copper(), 4321, "the repair puts the waiting town file in place")
	_expect(not FileAccess.file_exists(PARTY + GameSave.SUFFIX_MARK), "the repair takes the marker away")

	_clear()
	print("")
	if _failures == 0:
		print("OPTIONS CHECK PASSED")
		quit(0)
	else:
		print("OPTIONS CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _make_party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	var weapon := PartyBuilder.weapons()[0]
	var heroes: Array[Character] = []
	for i in 2:
		heroes.append(builder.add(ancestry, null, job, "Hero %d" % (i + 1), weapon))
	return heroes


func _key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _damage(amount: int) -> void:
	_write_party(null, amount)


## Writes the party file with a known experience and wounds.
func _write_party(xp, damage: int) -> void:
	var save := SaveGame.new()
	save.load_party(PARTY)
	for hero in save.members:
		if xp != null:
			hero.xp = xp
		hero.damage_taken = damage
	SaveGame.save_party(save.members, PARTY)


## The party as the party file holds it now.
func _party_data() -> Dictionary:
	var save := SaveGame.new()
	save.load_party(PARTY)
	return SaveGame.data_of(save.members)


## The town as text, as a pair write would store it.
func _town_data_text() -> String:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.text()


## Writes a text file, as a stopped run would leave it.
func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## The town as the town file holds it now.
func _town_data() -> Dictionary:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.data()


## The first hero's experience in the party file, or -1.
func _party_xp() -> int:
	var save := SaveGame.new()
	save.load_party(PARTY)
	if save.members.is_empty():
		return -1
	return save.members[0].xp


## The copper in the town file, or -1.
func _copper() -> int:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.purse.copper


## Writes the town file with a known purse, bag and frontier.
func _write_wallet(copper: int, items: Array, built: Array, day: int) -> void:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	wallet.purse = Purse.new(copper)
	var stash: Array[String] = []
	for item in items:
		stash.append(String(item))
	wallet.stash = stash
	var stands: Array[String] = []
	for building in built:
		stands.append(String(building))
	wallet.built = stands
	wallet.deed = not stands.is_empty()
	wallet.followers = 2 if not stands.is_empty() else 0
	wallet.day = day
	wallet.stock = {"timber": 5} if day > 0 else {}
	wallet.cart = {"stone": 2} if day > 0 else {}
	wallet.write(TOWN)


func _damage_now() -> int:
	var save := SaveGame.new()
	save.load_party(PARTY)
	var worst := 0
	for hero in save.members:
		worst = maxi(worst, hero.damage_taken)
	return worst


func expect_options(want: bool, label: String) -> void:
	_expect(_options.visible == want, "%s (%s)" % [label, "shown" if want else "hidden"])


func expect_hidden(explore_hidden: bool, label: String) -> void:
	_expect(_explore.visible != explore_hidden, label)


func _clear() -> void:
	for path in [PARTY, TOWN, GAME]:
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
