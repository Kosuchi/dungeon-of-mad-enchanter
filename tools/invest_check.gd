extends SceneTree
## Checks the share a party can buy of a town business (PLAN.md, M4): the price of
## a tenth, the half it may not pass, the small daily pay, the file, and the day
## the party is paid when it walks home from the dungeon.
##
## Run headless: godot --headless --path . --script res://tools/invest_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const SCRATCH := "user://invest_check.json"
const PARTY := "user://invest_check_party.json"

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
	_test_price()
	_test_buy()
	_test_half()
	_test_day()
	_test_no_trade()
	_test_file()
	_test_stock()
	await _test_payout()
	_clear()
	print("")
	if _failures == 0:
		print("INVEST CHECK PASSED")
		quit(0)
	else:
		printerr("INVEST CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## A tenth costs twenty days of the whole takings, so the coin comes back slowly.
func _test_price() -> void:
	var smith: int = TownMap.Kind.SMITH
	_expect(Enterprise.can_invest(smith), "the smith is a trade")
	_expect(Enterprise.step_price(smith) == Enterprise.takings(smith) * 20, "a tenth costs 20 days of takings")
	_expect(Enterprise.takings(smith) > 0, "the smith takes coin")


## One purchase takes the coin and gives a tenth.
func _test_buy() -> void:
	var shares := {}
	var purse := Purse.new(5000)
	var result := Enterprise.buy(shares, purse, TownMap.Kind.SMITH, "Harl's Forge")
	_expect(bool(result.get("done", false)), "a rich purse buys a tenth")
	_int(Enterprise.owned(shares, TownMap.Kind.SMITH), 10, "the party owns a tenth")
	_int(purse.copper, 5000 - Enterprise.step_price(TownMap.Kind.SMITH), "the coin left the purse")
	_expect(String(result.get("text", "")).contains("10%"), "the line names the tenth")

	var thin := Purse.new(10)
	var nothing := Enterprise.buy({}, thin, TownMap.Kind.SMITH, "Harl's Forge")
	_expect(not bool(nothing.get("done", false)), "a light purse buys nothing")
	_int(thin.copper, 10, "a refused purchase keeps the coin")


## The party never owns more than half of a business.
func _test_half() -> void:
	var shares := {}
	var purse := Purse.new(1000000)
	for i in Enterprise.MAX_SHARE / Enterprise.STEP:
		Enterprise.buy(shares, purse, TownMap.Kind.SMITH, "Harl's Forge")
	_int(Enterprise.owned(shares, TownMap.Kind.SMITH), 50, "five tenths are half the trade")
	_expect(
		not Enterprise.can_buy(shares, TownMap.Kind.SMITH, purse),
		"half is the most the party may own, even with the coin in hand"
	)
	var extra := Enterprise.buy(shares, purse, TownMap.Kind.SMITH, "Harl's Forge")
	_expect(not bool(extra.get("done", false)), "a sixth tenth is refused")
	_int(Enterprise.owned(shares, TownMap.Kind.SMITH), 50, "the share stays at half")


## A day pays the party its part of the takings, and only for what it owns.
func _test_day() -> void:
	var wallet := TownSave.new()
	_expect(int(Enterprise.day(wallet).get("paid", 0)) == 0, "no share pays nothing")
	wallet.shares = {"0": 20}
	var before := wallet.purse.copper
	var paid := Enterprise.day(wallet)
	var want := Enterprise.takings(TownMap.Kind.SMITH) * 20 / 100
	_int(int(paid.get("paid", 0)), want, "a fifth of the smith pays a fifth of the takings")
	_int(wallet.purse.copper, before + want, "the coin lands in the purse")
	_expect(String(paid.get("text", "")) != "", "the day says what it paid")
	_expect(
		want < Enterprise.step_price(TownMap.Kind.SMITH),
		"a day pays far less than the share cost"
	)


## The temple and the city hall take no coin for their work, so they are no trade.
func _test_no_trade() -> void:
	_expect(not Enterprise.can_invest(TownMap.Kind.TEMPLE), "the temple is no trade")
	_expect(not Enterprise.can_invest(TownMap.Kind.CITY_HALL), "the city hall is no trade")
	_expect(not Enterprise.can_buy({}, TownMap.Kind.TEMPLE, Purse.new(100000)), "no coin goes into the temple")
	_int(Enterprise.step_price(TownMap.Kind.TEMPLE), 0, "a temple share costs nothing because it is no trade")


## The town file keeps the shares.
func _test_file() -> void:
	var wallet := TownSave.new()
	wallet.purse = Purse.new(1000)
	wallet.shares = {"0": 20, "2": 10}
	_expect(wallet.write(SCRATCH), "the town file is written")
	var back := TownSave.new()
	back.load_town(SCRATCH)
	_int(Enterprise.owned(back.shares, TownMap.Kind.SMITH), 20, "the smith share comes back")
	_int(Enterprise.owned(back.shares, TownMap.Kind.GENERAL), 10, "the store share comes back")
	_int(back.purse.copper, 1000, "the purse comes back")


## The counters the shares belong to have more on their shelves now.
func _test_stock() -> void:
	_expect(_sells(TownMap.Kind.SMITH, "Handaxe"), "the smith sells a handaxe")
	_expect(_sells(TownMap.Kind.GENERAL, "Jug of ale"), "the general store sells ale")
	_expect(_sells(TownMap.Kind.GENERAL, "Bedroll"), "the general store sells a bedroll")
	_expect(_sells(TownMap.Kind.TAVERN, "Stew and bread"), "the tavern sells stew")
	_expect(_sells(TownMap.Kind.WIZARD, "Scroll of shield"), "the wizard sells a scroll of shield")
	_expect(_sells(TownMap.Kind.ALCHEMIST, "Lesser healing potion"), "the alchemist sells a lesser draught")
	_expect(_sells(TownMap.Kind.MARKET, "Silver cup"), "the market takes a silver cup")


## The way home from the dungeon pays the day. The party walks back through the
## Mad Enchanter's Gate, and the shares pay once for that trip.
func _test_payout() -> void:
	_clear()
	if FileAccess.file_exists(PARTY):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PARTY))
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	var town: Node = main.get_node("%TownView")
	# The check never reads or writes the player's own town file.
	town.town_path = SCRATCH
	main.get_node("%ExploreView").town_path = SCRATCH
	main.get_node("%ExploreView").party_path = PARTY
	await process_frame

	# A party that owns no share is paid nothing on the way home.
	var wallet := TownSave.new()
	wallet.purse = Purse.new(1000)
	_expect(wallet.write(SCRATCH), "the town file is written for the trip home")
	main._on_town_gate()
	await process_frame
	_int(_wallet().purse.copper, 1000, "a party with no share is paid nothing on the way home")
	_expect(not _has_line(main, "shares pay"), "the log says nothing about shares when there are none")

	# A tenth of the smith pays its day when the party walks in from the dungeon.
	wallet = TownSave.new()
	wallet.purse = Purse.new(1000)
	wallet.shares = {str(TownMap.Kind.SMITH): 10}
	_expect(wallet.write(SCRATCH), "the town file holds the share")
	var want := Enterprise.day_pay(wallet.shares, TownMap.Kind.SMITH)
	_expect(want > 0, "a tenth of the smith pays something")
	main._on_town_gate()
	await process_frame
	var after := _wallet()
	_int(after.purse.copper, 1000 + want, "the way home pays the share into the purse")
	_int(Enterprise.owned(after.shares, TownMap.Kind.SMITH), 10, "the share is kept in the file")
	_expect(_has_line(main, "shares pay"), "the log says what the shares paid")
	_expect(_has_line(main, "from the smith"), "the log names the trade that paid")

	# One trip home pays one day, so a second trip pays another.
	main._on_town_gate()
	await process_frame
	_int(
		_wallet().purse.copper, 1000 + want * 2,
		"a second trip home pays a second day, and no more"
	)

	main.queue_free()
	await process_frame


## True when the log holds a line with this text in it.
func _has_line(main: Node, part: String) -> bool:
	var log_node: MessageLog = main.get_node("%MessageLog")
	for line in log_node.get_lines():
		if String(line).contains(part):
			return true
	return false


## The town file as it stands on disk.
func _wallet() -> TownSave:
	var wallet := TownSave.new()
	wallet.load_town(SCRATCH)
	return wallet


## True when the counter of this kind has an item of this name on its shelves.
func _sells(kind: int, name: String) -> bool:
	var shop := Shop.new("", "", "", TownShops.stock(kind), 1.0, 0.5)
	for item in shop.items():
		if item.display_name == name:
			return true
	return false


func _clear() -> void:
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	if FileAccess.file_exists(PARTY):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PARTY))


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
