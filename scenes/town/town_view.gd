extends VBoxContainer
## The town (PLAN.md, M4).
##
## The party walks the cobbles in first person, the same way it walks the dungeon:
## Up or W steps, Left and Right turn. The town doors stand open, so the party
## walks onto a doorstep and the keeper opens up; Escape closes the counter.
## Every counter sells from the item catalogue and buys back at half price, the
## temple mends and the inn beds the party for coin, and the purse and the stash
## live in the town file so the dungeon can fill the purse too.

signal message(text: String, kind: int)
## The party walked onto the gate that leads into the dungeon. The root scene
## opens the Dungeon mode, so the party leaves town on foot.
signal dungeon_gate

const YAW := {
	DungeonWalker.Facing.NORTH: 0.0,
	DungeonWalker.Facing.EAST: -PI / 2,
	DungeonWalker.Facing.SOUTH: PI,
	DungeonWalker.Facing.WEST: PI / 2,
}
const FACING_NAMES := ["north", "east", "south", "west"]
const CELL_SIZE := 1.0
const EYE_HEIGHT := 1.6
const WALL_HEIGHT := 2.6
const ROOF_HEIGHT := 0.35
## The trade sign over a door: a board with the trade's mark, under the name.
const SIGN_SIZE := 0.40
const SIGN_HEIGHT := 1.95
## How far beside the door the board hangs, so it never fills the view at the door.
const SIGN_SIDE := 0.66
const SIGN_WOOD := Color("3a2717")
## How many rows of a counter list show whole, so the note below stays in sight.
const ROWS_SHOWN := 5

const STREET_MATERIAL := preload("res://art/town/town_street_material.tres")
const WALL_MATERIAL := preload("res://art/town/town_wall_material.tres")
const DOOR_MATERIAL := preload("res://art/town/town_door_material.tres")
const WALL_SHADER := preload("res://scenes/exploration/shaders/town_wall.gdshader")
const ROOF_TEXTURE := preload("res://art/town/roof.jpg")
## The mark each trade hangs over its door.
const TRADE_SIGNS := preload("res://scenes/town/trade_signs.gd")
## One tint a building, so neighbouring houses read apart on the street.
const TINTS := [
	Color(1.0, 0.97, 0.90),
	Color(0.92, 0.96, 1.0),
	Color(1.0, 0.90, 0.84),
	Color(0.90, 1.0, 0.92),
	Color(1.0, 0.94, 0.76),
]

@onready var _world: Node3D = %World
@onready var _camera: Camera3D = %Camera
@onready var _place: Label = %Place
@onready var _status: Label = %Status
@onready var _purse_label: Label = %Purse
@onready var _directory: VBoxContainer = %Directory
@onready var _directory_title: Label = %DirectoryTitle
@onready var _service: PanelContainer = %Service
@onready var _service_title: Label = %ServiceTitle
@onready var _service_line: Label = %ServiceLine
@onready var _act_button: Button = %Act
## The counter's second action: a shift, a drill or a wager.
@onready var _act2_button: Button = %Act2
## The share of the trade, fixed on the counter above its goods.
@onready var _share_row: HBoxContainer = %ShareRow
@onready var _share_label: Label = %ShareLabel
@onready var _share_button: Button = %ShareBuy
@onready var _goods: VBoxContainer = %Goods
@onready var _goods_scroll: ScrollContainer = %GoodsScroll
@onready var _service_note: Label = %ServiceNote

## Where the party file and the town file are kept. Tests point these at scratch
## files.
var party_path := SaveGame.PATH
var town_path := TownSave.PATH

## The town and the ground beyond the Shadow Woods Gate. `map` points at one of
## them, so the walker and the drawing code work the same on both.
var _town := TownMap.new()
var _woods := ShadowWoods.new()
var map: TownMap = _town
var walker: DungeonWalker
## True while the party walks the woods, so the ground and the trees draw right.
var _woods_mode := false

## The coin, the bag and the city hall's notice, as one file.
var wallet := TownSave.new()
var _shop: Shop = null
var _building := -1
## The trade whose share the counter is offering, or -1 for a counter that is no
## trade.
var _share_kind := -1
var _visits := 0
var _rng := RandomNumberGenerator.new()
## The gate cell that already sent the party into the dungeon, so standing on it
## does not send them again.
var _gate_sent := Vector2i(-1, -1)
## The die the forge rolls. Real play wants a random one.
var _dice := Dice.random()

var _water_material := _flat(Color("0e1a1e"))
var _wall_material := _flat(Color("3a3f47"))
var _gate_material := _flat(Color("0a0b0d"))
var _grass_material := _flat(Color("2f3a24"))
## The land past the map edge: a muted green, so it reads as far ground.
var _far_land_material := _flat(Color("44503f"))
## The ridge at the distance: a dark green, so it stands against the far land.
var _ridge_material := _flat(Color("1f2c1c"))
var _tree_material := _flat(Color("1d2a1a"))
var _wood_material := _flat(Color("4a3520"))
var _thatch_material := _flat(Color("2e2113"))
var _stake_material := _flat(Color("5a4326"))
var _roof_material: ShaderMaterial


func _ready() -> void:
	_roof_material = ShaderMaterial.new()
	_roof_material.shader = WALL_SHADER
	_roof_material.set_shader_parameter("tex", ROOF_TEXTURE)
	map = _town
	_rng.seed = map.seed_value
	_read_wallet()
	_purse_label.text = wallet.purse.text()
	_act_button.pressed.connect(_act)
	_act2_button.pressed.connect(_act2)
	_share_button.pressed.connect(_buy_share)
	visibility_changed.connect(_on_visibility_changed)
	_build_directory()
	_close_service()
	_enter_town()


## The party may buy, or take a hoard, or wear something while the town is away.
## The purse and the bag are read again when the town comes back.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	_read_wallet()
	_purse_label.text = wallet.purse.text()
	if _woods_mode:
		_open_frontier()
	elif _service.visible and _shop != null:
		_fill_goods()


## Puts the party on the docks and builds the street. Tests call it again after a
## walk.
func _enter_town() -> void:
	map = _town
	_woods_mode = false
	# The frontier panel belongs to the woods, so it closes with them.
	_close_service()
	walker = DungeonWalker.new(map, map.start)
	# Face the water: the party comes ashore at the quay and looks at the harbour.
	walker.facing = DungeonWalker.Facing.EAST
	_clear_world()
	_build()
	_build_directory()
	_apply("")


