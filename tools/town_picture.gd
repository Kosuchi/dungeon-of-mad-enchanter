extends SceneTree
## Takes two pictures of the town: a street, and the smith's counter open.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/town_picture.gd
## The pictures go to screenshots/town.png and screenshots/town_shop.png.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://town_picture_party.json"
const WALLET := "user://town_picture_town.json"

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
	# A hero at the forge, so the smith's craft list has a crafter.
	var builder := PartyBuilder.new()
	builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		PartyBuilder.classes()[0],
		"Borin",
		load("res://content/items/longsword.tres") as ItemData,
	)
	SaveGame.save_party(builder.members, SAVE)
	town._read_wallet()
	town.wallet.purse.add(5000)
	town.wallet.stash.append("res://content/items/ruby.tres")
	town._write_wallet()
	main.set_mode(main.Mode.TOWN)
	# Let the layout settle, so the 3D box is its true size in the first picture.
	for _frame in 30:
		await process_frame

	# The docks: the party comes ashore beside the harbour, under the Long Quay.
	town._enter_town()
	await process_frame
	await _shot("res://screenshots/town_docks.png")

	# The Mad Enchanter's Gate, the road into the dungeon. The gate already counts
	# as sent, so the picture stays in town instead of opening the dungeon.
	town.walker.cell = TownMap.GATES[1]["cell"]
	town.walker.facing = DungeonWalker.Facing.EAST
	town._gate_sent = town.walker.cell
	town._apply("")
	await process_frame
	await _shot("res://screenshots/town_gate.png")

	# The Shadow Woods beyond the gate: a path, a clearing and a pond.
	town._enter_woods()
	town.walker.cell = Vector2i(7, 5)
	town.walker.facing = DungeonWalker.Facing.NORTH
	town._apply("")
	await process_frame
	await _shot("res://screenshots/shadow_woods.png")

	# The square: houses on both sides of Cross Street.
	town._enter_town()
	town.walker.cell = Vector2i(15, 11)
	town.walker.facing = DungeonWalker.Facing.WEST
	town._apply("")
	await process_frame
	await _shot("res://screenshots/town.png")
	_check_distance(town)

	# Temple Lane: two doors face the lane, with their signs over them.
	town.walker.cell = Vector2i(7, 11)
	town.walker.facing = DungeonWalker.Facing.NORTH
	town._apply("")
	await process_frame
	await _shot("res://screenshots/town_lane.png")

	# Walk onto the smith's doorstep, so the counter opens.
	var smith := -1
	for i in town.map.building_count():
		if int(town.map.building(i)["kind"]) == TownMap.Kind.SMITH:
			smith = i
	_expect(smith >= 0, "the town has a smith")
	if smith >= 0:
		town.walker.cell = town.map.building(smith)["door"]
		town.walker.facing = DungeonWalker.Facing.EAST
		town._apply("")
		# Standing at a doorstep only says how to go in, so the party can walk past.
		await process_frame
		await _shot("res://screenshots/town_doorstep.png")
		# The counter opens when the party goes in.
		town._open_service(smith)
		await process_frame
		await _shot("res://screenshots/town_shop.png")

	# The city hall points the party at the ground the council gave it.
	town._close_service()
	town.wallet.deed = true
	town.wallet.followers = Frontier.SETTLERS
	town.wallet.built.clear()
	town._write_wallet()
	var hall := -1
	for i in town.map.building_count():
		if int(town.map.building(i)["kind"]) == TownMap.Kind.CITY_HALL:
			hall = i
	_expect(hall >= 0, "the town has a city hall")
	if hall >= 0:
		town.walker.cell = town.map.building(hall)["door"]
		town.walker.facing = DungeonWalker.Facing.WEST
		town._apply("")
		await process_frame
		await _shot("res://screenshots/town_hall.png")

	# The frontier: the deed, the settlers and the buildings of the woods.
	town._close_service()
	town.wallet.deed = true
	town.wallet.followers = Frontier.SETTLERS
	town.wallet.built.clear()
	town.wallet.built.append("palisade")
	town.wallet.built.append("lodgings")
	town.wallet.built.append("woodcutter")
	town.wallet.purse = Purse.new(9000)
	town._write_wallet()
	town._enter_woods()
	town.walker.cell = Vector2i(7, 5)
	town.walker.facing = DungeonWalker.Facing.NORTH
	town._apply("")
	await process_frame
	await _shot("res://screenshots/frontier.png")

	_clear()
	print("")
	if _failures == 0:
		print("TOWN PICTURE PASSED")
		quit(0)
	else:
		print("TOWN PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


## The distance draws: sky above the roofs, and land at the horizon, not the empty
## edge of the map. The horizon sits at the middle of the view, because the camera
## looks straight ahead.
func _check_distance(town: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var square := _pixels("res://screenshots/town.png")
	var docks := _pixels("res://screenshots/town_docks.png")
	if square == null or docks == null:
		_expect(false, "the town pictures load for the distance check")
		return
	var box: Control = town.get_node("ViewRow/ViewBox/ViewportContainer")
	var rect := box.get_global_rect()
	var middle := int(rect.get_center().x)
	var sky := square.get_pixel(middle, int(rect.position.y + rect.size.y * 0.2))
	_expect(sky.b > sky.r + 0.2 and sky.b > 0.6, "the sky shows above the roofs (%s)" % sky)
	var horizon := docks.get_pixel(middle, int(rect.get_center().y + rect.size.y * 0.2))
	_expect(
		horizon.g > horizon.b and horizon.b < sky.b - 0.2,
		"land shows at the horizon (%s)" % horizon,
	)


func _pixels(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Let the new world draw a few frames, so the picture is not a stale frame.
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
