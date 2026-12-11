extends SceneTree
## Takes one picture of a generated deep level, and proves the stairs both ways.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/deep_picture.gd
##
## The picture goes to screenshots/deep_level.png. A headless run skips the
## picture and only checks the stairs.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## A fight in the deep level saves the party, so this run gets its own file.
const SAVE := "user://deep_picture_party.json"
const SHOT := "res://screenshots/deep_level.png"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear_save()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var main: Node = MAIN.instantiate()
	root.add_child(main)  # runs _ready() on every view
	await process_frame
	var explore: Node = main.get_node("%ExploreView")
	var combat: Node = main.get_node("%CombatView")
	combat.party_path = SAVE
	main.set_mode(main.Mode.EXPLORE)
	for _frame in 10:  # the window can settle a size of its own first
		await process_frame

	# Stand on the stair in the Hidden Store and take it down.
	var stair := DungeonLevel.new(1).stairs_cell(true)
	_expect(stair != Vector2i(-1, -1), "the Hidden Store holds the stairs down")
	# The Hidden Store has a fight. This picture is about the stairs, so the room
	# counts as won: "1:3" is depth 1, room 3.
	explore._cleared["1:3"] = true
	explore._enter(1, true, stair)
	await process_frame
	_key(explore, KEY_DOWN)
	await process_frame
	await process_frame
	_expect(explore._level.depth == 2, "the stairs down reach a generated level")
	_expect(explore._level.is_generated(), "the level below is generated")
	_expect(explore._walker.cell == explore._level.start, "the party lands on the deep landing")

	# Walk to a corner of the landing hall and look along it, so the picture shows
	# the size of a deep room and not a wall one cell away.
	var hall: int = explore._level.room_at(explore._walker.cell)
	_expect(hall >= 0, "the party lands in a room")
	if hall >= 0:
		var rect: Rect2i = explore._level.rooms[hall]
		var corner := rect.position + Vector2i(1, 1)
		for _try in 8:
			var here: Vector2i = explore._walker.cell
			if here == corner:
				break
			var step := Vector2i(signi(corner.x - here.x), 0)
			if here.x == corner.x:
				step = Vector2i(0, signi(corner.y - here.y))
			_face(explore._walker, step)
			_key(explore, KEY_UP)
			await process_frame
		for _turn in 4:  # look across the hall, so the far wall shows
			if explore._walker.facing == DungeonWalker.Facing.EAST:
				break
			_key(explore, KEY_RIGHT)
			await process_frame
		_expect(explore._level.room_at(explore._walker.cell) == hall, "the party stands in the hall")
	await _shot()

	# A secret door looks like rock until the party looks at it.
	var secret := _find(explore._level, DungeonLevel.Cell.SECRET_DOOR)
	_expect(secret != Vector2i(-1, -1), "the deep level hides a secret door")
	var beside := _open_beside(explore._level, secret)
	_expect(beside != Vector2i(-1, -1), "the secret door has an open cell beside it")
	if beside != Vector2i(-1, -1):
		explore._enter(2, false, beside)
		await process_frame
		_face(explore._walker, secret - beside)
		_key(explore, KEY_L)
		await process_frame
		_expect(explore._level.is_open(secret), "L opens the secret door in play")

	# A wandering patrol, so the picture shows the new monsters on the board.
	explore.wander_chance = 1.0
	explore._enter(2, false)
	await process_frame
	var patrol_way := _way_out(explore._level, explore._walker.cell)
	if patrol_way != Vector2i.ZERO:
		_face(explore._walker, patrol_way)
		_key(explore, KEY_UP)  # a shut door opens
		await process_frame
		_key(explore, KEY_UP)  # the party steps through
		await process_frame
		_expect(combat.visible, "a step wakes a wandering patrol")
		if combat.visible:
			await _shot("res://screenshots/wandering.png")
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					fighter.take_damage(99)
			combat._after_action()
			await process_frame

	# The vault fight happens on the ground of the vault room: a picture of it.
	var boss := _room_with_event(explore._level, "boss")
	_expect(boss >= 0, "the deep level has a vault")
	if boss >= 0:
		explore._enter(2, false, DungeonLevel._centre(explore._level.rooms[boss]))
		await process_frame
		_expect(combat.visible, "the vault fight starts")
		if combat.visible:
			await _shot("res://screenshots/vault_fight.png")
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					fighter.take_damage(99)
			combat._after_action()
			await process_frame

	# The way back up returns to the stair the party came down.
	explore._enter(2, false)
	await process_frame
	_key(explore, KEY_U)
	await process_frame
	await process_frame
	_expect(explore._level.depth == 1, "the stairs up leave the deep level")
	_expect(explore._walker.cell == stair, "the party comes back to the Hidden Store stair")

	_clear_save()
	print("")
	if _failures == 0:
		print("DEEP PICTURE PASSED")
		quit(0)
	else:
		print("DEEP PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


## Saves the frame as a PNG in the project's screenshots folder. A headless run has
## no frame to save.
func _shot(path: String = SHOT) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture for %s" % path)
		return
	var err := image.save_png(ProjectSettings.globalize_path(path))
	_expect(err == OK, "the picture %s is saved" % path.get_file())


## The room with an event, or -1.
func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


## The first cell of a kind, or (-1, -1).
func _find(level: DungeonLevel, kind: int) -> Vector2i:
	for y in level.height:
		for x in level.width:
			if level.kind(Vector2i(x, y)) == kind:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## An open cell beside `cell`, where the party can stand to look at it.
func _open_beside(level: DungeonLevel, cell: Vector2i) -> Vector2i:
	for step: Vector2i in DungeonWalker.STEP.values():
		if level.is_open(cell + step):
			return cell + step
	return Vector2i(-1, -1)


## The way out of a room: a door beside the party if there is one, else the first
## open cell.
func _way_out(level: DungeonLevel, cell: Vector2i) -> Vector2i:
	for step: Vector2i in DungeonWalker.STEP.values():
		if level.is_closed_door(cell + step):
			return step
	for step: Vector2i in DungeonWalker.STEP.values():
		if level.is_open(cell + step):
			return step
	return Vector2i.ZERO


## Turns the party to look along `step`.
func _face(walker: DungeonWalker, step: Vector2i) -> void:
	var want := -1
	match step:
		Vector2i(0, -1):
			want = DungeonWalker.Facing.NORTH
		Vector2i(1, 0):
			want = DungeonWalker.Facing.EAST
		Vector2i(0, 1):
			want = DungeonWalker.Facing.SOUTH
		Vector2i(-1, 0):
			want = DungeonWalker.Facing.WEST
	var turns := 0
	while want >= 0 and walker.facing != want and turns < 4:
		walker.turn_right()
		turns += 1


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
