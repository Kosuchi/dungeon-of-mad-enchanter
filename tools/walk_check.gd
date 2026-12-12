extends SceneTree
## Walks the party through both dungeon levels and starts every fight (PLAN.md, M4).
##
## Run from the project folder, with a window, so the pictures can be taken:
##   godot --path . --resolution 1280x720 --script res://tools/walk_check.gd
##
## It takes the real keys through `explore_view._input()`, so doors, stairs and the
## fights run as they do in play. Each fight is won at once, so the party can walk
## on; the pictures are the point, not the fight. Screenshots of the first room and
## of one fight of each kind go to `screenshots/` in the project. A headless run
## skips the pictures and only says that every fight starts.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The fights save the party, so this run gets its own scratch file.
const SAVE := "user://walk_check_party.json"
const SHOT_DIR := "res://screenshots"
## The fights worth a picture, by "depth:room" and the file name.
const SHOTS := {
	"0:3": "01_antechamber",
	"0:4": "02_great_hall",
	"0:6": "03_cellar",
	"0:7": "04_old_kitchen",
	"0:8": "05_workroom",
	"1:1": "06_barrel_room",
	"1:2": "07_the_well",
	"1:3": "08_hidden_store",
}

var _failures := 0
var _started := false
var _main: Node
var _explore: Node
var _combat: Node
var _fights := 0
## Rooms whose fight started, by "depth:room".
var _started_rooms := {}


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear_save()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_main = MAIN.instantiate()
	root.add_child(_main)  # runs _ready() on every view
	await process_frame
	_explore = _main.get_node("%ExploreView")
	_combat = _main.get_node("%CombatView")
	_combat.party_path = SAVE
	_main.set_mode(_main.Mode.EXPLORE)
	for _frame in 10:  # the window can settle a size of its own first
		await process_frame
	await _shot("00_entry_hall")

	await _visit_every_room()
	await _descend()
	await _visit_every_room()

	# Every room that has a fight in its file must have started that fight.
	var expected := {}
	for depth in 2:
		var fresh := DungeonLevel.new(depth)
		for room in fresh.room_count():
			if fresh.encounter_at(room) != null:
				expected["%d:%d" % [depth, room]] = fresh.room_name(room)
	var missed: Array[String] = []
	for key in expected:
		if not _started_rooms.has(key):
			missed.append(expected[key])
	_expect(missed.is_empty(), "every room with a fight started it (%s)" % ", ".join(missed))
	_int(_fights, expected.size(), "the party met every fight")
	_expect(_main.mode == _main.Mode.EXPLORE, "the party is back in the dungeon at the end")

	_clear_save()
	print("")
	if _failures == 0:
		print("WALK CHECK PASSED")
		quit(0)
	else:
		print("WALK CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Walks into every room of the level the party stands on, and fights what is there.
func _visit_every_room() -> void:
	var level: DungeonLevel = _explore._level
	for room in level.room_count():
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		var tries := 0
		# A fight can start on the way, so the walk is taken again after each one.
		while not await _walk_to(centre) and tries < 8:
			tries += 1
			if not _combat.visible:
				_failures += 1
				printerr(
					"  FAIL  cannot walk to %s: stopped at %s, wanted %s" % [
						level.room_name(room), _explore._walker.cell, centre,
					]
				)
				break
			await _resolve_fight()


## Takes the stairs down and waits until the party stands on the level below.
func _descend() -> void:
	var level: DungeonLevel = _explore._level
	await _walk_to(level.stairs_cell(true))
	_key(_explore, KEY_DOWN)
	await process_frame
	await process_frame
	_int(_explore._level.depth, level.depth + 1, "the party takes the stairs down")


## Wins the fight at once, so the party can walk on. A picture is taken first for
## the rooms on the list. The fight belongs to the room the party stands in, which
## may not be the room it was walking to.
func _resolve_fight() -> void:
	var level: DungeonLevel = _explore._level
	var here := level.room_at(_explore._walker.cell)
	var key := "%d:%d" % [level.depth, here]
	_started_rooms[key] = true
	_fights += 1
	await process_frame
	await process_frame
	if SHOTS.has(key):
		await _shot(SHOTS[key])
	for fighter in _combat.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(99)
	_combat._after_action()
	await process_frame
	await process_frame
	_expect(not _combat.visible, "the fight in %s is over" % level.room_name(here))
	# Goods open the loot sheet over the dungeon, as in play. C closes it, so the
	# walk goes on.
	if _main._sheet_open:
		_main._unhandled_key_input(_event(KEY_C))
		await process_frame
	_expect(not _main._sheet_open, "the loot sheet closes after the fight in %s" % level.room_name(here))


## Saves the frame as a PNG in the project's screenshots folder. A headless run has
## no frame to save, so the pictures are skipped.
func _shot(file_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture for %s" % file_name)
		return
	var path := ProjectSettings.globalize_path(SHOT_DIR.path_join(file_name + ".png"))
	var err := image.save_png(path)
	_expect(err == OK, "the picture of %s is saved" % file_name)


## Walks one cell at a time to `target`. True when the party stands there, false when
## a fight stopped the walk or the way is closed. A closed door takes a second
## press, as in play.
func _walk_to(target: Vector2i) -> bool:
	var level: DungeonLevel = _explore._level
	var path := _path(level, _explore._walker.cell, target)
	for step in path:
		if _combat.visible:
			return false
		var tries := 0
		while _explore._walker.cell != step and tries < 4 and not _combat.visible:
			_face(step - _explore._walker.cell)
			_key(_explore, KEY_UP)
			await process_frame
			tries += 1
	return _explore._walker.cell == target and not _combat.visible


## Turns the party to look along `step`.
func _face(step: Vector2i) -> void:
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
	if want < 0:
		return
	var turns := 0
	while _explore._walker.facing != want and turns < 4:
		_key(_explore, KEY_RIGHT)
		turns += 1


## The cells to step through, corners included. Rock stops the search; a closed door
## does not, because the party can open it.
func _path(level: DungeonLevel, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(to):
		var cell: Vector2i = queue.pop_front()
		for step in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if came.has(next):
				continue
			if not level.is_open(next) and not level.is_closed_door(next):
				continue
			came[next] = cell
			queue.append(next)
	var path: Array[Vector2i] = []
	if not came.has(to):
		return path
	var walk := to
	while walk != from:
		path.push_front(walk)
		walk = came[walk]
	return path


func _key(view: Node, code: Key) -> void:
	view._input(_event(code))


func _event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
