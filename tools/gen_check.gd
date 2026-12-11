extends SceneTree
## Headless check of the procedural dungeon (DungeonGen) and the levels made from
## it (PLAN.md, "The deep").
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/gen_check.gd
##
## It rolls forty dungeons at each size and checks every one, then builds the two
## levels the game descends into and walks them.
## Exit code 0 = pass, 1 = at least one wrong result.

const SEEDS := 40
const SIZES := [24, 30]

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	# The same seed always makes the same dungeon.
	var a := DungeonGen.make(7, 24)
	var b := DungeonGen.make(7, 24)
	_expect(a["cells"] == b["cells"], "the same seed makes the same terrain")
	_expect(a["rooms"] == b["rooms"], "the same seed makes the same rooms")
	_expect(a["stairs_down"] == b["stairs_down"], "the same seed puts the stairs down in the same cell")
	_expect(DungeonGen.make(8, 24)["cells"] != a["cells"], "another seed makes another dungeon")

	# Every roll of both sizes is one piece, with rooms to walk into.
	for size in SIZES:
		var rooms := 0
		var rolls := 0
		var traps := 0
		var worst: Array[String] = []
		for seed in range(1, SEEDS + 1):
			var plan := DungeonGen.make(seed, size)
			rooms += (plan["rooms"] as Array).size()
			rolls += int(plan["attempts"])
			for room: Dictionary in plan["rooms"]:
				if String(room["event_id"]) == "trap":
					traps += 1
			var bad := _problems(plan, size)
			if not bad.is_empty():
				worst.append("seed %d: %s" % [seed, ", ".join(bad)])
		_expect(worst.is_empty(), "every %d x %d dungeon is valid (%s)" % [size, size, "; ".join(worst)])
		_expect(
			rooms >= SEEDS * DungeonGen.MIN_ROOMS,
			"%d x %d dungeons have %d rooms each" % [size, size, DungeonGen.MIN_ROOMS],
		)
		_expect(traps > 0, "%d x %d dungeons have trap rooms" % [size, size])
		print("  note  %d x %d: %d rooms, %d traps, %d rolls" % [size, size, rooms, traps, rolls])

	# The game levels below the two hand-made ones.
	var deep := DungeonLevel.new(2)
	_expect(deep.is_generated(), "depth 3 is a generated level")
	_int(deep.depth, 2, "the level knows its depth")
	_int(deep.width, 30, "the first deep level is 30 cells wide")
	_int(DungeonLevel.new(3).width, 24, "the next deep level is 24 cells wide")
	_expect(deep.is_stairs_up(deep.start), "the party lands on the stairs up")
	_expect(deep.is_stairs_down(deep.stairs_cell(true)), "the stairs down lead on")
	_expect(deep.stairs_cell(true) != deep.start, "the two stairs are not the same cell")
	_expect(deep.room_count() >= DungeonGen.MIN_ROOMS, "the deep level has rooms")
	_expect(
		deep.place_name(deep.start) == deep.room_name(deep.room_at(deep.start)),
		"the party lands in a named room",
	)
	var bare: Array[String] = []
	var fights := 0
	for room in deep.room_count():
		if deep.room_name(room) == "" or deep.room_text(room) == "":
			bare.append(str(room))
		if deep.encounter_at(room) != null:
			fights += 1
	_expect(bare.is_empty(), "every deep room has a name and a text (%s)" % ", ".join(bare))
	_expect(fights >= 1, "at least one deep room holds a fight")
	_expect(_same_deep(), "the deep level is the same on a second visit")
	_expect(_all_rooms_reachable(deep), "every deep room can be walked to")
	_expect(DungeonLevel.new(3).room_count() >= DungeonGen.MIN_ROOMS, "the level below that has rooms too")

	# The vault grows with depth: a deeper level holds the deeper court, and a very
	# deep one is harder still.
	var deep_six := DungeonLevel.new(6)
	var vault_six := _room_with_event(deep_six, "boss")
	var fight_six: EncounterData = null if vault_six < 0 else deep_six.encounter_at(vault_six)
	_expect(_fight_names(fight_six).has("Wraith"), "the depth 6 vault holds the court")
	var deep_twelve := DungeonLevel.new(12)
	var vault_twelve := _room_with_event(deep_twelve, "boss")
	var fight_twelve: EncounterData = null if vault_twelve < 0 else deep_twelve.encounter_at(vault_twelve)
	_expect(
		_fight_names(fight_twelve).size() > _fight_names(fight_six).size(),
		"a depth 12 vault brings more foes than a depth 6 one (%d then %d)"
		% [_fight_names(fight_six).size(), _fight_names(fight_twelve).size()],
	)
	_expect(
		_fight_hp(fight_twelve) > _fight_hp(fight_six),
		"a depth 12 vault is harder than a depth 6 one (%d then %d hit points)"
		% [_fight_hp(fight_six), _fight_hp(fight_twelve)],
	)
	# A fight happens on the ground of its room: the room gives the board, scaled so
	# the whole court fits.
	var vault_rows: Array[String] = deep_six.room_shape(vault_six)
	_expect(not vault_rows.is_empty(), "a room gives a battle board")
	_expect(
		vault_rows.size() == 12 and String(vault_rows[0]).length() == 12,
		"a 6 x 6 room is a 12 x 12 board (%dx%d)" % [vault_rows.size(), String(vault_rows[0]).length()],
	)
	var floor := 0
	for row in vault_rows:
		for i in String(row).length():
			if String(row)[i] != "#":
				floor += 1
	_expect(floor >= 64, "the vault board has real ground to cross (%d cells)" % floor)
	_expect(
		not DungeonLevel.new(0).room_shape(1).is_empty(), "a hand-made room gives a board too"
	)
	_expect(DungeonLevel.new(2).room_shape(-1).is_empty(), "a patrol has no room board")
	var tough := false
	if fight_twelve != null:
		for fighter in fight_twelve.fighters():
			if fighter.display_name.begins_with("Skeleton Servant") and fighter.max_hit_points > 4:
				tough = true
	_expect(tough, "the depth 12 court holds servants tougher than a plain skeleton")

	# The history: who held the level, what they built, and who waits at the bottom.
	var story := deep.chronicle()
	_expect(story.size() >= 4, "the deep level has a chronicle")
	_expect(story[0].begins_with("Year 1."), "the chronicle starts at the founding")
	var story_plan: Dictionary = DungeonGen.make(7, 24)
	var first_story: Array = story_plan["story"]
	var second_story: Array = DungeonGen.make(7, 24)["story"]
	var story_rooms := (story_plan["rooms"] as Array).size()
	var same := first_story.size() == second_story.size()
	for i in mini(first_story.size(), second_story.size()):
		if String(first_story[i]["text"]) != String(second_story[i]["text"]):
			same = false
		if int(first_story[i]["place"]) != int(second_story[i]["place"]):
			same = false
	_expect(same, "the same seed tells the same story")
	var placed := true
	for line in first_story:
		var place := int(line["place"])
		if place < 0 or place >= story_rooms:
			placed = false
	_expect(placed, "every year of the chronicle has a room")
	var unheld: Array[String] = []
	for room in deep.room_count():
		if deep.room_holder(room) == "":
			unheld.append(str(room))
	_expect(unheld.is_empty(), "every deep room has a holder (%s)" % ", ".join(unheld))
	var boss := _room_with_event(deep, "boss")
	_expect(boss >= 0, "the deep level has a boss room")
	if boss >= 0:
		var fight := deep.encounter_at(boss)
		_expect(fight != null, "the boss room holds a fight")
		if fight != null:
			var names: Array[String] = []
			for fighter in fight.fighters():
				names.append(fighter.display_name)
			_expect(
				names.has("Enchanter's Simulacrum"),
				"the boss of the deep is the Simulacrum (%s)" % ", ".join(names),
			)

	# A secret door looks like rock until the party looks at it.
	var secret := _find(deep, DungeonLevel.Cell.SECRET_DOOR)
	_expect(secret.x >= 0, "the treasure room is behind a secret door")
	if secret.x >= 0:
		_expect(not deep.is_open(secret), "a secret door is not open")
		_expect(deep.blocks(secret), "a secret door stops the party like rock")
		_expect(deep.open_secret(secret), "looking at a secret door opens it")
		_expect(deep.is_open(secret), "the way through is open after the find")
		_expect(not deep.open_secret(secret), "an open secret door cannot be opened again")

	print("")
	if _failures == 0:
		print("GEN CHECK PASSED")
		quit(0)
	else:
		print("GEN CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## The room in `list` that holds `event`, or an empty dictionary.
func _plan_room(list: Array, event: String) -> Dictionary:
	for room in list:
		if String(room["event_id"]) == event:
			return room
	return {}


## `list` without the room with the same id as `room`.
func _without(list: Array, room: Dictionary) -> Array:
	if room.is_empty():
		return list
	var rest: Array = []
	for other in list:
		if int(other["id"]) != int(room["id"]):
			rest.append(other)
	return rest


## True when a room in `list` has `count` ways in.
func _has_ways(list: Array, count: int) -> bool:
	for room in list:
		if int(room["ways"]) == count:
			return true
	return false


## Every rule a rolled dungeon must keep.
func _problems(plan: Dictionary, size: int) -> Array[String]:
	var bad: Array[String] = []
	var cells: PackedByteArray = plan["cells"]
	if cells.size() != size * size:
		bad.append("the grid is %d cells" % cells.size())
		return bad
	var up := 0
	var down := 0
	var doors := 0
	var secrets := 0
	var open := 0
	for index in cells.size():
		var terrain := int(cells[index])
		if terrain < DungeonGen.Terrain.SOLID or terrain > DungeonGen.Terrain.STAIRS_DOWN:
			bad.append("terrain %d" % terrain)
		match terrain:
			DungeonGen.Terrain.STAIRS_UP:
				up += 1
			DungeonGen.Terrain.STAIRS_DOWN:
				down += 1
			DungeonGen.Terrain.DOOR:
				doors += 1
			DungeonGen.Terrain.SECRET:
				secrets += 1
		if terrain != DungeonGen.Terrain.SOLID:
			open += 1
	if up != 1:
		bad.append("%d stairs up" % up)
	if down != 1:
		bad.append("%d stairs down" % down)
	if doors < 1:
		bad.append("no door")
	if secrets < 1:
		bad.append("no secret door")
	if plan["stairs_up"] == plan["stairs_down"]:
		bad.append("one stair for both")
	if open != int(plan["open"]):
		bad.append("%d open cells, plan says %d" % [open, int(plan["open"])])
	if not plan["connected"]:
		bad.append("%d of %d open cells can be walked to" % [int(plan["reached"]), open])

	var rooms: Array = plan["rooms"]
	if rooms.size() < DungeonGen.MIN_ROOMS:
		bad.append("%d rooms" % rooms.size())
	var roles := {}
	for room: Dictionary in rooms:
		var rect: Rect2i = room["rect"]
		if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > size or rect.end.y > size:
			bad.append("room %d leaves the grid" % int(room["id"]))
			continue
		var centre := rect.position + Vector2i(2, 2)
		if int(cells[centre.y * size + centre.x]) == DungeonGen.Terrain.SOLID:
			bad.append("room %d has no floor at its centre" % int(room["id"]))
		var links: Array = room["connections"]
		if links.is_empty():
			bad.append("room %d has no way in" % int(room["id"]))
		var role := int(room["role"])
		roles[role] = int(roles.get(role, 0)) + 1
		if String(room["holder"]) == "" or String(room["name"]) == "" or String(room["text"]) == "":
			bad.append("room %d has no history" % int(room["id"]))
		var event := String(room["event_id"])
		var fight := String(room["fight"])
		if event == "guardroom" and fight == "":
			bad.append("the watch in room %d has no fight" % int(room["id"]))
		if event == "trap" and fight != "":
			bad.append("the trap room %d also holds a fight" % int(room["id"]))
		if event == "boss" and fight != "res://content/encounters/simulacrum.tres":
			bad.append("the boss room %d does not hold the Simulacrum" % int(room["id"]))
	# The history shapes the map, not only the labels: the trap at a chokepoint,
	# the shrine at a dead end, the homes nearest the gate.
	var free_all: Array = []
	for room in rooms:
		var role := int(room["role"])
		if role == DungeonGen.Role.ENTRANCE or role == DungeonGen.Role.BOSS or role == DungeonGen.Role.TREASURE:
			continue
		free_all.append(room)
	# The trap goes first: a chokepoint if the map has one.
	var trap_room := _plan_room(free_all, "trap")
	if not trap_room.is_empty() and _has_ways(free_all, 2) and int(trap_room["ways"]) != 2:
		bad.append("the trap is not at a chokepoint")
	var left := _without(free_all, trap_room)
	# Then the shrine: a dead end, or a quiet pass-through when there is none.
	var shrine_room := _plan_room(left, "shrine")
	if not shrine_room.is_empty():
		if _has_ways(left, 1) and int(shrine_room["ways"]) != 1:
			bad.append("the shrine is not at a dead end")
		if not _has_ways(left, 1) and _has_ways(left, 2) and int(shrine_room["ways"]) != 2:
			bad.append("the shrine is not at a quiet pass-through")
	var rest := _without(left, shrine_room)
	# Then the homes: the rooms nearest the gate.
	var home_near := 999
	var free_near := 999
	for room in rest:
		if int(room["role"]) == DungeonGen.Role.HOME:
			home_near = mini(home_near, int(room["near"]))
		else:
			free_near = mini(free_near, int(room["near"]))
	if home_near < 999 and free_near < 999 and home_near > free_near:
		bad.append("a home is not the nearest free room")
	if home_near >= 999 and not rest.is_empty():
		bad.append("no home")

	if int(roles.get(DungeonGen.Role.ENTRANCE, 0)) != 1:
		bad.append("no single entrance")
	if int(roles.get(DungeonGen.Role.BOSS, 0)) != 1:
		bad.append("no single boss room")
	if int(roles.get(DungeonGen.Role.TREASURE, 0)) == 0:
		bad.append("no treasure room")

	if (plan["story"] as Array).size() < 4:
		bad.append("the chronicle is short")

	var up_cell: Vector2i = plan["stairs_up"]
	var down_cell: Vector2i = plan["stairs_down"]
	if not _in_role(rooms, up_cell, DungeonGen.Role.ENTRANCE):
		bad.append("the stairs up leave the entrance")
	if not _in_role(rooms, down_cell, DungeonGen.Role.BOSS):
		bad.append("the stairs down leave the boss room")
	for index in cells.size():
		if int(cells[index]) != DungeonGen.Terrain.SECRET:
			continue
		var cell := Vector2i(index % size, floori(float(index) / float(size)))
		if not _on_edge(rooms, cell, DungeonGen.Role.TREASURE):
			bad.append("a secret door stands outside the treasure room")
	return bad


## The names of a fight's fighters.
func _fight_names(fight: EncounterData) -> Array[String]:
	var names: Array[String] = []
	if fight == null:
		return names
	for fighter in fight.fighters():
		names.append(fighter.display_name)
	return names


## The hit points of a fight together.
func _fight_hp(fight: EncounterData) -> int:
	if fight == null:
		return 0
	var total := 0
	for fighter in fight.fighters():
		total += fighter.max_hit_points
	return total


## The room with an event, or -1.
func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


func _in_role(rooms: Array, cell: Vector2i, role: int) -> bool:
	for room: Dictionary in rooms:
		var rect: Rect2i = room["rect"]
		if int(room["role"]) == role and rect.has_point(cell):
			return true
	return false


func _on_edge(rooms: Array, cell: Vector2i, role: int) -> bool:
	for room: Dictionary in rooms:
		var rect: Rect2i = room["rect"]
		if int(room["role"]) != role or not rect.has_point(cell):
			continue
		return cell.x == rect.position.x or cell.y == rect.position.y \
			or cell.x == rect.end.x - 1 or cell.y == rect.end.y - 1
	return false


## The level the game builds now is the same as the one it built a moment ago.
func _same_deep() -> bool:
	var one := DungeonLevel.new(2)
	var two := DungeonLevel.new(2)
	if one.width != two.width or one.room_count() != two.room_count():
		return false
	if one.stairs_cell(true) != two.stairs_cell(true) or one.start != two.start:
		return false
	for y in one.height:
		for x in one.width:
			if one.kind(Vector2i(x, y)) != two.kind(Vector2i(x, y)):
				return false
	return true


## Every room centre can be walked to from the start. A shut door and a secret
## door count as a way through, because the party can open both.
func _all_rooms_reachable(level: DungeonLevel) -> bool:
	var seen := {level.start: true}
	var queue: Array[Vector2i] = [level.start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if seen.has(next):
				continue
			if not level.is_open(next) and not level.is_closed_door(next) and not level.is_secret_door(next):
				continue
			seen[next] = true
			queue.append(next)
	for room in level.room_count():
		if not seen.has(DungeonLevel._centre(level.rooms[room])):
			return false
	return true


func _find(level: DungeonLevel, kind: int) -> Vector2i:
	for y in level.height:
		for x in level.width:
			if level.kind(Vector2i(x, y)) == kind:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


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
