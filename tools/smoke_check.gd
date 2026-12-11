extends SceneTree
## Headless smoke check for milestone M0.
##
## Run from the project folder:
##   godot --headless --script res://tools/smoke_check.gd
##
## It loads the main scene, checks the log writes lines, and checks that the
## mode switcher shows one view and marks one button. Exit code 0 = pass.
##
## The work runs on the first frame, not in _initialize(): the scene root is not
## inside the tree yet when _initialize() runs, so _ready() has not fired there.

const MainScene := preload("res://scenes/main.tscn")
const MainScript := preload("res://scenes/main.gd")
## This run gets its own party file, so the player's own party is never touched.
const PARTY := "user://smoke_check_party.json"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	if FileAccess.file_exists(PARTY):
		DirAccess.remove_absolute(PARTY)
	var main := MainScene.instantiate()
	root.add_child(main)  # runs _ready()
	# The party screen reads its file when it comes into view, so point it at this
	# run's own file and let it read again.
	var party: Node = main.get_node("%PartyView")
	party.save_path = PARTY
	main.set_mode(MainScript.Mode.TOWN)
	main.set_mode(MainScript.Mode.PARTY)

	var log := main.get_node("%MessageLog") as MessageLog
	_expect(log != null, "message log is reachable")
	_expect(log.get_lines().size() >= 2, "startup lines are in the log")

	_expect_mode(main, MainScript.Mode.PARTY, "party at start")

	for target in [MainScript.Mode.TOWN, MainScript.Mode.EXPLORE, MainScript.Mode.PARTY]:
		var before := log.get_lines().size()
		main.set_mode(target)
		_expect_mode(main, target, "switch to %d" % target)
		_expect(log.get_lines().size() == before + 1, "switch to %d writes one log line" % target)

	# The party screen asks for the game to begin, and the town opens.
	main.set_mode(MainScript.Mode.PARTY)
	party.get_node("%StartButton").pressed.emit()
	_expect_mode(main, MainScript.Mode.PARTY, "an empty party cannot start")
	var builder: PartyBuilder = party._builder
	builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		PartyBuilder.classes()[0],
		"Test",
		null,
	)
	party.get_node("%StartButton").pressed.emit()
	_expect_mode(main, MainScript.Mode.TOWN, "start the game opens the town")

	# Walking onto the Mad Enchanter's Gate leaves town on foot.
	main.set_mode(MainScript.Mode.TOWN)
	var town := main.get_node("%TownView")
	var gate := -1
	var town_map := TownMap.new()
	for i in town_map.gate_count():
		if town_map.gate_leads_to_dungeon(i):
			gate = i
	var explore := main.get_node("%ExploreView")
	_expect(gate >= 0, "one gate leads into the dungeon")
	if gate >= 0:
		town.walker.cell = TownMap.GATES[gate]["cell"]
		town._apply("")
		_expect_mode(main, MainScript.Mode.EXPLORE, "the gate opens the dungeon")
		_expect(
			String(town._status.text).contains("Step through"),
			"the gate says it leads into the dungeon",
		)
		_expect(
			explore._walker.cell == explore._level.stairs_cell(false),
			"the party arrives on the entry stairs",
		)
		_expect_mode(main, MainScript.Mode.EXPLORE, "the arrival does not walk the party back out")

	# The Shadow Woods Gate leads to the woods, and the return cell leads home.
	main.set_mode(MainScript.Mode.TOWN)
	town.walker.cell = TownMap.GATES[0]["cell"]
	town._apply("")
	_expect(town.map is ShadowWoods, "the woods gate opens the woods")
	_expect(town.walker.cell == ShadowWoods.WOODS_START, "the party stands on the woods path")
	_expect(
		town.get_node("%Directory").get_child_count() == ShadowWoods.places().size(),
		"the panel lists the places of the woods",
	)
	_expect(
		town.get_node("%DirectoryTitle").text == "The Shadow Woods",
		"the panel names the woods",
	)
	town.walker.cell = ShadowWoods.RETURN_CELL
	town._apply("")
	_expect(not (town.map is ShadowWoods), "the return cell opens the town")
	_expect(town.walker.cell == TownMap.GATES[0]["cell"], "the party comes back to the woods gate")
	_expect(
		town.get_node("%Directory").get_child_count() == 14,
		"the panel lists the town again",
	)

	# The entry stairs lead back to town, at the Mad Enchanter's Gate. The party
	# arrived on them, so it steps off first and walks back on.
	main.set_mode(MainScript.Mode.EXPLORE)
	explore._walker.cell = explore._level.stairs_cell(false) + Vector2i(0, 1)
	explore._apply("")
	explore._walker.cell = explore._level.stairs_cell(false)
	explore._apply("")
	_expect_mode(main, MainScript.Mode.TOWN, "the entry stairs open the town")
	_expect(
		town.walker.cell == TownMap.dungeon_gate_cell(),
		"the party comes back to the gate",
	)

	main.set_mode(MainScript.Mode.PARTY)
	var settled := log.get_lines().size()
	main.set_mode(MainScript.Mode.PARTY)
	_expect(log.get_lines().size() == settled, "same mode again writes nothing")

	# A bracket in narration must stay text, not become markup.
	log.add_line("[17 vs AC 15] hit", MessageLog.Kind.INFO)
	_expect(log.get_lines()[-1] == "[17 vs AC 15] hit", "log keeps brackets as text")

	log.add_line("trim me")
	_expect(log.get_lines().size() == settled + 2, "log accepts more lines")

	print("")
	if _failures == 0:
		print("SMOKE CHECK PASSED")
		quit(0)
	else:
		print("SMOKE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _expect_mode(main: Node, want: int, label: String) -> void:
	var shown: Array = []
	var pressed: Array = []
	for m in MainScript.MODES:
		if main.get_node(MainScript.MODES[m].view).visible:
			shown.append(m)
		if main.get_node(MainScript.MODES[m].button).button_pressed:
			pressed.append(m)
	_expect(shown == [want], "%s: view %d is the only visible one" % [label, want])
	_expect(pressed == [want], "%s: button %d is the only pressed one" % [label, want])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
