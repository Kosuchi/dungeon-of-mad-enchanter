extends SceneTree
## Plays the frontier loop in a real window and takes pictures of it: the build
## list, the buildings up, a trip below, the day line, the loaded cart and the
## market sale. It also measures every row against the panel, so a row that
## clips fails here.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/frontier_picture.gd
## The pictures go to screenshots/frontier_*.png. Exit code 0 = pass.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://frontier_picture_party.json"
const WALLET := "user://frontier_picture_town.json"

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var town: Node = main.get_node("%TownView")
	var combat: Node = main.get_node("%CombatView")
	combat.party_path = SAVE
	town.party_path = SAVE
	town.town_path = WALLET
	var builder := PartyBuilder.new()
	builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		PartyBuilder.classes()[0],
		"Borin",
		load("res://content/items/longsword.tres") as ItemData,
	)
	SaveGame.save_party(builder.members, SAVE)
	main.set_mode(main.Mode.TOWN)
	town._read_wallet()
	town.wallet.deed = true
	town.wallet.followers = Frontier.SETTLERS
	town.wallet.purse = Purse.new(60000)
	town._write_wallet()
	for _frame in 30:
		await process_frame

	# The build list with nothing built: price, upkeep, settlers and the tooltip.
	town._enter_woods()
	town._open_frontier()
	await process_frame
	_measure_rows(town, "the build list")
	await _shot("res://screenshots/frontier_build.png")

	# Put the six buildings up through the panel's own action, one at a time.
	for entry in Frontier.BUILDINGS:
		town._build_frontier(String(entry["id"]))
		await process_frame
	_measure_rows(town, "the built list")
	_expect(town.wallet.built.size() == 6, "all six buildings stand")
	_expect(town.wallet.followers == 6, "the lodgings bring the settlers")
	await _shot("res://screenshots/frontier_built.png")

	# A trip below and back: the real gate path makes one day of work.
	town._close_service()
	main._on_dungeon_gate()
	for _frame in 5:
		await process_frame
	main._on_town_gate()
	for _frame in 10:
		await process_frame
	var wallet := TownSave.new()
	wallet.load_town(WALLET)
	_expect(wallet.day == 1, "one trip below is one day")
	_expect(Frontier.stock_units(wallet.stock) == 12, "the store holds the day's twelve units")
	print("  day line: ", Frontier._work_text(
		{"timber": 4, "meat": 2, "grain": 4, "stone": 2}, 120, 300, 300,
	))
	await _shot("res://screenshots/frontier_day.png")

	# The woods show the store, and Load fills the cart.
	town._enter_woods()
	town._open_frontier()
	var said := String(town._service_line.text)
	print("  store line: ", said.replace("\n", " / "))
	_expect(said.contains("Store: 4 timber, 2 meat, 4 grain, 2 stone"), "the store line reads")
	town._load_cart()
	await process_frame
	_expect(Frontier.cart_units(town.wallet.cart) == 12, "the cart takes the store")
	await _shot("res://screenshots/frontier_cart.png")

	# The market says what the cart is worth, and the action sells it.
	town._close_service()
	town._enter_town()
	town._read_wallet()
	var market := -1
	for i in town.map.building_count():
		if int(town.map.building(i)["kind"]) == TownMap.Kind.MARKET:
			market = i
	_expect(market >= 0, "the town has a market")
	if market >= 0:
		var before_coin: int = town.wallet.purse.copper
		town._open_service(market)
		await process_frame
		_expect(String(town._service_line.text).contains("cart holds 12 units"), "the market names the load")
		await _shot("res://screenshots/frontier_market.png")
		town._act()
		await process_frame
		_expect(town.wallet.purse.copper == before_coin + 380, "the load sells for 3 gp 8 sp")
		_expect(Frontier.cart_units(town.wallet.cart) == 0, "the cart is empty after the sale")
		await _shot("res://screenshots/frontier_sold.png")

	_clear()
	print("")
	if _failures == 0:
		print("FRONTIER PICTURE PASSED")
		quit(0)
	else:
		print("FRONTIER PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


## Every row must fit the panel: a clipped row is a row the player cannot read.
func _measure_rows(town: Node, label: String) -> void:
	var rows: Node = town.get_node("%Goods")
	var scroll: ScrollContainer = town.get_node("%GoodsScroll")
	print("  %s: %d rows, %.0f px tall in %.0f px" % [
		label, rows.get_child_count(), rows.get_combined_minimum_size().y, scroll.size.y,
	])
	_expect(
		rows.get_combined_minimum_size().y <= scroll.size.y,
		"every row of the %s fits the panel top to bottom" % label,
	)
	for child in rows.get_children():
		var text := child.get_child(0) as Label
		if text == null:
			continue
		var font := text.get_theme_font("font")
		var size := font.get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var room := text.size.x
		if room <= 0:
			continue
		print("    %.0f / %.0f px  %s" % [size.x, room, text.text])
		_expect(size.x <= room - 24.0, "the row fits with a spare margin: %s" % text.text)


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture for %s" % path)
		return
	var err := image.save_png(ProjectSettings.globalize_path(path))
	_expect(err == OK, "the picture %s is saved" % path.get_file())


func _clear() -> void:
	for path in [SAVE, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
