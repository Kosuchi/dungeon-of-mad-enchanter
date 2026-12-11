class_name DungeonGen
extends RefCounted
## A procedural dungeon, made by wave function collapse (CC0).
##
## The level is a square lattice of MODULE x MODULE cell blocks. Every block
## starts as a superposition of all module shapes. A module shape says which of
## its four sides are open: a room with one door, a straight passage, a corner, a
## junction. Two modules may stand side by side only when both agree about the
## side between them, and no two rooms touch without a passage between them. The
## block with the fewest shapes left collapses first, and the collapse pushes onto
## its neighbours, as in WFC. The whole dungeon is one roll from a seed: the same
## seed makes the same cells, rooms and stairs.
##
## The result is plain data: a terrain code per cell (0 solid, 1 floor, 2 door,
## 3 secret door, 4 stairs up, 5 stairs down), a region id per cell, rooms with a
## role, their connections, their event, and the two stairs. No node, no scene,
## no picture, so the checks can roll a thousand dungeons headless.

## Terrain codes of one cell. The numbers are part of the data.
enum Terrain { SOLID, FLOOR, DOOR, SECRET, STAIRS_UP, STAIRS_DOWN }

## What a room is for. HALL is a plain chamber. The last four are what a people
## built there, and DungeonHistory decides them.
enum Role { ENTRANCE, BOSS, TREASURE, GUARDROOM, SHRINE, HALL, TRAP, HOME, WORKSHOP, TRADE }

## What waits in a room, if anything.
enum Event { NONE, FIXED_ENCOUNTER, TREASURE, TRAP, LORE_TEXT, BOSS }

## Cells on a side of one module block, and of the openings in it. A room is a
## 4 x 4 hall inside its block, so a fight has real ground to cross.
const MODULE := 6
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## The two cells of each open side, in the order of SIDES.
const SIDE_CELLS := [
	[Vector2i(2, 0), Vector2i(3, 0)],
	[Vector2i(5, 2), Vector2i(5, 3)],
	[Vector2i(2, 5), Vector2i(3, 5)],
	[Vector2i(0, 2), Vector2i(0, 3)],
]
## The two cells that join the middle of a block to each side, in the order of
## SIDES.
const ARMS := [
	[Vector2i(2, 1), Vector2i(3, 1)],
	[Vector2i(4, 2), Vector2i(4, 3)],
	[Vector2i(2, 4), Vector2i(3, 4)],
	[Vector2i(1, 2), Vector2i(1, 3)],
]

## Module kinds.
const EMPTY := 0
const PASSAGE := 1
const ROOM := 2

## A roll is kept only when it is one piece and has this many rooms. A roll that
## fails is thrown away and rolled again from a new sub-seed. Five rooms leave
## room for the gate, the vault, the hoard, a trap and a shrine.
const ATTEMPTS := 32
const MIN_ROOMS := 5

var _rng := RandomNumberGenerator.new()
var _masks := PackedInt32Array()
var _kinds := PackedInt32Array()
var _weights := PackedFloat32Array()
## For each side, the modules whose matching side is open.
var _open_sides := PackedInt64Array()
## _support[module][side] = the modules allowed in the neighbour on that side.
var _support: Array[PackedInt64Array] = []


## A fresh dungeon from a seed. `size` is 24 or 30 cells on a side.
static func make(seed_: int, size_: int = 24) -> Dictionary:
	var gen := DungeonGen.new()
	return gen.generate(seed_, size_)


func generate(seed_: int, size_: int = 24) -> Dictionary:
	_build_modules()
	_build_support()
	# Three modules on a side is the smallest lattice that holds a walk.
	size_ = maxi(size_, MODULE * 3)
	var plan := {}
	var tries := 0
	for attempt in ATTEMPTS:
		tries += 1
		_rng.seed = seed_ * 7919 + attempt * 104729
		var rolled := _roll(size_, seed_)
		if rolled.is_empty():
			continue
		plan = rolled
		if plan["connected"] and (plan["rooms"] as Array).size() >= MIN_ROOMS:
			break
	if plan.is_empty():
		# Every roll hit a contradiction, which the weights make very rare. A plain
		# two-room plan keeps the caller alive and lets the check name the seed.
		plan = _plain(size_)
	plan["seed"] = seed_
	plan["size"] = size_
	plan["attempts"] = tries
	return plan


