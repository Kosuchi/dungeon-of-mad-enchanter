extends SceneTree
## Checks the frontier in the Shadow Woods (PLAN.md, M5): the deed, the settlers,
## the buildings, the file and the panel in the woods.
##
## Run headless: godot --headless --path . --script res://tools/frontier_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const TOWN_SCENE := preload("res://scenes/town/town_view.tscn")
const MAIN := preload("res://scenes/main.tscn")
const SCRATCH := "user://frontier_check.json"
const PARTY := "user://frontier_check_party.json"

var _failures := 0
var _started := false
var _view: Node


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	_test_catalogue()
	_test_cost()
	_test_settlers()
	_test_build()
	_test_work()
	_test_cart()
	_test_save()
	_test_grant()
	await _test_view()
	await _test_deep_grant()
	_clear()
	print("")
	if _failures == 0:
		print("FRONTIER CHECK PASSED")
		quit(0)
	else:
		print("FRONTIER CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Every building has a name, a price, its settlers, its upkeep, what it brings and
## a requirement that exists.
func _test_catalogue() -> void:
	_expect(Frontier.BUILDINGS.size() == 6, "the frontier has six buildings")
	var ids := {}
	var names := {}
	var makers := 0
	for entry in Frontier.BUILDINGS:
		var id := String(entry["id"])
		ids[id] = true
		names[String(entry["name"])] = true
		_expect(int(entry["cost"]) > 0, "%s has a price" % id)
		_expect(int(entry["settlers"]) >= 0, "%s names its settlers" % id)
		_expect(int(entry["upkeep"]) >= 0, "%s names its upkeep" % id)
		var makes := String(entry["makes"])
		if makes != "":
			makers += 1
			_expect(not Frontier.material(makes).is_empty(), "%s brings a material the town buys" % id)
			_expect(int(entry["rate"]) > 0, "%s says how much it brings" % id)
		var needs := String(entry["needs"])
		_expect(
			needs == "" or not Frontier.building(needs).is_empty(),
			"%s needs a building that exists" % id,
		)
		_expect(String(entry["text"]) != "", "%s says what it does" % id)
	_expect(ids.size() == 6, "every building has its own id")
	_expect(names.size() == 6, "every building has its own name")
	_expect(makers >= 4, "most buildings bring a material (%d of 6)" % makers)
	_expect(Frontier.MATERIALS.size() == 4, "the frontier has four materials")
	for id in Frontier.MATERIALS:
		_expect(int(Frontier.material(id)["price"]) > 0, "the town buys %s" % id)
	for wanted in ["palisade", "lodgings", "woodcutter", "hunters_lodge", "farm", "quarry"]:
		_expect(ids.has(wanted), "the frontier has a %s" % wanted)


## The woodcutters cut the price of every later building.
func _test_cost() -> void:
	_expect(Frontier.cost("palisade", []) == 6000, "the palisade costs 60 gp")
	_expect(Frontier.cost("palisade", ["woodcutter"]) == 5000, "one hut takes 10 gp off")
	_expect(Frontier.cost("palisade", ["woodcutter", "woodcutter"]) == 4000, "two huts take 20 gp off")
	var many: Array[String] = []
	for i in 9:
		many.append("woodcutter")
	_expect(Frontier.cost("palisade", many) == Frontier.CHEAPEST, "the price stops at 10 gp")


## The settlers at work and the settlers with no work.
func _test_settlers() -> void:
	_expect(Frontier.workers([]) == 0, "no building works no settler")
	_expect(Frontier.workers(["woodcutter", "hunters_lodge"]) == 2, "two working buildings use two settlers")
	_expect(Frontier.free_settlers(4, ["woodcutter"]) == 3, "one hut leaves three settlers")
	_expect(Frontier.free_settlers(1, ["woodcutter"]) == 0, "no settler goes below zero")


## The rules of building: the requirement, the price, the settlers and the record.
func _test_build() -> void:
	var purse := Purse.new(20000)
	var built: Array[String] = []
	_expect(not Frontier.can_build("lodgings", built, purse, 4), "the lodgings wait for the palisade")
	_expect(Frontier.missing(built, "lodgings") == "palisade", "the lodgings name the palisade")
	_expect(Frontier.can_build("palisade", built, purse, 0), "the palisade needs no settler")
	var result := Frontier.build("palisade", built, purse, 0)
	_expect(bool(result["done"]), "the palisade goes up")
	_expect(purse.copper == 14000, "the palisade takes 60 gp (%d)" % purse.copper)
	_expect(built.has("palisade"), "the palisade is recorded")
	_expect(not Frontier.can_build("palisade", built, purse, 4), "a building stands once")
	_expect(not Frontier.can_build("woodcutter", built, purse, 0), "a hut needs a settler")
	_expect(Frontier.can_build("woodcutter", built, purse, 1), "a settler can work a hut")
	var before := purse.copper
	result = Frontier.build("lodgings", built, purse, 1)
	_expect(int(result["followers"]) == 3, "the lodgings bring two more settlers")
	_expect(purse.copper == before - 4000, "the lodgings take 40 gp")
	var poor := Purse.new(100)
	_expect(not Frontier.can_build("hunters_lodge", built, poor, 9), "a short purse builds nothing")
	_expect(
		not bool(Frontier.build("hunters_lodge", built, poor, 9).get("done", false)),
		"a short purse pays nothing",
	)
	_expect(poor.copper == 100, "a failed build takes no coin")


## A day of work: the material, the rent and the upkeep of the buildings.
func _test_work() -> void:
	var wallet := TownSave.new()
	wallet.built.append("palisade")
	wallet.built.append("lodgings")
	wallet.built.append("woodcutter")
	wallet.followers = Frontier.SETTLERS
	wallet.purse = Purse.new(1000)
	var day := Frontier.work(wallet)
	TownClock.turn(wallet)
	_expect(bool(day["done"]), "a built frontier works a day")
	_expect(int(wallet.stock.get("timber", 0)) == 4, "a woodcutter's hut brings four timber")
	_expect(int(day["tax"]) == 120, "the lodgings bring 1 gp 2 sp of rent")
	_expect(int(day["upkeep"]) == 130, "the three buildings ask 1 gp 3 sp of upkeep")
	_expect(wallet.purse.copper == 990, "the day moves the coin by the rent less the upkeep")
	_expect(wallet.day == 1, "a day passes")
	_expect(String(day["text"]).contains("4 timber"), "the day names the timber")
	_expect(String(day["text"]).contains("rent"), "the day names the rent")
	# The store keeps what came before.
	Frontier.work(wallet)
	_expect(int(wallet.stock.get("timber", 0)) == 8, "a second day adds to the store")
	_expect(wallet.purse.copper == 980, "a second day moves the coin again")
	# A short purse pays what it can, and the day says so.
	var poor := TownSave.new()
	poor.built.append("palisade")
	poor.purse = Purse.new(10)
	var short := Frontier.work(poor)
	_expect(int(short["paid"]) == 10, "a short purse pays all it has")
	_expect(poor.purse.copper == 0, "the purse never goes below zero")
	_expect(String(short["text"]).contains("short"), "the day says the purse is short")
	# No building, no day.
	var bare := TownSave.new()
	_expect(not bool(Frontier.work(bare).get("done", true)), "a bare ground works no day")


## The cart takes a load of the store, and the town pays for it.
func _test_cart() -> void:
	var wallet := TownSave.new()
	wallet.stock = {"timber": 10, "meat": 5}
	_expect(Frontier.stock_units(wallet.stock) == 15, "the store counts its units")
	_expect(Frontier.load_cart(wallet) == 15, "the cart takes the whole store")
	_expect(Frontier.cart_units(wallet.cart) == 15, "the cart counts its units")
	_expect(int(wallet.stock.get("timber", 1)) == 0, "the loaded timber leaves the store")
	_expect(Frontier.cart_value(wallet.cart) == 550, "the load is worth its units (%d)" % Frontier.cart_value(wallet.cart))
	_expect(Frontier.sell_cart(wallet) == 550, "the town pays for the load")
	_expect(wallet.purse.copper == 550, "the coin goes into the purse")
	_expect(Frontier.cart_units(wallet.cart) == 0, "the cart is empty after the sale")
	# One load is twenty units, and the rest waits.
	var full := TownSave.new()
	full.stock = {"grain": 30}
	_expect(Frontier.load_cart(full) == Frontier.CART_LOAD, "a load is twenty units")
	_expect(int(full.stock.get("grain", 0)) == 10, "the rest of the grain waits in the store")
	_expect(Frontier.load_cart(full) == 0, "a full cart takes no more")


## The deed, the settlers and the buildings live in the town file.
func _test_save() -> void:
	var save := TownSave.new()
	save.purse = Purse.new(1234)
	save.deed = true
	save.followers = 6
	save.built = ["palisade", "woodcutter"]
	save.day = 3
	save.stock = {"timber": 8}
	save.cart = {"meat": 2}
	save.write(SCRATCH)
	var back := TownSave.new()
	back.load_town(SCRATCH)
	_expect(back.status == TownSave.Status.OK, "the frontier loads")
	_expect(back.deed, "the deed survives the round trip")
	_expect(back.followers == 6, "the settlers survive the round trip")
	_expect(back.built.size() == 2 and back.built.has("woodcutter"), "the buildings survive the round trip")
	_expect(back.day == 3, "the day survives the round trip")
	_expect(int(back.stock.get("timber", 0)) == 8, "the store survives the round trip")
	_expect(int(back.cart.get("meat", 0)) == 2, "the cart survives the round trip")
	# A file from before the frontier opens with no deed and no buildings.
	var old := FileAccess.open(SCRATCH, FileAccess.WRITE)
	old.store_string('{"version": 2, "purse": 500}')
	old.close()
	var older := TownSave.new()
	older.load_town(SCRATCH)
	_expect(older.status == TownSave.Status.OK, "an old town file still loads")
	_expect(not older.deed and older.followers == 0 and older.built.is_empty(), "an old town file has no frontier")
	_expect(older.day == 0 and older.stock.is_empty() and older.cart.is_empty(), "an old town file has no store")


## The council's gift comes once, and only a party without the deed gets it.
func _test_grant() -> void:
	var wallet := TownSave.new()
	wallet.purse = Purse.new(0)
	var said := Frontier.grant(wallet)
	_expect(said != "", "the gift names the ground")
	_expect(wallet.deed, "the gift grants the deed")
	_expect(wallet.followers == Frontier.SETTLERS, "the gift brings the settlers")
	_expect(Frontier.grant(wallet) == "", "the gift comes once")
	_expect(wallet.followers == Frontier.SETTLERS, "a second gift adds no settler")
	# The party is pointed at its new ground until something stands on it.
	var line := Frontier.pointer(wallet)
	_expect(line.contains("Shadow Woods Gate"), "the pointer names the gate (%s)" % line)
	_expect(line.contains("yours"), "the pointer says the ground is the party's")
	wallet.built.append("palisade")
	_expect(Frontier.pointer(wallet) == "", "a built frontier needs no pointer")
	var bare := TownSave.new()
	_expect(Frontier.pointer(bare) == "", "a party with no deed is not pointed anywhere")


## A deep level cleared at its boss grants the deed, the same way the city hall does.
func _test_deep_grant() -> void:
	_clear()
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	var explore: Node = main.get_node("%ExploreView")
	explore.party_path = PARTY
	explore.town_path = SCRATCH
	main.set_mode(main.Mode.EXPLORE)
	await process_frame
	explore._enter(2, true)
	await process_frame
	_expect(not _wallet().deed, "the party has no deed before the deep is cleared")
	# A plain room is not the level cleared.
	var plain := -1
	for room in explore._level.room_count():
		if explore._level.room_event(room) != "boss" and explore._level.encounter_at(room) == null:
			plain = room
			break
	_expect(plain >= 0, "the deep level has a quiet room")
	if plain >= 0:
		explore.clear_room(plain)
		_expect(not _wallet().deed, "a quiet room grants no ground")
	# The boss room is the level cleared.
	var boss := _room_with_event(explore._level, "boss")
	_expect(boss >= 0, "the deep level has a boss room")
	if boss >= 0:
		explore.clear_room(boss)
		var wallet := _wallet()
		_expect(wallet.deed, "clearing the deep boss grants the deed")
		_expect(wallet.followers == Frontier.SETTLERS, "clearing the deep boss brings the settlers")
	# A second deep level cleared adds no settlers.
	explore._enter(3, true)
	await process_frame
	var boss_two := _room_with_event(explore._level, "boss")
	if boss_two >= 0:
		explore.clear_room(boss_two)
		_expect(_wallet().followers == Frontier.SETTLERS, "a second cleared deep adds no settler")
	# The way home points the party at the ground it earned in the dungeon.
	main._on_town_gate()
	await process_frame
	var town: Node = main.get_node("%TownView")
	town.town_path = SCRATCH
	town._read_wallet()
	var hall := -1
	for i in town.map.building_count():
		if int(town.map.building(i)["kind"]) == TownMap.Kind.CITY_HALL:
			hall = i
	_expect(hall >= 0, "the town has a city hall")
	if hall >= 0:
		town._open_service(hall)
		_expect(
			String(town._service_line.text).contains("Shadow Woods Gate"),
			"the city hall points at the new ground (%s)" % town._service_line.text,
		)
	main.queue_free()
	await process_frame


## True when the world holds a sign with this text.
func _find_button(node: Node, text: String) -> Button:
	for child in node.get_children():
		var button := child as Button
		if button != null and button.text == text:
			return button
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _has_sign(node: Node, text: String) -> bool:
	for child in node.get_children():
		var sign := child as Label3D
		if sign != null and sign.text == text:
			return true
		if _has_sign(child, text):
			return true
	return false


func scene_spot(id: String) -> Vector2i:
	return _view.WOODS_SPOTS[id] as Vector2i


func _wallet() -> TownSave:
	var wallet := TownSave.new()
	wallet.load_town(SCRATCH)
	return wallet


func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


## The panel in the woods: the deed from the city hall, then the buildings.
func _test_view() -> void:
	_clear()
	_view = TOWN_SCENE.instantiate()
	root.add_child(_view)
	await process_frame
	_view.town_path = SCRATCH
	_view.party_path = PARTY
	_view.wallet = TownSave.new()
	_view._write_wallet()
	# No deed yet: the woods say where the deed comes from.
	_view._enter_woods()
	_expect(_view._service.visible, "the woods open the frontier panel")
	_expect(_view._goods_scroll.scroll_vertical == 0, "the build list starts at its top row")
	_expect(not _view.wallet.deed, "the party has no deed yet")
	_expect(
		String(_view._service_line.text).contains("city hall"),
		"the panel says where the deed comes from",
	)
	_expect(
		_view.get_node("%Goods").get_child_count() == 1,
		"the panel lists no building without a deed",
	)
	# A job done at the city hall earns the deed and the settlers.
	_view._leave_woods()
	var hall := -1
	for i in _view.map.building_count():
		if int(_view.map.building(i)["kind"]) == TownMap.Kind.CITY_HALL:
			hall = i
	_expect(hall >= 0, "the town has a city hall")
	if hall < 0:
		return
	_view.wallet.purse = Purse.new(20000)
	_view._open_service(hall)
	_view._act()
	# The clerk pays for work below: a won dungeon fight marks the notice as earned.
	_view.wallet.bounty_ready = true
	_view._write_wallet()
	_view._open_service(hall)
	_expect(_view.wallet.deed, "a job done earns the deed")
	_expect(_view.wallet.followers == Frontier.SETTLERS, "the deed brings the settlers")
	# The woods now build.
	_view._enter_woods()
	_expect(
		String(_view._service_line.text).contains("settlers"),
		"the panel counts the settlers",
	)
	_expect(
		_view.get_node("%Goods").get_child_count() == Frontier.BUILDINGS.size(),
		"the panel lists one short row a building (%d)" % _view.get_node("%Goods").get_child_count(),
	)
	# The price is not the whole cost: a row names the upkeep and the tooltip says
	# what the building brings in a day, before the party pays for it.
	var names_upkeep := false
	var names_timber := false
	var names_workers := false
	for child in _view.get_node("%Goods").get_children():
		var label := child.get_child(0) as Label
		if label == null:
			continue
		if label.text.contains("upkeep"):
			names_upkeep = true
		if String(child.tooltip_text).contains("4 timber"):
			names_timber = true
		if String(child.tooltip_text).contains("One settler works it"):
			names_workers = true
	_expect(names_upkeep, "a building row names its upkeep")
	_expect(names_timber, "the hut says what it brings in a day")
	_expect(names_workers, "the hut says how many settlers it needs")
	var before: int = _view.wallet.purse.copper
	var assets := _view.get_node("%World").get_child_count()
	_view._build_frontier("palisade")
	_expect(_view.wallet.built.has("palisade"), "the palisade stands")
	_expect(
		_view.get_node("%World").get_child_count() > assets,
		"the palisade shows in the woods (%d nodes)" % _view.get_node("%World").get_child_count(),
	)
	_expect(
		_view.wallet.purse.copper == before - Frontier.cost("palisade", []),
		"the palisade takes its price (%d)" % _view.wallet.purse.copper,
	)
	assets = _view.get_node("%World").get_child_count()
	_view._build_frontier("lodgings")
	_expect(
		_view.wallet.followers == Frontier.SETTLERS + Frontier.LODGINGS_SETTLERS,
		"the lodgings bring two more settlers",
	)
	_expect(
		_view.get_node("%World").get_child_count() > assets,
		"the lodgings show in the woods (%d nodes)" % _view.get_node("%World").get_child_count(),
	)
	_expect(
		not _view._woods.is_open(scene_spot("lodgings")),
		"the party walks round the lodgings",
	)
	_expect(
		_has_sign(_view.get_node("%World"), "Lodgings"),
		"the lodgings carry their name on a sign",
	)
	# The buildings are in the file, so they come back with the party.
	var saved := TownSave.new()
	saved.load_town(SCRATCH)
	_expect(saved.built.has("palisade") and saved.built.has("lodgings"), "the buildings are written to the file")
	_expect(saved.followers == _view.wallet.followers, "the settlers are written to the file")
	# The store fills the cart in the woods.
	_view.wallet.stock = {"timber": 4, "meat": 2}
	_view._write_wallet()
	_view._open_frontier()
	_expect(
		String(_view._service_line.text).contains("Store: 4 timber, 2 meat"),
		"the panel names the store",
	)
	_expect(_find_button(_view.get_node("%Goods"), "Load") != null, "the panel offers to load the cart")
	_view._load_cart()
	_expect(Frontier.cart_units(_view.wallet.cart) == 6, "the cart takes the store")
	# Back in town the counter closes and the town list comes back.
	_view._leave_woods()
	_expect(not _view._service.visible, "the town closes the frontier panel")
	_expect(_view.get_node("%Directory").get_child_count() == 14, "the town lists its places again")
	# The market buys the load the woods filled.
	_view._read_wallet()
	var market := -1
	for i in _view.map.building_count():
		if int(_view.map.building(i)["kind"]) == TownMap.Kind.MARKET:
			market = i
	_expect(market >= 0, "the town has a market")
	if market >= 0:
		var before_coin: int = _view.wallet.purse.copper
		var worth := Frontier.cart_value(_view.wallet.cart)
		_view._open_service(market)
		_expect(String(_view._service_line.text).contains("cart"), "the market names the cart")
		_view._act()
		_expect(_view.wallet.purse.copper == before_coin + worth, "the market pays for the load")
		_expect(Frontier.cart_units(_view.wallet.cart) == 0, "the cart is empty after the sale")
	_view.queue_free()
	await process_frame


func _clear() -> void:
	for path in [SCRATCH, PARTY]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label)
