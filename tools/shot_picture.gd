extends SceneTree
## One picture of a hero shooting an enemy across a room, with the fight log in the
## frame, so the shot and its log line can be checked by eye. Throwaway tool: run it
## with a window.
##
##   godot --path . --resolution 1280x720 --script res://tools/shot_picture.gd
##
## It writes `screenshots/shot_picture.png` and prints the log lines it saw. Nothing
## in the game changes: the party file is a scratch file.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://shot_picture_party.json"
const OUT := "res://screenshots/shot_picture.png"

var _started := false
var _said: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var main := MAIN.instantiate() as Node
	root.add_child(main)
	await process_frame
	var combat: Node = main.get_node("%CombatView")
	combat.party_path = SAVE
	combat.message.connect(func(line: String, _kind: int) -> void: _said.append(line))

	# The Great Hall has the widest board, so a shot can run across it.
	var level := DungeonLevel.new(0)
	main._on_fight_found(4, level.encounter_at(4))
	for _frame in 4:
		await process_frame

	var battle: Battle = combat.battle
	var heroes: Array[Combatant] = []
	var foes: Array[Combatant] = []
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY:
			heroes.append(fighter)
		else:
			foes.append(fighter)

	# One row with room for a shot: five cells of open floor between the shooter and a
	# foe that has no stone at its side, so the shot has no cover to beat. A row near
	# the middle of the board keeps the line easy to read.
	var lane := Vector2i(-1, -1)
	var best_score := -999
	for y in battle.height:
		for x in range(1, battle.width - 5):
			var near := Vector2i(x, y)
			var far := Vector2i(x + 5, y)
			if not battle.is_open(near) or not battle.is_open(far) or battle.cover_of(far) != 0:
				continue
			var clear_run := true
			for step in range(1, 5):
				if battle.tile_at(Vector2i(x + step, y)) != Battle.Tile.FLOOR:
					clear_run = false
					break
			if not clear_run:
				continue
			var score := -absi(y - battle.height / 2)
			if score > best_score:
				best_score = score
				lane = near
	if lane.x < 0:
		print("SHOT PICTURE FAILED: no row with room for a shot")
		quit(1)
		return
	print("  shot line: %s to %s" % [lane, lane + Vector2i(5, 0)])

	var used := {}
	battle.cells.clear()
	_place(battle, heroes[0], lane, used)
	_place(battle, foes[0], lane + Vector2i(5, 0), used)
	for i in range(1, heroes.size()):
		_place(battle, heroes[i], lane + Vector2i(-1, i), used)
	for i in range(1, foes.size()):
		_place(battle, foes[i], lane + Vector2i(6, i), used)

	# The turn belongs to the shooter, and a shot costs one of its three actions.
	battle.encounter.turn = battle.encounter.order.find(heroes[0])
	battle.encounter.actions = 3
	combat._refresh()
	await process_frame

	# The real key: F shoots when no enemy stands next to the hero.
	for _try in 3:
		var key := InputEventKey.new()
		key.keycode = KEY_F
		key.pressed = true
		combat._input(key)
		await process_frame
		if _said.any(func(line: String) -> bool: return line.contains("shoots at") and line.contains("hit")):
			break

	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(OUT)
	print("SHOT PICTURE SAVED: ", OUT)
	for line in _said:
		print("  log  ", line)
	quit(0)


## Puts a fighter on the open cell nearest to `prefer` that no other fighter holds.
func _place(battle: Battle, fighter: Combatant, prefer: Vector2i, used: Dictionary) -> void:
	var best := Vector2i(-1, -1)
	var best_away := 999
	for y in battle.height:
		for x in battle.width:
			var cell := Vector2i(x, y)
			if not battle.is_open(cell) or used.has(cell):
				continue
			var away := Battle.steps(cell, prefer)
			if away < best_away:
				best_away = away
				best = cell
	used[best] = true
	battle.cells[fighter] = best
