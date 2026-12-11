extends SceneTree
## Headless test of the town grid (PLAN.md, M4).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/town_check.gd
##
## Exit code 0 = pass, 1 = at least one wrong result.

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var town := TownMap.new()
	_int(town.width, TownMap.WIDTH, "the town is %d cells wide" % TownMap.WIDTH)
	_int(town.height, TownMap.HEIGHT, "the town is %d cells high" % TownMap.HEIGHT)
	_expect(town.is_open(town.start), "the party starts on cobbles")
	_expect(town.street_name(town.start) == "Harbour Walk", "the start is Harbour Walk")
	_expect(
		town.kind(town.start + Vector2i(2, 0)) == TownMap.Cell.WATER,
		"the harbour lies beside the start",
	)

	# The town wall has two gates, one to the woods and one to the mountains.
	_int(town.gate_count(), 2, "the town wall has two gates")
	var gate_names := {}
	for i in town.gate_count():
		var gate := town.gate(i)
		var gate_cell: Vector2i = gate["cell"]
		_expect(town.is_open(gate_cell), "the gate at %s is open" % gate_cell)
		_expect(town.street_name(gate_cell) == String(gate["name"]), "the gate names itself")
		_expect(town.gate_at(gate_cell) == i, "the gate is known by its cell")
		gate_names[String(gate["name"])] = true
	_expect(gate_names.has("The Shadow Woods Gate"), "one gate leads to the Shadow Woods")
	_expect(not town.gate_leads_to_dungeon(0), "the Shadow Woods Gate does not lead into the dungeon")
	_expect(town.gate_leads_to_dungeon(1), "the Mad Enchanter's Gate leads into the dungeon")
	_expect(
		gate_names.has("The Mad Enchanter's Gate"),
		"one gate leads to the Mad Enchanter's mountains",
	)
	# The wall rings the town: every border cell is wall or water.
	var ringed := true
	for x in town.width:
		for y in [0, town.height - 1]:
			var k := town.kind(Vector2i(x, y))
			if k != TownMap.Cell.WALL and k != TownMap.Cell.WATER:
				ringed = false
	for y in town.height:
		for x in [0, town.width - 1]:
			var k := town.kind(Vector2i(x, y))
			if k != TownMap.Cell.WALL and k != TownMap.Cell.WATER:
				ringed = false
	_expect(ringed, "the town wall rings the town")

	# The Shadow Woods beyond the gate: a small ground the party can walk.
	var woods := ShadowWoods.new()
	_expect(woods.is_open(woods.start), "the woods start on open ground")
	_expect(woods.place_name(woods.start) != "", "the woods start has a name")
	_expect(woods.is_open(ShadowWoods.RETURN_CELL), "the way back is open")
	_expect(ShadowWoods.RETURN_CELL != woods.start, "the party does not arrive on the way back")
	_expect(woods.kind(Vector2i(11, 3)) == TownMap.Cell.WATER, "the woods have a pond")
	_expect(
		woods.street_name(Vector2i(7, 4)) == "The Clearing",
		"the middle of the woods is a clearing",
	)
	_expect(woods.building_count() == 0, "the woods have no buildings")
	_expect(woods.gate_count() == 0, "the woods have no gates")
	var trees := true
	for x in woods.width:
		for y in [0, woods.height - 1]:
			if woods.kind(Vector2i(x, y)) != TownMap.Cell.WALL:
				trees = false
	for y in woods.height:
		for x in [0, woods.width - 1]:
			if woods.kind(Vector2i(x, y)) != TownMap.Cell.WALL:
				trees = false
	_expect(trees, "the woods are ringed by trees")
	# The path joins the start to the clearing and to the way back.
	var reach := {woods.start: true}
	var queue: Array[Vector2i] = [woods.start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if reach.has(next) or not woods.is_open(next):
				continue
			reach[next] = true
			queue.append(next)
	_expect(reach.has(Vector2i(7, 4)), "the path reaches the clearing")
	_expect(reach.has(ShadowWoods.RETURN_CELL), "the path reaches the way back")

	# Fourteen buildings, one of each kind, each with its own name and keeper.
	_int(town.building_count(), 14, "the town has fourteen buildings")
	var kinds := {}
	var names := {}
	for i in town.building_count():
		var house := town.building(i)
		kinds[int(house["kind"])] = true
		var name := String(house["name"])
		_expect(not names.has(name), "the name %s is used once" % name)
		names[name] = true
		_expect(String(house["keeper"]) != "", "%s has a keeper" % name)
		_expect(String(house["line"]) != "", "%s has a greeting line" % name)
	_int(kinds.size(), 14, "all fourteen kinds of building are in town")

	# Every door stands on cobbles in front of its own walls.
	for i in town.building_count():
		var house := town.building(i)
		var name := String(house["name"])
		var door := house["door"] as Vector2i
		var rect := house["rect"] as Rect2i
		_expect(town.kind(door) == TownMap.Cell.DOOR, "%s has a doorstep" % name)
		_expect(town.is_open(door) and not town.blocks(door), "the door of %s is open" % name)
		_expect(town.door_at(door) == i, "the doorstep of %s names it" % name)
		_expect(not rect.has_point(door), "the doorstep of %s is outside its walls" % name)
		_expect(_touches(rect, door), "the doorstep of %s touches its walls" % name)
		_expect(_street_beside(town, door), "a street runs past the door of %s" % name)
		_expect(town.place_name(door) == name, "the doorstep of %s reads its name" % name)
		_expect(town.street_name(door) == "", "a doorstep is not a street (%s)" % name)
		_expect(town.building_at(rect.position) == i, "%s is known by its walls" % name)

	# One piece: every cobble is reachable from the square.
	var open := 0
	for y in town.height:
		for x in town.width:
			if town.is_open(Vector2i(x, y)):
				open += 1
	var seen := _flood(town)
	_int(seen.size(), open, "every cobbled cell is reachable from the square")

	# The party walks to every door one cell at a time, on the same rule as the
	# dungeon walker: a cell that blocks stops the step.
	for i in town.building_count():
		var house := town.building(i)
		_expect(
			_walk_to(town, town.start, house["door"] as Vector2i),
			"the party can walk to the door of %s" % house["name"],
		)

	# The harbour blocks the party, and the docks stand beside it.
	var water := Vector2i(28, 15)
	_expect(town.blocks(water), "the harbour blocks the party")
	_expect(town.place_name(water) == "The Harbour", "the harbour reads as the harbour")
	var docks := _building_of_kind(town, TownMap.Kind.DOCKS)
	_expect(docks >= 0, "the town has docks")
	if docks >= 0:
		var rect := town.buildings[docks]["rect"] as Rect2i
		_expect(_beside_water(town, rect), "the docks stand by the water")

	# The layout is written down, not rolled, so two towns are the same town.
	var again := TownMap.new()
	var same := again.building_count() == town.building_count()
	for i in town.building_count():
		if String(again.buildings[i]["name"]) != String(town.buildings[i]["name"]):
			same = false
		if (again.buildings[i]["door"] as Vector2i) != (town.buildings[i]["door"] as Vector2i):
			same = false
	_expect(same, "the town is the same on every build")
	_expect(again.kind(town.start) == town.kind(town.start), "the cobbles are the same too")

	print("")
	if _failures == 0:
		print("TOWN CHECK PASSED")
		quit(0)
	else:
		print("TOWN CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## True when the cell is in the ring around the rectangle: a doorstep touches the
## walls it stands in front of.
func _touches(rect: Rect2i, cell: Vector2i) -> bool:
	var ring := Rect2i(rect.position - Vector2i.ONE, rect.size + Vector2i(2, 2))
	return ring.has_point(cell)


## True when a street cell stands beside the door.
func _street_beside(town: TownMap, door: Vector2i) -> bool:
	for step: Vector2i in DungeonWalker.STEP.values():
		if town.kind(door + step) == TownMap.Cell.STREET:
			return true
	return false


## Every open cell reachable from the start.
func _flood(town: TownMap) -> Dictionary:
	var seen := {town.start: true}
	var queue: Array[Vector2i] = [town.start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_back()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next := here + step
			if seen.has(next) or not town.is_open(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## The cells of one step at a time from `from` to `to`, or an empty list.
func _path(town: TownMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		if here == to:
			break
		for step: Vector2i in DungeonWalker.STEP.values():
			var next := here + step
			if came.has(next) or town.blocks(next):
				continue
			came[next] = here
			queue.append(next)
	var steps: Array[Vector2i] = []
	if not came.has(to):
		return steps
	var cell := to
	while cell != from:
		var back: Vector2i = came[cell]
		steps.append(cell - back)
		cell = back
	steps.reverse()
	return steps


## Walks the party to a cell one step at a time. True when it gets there.
func _walk_to(town: TownMap, from: Vector2i, target: Vector2i) -> bool:
	var here := from
	for step: Vector2i in _path(town, from, target):
		var next := here + step
		if town.blocks(next):
			return false
		here = next
	return here == target


func _building_of_kind(town: TownMap, kind: int) -> int:
	for i in town.building_count():
		if int(town.buildings[i]["kind"]) == kind:
			return i
	return -1


## True when a water cell stands beside the rectangle.
func _beside_water(town: TownMap, rect: Rect2i) -> bool:
	for y in range(rect.position.y - 1, rect.end.y + 1):
		for x in range(rect.position.x - 1, rect.end.x + 1):
			if town.kind(Vector2i(x, y)) == TownMap.Cell.WATER:
				return true
	return false


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func _int(got: int, want: int, label: String) -> void:
	_expect(got == want, "%s (want %d, got %d)" % [label, want, got])