## The module set. A room is any mask except none, so a room can have one door or
## four. Passages are the straight runs, the corners, the T junctions and the
## cross.
func _build_modules() -> void:
	_masks.clear()
	_kinds.clear()
	_weights.clear()
	_add(0, EMPTY, 8.0)
	for mask in [5, 10]:
		_add(mask, PASSAGE, 4.0)
	for mask in [3, 6, 12, 9]:
		_add(mask, PASSAGE, 4.0)
	for mask in [7, 14, 13, 11]:
		_add(mask, PASSAGE, 2.0)
	_add(15, PASSAGE, 1.0)
	for mask in range(1, 16):
		_add(mask, ROOM, 2.2)
	_open_sides.resize(4)
	_open_sides.fill(0)
	for m in _masks.size():
		for d in 4:
			if ((_masks[m] >> d) & 1) != 0:
				_open_sides[d] |= (1 << m)


func _add(mask: int, kind: int, weight: float) -> void:
	_masks.append(mask)
	_kinds.append(kind)
	_weights.append(weight)


## Two modules fit side by side when the side they share is open on both or shut
## on both. Two rooms never fit together, so a door always leads to a passage.
func _build_support() -> void:
	_support.clear()
	for a in _masks.size():
		var per_side := PackedInt64Array()
		per_side.resize(4)
		for d in 4:
			var bits := 0
			var open_a := (_masks[a] >> d) & 1
			var opposite := (d + 2) % 4
			for b in _masks.size():
				if open_a != ((_masks[b] >> opposite) & 1):
					continue
				if _kinds[a] == ROOM and _kinds[b] == ROOM:
					continue
				bits |= (1 << b)
			per_side[d] = bits
		_support.append(per_side)


## One roll: collapse every block, then carve the cells and name the rooms.
func _roll(size_: int, seed_: int) -> Dictionary:
	var cols := floori(float(size_) / float(MODULE))
	var count := cols * cols
	var wave: Array[int] = []
	var queue: Array[int] = []
	for index in count:
		wave.append(_start_mask(index, cols))
		queue.append(index)
	if not _propagate(wave, queue, cols):
		return {}
	var guard := count * 4
	while guard > 0:
		guard -= 1
		var pick := _lowest(wave)
		if pick < 0:
			break
		var bits: int = wave[pick]
		wave[pick] = 1 << _choose(bits)
		var pushed: Array[int] = [pick]
		if not _propagate(wave, pushed, cols):
			return {}
	if guard <= 0:
		return {}
	var chosen := PackedInt32Array()
	chosen.resize(count)
	for index in count:
		chosen[index] = _first_bit(wave[index])
	return _carve(chosen, size_, cols, seed_)


## What a block may be at the start: every module, less the shapes that open a
## side off the edge of the grid.
func _start_mask(index: int, cols: int) -> int:
	var mask := (1 << _masks.size()) - 1
	var col := index % cols
	var row := floori(float(index) / float(cols))
	for d in 4:
		var step: Vector2i = SIDES[d]
		var next := Vector2i(col, row) + step
		if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= cols:
			mask &= ~int(_open_sides[d])
	return mask


## The block with the fewest shapes left, which collapses next. First found wins,
## so the order is the same on every machine. -1 when every block is settled.
func _lowest(wave: Array[int]) -> int:
	var best := -1
	var best_count := 999
	for index in wave.size():
		var count := _popcount(wave[index])
		if count > 1 and count < best_count:
			best_count = count
			best = index
	return best


## One shape for a block, picked by weight from the shapes it still allows.
func _choose(bits: int) -> int:
	var total := 0.0
	for m in _masks.size():
		if ((bits >> m) & 1) != 0:
			total += _weights[m]
	if total <= 0.0:
		return _first_bit(bits)
	var roll := _rng.randf() * total
	for m in _masks.size():
		if ((bits >> m) & 1) == 0:
			continue
		roll -= _weights[m]
		if roll <= 0.0:
			return m
	return _first_bit(bits)