## The party walks through the Shadow Woods Gate: the woods open and it stands on
## the path.
func _enter_woods() -> void:
	map = _woods
	_woods_mode = true
	# The buildings that stand come from the town file, so read it before drawing.
	_read_wallet()
	walker = DungeonWalker.new(map, map.start)
	walker.facing = DungeonWalker.Facing.NORTH
	_gate_sent = Vector2i(-1, -1)
	_clear_world()
	_build()
	_build_directory()
	_apply("")
	_open_frontier()
	# The hunter's lodge feeds the party as it comes in.
	if wallet.deed and Frontier.is_built(wallet.built, "hunters_lodge"):
		_mend_party()


## The party walks back onto the return cell: the town opens at the gate.
func _leave_woods() -> void:
	map = _town
	_woods_mode = false
	_close_service()
	var gate_cell: Vector2i = TownMap.GATES[0]["cell"]
	walker = DungeonWalker.new(map, gate_cell)
	walker.facing = DungeonWalker.Facing.SOUTH
	# The gate counts as already sent, so arriving does not walk back in.
	_gate_sent = gate_cell
	_clear_world()
	_build()
	_build_directory()
	_apply("")


## Where the party stands in the town or the woods, for the saved game file.
func snapshot() -> Dictionary:
	return {
		"woods": _woods_mode,
		"cell": [walker.cell.x, walker.cell.y],
		"facing": walker.facing,
	}


## True when the state gives a town cell or a woods cell to stand on. The options
## screen checks it before a load writes over the party and the town files.
func can_resume(state: Dictionary) -> bool:
	var value = state.get("cell", [])
	return typeof(value) == TYPE_ARRAY and value.size() == 2


## Puts the party back where a saved game stopped: in the town or in the woods.
func resume(state: Dictionary) -> bool:
	if bool(state.get("woods", false)):
		_enter_woods()
	else:
		_enter_town()
	var value = state.get("cell", [])
	if typeof(value) == TYPE_ARRAY and value.size() == 2:
		var cell := Vector2i(int(value[0]), int(value[1]))
		if not map.blocks(cell) and map.gate_at(cell) < 0:
			walker.cell = cell
	walker.facing = (int(state.get("facing", walker.facing)) + 4) % 4
	_apply("")
	return true


## Puts the party on a cell of the town, as when it comes back through the gate.
## The gate counts as already sent, so arriving does not walk the party out again.
func enter_at(cell: Vector2i) -> void:
	if walker == null:
		_enter_town()
	walker.cell = cell
	# Face back into town, away from the wall.
	walker.facing = DungeonWalker.Facing.WEST
	_gate_sent = cell
	_apply("")


## Keys come in before the interface sees them, so a button with the focus can
## never eat an arrow key.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# A counter takes the keys while it stands open. The frontier panel stays open
	# in the woods, so there the party walks on and the panel only reads.
	if _service.visible and not _woods_mode:
		if key.keycode == KEY_ESCAPE or key.keycode == KEY_BACKSPACE:
			_close_service()
			get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_UP, KEY_W:
			match walker.step_forward():
				DungeonWalker.Step.BLOCKED:
					# On a doorstep, walking into the door opens it.
					var door := map.door_at(walker.cell)
					if door >= 0:
						_open_service(door)
					else:
						_apply("A wall is in the way.")
				_:
					_apply("")
			# E opens the door the party stands at, so walking past a shop does
			# not stop the party at the counter.
		KEY_E, KEY_ENTER:
			var entry := map.door_at(walker.cell)
			if entry < 0:
				return
			_open_service(entry)
		KEY_LEFT, KEY_A:
			walker.turn_left()
			_apply("")
		KEY_RIGHT, KEY_D:
			walker.turn_right()
			_apply("")
		_:
			return
	get_viewport().set_input_as_handled()


## Says where the party stands, moves the camera and opens a doorstep.
func _apply(notice: String) -> void:
	var cell := walker.cell
	_camera.position = Vector3(cell.x + 0.5, EYE_HEIGHT, cell.y + 0.5)
	_camera.rotation = Vector3(0.0, YAW[walker.facing], 0.0)
	var text := "Cell %d,%d facing %s. %s. %s ahead." % [
		cell.x,
		cell.y,
		FACING_NAMES[walker.facing],
		_here_name(cell),
		_ahead_text(),
	]
	var gate := map.gate_at(cell)
	var go_woods := false
	var go_town := false
	if gate >= 0:
		text += " " + String(map.gate(gate)["line"])
	if gate >= 0 and map.gate_leads_to_dungeon(gate):
		text += " Step through to enter the dungeon."
		if _gate_sent != cell:
			_gate_sent = cell
			dungeon_gate.emit()
	elif gate == 0:
		text += " Step through to walk in the woods."
		if _gate_sent != cell:
			_gate_sent = cell
			go_woods = true
	else:
		_gate_sent = Vector2i(-1, -1)
	if _woods_mode and cell == ShadowWoods.RETURN_CELL:
		go_town = true
	# A doorstep tells the party how to go in. It never opens the counter by itself,
	# so a party can walk past a shop without stopping.
	if map.door_at(cell) >= 0 and not _service.visible:
		text += " Press E to go in."
	if notice != "":
		text += " " + notice
	_status.text = text
	_place.text = _here_name(cell)
	_purse_label.text = wallet.purse.text()
	if notice != "":
		message.emit(notice, MessageLog.Kind.SYSTEM)
	if go_woods:
		_enter_woods()
	elif go_town:
		_leave_woods()


## The name the party reads where it stands: the building at its feet, the street,
## or the quay.
func _here_name(cell: Vector2i) -> String:
	var door := map.door_at(cell)
	if door >= 0:
		return String(map.building(door)["name"])
	if map.kind(cell) == TownMap.Cell.WATER:
		var water := map.street_name(cell)
		return water if water != "" else "The Harbour"
	var street := map.street_name(cell)
	return street if street != "" else "A cobbled lane"


