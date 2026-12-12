extends SceneTree
## Headless test: a won fight that leaves only scraps writes the log line and opens
## no loot sheet (PLAN.md, M7).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/loot_sheet_check.gd
##
## It walks into the Guard Room, picks a seed that leaves scraps only, and settles the
## fight the way the screen does. Then it reads the sheet, the log, the bag and the
## purse: the sheet stays shut, the log names what the party took, and the bag holds
## only scraps.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const GUARD := "res://content/encounters/guard_room.tres"
const PARTY := "user://loot_sheet_party.json"
const TOWN := "user://loot_sheet_town.json"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	print("")
	if _failures == 0:
		print("LOOT SHEET CHECK PASSED")
		quit(0)
	else:
		print("LOOT SHEET CHECK FAILED: %d problem(s)" % _failures)
		quit(1)
	return true


func _run() -> void:
	_clear()
	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = PARTY
	main.get_node("%PartyView").town_path = TOWN
	main.get_node("%ExploreView").party_path = PARTY
	main.get_node("%ExploreView").town_path = TOWN
	main.get_node("%TownView").party_path = PARTY
	main.get_node("%TownView").town_path = TOWN
	main.get_node("%CombatView").party_path = PARTY
	root.add_child(main)  # runs _ready() on every view
	var explore: Node = main.get_node("%ExploreView")
	var combat: Node = main.get_node("%CombatView")
	var sheet: Node = main.get_node("%SheetView")
	var log_node: MessageLog = main.get_node("%MessageLog")
	main.set_mode(main.Mode.EXPLORE)

	# Walk east from the Entry Hall into the Guard Room, as the party does in play.
	var walked := 0
	while walked < 15 and not combat.visible:
		_key(explore, KEY_UP)
		walked += 1
	_expect(combat.visible, "walking into the Guard Room starts a fight")

	# A seed whose drop holds scraps and nothing worth handing out. The same seed gives
	# the same drop, so the sheet must stay shut whatever the trash is.
	var encounter := load(GUARD) as EncounterData
	var scrap_seed := -1
	var scrap_draw := 0
	for n in 400:
		seed(n)
		var draw := randi()
		var drop := Loot.fight(encounter, draw)
		if (drop["items"] as Array).is_empty():
			continue
		if Loot.worth_handing(drop):
			continue
		scrap_seed = n
		scrap_draw = draw
		break
	_expect(scrap_seed >= 0, "a seed leaves scraps and no good thing")
	if scrap_seed < 0:
		_clear()
		return
	var expected := Loot.fight(encounter, scrap_draw)
	var purse_before := _purse()
	var bag_before := _stash()

	# Win the fight. `_pay_loot` draws with `randi()`, so the seed just set decides the
	# drop: the same one the check read a moment ago.
	seed(scrap_seed)
	for fighter in combat.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(99)
	combat._after_action()

	# The board goes away, the dungeon comes back, and no sheet stands over it.
	_expect(not combat.visible, "the board goes out of sight after the fight")
	_expect(not sheet.visible, "the loot sheet stays shut on scraps")
	_expect(not main._sheet_open, "the sheet holds nothing after a scrap drop")
	_expect(explore.visible, "the dungeon is back after a scrap drop")

	# The log names what the party took, and the drop is the scraps the seed predicts.
	var lines: Array[String] = log_node.get_lines()
	_expect(not lines.is_empty(), "the log keeps its lines")
	var said := lines[lines.size() - 1] if not lines.is_empty() else ""
	_expect(said.contains("You take "), "the log says what the party took")
	_expect(said.contains("from the fallen"), "the log line names the fallen")
	var gained: Array[String] = []
	for path in _stash():
		if not bag_before.has(path):
			gained.append(path)
	_expect(not gained.is_empty(), "a scrap drop still fills the bag")
	_expect(not Loot.worth_handing({"copper": 0, "items": gained}), "the bag holds scraps only")
	_expect(
		str(gained) == str(expected["items"]), "the drop is the one the seed predicts"
	)
	_expect(_purse() > purse_before, "the purse takes the coin of the fight")
	_clear()


## The coin in the town file.
func _purse() -> int:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.purse.copper


## The bag in the town file.
func _stash() -> Array[String]:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet.stash


## Presses one key into the dungeon view.
func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _clear() -> void:
	for path in [PARTY, TOWN]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
