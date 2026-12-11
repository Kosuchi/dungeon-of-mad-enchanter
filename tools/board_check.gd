extends SceneTree
## Headless test: battlefields of different shapes, and random starting cells
## (PLAN.md, M5).
##
## Run from the project folder:
##   godot --headless --script res://tools/board_check.gd
##
## It shapes a board from text, checks that a wall and a shut door stop a stride and
## an archway does not, that the plain board is still open, and that three spawns in
## a row do not all land on the same cells.
## Exit code 0 = pass, 1 = at least one wrong result.

## A small room: three rows of floor, an archway and a door at the bottom, and a
## pillar in the first row.
const ROOM := ["#######", "#..#..#", "#.....#", "#.....#", "##AD###"]

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var dice := Dice.random()

	# The plain board is the one the old tests use: no shape, every cell open.
	var plain := Battle.new()
	plain.load_shape([])
	_int(plain.width, 10, "a board with no shape is ten cells wide")
	_int(plain.height, 6, "a board with no shape is six cells deep")
	_expect(plain.is_open(Vector2i(0, 0)) and plain.is_open(Vector2i(9, 5)), "every cell of it is open")

	# A shaped board reads its rows: stone and a shut door stop, an archway does not.
	var battle := Battle.new()
	battle.load_shape(ROOM)
	_int(battle.width, 7, "the shaped board takes its width from the rows")
	_int(battle.height, 5, "the shaped board takes its height from the rows")
	_int(battle.tile_at(Vector2i(0, 0)), Battle.Tile.WALL, "the border is stone")
	_int(battle.tile_at(Vector2i(3, 1)), Battle.Tile.WALL, "a pillar is stone")
	_int(battle.tile_at(Vector2i(3, 4)), Battle.Tile.DOOR, "the marked cell is a door")
	_int(battle.tile_at(Vector2i(-1, 2)), Battle.Tile.WALL, "there is stone beyond the board")
	_expect(not battle.is_open(Vector2i(3, 4)), "a shut door is not open floor")
	_expect(battle.is_open(Vector2i(2, 4)), "an archway is open floor")

	var hero := _fighter("Hero", Combatant.TEAM_PARTY)
	var only: Array[Combatant] = [hero]
	battle.encounter.combatants = only
	battle.cells[hero] = Vector2i(2, 2)
	battle.start(dice)
	_expect(battle.can_stride(hero, Vector2i(3, 2)), "open floor is a stride")
	_expect(not battle.can_stride(hero, Vector2i(3, 1)), "a wall stops the stride")
	_expect(not battle.can_stride(hero, Vector2i(0, 2)), "the border stops the stride")
	battle.encounter.actions = 3
	battle.cells[hero] = Vector2i(2, 3)
	_expect(battle.stride(hero, Vector2i(2, 4)), "an archway is not a wall")
	battle.encounter.actions = 3
	battle.cells[hero] = Vector2i(3, 3)
	_expect(not battle.stride(hero, Vector2i(3, 4)), "a shut door stops the stride")
	_int(battle.encounter.actions_left(), 3, "a shut door costs no action")

	# Cover: the stone at a fighter's side raises its armour class, and an opening
	# leaves it in the open.
	_int(battle.cover_of(Vector2i(1, 1)), 2, "stone at two sides gives cover of two")
	_int(battle.cover_of(Vector2i(1, 2)), 1, "stone at one side gives cover of one")
	_int(battle.cover_of(Vector2i(2, 2)), 0, "open floor gives no cover")
	_int(battle.cover_of(Vector2i(2, 4)), -1, "an archway is a gap, one point off")
	_int(battle.cover_of(Vector2i(3, 3)), 1, "a shut door at the side gives cover")

	# A strike reads that cover off the board and adds it to the armour class.
	var stones := Battle.new()
	stones.load_shape(ROOM)
	var striker := _fighter("Striker", Combatant.TEAM_PARTY)
	var sheltered := _fighter("Sheltered", Combatant.TEAM_ENEMY)
	stones.add(sheltered, Vector2i(1, 2))
	stones.add(striker, Vector2i(2, 2))
	var order: Array[Combatant] = [striker]
	stones.encounter.combatants = order
	stones.start(dice)
	var behind_stone := stones.strike(striker, sheltered, dice)
	_int(behind_stone.get("cover", 0), 1, "the strike finds the stone at the target's side")
	_int(
		behind_stone.get("target_ac", 0),
		sheltered.armor_class_now() + 1,
		"cover adds one to the target's armour class",
	)
	stones.encounter.actions = 3
	stones.cells[striker] = Vector2i(2, 3)
	var out_in_the_open := _fighter("Open", Combatant.TEAM_ENEMY)
	stones.cells[out_in_the_open] = Vector2i(2, 2)
	var in_the_open := stones.strike(striker, out_in_the_open, dice)
	_int(in_the_open.get("cover", 0), 0, "open floor leaves the target without cover")
	_int(
		in_the_open.get("target_ac", 0),
		out_in_the_open.armor_class_now(),
		"no cover, no change to the armour class",
	)

	# Shots: a wall and a shut door stop the line, an archway leaves it open, and the
	# range ends six cells away.
	var door_room := Battle.new()
	var door_rows: PackedStringArray = ["#####", "#.D.#", "#...#", "#...#", "#####"]
	door_room.load_shape(door_rows)
	_expect(not door_room.shot_is_clear(Vector2i(1, 1), Vector2i(3, 1)), "a shut door stops the shot")
	_int(door_room.line_block(Vector2i(1, 1), Vector2i(3, 1)), Battle.Tile.DOOR, "the line names the shut door")
	_int(door_room.line_block(Vector2i(1, 2), Vector2i(3, 3)), -1, "a clear line names no tile")
	_expect(door_room.shot_is_clear(Vector2i(1, 2), Vector2i(3, 3)), "open floor leaves the shot clear")
	var stone_room := Battle.new()
	var stone_rows: PackedStringArray = ["#####", "#.#.#", "#...#", "#...#", "#####"]
	stone_room.load_shape(stone_rows)
	_expect(not stone_room.shot_is_clear(Vector2i(1, 1), Vector2i(3, 1)), "stone in the line stops the shot")
	var arch_room := Battle.new()
	var arch_rows: PackedStringArray = ["#####", "#.A.#", "#...#", "#...#", "#####"]
	arch_room.load_shape(arch_rows)
	_expect(arch_room.shot_is_clear(Vector2i(1, 1), Vector2i(3, 1)), "an archway leaves the shot open")

	# A shot in play: the hero shoots an enemy in line, and the door in the same spot
	# holds the shot back.
	# A hero with a longbow shoots; a hero with a longsword cannot. Both come from
	# the item data, so no test sets the ranged mark by hand.
	var archer := _armed_hero("Archer", "longbow.tres")
	var blade := _armed_hero("Blade", "longsword.tres")
	_expect(archer.ranged, "the longbow marks its holder as ranged")
	_expect(not blade.ranged, "the longsword does not")
	var prey := _fighter("Prey", Combatant.TEAM_ENEMY)
	door_room.add(prey, Vector2i(3, 1))
	door_room.add(archer, Vector2i(1, 1))
	var tactics: Array[Combatant] = [archer]
	door_room.encounter.combatants = tactics
	door_room.start(dice)
	_expect(not door_room.can_shoot(archer, prey), "the shut door holds the shot back")
	door_room.cells[prey] = Vector2i(3, 3)
	_expect(door_room.can_shoot(archer, prey), "an enemy in line can be shot")
	var shot := door_room.shoot(archer, prey, dice)
	_expect(bool(shot.get("done", false)), "the shot goes off")
	_expect(bool(shot.get("shot", false)), "the result marks the hit as a shot")
	_int(door_room.encounter.actions_left(), 2, "a shot costs one action")
	_expect(not door_room.can_shoot(blade, prey), "a weapon without range cannot shoot")

	var field := Battle.new()
	var field_rows: PackedStringArray = ["##########", "#........#", "#........#", "##########"]
	field.load_shape(field_rows)
	var gunner := _armed_hero("Gunner", "longbow.tres")
	var distant := _fighter("Distant", Combatant.TEAM_ENEMY)
	field.add(gunner, Vector2i(1, 1))
	field.add(distant, Vector2i(8, 1))
	var far_off: Array[Combatant] = [gunner]
	field.encounter.combatants = far_off
	field.start(dice)
	_expect(not field.can_shoot(gunner, distant), "a target past the range cannot be shot")
	field.cells[distant] = Vector2i(7, 1)
	_expect(field.can_shoot(gunner, distant), "a target six cells away can be shot")

	# Spawns land on floor, keep the sides apart, and are not the same every time.
	var seen := {}
	for _round in 20:
		var spawn := Battle.new()
		spawn.load_shape(ROOM)
		var heroes: Array[Combatant] = [_fighter("A", Combatant.TEAM_PARTY), _fighter("B", Combatant.TEAM_PARTY)]
		var foes: Array[Combatant] = [
			_fighter("X", Combatant.TEAM_ENEMY),
			_fighter("Y", Combatant.TEAM_ENEMY),
			_fighter("Z", Combatant.TEAM_ENEMY),
		]
		spawn.spawn(heroes, foes, dice)
		var cells := {}
		var sides_ok := true
		for fighter in heroes:
			var cell := spawn.cell_of(fighter)
			cells[cell] = true
			sides_ok = sides_ok and spawn.tile_at(cell) == Battle.Tile.FLOOR and cell.x * 2 < spawn.width
		for fighter in foes:
			var cell := spawn.cell_of(fighter)
			cells[cell] = true
			sides_ok = sides_ok and spawn.tile_at(cell) == Battle.Tile.FLOOR and cell.x * 2 >= spawn.width
		if cells.size() != 5 or not sides_ok:
			_failures += 1
			printerr("  FAIL  a spawn put fighters on stone, on top of each other or on the wrong side")
			break
		seen[cells.keys().size()] = true
	_expect(not seen.is_empty(), "twenty spawns fit two heroes and three foes on the floor")

	# A room split by a pillar wall: both sides go on the same ground, so every foe
	# has an open way to a hero and the fight can close. The old spawn put the party
	# on the left and the foes on the right, cut off from each other.
	var split := Battle.new()
	split.load_shape([
		"###########",
		"#....#....#",
		"#....#....#",
		"#....#....#",
		"#....#....#",
		"#....#....#",
		"###########",
	])
	var split_heroes: Array[Combatant] = [
		_fighter("A", Combatant.TEAM_PARTY),
		_fighter("B", Combatant.TEAM_PARTY),
	]
	var split_foes: Array[Combatant] = [
		_fighter("X", Combatant.TEAM_ENEMY),
		_fighter("Y", Combatant.TEAM_ENEMY),
		_fighter("Z", Combatant.TEAM_ENEMY),
	]
	split.spawn(split_heroes, split_foes, Dice.new(21))
	var on_floor := true
	for fighter in split_heroes + split_foes:
		on_floor = on_floor and split.tile_at(split.cell_of(fighter)) == Battle.Tile.FLOOR
	var joined := true
	for foe in split_foes:
		var way := false
		for split_hero in split_heroes:
			if split.first_step(split.cell_of(foe), split.cell_of(split_hero)) != Vector2i(-1, -1):
				way = true
		joined = joined and way
	_expect(on_floor, "a split board still puts every fighter on floor")
	_expect(joined, "every foe has an open way to a hero on a split board")

	# The same room must not open the same way every fight.
	var spots := {}
	for _round in 20:
		var spawn := Battle.new()
		spawn.load_shape(ROOM)
		var heroes: Array[Combatant] = [_fighter("A", Combatant.TEAM_PARTY), _fighter("B", Combatant.TEAM_PARTY)]
		var foes: Array[Combatant] = [_fighter("X", Combatant.TEAM_ENEMY)]
		spawn.spawn(heroes, foes, dice)
		spots[str([spawn.cell_of(heroes[0]), spawn.cell_of(heroes[1])])] = true
	print("  ok    %d different opening set-ups in 20 fills" % spots.size())
	_expect(spots.size() > 1, "the party does not always start on the same cells")

	print("")
	if _failures == 0:
		print("BOARD CHECK PASSED")
		quit(0)
	else:
		print("BOARD CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _fighter(name: String, team: int) -> Combatant:
	var fighter := Combatant.monster(name, 10, 15, 10)
	fighter.team = team
	return fighter


## A real hero who holds one item from `content/items/`, so the ranged mark comes
## from the item data and not from the test.
func _armed_hero(name: String, item_file: String) -> Combatant:
	var builder := PartyBuilder.new()
	var hero := builder.add(
		PartyBuilder.ancestries()[0],
		null,
		PartyBuilder.classes()[0],
		name,
		load("res://content/items/" + item_file) as ItemData,
	)
	return Combatant.hero(hero)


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