## What the party looks into: a doorstep, a wall, the harbour or more cobbles.
func _ahead_text() -> String:
	var next: Vector2i = walker.ahead()
	if _woods_mode and next == ShadowWoods.RETURN_CELL:
		return "The way back to town"
	var door := map.door_at(next)
	if door >= 0:
		return String(map.building(door)["name"])
	if map.kind(next) == TownMap.Cell.WATER:
		var water := map.street_name(next)
		return water if water != "" else "The harbour"
	if map.blocks(next):
		return "A wall"
	var street := map.street_name(next)
	return street if street != "" else "Open cobbles"


## The side panel: the counters of the town, or the places of the woods.
func _build_directory() -> void:
	for child in _directory.get_children():
		_directory.remove_child(child)
		child.queue_free()
	_directory_title.text = "The Shadow Woods" if _woods_mode else "Places"
	if _woods_mode:
		for place in ShadowWoods.places():
			_directory.add_child(_directory_line(place))
		return
	for i in map.building_count():
		var building := map.building(i)
		_directory.add_child(_directory_line("%s - %s" % [building["name"], building["keeper"]]))


func _directory_line(text: String) -> Label:
	var line := Label.new()
	line.text = text
	line.add_theme_font_size_override("font_size", 12)
	return line


## Opens the counter of a building: its goods, its prices and its one action.
func _open_service(index: int) -> void:
	_building = index
	var building := map.building(index)
	_shop = TownShops.for_building(building)
	_visits += 1
	_rng.seed = map.seed_value * 31 + index * 7 + _visits
	_service.visible = true
	_service_title.text = "%s - %s" % [building["name"], building["keeper"]]
	_service_line.text = String(building["line"])
	# The docks run the town clock: a shift is a day, the day turns, and the trades
	# pay. The line says so, and a new shift comes after a trip below.
	if int(building["kind"]) == TownMap.Kind.DOCKS:
		var clock_line := (
			"\nDay %d. A shift is a day of work: the clock turns and the shops pay your shares."
			+ " A new shift comes after a trip to the dungeon."
		)
		_service_line.text += clock_line % (wallet.day + 1)
	_service_note.text = ""
	var action := TownService.action(int(building["kind"]))
	_act_button.visible = action != ""
	_act_button.text = action
	# A grey from the hall does not follow to the next counter.
	_act_button.disabled = false
	_name_second(int(building["kind"]))
	if int(building["kind"]) == TownMap.Kind.CITY_HALL:
		_hall_visit()
	if int(building["kind"]) == TownMap.Kind.MARKET:
		_market_visit()
	_fill_goods()


## The city hall: the clerk pays for the job the party took when it comes back
## with work done below, then puts up the next notice. One bounty stands at a
## time, and a notice only pays once.
func _hall_visit() -> void:
	if wallet.bounty_taken and not wallet.bounty_ready:
		_service_note.text = "Clerk Amber reads your name against the notice. The pay waits for work done below: win a fight in the dungeon."
		message.emit(_service_note.text, MessageLog.Kind.INFO)
	if wallet.bounty_taken and wallet.bounty_ready:
		var reward := TownService.bounty_reward(wallet.bounty_index)
		wallet.purse.add(reward)
		wallet.bounty_taken = false
		wallet.bounty_ready = false
		wallet.bounty_index = TownService.next_bounty(wallet.bounty_index)
		_write_wallet()
		_service_note.text = "Clerk Amber counts out %s for the last job." % Treasure.coins_text(reward)
		message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
		# The first job done earns the clearing beyond the Shadow Woods Gate.
		var said := Frontier.grant(wallet)
		if said != "":
			_write_wallet()
			message.emit(said, MessageLog.Kind.SYSTEM)
	var bounty := TownService.bounty(wallet.bounty_index)
	_service_line.text = "%s\nNotice: %s Pay: %s." % [
		_service_line.text,
		String(bounty["text"]),
		Treasure.coins_text(int(bounty["reward"])),
	]
	# The clerk points a party at the ground it holds and has not built on yet.
	var ground := Frontier.pointer(wallet)
	if ground != "":
		_service_line.text += "\n" + ground
	_hall_button()


## The hall's one button: a notice in hand reads "Job taken" and takes no press.
func _hall_button() -> void:
	_act_button.text = "Job taken" if wallet.bounty_taken else "Take the job"
	_act_button.disabled = wallet.bounty_taken


## The frontier panel: the deed, the settlers and the buildings. It stays open
## while the party walks the woods.
func _open_frontier() -> void:
	if not _woods_mode:
		return
	_read_wallet()
	_purse_label.text = wallet.purse.text()
	_service.visible = true
	# Six buildings and a load row: the list shows them all without a scroll, and
	# it keeps a spare margin right of the longest row.
	_goods_scroll.custom_minimum_size = Vector2(0, 160)
	_service_title.text = "The Shadow Woods"
	# Every short row of the list starts in sight, so nothing scrolls the town away.
	_goods_scroll.scroll_vertical = 0
	_act_button.visible = false
	_act2_button.visible = false
	_shop = null
	_building = -1
	_show_share(-1)
	if not wallet.deed:
		_service_line.text = "The council has not granted this ground. Do a job at the city hall, then come back."
		_service_note.text = ""
		_fill_frontier()
		return
	_service_line.text = "Your ground: %d settlers, %d at work.\nStore: %s. Cart: %d/%d." % [
		wallet.followers,
		Frontier.workers(wallet.built),
		_store_text(wallet.stock),
		Frontier.cart_units(wallet.cart),
		Frontier.CART_LOAD,
	]
	_fill_frontier()


## The store as the panel says it: "4 timber, 2 meat", or "nothing".
func _store_text(stock: Dictionary) -> String:
	var parts: Array[String] = []
	for id in Frontier.MATERIALS:
		var units := int(stock.get(id, 0))
		if units > 0:
			parts.append("%d %s" % [units, String(Frontier.material(id)["name"]).to_lower()])
	return "nothing" if parts.is_empty() else ", ".join(parts)


