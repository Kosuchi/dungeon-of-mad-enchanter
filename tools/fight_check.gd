extends SceneTree
## Headless test: the party meets goblins in a dungeon room (PLAN.md, M3).
##
## Run from the project folder:
##   godot --headless --script res://tools/fight_check.gd
##
## It walks the real dungeon view into the Guard Room, checks that a fight starts
## with the right number of goblins, wins it, and checks that the party is paid and
## put back in the dungeon with the room cleared.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The fight saves the party, so this test gets its own scratch file.
const SAVE := "user://fight_check_party.json"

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
	var level := DungeonLevel.new()
	var fight := level.encounter_at(1)
	_expect(fight != null, "the Guard Room has a fight in a content file")
	_int(fight.size(), 3, "the Guard Room holds three goblins")

	var main := MAIN.instantiate()
	root.add_child(main)  # runs _ready() on every view
	var combat: Node = main.get_node("%CombatView")
	combat.party_path = SAVE
	var explore: Node = main.get_node("%ExploreView")

	# Combat has no key: the board waits out of sight until a fight comes.
	_expect(main.MODES.size() == 3, "party, town and dungeon are the only modes")
	_expect(not combat.visible, "the combat board is out of sight at boot")
	_expect(main.get_node_or_null("%CombatButton") == null, "there is no Combat button")
	_int(combat.battle.encounter.combatants.size(), 0, "no fighters stand on the board at boot")
	main.set_mode(main.Mode.EXPLORE)

	# Walk east from the Entry Hall, where the party starts facing east.
	var walked := 0
	while walked < 15 and not combat.visible:
		_key(explore, KEY_UP)
		walked += 1
	_expect(combat.visible, "walking into the Guard Room starts a fight")
	_expect(not explore.visible, "the dungeon goes out of sight while the fight runs")
	main.set_mode(main.Mode.PARTY)
	_expect(combat.visible, "a mode key cannot leave a fight")
	_int(walked, 5, "the fight starts at the fifth step east, in the Guard Room")

	var goblins: Array[Combatant] = []
	var heroes: Array[Combatant] = []
	for fighter in combat.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			goblins.append(fighter)
		else:
			heroes.append(fighter)
	_int(goblins.size(), 3, "three goblins stand on the board")
	_int(heroes.size(), 2, "the stand-in party stands on the board")
	_int(goblins[0].xp_value, 30, "a dungeon goblin is worth 30 XP")

	# Win the fight the way the screen settles it.
	for goblin in goblins:
		goblin.take_damage(99)
	combat._after_action()
	_int(combat.battle.reward, 90, "the win is worth 90 XP")
	var paid := true
	for hero in heroes:
		if hero.character == null or hero.character.xp != 90:
			paid = false
	_expect(paid, "each hero gains the 90 XP")
	_expect(FileAccess.file_exists(SAVE), "the party file keeps the XP")
	_expect(main.mode == main.Mode.EXPLORE, "the party goes back to the dungeon")

	# Goods open the loot sheet over the dungeon. C closes it, and the dungeon is back.
	if main._sheet_open:
		main._unhandled_key_input(_event(KEY_C))
	_expect(not main._sheet_open, "no sheet stands over the dungeon after the fight")

	# The board goes away after the fight, and the same fight never pays again.
	_expect(not combat.visible, "the board goes out of sight after the fight")
	_expect(explore.visible, "the dungeon is back")
	combat._after_action()
	_expect(
		heroes[0].character.xp == 90 and heroes[1].character.xp == 90,
		"a settled fight pays no second time",
	)

	# The room is clear now, so being in it starts no second fight.
	_key(explore, KEY_LEFT)
	_key(explore, KEY_RIGHT)
	_expect(main.mode == main.Mode.EXPLORE, "a cleared room starts no second fight")

	_clear_save()
	print("")
	if _failures == 0:
		print("FIGHT CHECK PASSED")
		quit(0)
	else:
		print("FIGHT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _key(view: Node, code: Key) -> void:
	view._input(_event(code))


func _event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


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
