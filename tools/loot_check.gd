extends SceneTree
## Checks the hoards of the dungeon: a room shows a chest, T takes it once, and the
## coin and the goods land in the town file.
##
## Run headless: godot --headless --path . --script res://tools/loot_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const VIEW := preload("res://scenes/exploration/explore_view.tscn")
const SCRATCH := "user://loot_check.json"
const PARTY := "user://loot_check_party.json"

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
	var view: Node = VIEW.instantiate()
	root.add_child(view)
	await process_frame
	view.town_path = SCRATCH
	view.party_path = PARTY
	view._enter(0, false)

	var room := -1
	for index in view._level.room_count():
		if view._has_loot(index):
			room = index
			break
	_expect(room >= 0, "the first level holds a room with a hoard")
	if room < 0:
		_finish()
		return

	var centre: Vector2i = view._room_centre(room)
	view._enter(0, false, centre)
	_expect(view._has_loot(room), "the hoard waits for the party")
	var hoard := Treasure.hoard(0, view._level.seed, room, view._role_of(room))
	_expect(String(hoard["text"]) != "", "the hoard reads as a line (%s)" % hoard["text"])
	_expect(
		String(hoard["reward"]) != "",
		"the take reads as a reward (%s)" % hoard["reward"],
	)

	view._take_hoard()
	var save := TownSave.new()
	save.load_town(SCRATCH)
	_expect(
		save.purse.copper == int(hoard["copper"]),
		"the purse holds the hoard's coin (%d of %d)" % [save.purse.copper, int(hoard["copper"])],
	)
	_expect(save.stash.size() == (hoard["items"] as Array).size(), "the bag holds the hoard's items")
	_expect(not view._has_loot(room), "a taken hoard is gone")

	view._take_hoard()
	var again := TownSave.new()
	again.load_town(SCRATCH)
	_expect(again.purse.copper == save.purse.copper, "a hoard cannot be taken twice")

	# The vault of a deep level always holds a hoard, and it is worth more.
	var deep: Node = VIEW.instantiate()
	root.add_child(deep)
	await process_frame
	deep.town_path = SCRATCH
	deep._enter(6, false)
	var vault := -1
	for index in deep._level.room_count():
		if deep._level.room_event(index) == "boss":
			vault = index
			break
	_expect(vault >= 0, "the depth 6 level has a vault")
	if vault >= 0:
		_expect(deep._has_loot(vault), "the vault holds a hoard")
		deep._walker.cell = deep._room_centre(vault)
		deep._take_hoard()
		var taken := TownSave.new()
		taken.load_town(SCRATCH)
		_expect(
			taken.purse.copper > save.purse.copper,
			"the deep vault pays more than a shallow room (%d then %d)" % [save.purse.copper, taken.purse.copper],
		)
	deep.queue_free()
	view.queue_free()
	await process_frame
	_clear()
	_finish()


func _finish() -> void:
	_clear()
	print("")
	if _failures == 0:
		print("LOOT CHECK PASSED")
		quit(0)
	else:
		print("LOOT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _clear() -> void:
	for path in [SCRATCH, PARTY]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