## The building list: what stands, what it costs and what it needs.
func _fill_frontier() -> void:
	for child in _goods.get_children():
		_goods.remove_child(child)
		child.queue_free()
	if not wallet.deed:
		_add_row("No deed, no building.")
		return
	var room: int = Frontier.CART_LOAD - Frontier.cart_units(wallet.cart)
	if Frontier.stock_units(wallet.stock) > 0 and room > 0:
		var load_row := _add_row("Load the cart - %d units" % mini(Frontier.stock_units(wallet.stock), room))
		load_row.tooltip_text = "Fill the cart from the store, then sell the load in town."
		(load_row.get_child(0) as Label).add_theme_font_size_override("font_size", 12)
		var load_button := Button.new()
		load_button.text = "Load"
		load_button.focus_mode = Control.FOCUS_NONE
		load_button.add_theme_font_size_override("font_size", 11)
		load_button.custom_minimum_size = Vector2(48, 18)
		load_button.pressed.connect(_load_cart)
		load_row.add_child(load_button)
	for entry in Frontier.BUILDINGS:
		var id := String(entry["id"])
		var upkeep := Treasure.coins_text(int(entry["upkeep"]))
		if Frontier.is_built(wallet.built, id):
			var built_row := _building_row("%s - built, upkeep %s" % [entry["name"], upkeep])
			built_row.tooltip_text = _frontier_tip(entry)
			continue
		# One short row a building, so the list never pushes the town away: the row
		# names the price and the upkeep, and the tooltip what it brings in a day.
		var line := "%s - %s, upkeep %s" % [
			entry["name"], Treasure.coins_text(Frontier.cost(id, wallet.built)), upkeep,
		]
		var row := _building_row(line)
		# The long line waits in the tooltip, so the row stays one line tall.
		row.tooltip_text = _frontier_tip(entry)
		var make := Button.new()
		make.text = "Build"
		make.focus_mode = Control.FOCUS_NONE
		make.add_theme_font_size_override("font_size", 11)
		make.custom_minimum_size = Vector2(48, 18)
		make.disabled = not Frontier.can_build(id, wallet.built, wallet.purse, wallet.followers)
		make.pressed.connect(_build_frontier.bind(id))
		row.add_child(make)


## A building row: the same short line in every panel, wide enough that the
## longest name keeps a spare margin right of it.
func _building_row(text: String) -> HBoxContainer:
	var row := _add_row(text)
	var label := row.get_child(0) as Label
	label.custom_minimum_size.x = 260
	label.add_theme_font_size_override("font_size", 12)
	return row


## What a building brings in a day, the settlers it needs, then the line that
## says what it does.
func _frontier_tip(entry: Dictionary) -> String:
	var tip := ""
	var makes := String(entry["makes"])
	if makes != "":
		tip = "Brings %d %s a day. " % [
			int(entry["rate"]), String(Frontier.material(makes)["name"]).to_lower(),
		]
	if int(entry["tax"]) > 0:
		tip += "The rent brings %s a day. " % Treasure.coins_text(int(entry["tax"]))
	var workers := int(entry["settlers"])
	if workers == 1:
		tip += "One settler works it. "
	elif workers > 1:
		tip += "%d settlers work it. " % workers
	return tip + String(entry["text"])


## Puts one building up and tells the party what it cost.
func _build_frontier(id: String) -> void:
	var result := Frontier.build(id, wallet.built, wallet.purse, wallet.followers)
	if not bool(result.get("done", false)):
		_service_note.text = "The purse or the settlers are short, or the ground is not ready."
		return
	wallet.followers = int(result["followers"])
	_write_wallet()
	# The new building stands in the woods at once.
	_clear_world()
	_build()
	_open_frontier()
	_service_note.text = String(result["text"])
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)


## Fills the cart from the store, up to one load.
func _load_cart() -> void:
	var moved := Frontier.load_cart(wallet)
	if moved <= 0:
		_service_note.text = "The store is empty, or the cart is full."
		return
	_write_wallet()
	_open_frontier()
	_service_note.text = "You load %d units into the cart." % moved
	message.emit(_service_note.text, MessageLog.Kind.INFO)


## The market takes the cart load from the woods: the line says what it holds and
## the one action pays for it.
func _market_visit() -> void:
	var units := Frontier.cart_units(wallet.cart)
	if units <= 0:
		_service_line.text += "\nThe cart is empty. The frontier fills it."
		_act_button.visible = false
		return
	_service_line.text += "\nThe cart holds %d units, worth %s." % [
		units, Treasure.coins_text(Frontier.cart_value(wallet.cart)),
	]
	_act_button.visible = true
	_act_button.text = "Sell the cart"


func _sell_cart() -> void:
	var paid := Frontier.sell_cart(wallet)
	if paid <= 0:
		_service_note.text = "The cart is empty."
		return
	_write_wallet()
	_purse_label.text = wallet.purse.text()
	_service_note.text = "The stall keepers weigh the load and pay %s." % Treasure.coins_text(paid)
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_service_line.text = String(map.building(_building)["line"])
	_market_visit()
	_fill_goods()


## The hunter's lodge feeds the party: every hero comes in at full hit points.
func _mend_party() -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		return
	var hurt := false
	for hero in save.members:
		if hero.damage_taken > 0:
			hurt = true
		hero.damage_taken = 0
	if not hurt:
		return
	SaveGame.save_party(save.members, party_path)
	message.emit("The lodge feeds the party. Every hero is at full hit points.", MessageLog.Kind.SYSTEM)


