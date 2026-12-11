extends SceneTree
## One picture of a shut door stopping a hero's shot, with the fight log in the frame,
## so the door rule can be checked by eye. Throwaway tool: run it with a window.
##
##   godot --path . --resolution 1280x720 --script res://tools/door_picture.gd
##
## It fights in the Cellar, whose board has a door inside a stone wall, and stands the
## hero above the wall and the ooze below it, three cells apart and in line. The F key
## then says what the door does. It writes `screenshots/door_picture.png` and prints
## the log lines it saw. Nothing in the game changes: the party file is a scratch file.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://door_picture_party.json"
const OUT := "res://screenshots/door_picture.png"
## The hero and the ooze in the picture: the door at (5, 2) stands between them.
const HERO_CELL := Vector2i(5, 1)
const FOE_CELL := Vector2i(5, 4)
## Where the other heroes stand, so the whole party stays on the board.
const PARTY_CELLS := [Vector2i(1, 1), Vector2i(1, 3), Vector2i(7, 4)]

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

	var cellar := load("res://content/encounters/cellar.tres") as EncounterData
	main._on_fight_found(3, cellar)
	for _frame in 4:
		await process_frame

	var battle: Battle = combat.battle
	var hero: Combatant = null
	var foe: Combatant = null
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY and hero == null:
			hero = fighter
		elif fighter.team != Combatant.TEAM_PARTY and foe == null:
			foe = fighter
	if hero == null or foe == null:
		print("DOOR PICTURE FAILED: no fighter on the board")
		quit(1)
		return

	# The hero above the inner wall, the ooze below it, the shut door between them.
	battle.cells.clear()
	battle.cells[hero] = HERO_CELL
	battle.cells[foe] = FOE_CELL
	var spot := 0
	for fighter in battle.encounter.order:
		if fighter == hero or fighter == foe:
			continue
		if spot < PARTY_CELLS.size():
			battle.cells[fighter] = PARTY_CELLS[spot]
			spot += 1
	print("  door line: %s to %s through %s" % [HERO_CELL, FOE_CELL, Vector2i(5, 2)])

	# The turn belongs to the shooter, and a shot costs one of its three actions.
	battle.encounter.turn = battle.encounter.order.find(hero)
	battle.encounter.actions = 3
	combat._refresh()
	await process_frame

	# The real key: F strikes when an enemy stands next to the hero, else it shoots.
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	combat._input(key)
	await process_frame

	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(OUT)
	print("DOOR PICTURE SAVED: ", OUT)
	for line in _said:
		print("  log  ", line)
	quit(0)
