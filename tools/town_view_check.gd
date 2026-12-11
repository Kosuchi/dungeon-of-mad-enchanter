extends SceneTree
## Checks the town: the map, the counters, the coin and the town view itself.
##
## Run headless: godot --headless --path . --script res://tools/town_view_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const TOWN_SCENE := preload("res://scenes/town/town_view.tscn")
const SCRATCH := "user://town_view_check.json"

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
	_test_map()
	_test_counters()
	_test_purse_and_shop()
	_test_services()
	_test_bounty()
	_test_wallet_file()
	await _test_view()
	_clear()
	print("")
	if _failures == 0:
		print("TOWN VIEW CHECK PASSED")
		quit(0)
	else:
		print("TOWN VIEW CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _test_map() -> void:
	var map := TownMap.new()
	_expect(map.building_count() == 14, "the town has fourteen buildings (%d)" % map.building_count())
	_expect(map.is_open(map.start), "the party starts on the docks")
	var kinds := {}
	var missing: Array[String] = []
	for i in map.building_count():
		var building := map.building(i)
		kinds[int(building["kind"])] = true
		if map.door_at(building["door"]) != i:
			missing.append(String(building["name"]))
		if map.is_open(building["door"]) == false:
			missing.append(String(building["name"]) + " door")
	_expect(missing.is_empty(), "every door names its building (%s)" % ", ".join(missing))
	_expect(kinds.size() == 14, "every kind of building is in town (%d)" % kinds.size())
	_expect(_reachable(map), "the party can walk every street cell from the square")


## Flood fill from the start over open cells, the same rule the walker uses.
func _reachable(map: TownMap) -> bool:
	var seen := {map.start: true}
	var queue: Array[Vector2i] = [map.start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if seen.has(next) or not map.is_open(next):
				continue
			seen[next] = true
			queue.append(next)
	for y in map.height:
		for x in map.width:
			var cell := Vector2i(x, y)
			if map.is_open(cell) and not seen.has(cell):
				return false
	return true


func _test_counters() -> void:
	var map := TownMap.new()
	for i in map.building_count():
		var building := map.building(i)
		var shop := TownShops.for_building(building)
		_expect(
			shop.display_name == String(building["name"]) and shop.keeper == String(building["keeper"]),
			"%s keeps its name and keeper" % building["name"],
		)
		for path in shop.stock:
			var item := load(path) as ItemData
			_expect(item != null and item.price_cp > 0, "%s stock loads and is priced" % shop.display_name)
			break
	var smith := _shop(TownMap.Kind.SMITH)
	_expect(not smith.items().is_empty(), "the smith has goods to sell")
	var weapons := 0
	var potions := 0
	for item in smith.items():
		if item.damage != "":
			weapons += 1
		if item.kind == "potion":
			potions += 1
	_expect(weapons > 0 and potions == 0, "the smith sells weapons and no potions")
	_expect(not _shop(TownMap.Kind.ENCHANTER).items().is_empty(), "the enchanter sells magic")
	_expect(_shop(TownMap.Kind.CITY_HALL).stock.is_empty(), "the city hall sells nothing")
	_expect(not _shop(TownMap.Kind.PAWN).stock.is_empty(), "the pawn shop buys and sells")


func _shop(kind: int) -> Shop:
	var map := TownMap.new()
	for i in map.building_count():
		if int(map.building(i)["kind"]) == kind:
			return TownShops.for_building(map.building(i))
	return Shop.new()


func _test_purse_and_shop() -> void:
	var purse := Purse.new(1000)
	_expect(purse.text() == "10 gp", "ten gold reads as 10 gp (%s)" % purse.text())
	_expect(Purse.new(0).text() == "no coin", "an empty purse says no coin")
	_expect(not purse.spend(1001), "a purse cannot pay more than it holds")
	_expect(purse.copper == 1000, "a refused payment moves no coin")
	_expect(purse.spend(120) and purse.copper == 880, "a payment takes the right coin")
	purse.add(20)
	_expect(purse.copper == 900, "coin comes back in")

	var dagger := load("res://content/items/dagger.tres") as ItemData
	var shop := _shop(TownMap.Kind.SMITH)
	_expect(shop.price(dagger) == dagger.price_cp, "the smith charges the book price for a dagger")
	_expect(shop.sell_price(dagger) == floori(float(dagger.price_cp) * 0.5), "the smith buys back at half")
	var stash: Array = []
	var before := purse.copper
	_expect(shop.buy(purse, dagger, stash), "the party buys a dagger")
	_expect(purse.copper == before - shop.price(dagger), "buying takes the price")
	_expect(stash.size() == 1, "the bought item lands in the bag")
	var paid := shop.sell(purse, dagger)
	_expect(paid == shop.sell_price(dagger) and purse.copper == before - shop.price(dagger) + paid, "selling pays back")
	var empty := Purse.new(0)
	_expect(not shop.buy(empty, dagger, []), "an empty purse buys nothing")


func _test_services() -> void:
	_expect(TownService.action(TownMap.Kind.TEMPLE) == "Mend the party", "the temple mends")
	_expect(TownService.action(TownMap.Kind.SMITH) == "", "the smith has no service button")
	_expect(TownService.cost(TownMap.Kind.TEMPLE, 4) == 400, "a mending for four heroes costs 4 gp")
	_expect(TownService.cost(TownMap.Kind.INN, 4) == 80, "a bed for four heroes costs 8 sp")
	_expect(TownService.mends(TownMap.Kind.INN) and not TownService.mends(TownMap.Kind.SMITH), "the inn mends, the smith does not")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_expect(TownService.line(TownMap.Kind.TAVERN, rng) != "", "the tavern has news")
	_expect(TownService.line(TownMap.Kind.SMITH, rng) == "", "the smith has no line")


## The notices the city hall puts up: each has words and a pay, and they come
## round again after the last one.
func _test_bounty() -> void:
	_expect(TownService.bounty_count() >= 4, "the hall has notices (%d)" % TownService.bounty_count())
	var all_good := true
	for i in TownService.bounty_count():
		var bounty := TownService.bounty(i)
		if String(bounty["text"]) == "" or TownService.bounty_reward(i) <= 0:
			all_good = false
	_expect(all_good, "every notice has words and a pay")
	_expect(
		TownService.next_bounty(TownService.bounty_count() - 1) == 0,
		"the notices come round again after the last one",
	)


func _test_wallet_file() -> void:
	var missing := TownSave.new()
	missing.load_town(SCRATCH)
	_expect(missing.status == TownSave.Status.MISSING, "a missing wallet file is reported")
	_expect(missing.purse.copper == 0 and missing.stash.is_empty(), "a missing wallet file is empty")
	var wallet := TownSave.new()
	wallet.purse = Purse.new(4321)
	wallet.stash = ["res://content/items/dagger.tres"]
	wallet.bounty_index = 2
	wallet.bounty_taken = true
	_expect(wallet.write(SCRATCH), "the wallet saves")
	var back := TownSave.new()
	back.load_town(SCRATCH)
	_expect(back.status == TownSave.Status.OK, "the wallet loads")
	_expect(back.purse.copper == 4321, "the coin survives the round trip (%d)" % back.purse.copper)
	_expect(back.stash.size() == 1, "the bag survives the round trip")
	_expect(back.bounty_index == 2 and back.bounty_taken, "the notice survives the round trip")
	var broken := FileAccess.open(SCRATCH, FileAccess.WRITE)
	broken.store_string("{not json")
	broken.close()
	var bad := TownSave.new()
	bad.load_town(SCRATCH)
	_expect(bad.status == TownSave.Status.CORRUPT, "a damaged wallet file is reported")


## The view itself: a doorstep opens its counter, the counter sells, Escape closes.
func _test_view() -> void:
	_clear()
	_view = TOWN_SCENE.instantiate()
	root.add_child(_view)
	await process_frame
	_view.town_path = SCRATCH
	_view.party_path = "user://town_view_check_party.json"
	_view.wallet = TownSave.new()
	_view._write_wallet()
	var map: TownMap = _view.map
	_expect(_view.get_node("%Directory").get_child_count() == 14, "the directory lists every place")
	_test_distance(_view)
	var smith := -1
	for i in map.building_count():
		if int(map.building(i)["kind"]) == TownMap.Kind.SMITH:
			smith = i
	_expect(smith >= 0, "the town has a smith")
	if smith < 0:
		return
	_view.walker.cell = map.building(smith)["door"]
	_view.walker.facing = DungeonWalker.Facing.EAST
	_view._apply("")
	_expect(not _view._service.visible, "walking onto a doorstep does not stop the party")
	_expect(
		String(_view._status.text).contains("Press E"),
		"the doorstep says how to go in (%s)" % _view._status.text,
	)
	_view._input(_key(KEY_E))
	_expect(_view._service.visible, "E at the doorstep opens the counter")
	_expect(_view._shop != null and _view._shop.display_name == String(map.building(smith)["name"]), "the counter is the smith's")
	var dagger := load("res://content/items/dagger.tres") as ItemData
	_view.wallet.purse.add(1000)
	_view._buy(dagger)
	_expect(_view.wallet.purse.copper == 1000 - _view._shop.price(dagger), "the counter takes the price")
	_expect(_view.wallet.stash.has("res://content/items/dagger.tres"), "the bought dagger is in the bag")
	var spend: int = _view.wallet.purse.copper
	_view._sell(_view.wallet.stash.size() - 1)
	_expect(_view.wallet.purse.copper > spend, "selling puts coin back")
	_view._input(_key(KEY_ESCAPE))
	_expect(not _view._service.visible, "Escape closes the counter")
	await _test_hall(_view, map)
	_view.queue_free()
	await process_frame


## The town keeps its distance: a sky, fog in the same colour, and land past the
## map edge, so the view never ends at an empty edge.
func _test_distance(view: Node) -> void:
	var environment: Environment = null
	var far_land := 0.0
	for child in view.get_node("%World").get_children():
		if child is WorldEnvironment:
			environment = (child as WorldEnvironment).environment
		elif child is MeshInstance3D and (child as MeshInstance3D).mesh is PlaneMesh:
			far_land = maxf(far_land, ((child as MeshInstance3D).mesh as PlaneMesh).size.x)
	_expect(environment != null, "the town has a sky and fog")
	if environment == null:
		return
	_expect(environment.background_mode == Environment.BG_SKY, "the town background is a sky")
	var sky_material: ProceduralSkyMaterial = null
	if environment.sky != null:
		sky_material = environment.sky.sky_material as ProceduralSkyMaterial
	_expect(sky_material != null, "the sky has a material")
	_expect(environment.fog_enabled, "the town air has fog")
	if sky_material != null:
		_expect(
			sky_material.sky_horizon_color == environment.fog_light_color,
			"the sky and the fog share one haze colour",
		)
	_expect(far_land > view.map.width * 2.0, "land reaches past the map edge (%.0f cells)" % far_land)


## The city hall pays on the next visit, and only one job stands at a time.
func _test_hall(view: Node, map: TownMap) -> void:
	var hall := -1
	for i in map.building_count():
		if int(map.building(i)["kind"]) == TownMap.Kind.CITY_HALL:
			hall = i
	_expect(hall >= 0, "the town has a city hall")
	if hall < 0:
		return
	view.wallet.purse = Purse.new(0)
	view.wallet.bounty_index = 0
	view.wallet.bounty_taken = false
	view._write_wallet()
	view._open_service(hall)
	var offered := String(view._service_line.text)
	_expect(offered.contains("Notice:"), "the hall offers one notice (%s)" % offered)
	_expect(
		offered.contains(Treasure.coins_text(TownService.bounty_reward(0))),
		"the notice names its pay",
	)
	_expect(view.wallet.purse.copper == 0, "a first visit pays nothing")
	view._act()
	_expect(view.wallet.bounty_taken, "taking the job marks it taken")
	var saved := TownSave.new()
	saved.load_town(SCRATCH)
	_expect(saved.bounty_taken, "the taken job is written to the file")
	# The clerk pays for work below, not for walking the counter again.
	view._open_service(hall)
	_expect(view.wallet.purse.copper == 0, "a visit without work below pays nothing")
	_expect(String(view._service_note.text).contains("work done below"), "the clerk asks for work below")
	view.wallet.bounty_ready = true
	view._write_wallet()
	view._open_service(hall)
	_expect(
		view.wallet.purse.copper == TownService.bounty_reward(0),
		"the next visit pays the reward (%d copper)" % view.wallet.purse.copper,
	)
	_expect(not view.wallet.bounty_taken, "the paid job is closed")
	_expect(view.wallet.bounty_index == 1, "the hall puts up the next notice")
	_expect(String(view._service_line.text) != offered, "the new notice is a different one")
	var paid: int = view.wallet.purse.copper
	view._open_service(hall)
	_expect(view.wallet.purse.copper == paid, "a third visit pays nothing")


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _clear() -> void:
	for path in [SCRATCH, "user://town_view_check_party.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