## The goods list and the party's own bag, with a button on every row.
func _fill_goods() -> void:
	# Out of the tree at once, so `_rows_height()` measures the new rows only.
	for child in _goods.get_children():
		_goods.remove_child(child)
		child.queue_free()
	# The forge comes first, so the craft list is the first thing on the counter.
	if _building >= 0 and int(map.building(_building)["kind"]) == TownMap.Kind.SMITH:
		_add_craft_rows()
	# A counter with nothing to sell is no shop: the hall shows its notice alone.
	var stock := _shop.items()
	if not stock.is_empty():
		_add_row("For sale")
		for item in stock:
			var price := _shop.price(item)
			var row := _add_row("%s - %s" % [item.display_name, Treasure.coins_text(price)])
			var buy := _row_button("Buy")
			buy.disabled = not _shop.can_buy(wallet.purse, item)
			buy.pressed.connect(_buy.bind(item))
			row.add_child(buy)
		_add_row("")
		_add_row("Your goods")
		if wallet.stash.is_empty():
			_add_row("The bag is empty.")
		for i in wallet.stash.size():
			var path := wallet.stash[i]
			if not ResourceLoader.exists(path):
				continue
			var item := load(path) as ItemData
			if item == null:
				continue
			var paid := _shop.sell_price(item)
			var sell_row := _add_row("%s - sells for %s" % [item.display_name, Treasure.coins_text(paid)])
			var sell := _row_button("Sell")
			sell.disabled = paid <= 0
			sell.pressed.connect(_sell.bind(i))
			sell_row.add_child(sell)
	# The share of the trade sits on the counter itself, above the goods, so it is
	# seen at once and the goods still open at the top of the list.
	if _shop != null and _building >= 0:
		_show_share(int(map.building(_building)["kind"]))
	else:
		_show_share(-1)
	# An empty list keeps the note close; a stocked one shows its first rows whole.
	_goods_scroll.custom_minimum_size.y = 0.0 if stock.is_empty() else _rows_height(ROWS_SHOWN)
	_purse_label.text = wallet.purse.text()


## The share of the trade, on the counter above its goods. A party never owns more
## than half of a business (PLAN.md, M4). A counter that is no trade hides it.
func _show_share(kind: int) -> void:
	_share_kind = kind if Enterprise.can_invest(kind) else -1
	_share_row.visible = _share_kind >= 0
	if _share_kind < 0:
		return
	var have := Enterprise.owned(wallet.shares, kind)
	if have > 0:
		_share_label.text = "Your share: %d%%, pays %s a day." % [
			have, Treasure.coins_text(Enterprise.day_pay(wallet.shares, kind)),
		]
	else:
		var tenth := Enterprise.day_pay({str(kind): Enterprise.STEP}, kind)
		_share_label.text = "A tenth of the trade pays %s a day." % Treasure.coins_text(tenth)
	_share_button.text = "Buy %d%%" % Enterprise.STEP
	_share_button.disabled = not Enterprise.can_buy(wallet.shares, kind, wallet.purse)
	_share_button.tooltip_text = "A tenth costs %s, and half is the most you may own." % Treasure.coins_text(
		Enterprise.step_price(kind)
	)


## The counter's share button: buys a tenth of the trade whose counter is open.
func _buy_share() -> void:
	if _share_kind >= 0:
		_invest(_share_kind)


## Buys a tenth of the trade whose counter stands open.
func _invest(kind: int) -> void:
	var result := Enterprise.buy(
		wallet.shares, wallet.purse, kind, String(map.building(_building)["name"])
	)
	if not bool(result.get("done", false)):
		_service_note.text = "The purse is short, or you already own half the trade."
		return
	_write_wallet()
	_service_note.text = String(result["text"])
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_fill_goods()


## The height that shows `count` whole rows of the counter list, separations
## included.
func _rows_height(count: int) -> float:
	var shown: int = mini(count, _goods.get_child_count())
	var height := float(_goods.get_theme_constant("separation")) * float(maxi(shown - 1, 0))
	for i in shown:
		height += (_goods.get_child(i) as Control).get_combined_minimum_size().y
	return height


## The forge: every recipe, its Crafting DC and its materials. The party's best
## crafter does the work, so a hero with Crafting trained makes the better chance.
func _add_craft_rows() -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	var hero := Crafting.best_crafter(save.members)
	_add_row("Work the forge")
	if hero == null:
		_add_row("There is no hero here to work the forge.")
		return
	_add_row("%s, Crafting %+d" % [hero.display_name, Skills.modifier(hero, Skills.CRAFTING)])
	ForgeList.build(_goods, wallet.purse, _craft)


## One attempt at the forge: the materials are paid, the Crafting check rolls, and
## the item goes into the bag on a success.
func _craft(recipe: Dictionary) -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	var hero := Crafting.best_crafter(save.members)
	if hero == null:
		return
	var result := Crafting.craft(hero, recipe, wallet.purse, _dice)
	if result.is_empty():
		return
	if bool(result.get("done", false)) and bool(result["made"]):
		wallet.stash.append(String(result["path"]))
	_write_wallet()
	_service_note.text = Crafting.say(hero, result)
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_fill_goods()


## A button at the end of a list row, in the list's small type, so a row stays
## one line tall and five rows fit the counter.
func _row_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	return button


func _add_row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	_goods.add_child(row)
	return row


func _close_service() -> void:
	# The frontier panel stays up while the party walks the woods.
	if _woods_mode:
		return
	_service.visible = false
	_shop = null
	_building = -1
	_show_share(-1)


func _buy(item: ItemData) -> void:
	if not _shop.buy(wallet.purse, item, wallet.stash):
		_service_note.text = "The purse is short. That costs %s." % Treasure.coins_text(_shop.price(item))
		return
	_write_wallet()
	_service_note.text = "You buy the %s for %s." % [item.display_name, Treasure.coins_text(_shop.price(item))]
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_fill_goods()


func _sell(index: int) -> void:
	if index < 0 or index >= wallet.stash.size():
		return
	var path := wallet.stash[index]
	var item := load(path) as ItemData
	if item == null:
		return
	var paid := _shop.sell(wallet.purse, item)
	if paid <= 0:
		_service_note.text = "%s keeps nothing for that." % _shop.keeper
		return
	wallet.stash.remove_at(index)
	_write_wallet()
	_service_note.text = "You sell the %s for %s." % [item.display_name, Treasure.coins_text(paid)]
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_fill_goods()


## The one action of the counter: a mending, a bed, a job taken or a line of news.
func _act() -> void:
	if _woods_mode:
		_open_frontier()
		return
	if _building < 0 or _shop == null:
		return
	var kind := int(map.building(_building)["kind"])
	if kind == TownMap.Kind.MARKET:
		_sell_cart()
		return
	if kind == TownMap.Kind.CITY_HALL:
		_take_job()
		return
	if TownService.mends(kind):
		var save := SaveGame.new()
		save.load_party(party_path)
		if save.status != SaveGame.Status.OK or save.members.is_empty():
			_service_note.text = "There is no party here to mend."
			return
		var cost := TownService.cost(kind, save.members.size())
		if not wallet.purse.spend(cost):
			_service_note.text = "That costs %s. The purse is short." % Treasure.coins_text(cost)
			return
		for hero in save.members:
			hero.damage_taken = 0
		SaveGame.save_party(save.members, party_path)
		_write_wallet()
		_service_note.text = "Every hero is at full hit points. You pay %s." % Treasure.coins_text(cost)
		_apply(_service_note.text)
		message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
		_fill_goods()
		return
	var said := TownService.line(kind, _rng)
	if said != "":
		_service_note.text = said
		message.emit(said, MessageLog.Kind.INFO)