## Cut every block that no longer fits its neighbours. False on a contradiction,
## which throws the whole roll away.
func _propagate(wave: Array[int], queue: Array[int], cols: int) -> bool:
	while not queue.is_empty():
		var index: int = queue.pop_back()
		var here: int = wave[index]
		for d in 4:
			var next := _neighbour(index, d, cols)
			if next < 0:
				continue
			var allowed := 0
			for m in _masks.size():
				if ((here >> m) & 1) != 0:
					allowed |= int(_support[m][d])
			if allowed == 0:
				return false
			var before: int = wave[next]
			var after := before & allowed
			if after == before:
				continue
			if after == 0:
				return false
			wave[next] = after
			queue.append(next)
	return true


func _neighbour(index: int, d: int, cols: int) -> int:
	var col := index % cols
	var row := floori(float(index) / float(cols))
	var step: Vector2i = SIDES[d]
	var next := Vector2i(col, row) + step
	if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= cols:
		return -1
	return next.y * cols + next.x


## Turns the settled blocks into terrain, roles, stairs and regions.
func _carve(chosen: PackedInt32Array, size_: int, cols: int, seed_: int) -> Dictionary:
	var cells := PackedByteArray()
	cells.resize(size_ * size_)
	cells.fill(Terrain.SOLID)
	var rooms: Array = []
	for index in chosen.size():
		var m: int = chosen[index]
		var kind: int = _kinds[m]
		if kind == EMPTY:
			continue
		var col := index % cols
		var row := floori(float(index) / float(cols))
		var base := Vector2i(col * MODULE, row * MODULE)
		var mask: int = _masks[m]
		for cell: Vector2i in _floor_of(kind, mask):
			_put(cells, size_, base + cell, Terrain.FLOOR)
		for d in 4:
			if ((mask >> d) & 1) == 0:
				continue
			var mark := Terrain.FLOOR if kind == PASSAGE else Terrain.DOOR
			for cell: Vector2i in SIDE_CELLS[d]:
				_put(cells, size_, base + cell, mark)
		if kind == ROOM:
			rooms.append({
				"id": rooms.size(),
				"block": index,
				"rect": Rect2i(base, Vector2i(MODULE, MODULE)),
				"role": Role.HALL,
				"event": Event.NONE,
				"event_id": "",
				"connections": _connections(mask, col, row),
			})
	_assign_roles(rooms, chosen, cols)

	# The history decides what each room became: who holds it, what they built
	# there, and what the party reads on the wall.
	var ways: Array[int] = []
	var near: Array[int] = []
	for room: Dictionary in rooms:
		ways.append(int(room["ways"]))
		near.append(int(room["near"]))
	var history := DungeonHistory.make(
		seed_, ways, near, _room_with(rooms, Role.ENTRANCE),
		_room_with(rooms, Role.BOSS), _room_with(rooms, Role.TREASURE),
	)
	var told: Array = history["rooms"]
	for room: Dictionary in rooms:
		var line: Dictionary = told[int(room["id"])]
		room["role"] = line["role"]
		room["event"] = line["event"]
		room["event_id"] = line["event_id"]
		room["holder"] = line["holder"]
		room["name"] = line["name"]
		room["text"] = line["text"]
		room["fight"] = line["fight"]

	var up := Vector2i(-1, -1)
	var down := Vector2i(-1, -1)
	for room: Dictionary in rooms:
		var rect: Rect2i = room["rect"]
		var centre := rect.position + Vector2i(2, 2)
		match int(room["role"]):
			Role.ENTRANCE:
				up = centre
			Role.BOSS:
				down = centre
	if up.x >= 0:
		_put(cells, size_, up, Terrain.STAIRS_UP)
	if down.x >= 0:
		if down == up:
			down = up + Vector2i(-1, -1)
		_put(cells, size_, down, Terrain.STAIRS_DOWN)

	# The treasure room is a dead end behind secret doors: the party finds it with
	# a search, not by walking past it.
	for room: Dictionary in rooms:
		if int(room["role"]) != Role.TREASURE:
			continue
		var rect: Rect2i = room["rect"]
		for y in MODULE:
			for x in MODULE:
				var cell := rect.position + Vector2i(x, y)
				if _code_at(cells, size_, cell) == Terrain.DOOR:
					_put(cells, size_, cell, Terrain.SECRET)

	var label := _label(cells, size_, up if up.x >= 0 else Vector2i.ZERO)
	return {
		"cells": cells,
		"regions": label["regions"],
		"rooms": rooms,
		"stairs_up": up,
		"stairs_down": down,
		"connected": label["connected"],
		"open": label["open"],
		"reached": label["reached"],
		"peoples": history["peoples"],
		"story": history["story"],
	}


