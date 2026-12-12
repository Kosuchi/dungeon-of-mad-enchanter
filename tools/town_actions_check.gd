extends SceneTree
## Checks the counter actions that are not about buying (PLAN.md, M4): a shift at
## the docks, a drill at the armoury and a wager at the tavern, and the way home
## that starts a new day.
##
## Run headless: godot --headless --path . --script res://tools/town_actions_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const TOWN := "user://actions_check_town.json"
const PARTY := "user://actions_check_party.json"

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
	_test_actions()
	_test_shift()
	_test_wager()
	_test_train_cost()
	_test_drilled()
	await _test_view()
	_clear()
	print("")
	if _failures == 0:
		print("TOWN ACTIONS CHECK PASSED")
		quit(0)
	else:
		printerr("TOWN ACTIONS CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Only the three counters have a second action, and its label names the coin.
func _test_actions() -> void:
	var docks := TownService.action2(TownMap.Kind.DOCKS)
	var armoury := TownService.action2(TownMap.Kind.ARMOURY)
	var tavern := TownService.action2(TownMap.Kind.TAVERN)
	_expect(docks.contains("Work a shift"), "the docks offer a shift (%s)" % docks)
	_expect(docks.contains("2 sp"), "the shift names what it pays (%s)" % docks)
	_expect(armoury.contains("Train the party"), "the armoury offers a drill (%s)" % armoury)
	_expect(armoury.contains("2 gp"), "the drill names its price (%s)" % armoury)
	_expect(tavern.contains("wager"), "the tavern offers a wager (%s)" % tavern)
	_expect(tavern.contains("1 gp"), "the wager names the stake (%s)" % tavern)
	_expect(TownService.action2(TownMap.Kind.SMITH) == "", "the smith has no second action")
	# The tip names the rule the player cannot guess.
	var shift_tip := TownService.second_tip(TownMap.Kind.DOCKS)
	_expect(shift_tip.contains("dungeon"), "the shift's tip says a trip below brings a new shift (%s)" % shift_tip)
	_expect(shift_tip.contains("shares"), "the shift's tip says the day pays the shares")
	_expect(
		TownService.second_tip(TownMap.Kind.ARMOURY).contains("armour class"),
		"the drill's tip says what it gives"
	)
	_expect(
		TownService.second_tip(TownMap.Kind.TAVERN).contains("15 or better"),
		"the wager's tip says how it pays"
	)
	_expect(TownService.second_tip(TownMap.Kind.SMITH) == "", "a counter with no second action has no tip")
	_expect(TownService.action2(TownMap.Kind.TEMPLE) == "", "the temple has no second action")


## A shift pays 11 cp to 20 cp, and one shift a day is all the party gets.
func _test_shift() -> void:
	_int(TownService.shift_pay(1), 11, "the worst shift pays 1 sp 1 cp")
	_int(TownService.shift_pay(10), 20, "the best shift pays 2 sp")
	var wallet := TownSave.new()
	_expect(TownService.can_work(wallet), "a fresh party may work")
	var first := TownService.work(wallet, 10)
	_expect(bool(first.get("done", false)), "the first shift is worked")
	_int(int(first.get("pay", 0)), 20, "the shift pays what the roll says")
	_int(wallet.purse.copper, 20, "the pay lands in the purse")
	_int(wallet.shifts, 1, "the day's shift is spent")
	_expect(not TownService.can_work(wallet), "a second shift waits for a new day")
	_int(wallet.day, 1, "a shift turns the town clock")
	var second := TownService.work(wallet, 10)
	_expect(not bool(second.get("done", false)), "a second shift is refused")
	_int(wallet.purse.copper, 20, "the refused shift pays nothing")
	_int(wallet.day, 1, "a refused shift turns no clock")

	# A shift is a day of work, so the shares pay with it.
	var owner := TownSave.new()
	owner.shares = {str(TownMap.Kind.SMITH): 10}
	var day := TownService.work(owner, 10)
	var want := Enterprise.day_pay(owner.shares, TownMap.Kind.SMITH)
	_int(int(day.get("pay", 0)), 20, "the shift pays its own coin")
	_int(int(day.get("shares", 0)), want, "the day pays the share too")
	_int(owner.purse.copper, 20 + want, "both lots of coin land in the purse")
	_expect(String(day.get("text", "")).contains("shares pay"), "the line names the share's pay")


## A gold piece a throw: 15 or better pays 3 gp, 10 or better pays the stake back,
## and anything lower loses it.
func _test_wager() -> void:
	var win := TownSave.new()
	win.purse = Purse.new(1000)
	var won := TownService.wager(win, 15)
	_expect(bool(won.get("done", false)), "a throw is made")
	_int(int(won.get("win", 0)), 200, "a 15 leaves the party 2 gp up")
	_int(win.purse.copper, 1200, "the win lands in the purse")
	_int(TownService.wager(win, 20)["win"], 200, "a 20 pays the same as a 15")
	_int(win.purse.copper, 1400, "a second win lands too")

	var push := TownSave.new()
	push.purse = Purse.new(1000)
	_int(int(TownService.wager(push, 10)["win"]), 0, "a 10 is a push")
	_int(push.purse.copper, 1000, "a push leaves the purse as it was")

	var lose := TownSave.new()
	lose.purse = Purse.new(1000)
	_int(int(TownService.wager(lose, 9)["win"]), -100, "a 9 loses the stake")
	_int(lose.purse.copper, 900, "the lost stake leaves the purse")

	var thin := TownSave.new()
	thin.purse = Purse.new(50)
	var nothing := TownService.wager(thin, 20)
	_expect(not bool(nothing.get("done", false)), "a light purse cannot make the throw")
	_int(thin.purse.copper, 50, "the refused throw keeps the coin")


## A drill costs 2 gp a hero.
func _test_train_cost() -> void:
	_int(TownService.cost2(TownMap.Kind.ARMOURY, 4), 800, "a party of four trains for 8 gp")
	_int(TownService.cost2(TownMap.Kind.ARMOURY, 0), 0, "no hero, no price")
	_int(TownService.cost2(TownMap.Kind.DOCKS, 4), 0, "a shift costs nothing")
	_int(TownService.cost2(TownMap.Kind.TAVERN, 4), 100, "a wager costs the stake")


## A party that already carries the drill's guard is not drilled twice: the coin
## would buy nothing.
func _test_drilled() -> void:
	_expect(not TownService.drilled([]), "an empty party is never drilled")
	var party: Array = [Character.new(), Character.new()]
	_expect(not TownService.drilled(party), "heroes with no guard are not drilled")
	party[0].guard = TownService.TRAIN_GUARD
	_expect(not TownService.drilled(party), "one drilled hero is not the whole party")
	party[1].guard = TownService.TRAIN_GUARD
	_expect(TownService.drilled(party), "a party where every hero carries the guard is drilled")
	party[1].guard = TownService.TRAIN_GUARD + 2
	_expect(TownService.drilled(party), "a stronger guard counts as drilled too")


## The counters show the action, it moves the coin and the party, and the way home
## starts a new day.
func _test_view() -> void:
	_clear()
	var builder := PartyBuilder.new()
	builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		PartyBuilder.classes()[0],
		"Borin",
		load("res://content/items/longsword.tres") as ItemData,
	)
	_expect(SaveGame.save_party(builder.members, PARTY), "the party file is written")
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	var town: Node = main.get_node("%TownView")
	town.town_path = TOWN
	town.party_path = PARTY
	main.get_node("%ExploreView").town_path = TOWN
	main.get_node("%ExploreView").party_path = PARTY
	await process_frame
	var wallet := TownSave.new()
	wallet.purse = Purse.new(5000)
	_expect(wallet.write(TOWN), "the town file is written")
	town._read_wallet()

	# The armoury: the drill is shown, and it costs 2 gp for the one hero.
	var armoury := _counter(town, TownMap.Kind.ARMOURY)
	_expect(armoury >= 0, "the town has an armoury")
	if armoury >= 0:
		town._open_service(armoury)
		var second: Button = town.get_node("%Act2")
		_expect(second.visible, "the armoury shows a second action")
		_expect(second.text.begins_with("Train the party"), "the drill is named (%s)" % second.text)
		second.pressed.emit()
		await process_frame
		_int(town.wallet.purse.copper, 4800, "the drill takes 2 gp for the one hero")
		var save := SaveGame.new()
		save.load_party(PARTY)
		_expect(save.members[0].guard == TownService.TRAIN_GUARD, "the drill sets a guard of 1")
		_expect(String(town._service_note.text).contains("armour class"), "the counter says what the drill gave")
		# A second drill takes no coin and says why.
		second.pressed.emit()
		await process_frame
		_int(town.wallet.purse.copper, 4800, "a second drill takes no coin")
		_expect(
			String(town._service_note.text).contains("already drilled"),
			"the counter says the party is already drilled (%s)" % town._service_note.text
		)
		town._close_service()

	# The temple: no second action.
	var temple := _counter(town, TownMap.Kind.TEMPLE)
	if temple >= 0:
		town._open_service(temple)
		_expect(not (town.get_node("%Act2") as Button).visible, "the temple shows no second action")
		town._close_service()

	# The docks: one shift pays, and the second waits for a new day.
	var docks := _counter(town, TownMap.Kind.DOCKS)
	_expect(docks >= 0, "the town has docks")
	if docks >= 0:
		town._open_service(docks)
		var second: Button = town.get_node("%Act2")
		_expect(second.visible, "the docks show a second action")
		_expect(
			String(town._service_line.text).contains("A shift is a day of work"),
			"the docks' counter says a shift is a day (%s)" % town._service_line.text
		)
		_expect(
			String(town._service_line.text).contains("new shift comes"),
			"the docks' counter says when a new shift comes"
		)
		_expect(
			String(town._service_line.text).contains("Day 1"),
			"the docks' counter shows the day"
		)
		_expect(
			String(second.tooltip_text).contains("dungeon"),
			"the shift's button names the new shift too"
		)
		var before: int = town.wallet.purse.copper
		second.pressed.emit()
		await process_frame
		var paid: int = town.wallet.purse.copper - before
		_expect(paid >= 11 and paid <= 20, "the shift pays 11 cp to 20 cp (%d)" % paid)
		_expect(second.disabled, "the docks offer no second shift today")
		_expect(String(town._service_note.text).contains("quay"), "the counter says the shift was worked")
		_int(town.wallet.shifts, 1, "the day's shift is spent")
		_int(town.wallet.day, 1, "the shift turned the town clock")
		town._close_service()

	# The tavern: a throw moves the coin by the stake or the win.
	var tavern := _counter(town, TownMap.Kind.TAVERN)
	if tavern >= 0:
		town._open_service(tavern)
		var before: int = town.wallet.purse.copper
		var shifts: int = town.wallet.shifts
		(town.get_node("%Act2") as Button).pressed.emit()
		await process_frame
		var moved: int = town.wallet.purse.copper - before
		_expect(
			moved == 200 or moved == 0 or moved == -100,
			"a throw moves the coin by a win, a push or the stake (%d)" % moved
		)
		_int(town.wallet.shifts, shifts, "a wager spends no shift")
		town._close_service()

	# The way home starts a new day, so the docks open again. The clock turns it even
	# with nothing built at the frontier.
	var day_before: int = town.wallet.day
	main._on_town_gate()
	await process_frame
	var after := TownSave.new()
	after.load_town(TOWN)
	_int(after.shifts, 0, "the way home starts a new day")
	_int(after.day, day_before + 1, "the way home turns the clock once, with no building at the frontier")
	if docks >= 0:
		town._open_service(docks)
		_expect(not (town.get_node("%Act2") as Button).disabled, "the shift is open again after a trip below")

	main.queue_free()
	await process_frame


## The index of the first building of this kind, or -1.
func _counter(town: Node, kind: int) -> int:
	for i in town.map.building_count():
		if int(town.map.building(i)["kind"]) == kind:
			return i
	return -1


func _clear() -> void:
	for path in [TOWN, PARTY]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    %s (%d)" % [label, got])
	else:
		_failures += 1
		printerr("  FAIL  %s: got %d, want %d" % [label, got, want])