## The counter's second action, which is not about buying: a shift at the docks, a
## drill at the armoury or a wager at the tavern.
func _act2() -> void:
	if _building < 0 or _shop == null:
		return
	match int(map.building(_building)["kind"]):
		TownMap.Kind.DOCKS:
			_work_shift()
		TownMap.Kind.ARMOURY:
			_train_party()
		TownMap.Kind.TAVERN:
			_lay_wager()


## One shift on the quay: the coin comes in and the day's shift is spent.
func _work_shift() -> void:
	var result := TownService.work(wallet, _rng.randi_range(1, TownService.SHIFT_RANGE))
	_service_note.text = String(result["text"])
	if not bool(result.get("done", false)):
		return
	_write_wallet()
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_refresh_action2()


## A day's drill: the party pays, and every hero gets a guard of 1 armour class
## that holds until the next fight.
func _train_party() -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		_service_note.text = "There is no party here to train."
		return
	if TownService.drilled(save.members):
		_service_note.text = "The party is already drilled. The drill holds until the next fight."
		return
	var cost := TownService.cost2(TownMap.Kind.ARMOURY, save.members.size())
	if not wallet.purse.spend(cost):
		_service_note.text = "That costs %s. The purse is short." % Treasure.coins_text(cost)
		return
	for hero in save.members:
		hero.guard = maxi(hero.guard, TownService.TRAIN_GUARD)
	SaveGame.save_party(save.members, party_path)
	_write_wallet()
	_service_note.text = (
		"The drill sergeant works the party until it stands straight. Each hero gets "
		+ "+%d armour class until the next fight. You pay %s." % [
			TownService.TRAIN_GUARD, Treasure.coins_text(cost),
		]
	)
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_refresh_action2()


## One throw of the tavern's dice: a gold piece on the table, and the Kettle pays
## out on 15 or better.
func _lay_wager() -> void:
	var result := TownService.wager(wallet, _rng.randi_range(1, 20))
	_service_note.text = String(result["text"])
	if not bool(result.get("done", false)):
		return
	_write_wallet()
	message.emit(_service_note.text, MessageLog.Kind.SYSTEM)
	_refresh_action2()


## True when the counter's second action cannot be taken: no shift left, no party
## to train, or a purse too light for the price.
func _second_blocked(kind: int) -> bool:
	if TownService.action2(kind) == "":
		return true
	if kind == TownMap.Kind.DOCKS:
		return not TownService.can_work(wallet)
	return wallet.purse.copper < TownService.cost2(kind, _party_size())


## How many heroes the party file holds. 0 when it cannot be read.
func _party_size() -> int:
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK:
		return 0
	return save.members.size()


## The second action's label, its tip and whether it may be taken yet.
func _name_second(kind: int) -> void:
	var second := TownService.action2(kind)
	_act2_button.visible = second != ""
	_act2_button.text = second
	_act2_button.tooltip_text = TownService.second_tip(kind)
	_act2_button.disabled = _second_blocked(kind)


## After an action the coin and the buttons change, so the counter is filled again.
func _refresh_action2() -> void:
	_purse_label.text = wallet.purse.text()
	var kind := -1 if _building < 0 else int(map.building(_building)["kind"])
	_name_second(kind)
	_fill_goods()


## Takes the notice on the board. The pay waits for the next visit.
func _take_job() -> void:
	if wallet.bounty_taken:
		_service_note.text = "The clerk already has your name against this notice. Come back for the pay."
		return
	wallet.bounty_taken = true
	wallet.bounty_ready = false
	_write_wallet()
	_service_note.text = "Clerk Amber writes your name against the notice. The pay waits for your return, with work done below."
	message.emit(_service_note.text, MessageLog.Kind.INFO)
	_hall_button()


## The purse, the bag and the notice, from the town file.
func _read_wallet() -> void:
	wallet.load_town(town_path)


## Reads the town file again and shows the coin: the day's work changes it while
## the town is away.
func refresh_wallet() -> void:
	_read_wallet()
	_purse_label.text = wallet.purse.text()


func _write_wallet() -> void:
	wallet.write(town_path)


## Cobbles, the harbour, a stone rail round the town, and the buildings with their
## roofs and doors.
func _build() -> void:
	_add_sky()
	var ground: Material = _grass_material if _woods_mode else STREET_MATERIAL
	_add_plane(Vector2(map.width, map.height), 0.0, ground, false)
	_add_far_land()
	_add_ridge()
	for y in map.height:
		for x in map.width:
			var cell := Vector2i(x, y)
			match map.kind(cell):
				TownMap.Cell.WATER:
					_add_plane_at(cell, 0.04, _water_material)
				TownMap.Cell.WALL:
					# A cell a frontier building stands on gets no tree, only the building.
					if map.building_at(cell) < 0 and not (_woods_mode and _woods.is_blocked(cell)):
						_add_wall(cell)
	for i in map.building_count():
		_add_building(map.building(i), i)
	for i in map.gate_count():
		_add_gate(map.gate(i))
	if _woods_mode:
		_add_frontier()


## The buildings the party has put up in the woods: a line of stakes for the
## palisade, and a hut with its name over the door for each other building.
const WOODS_SPOTS := {
	"lodgings": Vector2i(5, 4),
	"woodcutter": Vector2i(8, 3),
	"hunters_lodge": Vector2i(9, 6),
	"farm": Vector2i(5, 6),
	"quarry": Vector2i(8, 5),
}


func _add_frontier() -> void:
	for entry in Frontier.BUILDINGS:
		var id := String(entry["id"])
		if not Frontier.is_built(wallet.built, id):
			continue
		if id == "palisade":
			_add_palisade()
			continue
		if not WOODS_SPOTS.has(id):
			continue
		var spot: Vector2i = WOODS_SPOTS[id]
		# The hut stands on its ground, so the party walks round it, never through it.
		if walker == null or walker.cell != spot:
			_woods.block(spot)
		_add_hut(spot, String(entry["name"]))