## The entrance is the first room in reading order, the boss is the room furthest
## from it, the treasure is the dead end, and the rooms near the entrance are
## guarded.
func _assign_roles(rooms: Array, chosen: PackedInt32Array, cols: int) -> void:
	if rooms.is_empty():
		return
	var open := {}
	for index in chosen.size():
		if _kinds[chosen[index]] != EMPTY:
			open[index] = true
	var entrance := 0
	for i in rooms.size():
		if int(rooms[i]["block"]) < int(rooms[entrance]["block"]):
			entrance = i
	var dist := _block_distance(int(rooms[entrance]["block"]), chosen, open, cols)
	# How many ways in each room has, and how far it lies from the entrance. The
	# history places its deeds by these: the trap at a chokepoint, the shrine at a
	# dead end, the homes near the gate.
	for room: Dictionary in rooms:
		room["ways"] = (room["connections"] as Array).size()
		room["near"] = int(dist.get(int(room["block"]), 999))
	_set_role(rooms[entrance], Role.ENTRANCE)

	var boss := entrance
	var far := -1
	for i in rooms.size():
		if i == entrance:
			continue
		var d: int = int(dist.get(int(rooms[i]["block"]), 999))
		if d > far:
			far = d
			boss = i
	if boss == entrance and rooms.size() > 1:
		boss = 0 if entrance != 0 else 1
	_set_role(rooms[boss], Role.BOSS)

	var treasure := -1
	var fewest := 999
	var deepest := -1
	for i in rooms.size():
		if i == entrance or i == boss:
			continue
		var links: Array = rooms[i]["connections"]
		var d: int = int(dist.get(int(rooms[i]["block"]), 999))
		if links.size() < fewest or (links.size() == fewest and d > deepest):
			fewest = links.size()
			deepest = d
			treasure = i
	if treasure >= 0:
		_set_role(rooms[treasure], Role.TREASURE)

	var shrine := -1
	for i in rooms.size():
		if i == entrance or i == boss or i == treasure:
			continue
		var d: int = int(dist.get(int(rooms[i]["block"]), 999))
		if d <= 2:
			_set_role(rooms[i], Role.GUARDROOM)
		elif shrine < 0:
			shrine = i
	if shrine >= 0:
		_set_role(rooms[shrine], Role.SHRINE)


## The room with a role, or -1.
func _room_with(rooms: Array, role: int) -> int:
	for room: Dictionary in rooms:
		if int(room["role"]) == role:
			return int(room["id"])
	return -1


func _set_role(room: Dictionary, role: int) -> void:
	room["role"] = role
	match role:
		Role.GUARDROOM:
			room["event"] = Event.FIXED_ENCOUNTER
			room["event_id"] = "guardroom"
		Role.SHRINE:
			room["event"] = Event.LORE_TEXT
			room["event_id"] = "shrine"
		Role.TREASURE:
			room["event"] = Event.TREASURE
			room["event_id"] = "treasure"
		Role.BOSS:
			room["event"] = Event.BOSS
			room["event_id"] = "boss"
		_:
			room["event"] = Event.NONE
			room["event_id"] = ""


## Steps between the blocks, through open sides only.
func _block_distance(from: int, chosen: PackedInt32Array, open: Dictionary, cols: int) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var here: int = queue.pop_front()
		var mask: int = _masks[chosen[here]]
		for d in 4:
			if ((mask >> d) & 1) == 0:
				continue
			var next := _neighbour(here, d, cols)
			if next < 0 or not open.has(next) or dist.has(next):
				continue
			dist[next] = int(dist[here]) + 1
			queue.append(next)
	return dist


