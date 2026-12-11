extends SceneTree
## Takes two pictures of the spell list in the fight screen: the wizard's list with
## the Fireball burst picked, and the cleric's list with the Heal Burst picked.
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/spells_picture.gd
##
## The pictures go to screenshots/spells_<width>x<height>.png and
## screenshots/spells_burst_<width>x<height>.png. A headless run saves no picture and
## only checks that the lists open.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://spells_picture_party.json"
const WALLET := "user://spells_picture_town.json"
const SCREENSHOT_DIR := "res://screenshots"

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCREENSHOT_DIR))
	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = SAVE
	main.get_node("%PartyView").town_path = WALLET
	main.get_node("%CombatView").party_path = SAVE
	root.add_child(main)
	await process_frame
	_expect(SaveGame.save_party(_party(), SAVE), "the party is written")

	# The fight screen takes the whole view, as it does in a real fight.
	main._fighting = true
	main._apply_mode()
	var combat: Node = main.get_node("%CombatView")
	var encounter := load("res://content/encounters/guard_room.tres") as EncounterData
	combat.start_encounter(encounter, Dice.new(11))
	var wizard: Combatant = null
	for f: Combatant in combat.battle.cells:
		if f.character != null and f.character.class_data.display_name == "Wizard":
			wizard = f
	_expect(wizard != null, "the wizard stands on the board")
	if wizard == null:
		_finish()
		return
	for f: Combatant in combat.battle.cells:
		if f.team == Combatant.TEAM_ENEMY:
			f.hit_points = 40
			_spread(combat.battle, f, wizard)
	var at: int = combat.battle.encounter.order.find(wizard)
	combat.battle.encounter.turn = at
	combat.battle.encounter.actions = Encounter.ACTIONS_PER_TURN
	_key(combat, KEY_K)
	_expect(combat._spell_open, "K opens the spell list")
	_expect(combat._shift < 1.0, "the board starts its glide when the list opens")
	_expect(combat._spell_panel.modulate.a < 1.0, "the list starts to fade in when it opens")
	# Pick the last spells, so the picture shows the highest ranks.
	for _press in 2:
		_key(combat, KEY_UP)
	var picked: SpellData = combat._current_spell()
	_expect(picked != null and picked.rank == 3, "the list reaches the 3rd rank")
	await _settle(combat, 1.0)
	_expect(is_equal_approx(combat._shift, 1.0), "the board settles beside the list")
	_expect(is_equal_approx(combat._spell_panel.modulate.a, 1.0), "the list is fully shown when it settles")
	await _shot("")

	# The cleric's heal burst: the ring round the caster and the hurt ally it catches.
	var cleric := _cleric(combat.battle)
	_expect(cleric != null, "the cleric stands on the board")
	if cleric != null:
		_key(combat, KEY_ESCAPE)
		await _settle(combat, 0.0)
		var ally := _hurt_beside(combat.battle, cleric)
		combat.battle.encounter.turn = combat.battle.encounter.order.find(cleric)
		combat.battle.encounter.actions = Encounter.ACTIONS_PER_TURN
		_key(combat, KEY_K)
		_expect(combat._spell_open, "the cleric opens the spell list")
		_pick_named(combat, "Heal Burst")
		var spell: SpellData = combat._current_spell()
		_expect(spell != null and spell.display_name == "Heal Burst", "the list reaches the heal burst")
		var ring: Array = combat._area_cells(cleric)
		_expect(not ring.is_empty(), "the board shows the burst cells")
		_expect(ring.has(combat.battle.cell_of(cleric)), "the burst covers the caster's cell")
		_expect(ally != null and combat._area_targets(cleric).has(ally), "the burst catches the hurt ally")
		await _settle(combat, 1.0)
		_expect(not _list_covers(combat, ring), "the list covers none of the burst cells")
		await _shot("burst_")
	_finish()


func _finish() -> void:
	_clear()
	print("")
	if _failures == 0:
		print("SPELLS PICTURE PASSED")
		quit(0)
	else:
		print("SPELLS PICTURE FAILED: %d problem(s)" % _failures)
		quit(1)


func _party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var names := ["Mira", "Dorun", "Bran", "Pip"]
	var jobs := ["Wizard", "Cleric", "Fighter", "Rogue"]
	var keys := ["intelligence", "wisdom", "strength", "dexterity"]
	for i in 4:
		var job: ClassData = classes[0]
		for entry in classes:
			if entry.display_name == jobs[i]:
				job = entry
		var hero := builder.add(ancestries[i % ancestries.size()], null, job, names[i], null, null, null)
		hero.strength = 12
		hero.dexterity = 14
		hero.constitution = 12
		hero.intelligence = 10
		hero.wisdom = 12
		hero.charisma = 10
		match keys[i]:
			"intelligence":
				hero.intelligence = 16
			"wisdom":
				hero.wisdom = 16
			"dexterity":
				hero.dexterity = 16
			_:
				hero.strength = 16
		# 6,000 XP is the 7th level, where the 2nd and 3rd rank slots are open.
		hero.xp = 6000
		hero.prepare()
	return builder.members


## Presses a key on the fight screen.
func _key(combat: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	combat._input(event)


## Waits for the glide to reach its end, and no longer than a second of frames.
func _settle(combat: Node, want: float) -> void:
	for _frame in 240:
		if is_equal_approx(combat._shift, want):
			return
		await process_frame


## Presses Down until the picked spell is the wanted one.
func _pick_named(combat: Node, wanted: String) -> void:
	for _press in 20:
		if combat._spells.is_empty() or String(combat._current_spell().display_name) == wanted:
			return
		_key(combat, KEY_DOWN)


## True when the open spell list covers one of these cells.
func _list_covers(combat: Node, cells: Array) -> bool:
	for cell: Vector2i in cells:
		if combat.list_hides(cell):
			return true
	return false


## The hero whose class is the cleric, or null.
func _cleric(battle: Battle) -> Combatant:
	for fighter: Combatant in battle.cells:
		if fighter.character != null and fighter.character.class_data.display_name == "Cleric":
			return fighter
	return null


## Hurts one ally and stands it beside the caster, so the burst catches someone.
func _hurt_beside(battle: Battle, caster: Combatant) -> Combatant:
	for fighter: Combatant in battle.cells:
		if fighter == caster or fighter.team != caster.team:
			continue
		fighter.hit_points = maxi(fighter.max_hit_points - 8, 1)
		_put_beside(battle, fighter, caster)
		return fighter
	return null


## Moves a fighter to the first open cell beside another.
func _put_beside(battle: Battle, fighter: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	for step in Battle.STEPS:
		var cell: Vector2i = here + step
		if battle.is_open(cell) and battle.standing_at(cell) == null:
			battle.cells[fighter] = cell
			return


## Moves a foe to an open cell two or three steps from the caster. The foes stand
## away from the spell list, so the picture shows the cells of the burst.
func _spread(battle: Battle, fighter: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	var steps := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(2, 0), Vector2i(1, -1)]
	for gap in [2, 3]:
		for step: Vector2i in steps:
			var cell: Vector2i = here + step * gap
			if battle.is_open(cell) and battle.standing_at(cell) == null:
				battle.cells[fighter] = cell
				return


## Saves the frame as a PNG named after the tag and the window size. A headless run
## has no frame to save.
func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_failures += 1
		printerr("  FAIL  no picture of the spell list")
		return
	var size := DisplayServer.window_get_size()
	var path := "%s/spells_%s%dx%d.png" % [SCREENSHOT_DIR, tag, size.x, size.y]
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