## The face of a hut that looks at the path, so the door and the sign face the
## party as it walks by.
func _hut_normal(cell: Vector2i) -> Vector2i:
	if cell.x > ShadowWoods.PATH_X:
		return Vector2i(-1, 0)
	if cell.x < ShadowWoods.PATH_X:
		return Vector2i(1, 0)
	return Vector2i(0, 1)


## One hut on its spot of the clearing: walls, a dark roof, a door on the side that
## faces the path and its name on a sign at eye level, so the party can read it.
func _add_hut(cell: Vector2i, building_name: String) -> void:
	var normal := _hut_normal(cell)
	var walls := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 1.7, 0.9)
	walls.mesh = box
	walls.material_override = _wood_material
	walls.position = Vector3(cell.x + 0.5, 0.85, cell.y + 0.5)
	_world.add_child(walls)

	var roof := MeshInstance3D.new()
	var roof_box := BoxMesh.new()
	roof_box.size = Vector3(1.0, 0.16, 1.0)
	roof.mesh = roof_box
	roof.material_override = _thatch_material
	roof.position = Vector3(cell.x + 0.5, 1.78, cell.y + 0.5)
	_world.add_child(roof)

	var leaf := MeshInstance3D.new()
	var door_box := BoxMesh.new()
	door_box.size = Vector3(0.46, 1.15, 0.07)
	leaf.mesh = door_box
	leaf.material_override = (DOOR_MATERIAL as ShaderMaterial).duplicate()
	leaf.position = Vector3(cell.x + 0.5, 0.58, cell.y + 0.5) + Vector3(normal.x, 0.0, normal.y) * 0.47
	if normal.x != 0:
		leaf.rotation.y = PI / 2
	_world.add_child(leaf)

	var sign := Label3D.new()
	sign.text = building_name
	sign.font_size = 40
	sign.pixel_size = 0.004
	sign.modulate = Color(1.0, 0.95, 0.7)
	sign.outline_size = 10
	sign.double_sided = true
	sign.position = Vector3(cell.x + 0.5, 1.45, cell.y + 0.5) + Vector3(normal.x, 0.0, normal.y) * 0.52
	# The readable face looks along the normal, at the party on the path.
	sign.rotation.y = atan2(float(normal.x), float(normal.y))
	_world.add_child(sign)


## The palisade: a line of stakes across the north side of the clearing.
func _add_palisade() -> void:
	var row := ShadowWoods.CLEARING.position.y
	for x in range(ShadowWoods.CLEARING.position.x, ShadowWoods.CLEARING.end.x):
		var stake := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 1.6, 0.24)
		stake.mesh = box
		stake.material_override = _stake_material
		stake.position = Vector3(float(x) + 0.5, 0.8, float(row) + 0.15)
		_world.add_child(stake)


func _clear_world() -> void:
	for child in _world.get_children():
		_world.remove_child(child)
		child.queue_free()


## One box for the walls of a building, a roof on top, a door on its doorstep and
## its name on a sign above the door.
func _add_building(building: Dictionary, index: int) -> void:
	var rect: Rect2i = building["rect"]
	var centre := Vector3(
		rect.position.x + rect.size.x * 0.5,
		0.0,
		rect.position.y + rect.size.y * 0.5,
	)
	var walls := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, WALL_HEIGHT, rect.size.y)
	walls.mesh = box
	var walls_material := (WALL_MATERIAL as ShaderMaterial).duplicate() as ShaderMaterial
	walls_material.set_shader_parameter("tint", TINTS[index % TINTS.size()])
	walls.material_override = walls_material
	walls.position = centre + Vector3(0.0, WALL_HEIGHT * 0.5, 0.0)
	_world.add_child(walls)

	var roof := MeshInstance3D.new()
	var roof_box := BoxMesh.new()
	roof_box.size = Vector3(rect.size.x + 0.5, ROOF_HEIGHT, rect.size.y + 0.5)
	roof.mesh = roof_box
	roof.material_override = _roof_material
	roof.position = centre + Vector3(0.0, WALL_HEIGHT + ROOF_HEIGHT * 0.5, 0.0)
	_world.add_child(roof)

	_add_door(building)


## The door leaf stands on the wall face that looks at the doorstep, the trade's
## mark hangs over it and the name above that, so the party can read what it is
## about to enter.
func _add_door(building: Dictionary) -> void:
	var door: Vector2i = building["door"]
	var rect: Rect2i = building["rect"]
	var normal := Vector2i.ZERO
	for step: Vector2i in DungeonWalker.STEP.values():
		if rect.has_point(door + step):
			normal = step
			break
	var sign := Label3D.new()
	sign.text = String(building["name"])
	sign.font_size = 32
	sign.pixel_size = 0.0035
	sign.modulate = Color(1.0, 0.92, 0.62)
	sign.outline_size = 10
	sign.double_sided = false
	sign.position = Vector3(door.x + 0.5, 2.40, door.y + 0.5) + Vector3(normal.x, 0.0, normal.y) * 0.46
	sign.rotation.y = atan2(float(-normal.x), float(-normal.y))
	_world.add_child(sign)

	var leaf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.85, 1.7, 0.06)
	leaf.mesh = box
	leaf.material_override = (DOOR_MATERIAL as ShaderMaterial).duplicate()
	leaf.position = Vector3(door.x + 0.5, 0.85, door.y + 0.5) + Vector3(normal.x, 0.0, normal.y) * 0.5
	if normal.x != 0:
		leaf.rotation.y = PI / 2
	_world.add_child(leaf)

	_add_trade_sign(building, normal)