func _connections(mask: int, col: int, row: int) -> Array[Vector2i]:
	var list: Array[Vector2i] = []
	for d in 4:
		if ((mask >> d) & 1) != 0:
			var step: Vector2i = SIDES[d]
			list.append(Vector2i(col, row) + step)
	return list


## One id per open cell: 0 for rock, then 1 for the first piece, 2 for the next.
## `connected` is true when the piece that holds the stairs up holds every open
## cell, which is the guarantee the party can reach every room.
func _label(cells: PackedByteArray, size_: int, from: Vector2i) -> Dictionary:
	var regions := PackedInt32Array()
	regions.resize(size_ * size_)
	regions.fill(0)
	var open := 0
	for index in cells.size():
		if _passable(int(cells[index])):
			open += 1
	var next_id := 0
	for index in cells.size():
		if regions[index] != 0 or not _passable(int(cells[index])):
			continue
		next_id += 1
		regions[index] = next_id
		var queue: Array[Vector2i] = [_cell_of(index, size_)]
		while not queue.is_empty():
			var here: Vector2i = queue.pop_back()
			for step: Vector2i in SIDES:
				var next := here + step
				if next.x < 0 or next.y < 0 or next.x >= size_ or next.y >= size_:
					continue
				var other := next.y * size_ + next.x
				if regions[other] != 0 or not _passable(int(cells[other])):
					continue
				regions[other] = next_id
				queue.append(next)
	var reached := 0
	if from.x >= 0:
		var here_id: int = regions[from.y * size_ + from.x]
		for index in regions.size():
			if regions[index] == here_id:
				reached += 1
	return {
		"regions": regions,
		"open": open,
		"reached": reached,
		"connected": reached == open and open > 0,
	}


## The last resort: two rooms and one passage down the first column, so a caller
## always has a dungeon.
func _plain(size_: int) -> Dictionary:
	var cols := floori(float(size_) / float(MODULE))
	var count := cols * cols
	var chosen := PackedInt32Array()
	chosen.resize(count)
	chosen.fill(_module(0, EMPTY))
	chosen[0] = _module(4, ROOM)
	chosen[cols] = _module(5, PASSAGE)
	chosen[2 * cols] = _module(1, ROOM)
	return _carve(chosen, size_, cols, 0)


## The floor cells of one module. A room is a 4 x 4 hall; a passage is a 2-wide
## corridor through the middle, with one arm for each open side.
func _floor_of(kind: int, mask: int) -> Array[Vector2i]:
	var list: Array[Vector2i] = []
	if kind == ROOM:
		for y in range(1, MODULE - 1):
			for x in range(1, MODULE - 1):
				list.append(Vector2i(x, y))
		return list
	for y in range(2, 4):
		for x in range(2, 4):
			list.append(Vector2i(x, y))
	for d in 4:
		if ((mask >> d) & 1) == 0:
			continue
		for cell: Vector2i in ARMS[d]:
			list.append(cell)
	return list


func _module(mask: int, kind: int) -> int:
	for m in _masks.size():
		if _masks[m] == mask and _kinds[m] == kind:
			return m
	return 0


static func _passable(terrain: int) -> bool:
	return terrain != Terrain.SOLID


func _put(cells: PackedByteArray, size_: int, cell: Vector2i, mark: int) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= size_ or cell.y >= size_:
		return
	cells[cell.y * size_ + cell.x] = mark


func _code_at(cells: PackedByteArray, size_: int, cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= size_ or cell.y >= size_:
		return Terrain.SOLID
	return int(cells[cell.y * size_ + cell.x])


static func _cell_of(index: int, size_: int) -> Vector2i:
	return Vector2i(index % size_, floori(float(index) / float(size_)))


static func _popcount(bits: int) -> int:
	var count := 0
	var rest := bits
	while rest != 0:
		count += rest & 1
		rest = rest >> 1
	return count


static func _first_bit(bits: int) -> int:
	for i in 64:
		if ((bits >> i) & 1) != 0:
			return i
	return -1