## The mark of the trade on a board beside the door, so the smith, the general
## store and the rest read apart from the street and not only from their names.
## The mark is a small picture with a nearest filter, so its pixels stay square.
func _add_trade_sign(building: Dictionary, normal: Vector2i) -> void:
	var door: Vector2i = building["door"]
	# Along the wall, so the board hangs beside the door and not over it.
	var side := Vector2i(-normal.y, normal.x)
	var spot := Vector3(
		door.x + 0.5 + side.x * SIGN_SIDE,
		SIGN_HEIGHT,
		door.y + 0.5 + side.y * SIGN_SIDE,
	)
	var face := spot + Vector3(normal.x, 0.0, normal.y) * 0.46
	# The readable side looks along the wall face, at the party on the street.
	var turn := atan2(float(-normal.x), float(-normal.y))

	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(SIGN_SIZE, SIGN_SIZE, 0.05)
	board.mesh = box
	board.material_override = _flat(SIGN_WOOD)
	board.position = face
	board.rotation.y = turn
	_world.add_child(board)

	var mark := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(SIGN_SIZE * 0.86, SIGN_SIZE * 0.86)
	mark.mesh = quad
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = TRADE_SIGNS.texture(int(building["kind"]))
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# A sign is read from the street, and from both ends of it.
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	mark.material_override = ink
	mark.position = face - Vector3(normal.x, 0.0, normal.y) * 0.04
	mark.rotation.y = turn
	_world.add_child(mark)


## The town wall: a stone block on every border cell that faces the street, so the
## town has an edge and the harbour is the only open side.
func _add_wall(cell: Vector2i) -> void:
	for step: Vector2i in DungeonWalker.STEP.values():
		var neighbour: Vector2i = cell + step
		if not map.is_open(neighbour):
			continue
		var wall := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(CELL_SIZE, WALL_HEIGHT, CELL_SIZE)
		wall.mesh = box
		wall.material_override = _tree_material if _woods_mode else _wall_material
		wall.position = Vector3(cell.x + 0.5, WALL_HEIGHT * 0.5, cell.y + 0.5)
		_world.add_child(wall)
		return


## A gate in the town wall: a dark opening in the stone and a sign over it that
## names the road beyond.
func _add_gate(gate: Dictionary) -> void:
	var cell: Vector2i = gate["cell"]
	var outward := Vector2i.ZERO
	for step: Vector2i in DungeonWalker.STEP.values():
		if map.kind(cell + step) == TownMap.Cell.WALL:
			outward = step
			break
	if outward == Vector2i.ZERO:
		return
	var opening := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 1.9, 0.08)
	opening.mesh = box
	opening.material_override = _gate_material
	opening.position = Vector3(cell.x + 0.5, 0.95, cell.y + 0.5) + Vector3(outward.x, 0.0, outward.y) * 0.5
	if outward.x != 0:
		opening.rotation.y = PI / 2
	_world.add_child(opening)
	# The gate is one cell wide, so the sign breaks before its last word: a single
	# long line runs behind the wall beside the gate and loses its last letters.
	var gate_name := String(gate["name"])
	var cut := gate_name.rfind(" ")
	var sign := Label3D.new()
	sign.text = gate_name if cut < 0 else gate_name.substr(0, cut) + "\n" + gate_name.substr(cut + 1)
	sign.font_size = 30
	sign.pixel_size = 0.0031
	sign.modulate = Color(1.0, 0.92, 0.62)
	sign.outline_size = 10
	sign.double_sided = false
	sign.position = Vector3(cell.x + 0.5, 2.3, cell.y + 0.5) + Vector3(outward.x, 0.0, outward.y) * 0.46
	sign.rotation.y = atan2(float(-outward.x), float(-outward.y))
	_world.add_child(sign)


## How far the land past the map edge reaches: wider than the town camera's far
## plane (300), so the land always meets the distance in view.
const FAR_LAND := 700.0
## The colour of the air at the distance: land fades into it, and the sky below
## the horizon carries the same colour, so no hard edge shows.
const HAZE := Color("c6d2d8")


## The sky over the roofs, so the gap above the town reads as sky and not as the
## empty viewport. The town draws with unshaded materials, so the sky lights
## nothing; it only fills the background.
func _add_sky() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("5f8fc4")
	sky_material.sky_horizon_color = HAZE
	sky_material.ground_horizon_color = HAZE
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# The far land melts into the same haze as the sky at the horizon, so the map
	# edge never shows as a hard line.
	environment.fog_enabled = true
	environment.fog_light_color = HAZE
	environment.fog_density = 0.02
	environment.fog_sky_affect = 0.0
	var node := WorldEnvironment.new()
	node.environment = environment
	_world.add_child(node)


## A low ridge round the town, far past the wall, so the horizon reads as land and
## not as one flat green plane. The mist fades it, so it sits in the distance.
const RIDGE_SEGMENTS := 24
const RIDGE_RADIUS := 50.0


func _add_ridge() -> void:
	var centre := Vector3(map.width * 0.5, 0.0, map.height * 0.5)
	for i in RIDGE_SEGMENTS:
		var angle := TAU * float(i) / float(RIDGE_SEGMENTS)
		var height := 2.5 + 2.0 * absf(sin(float(i) * 2.3))
		var ridge := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(14.0, height, 3.0)
		ridge.mesh = box
		ridge.material_override = _ridge_material
		ridge.position = centre + Vector3(cos(angle) * RIDGE_RADIUS, height * 0.5, sin(angle) * RIDGE_RADIUS)
		ridge.rotation.y = -(angle + PI / 2.0)
		_world.add_child(ridge)


## The land past the map edge: one wide, low plane under the street, so the
## distance reads as land or far shore instead of the empty edge of the map.
func _add_far_land() -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(FAR_LAND, FAR_LAND)
	plane.mesh = mesh
	plane.material_override = _far_land_material
	plane.position = Vector3(map.width * 0.5, -0.05, map.height * 0.5)
	_world.add_child(plane)


func _add_plane(area: Vector2, y: float, material: Material, face_down: bool) -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = area * CELL_SIZE
	plane.mesh = mesh
	plane.material_override = material
	plane.position = Vector3(area.x * CELL_SIZE * 0.5, y, area.y * CELL_SIZE * 0.5)
	if face_down:
		plane.rotation = Vector3(PI, 0.0, 0.0)
	_world.add_child(plane)


func _add_plane_at(cell: Vector2i, y: float, material: Material) -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(CELL_SIZE, CELL_SIZE)
	plane.mesh = mesh
	plane.material_override = material
	plane.position = Vector3(cell.x + 0.5, y, cell.y + 0.5)
	_world.add_child(plane)


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material
