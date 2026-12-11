extends SceneTree
## Headless test: pick a spell and a target in the fight screen (PLAN.md, M3).
##
## Run from the project folder:
##   godot --headless --script res://tools/cast_check.gd
##
## It builds a party with a wizard, a cleric and a fighter, starts the Guard Room
## fight, and drives the real keys: K opens the spell list, Up and Down choose a
## spell, Tab picks the next target, Enter casts and Escape closes. It checks the
## log, the actions, the slots, an area spell that hits two foes, and that a
## fighter gets no spell list.
## Exit code 0 = pass, 1 = at least one wrong result.

const COMBAT := preload("res://scenes/combat/combat_view.tscn")
const SAVE := "user://cast_check_party.json"

var _failures := 0
var _started := false
var _lines: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear()
	var heroes := _party()
	_expect(SaveGame.save_party(heroes, SAVE), "the party is written")
	var view: Node = COMBAT.instantiate()
	view.party_path = SAVE
	view.message.connect(func(text: String, _kind: int) -> void: _lines.append(text))
	root.add_child(view)
	var encounter := load("res://content/encounters/guard_room.tres") as EncounterData
	view.start_encounter(encounter, Dice.new(11))

	var wizard: Combatant = null
	var cleric: Combatant = null
	var fighter: Combatant = null
	for f: Combatant in view.battle.cells:
		if f.character == null:
			continue
		match f.character.class_data.display_name:
			"Wizard":
				wizard = f
			"Cleric":
				cleric = f
			"Fighter":
				fighter = f
	_expect(wizard != null, "the wizard stands on the board")
	_expect(cleric != null, "the cleric stands on the board")
	_expect(fighter != null, "the fighter stands on the board")
	if wizard == null or cleric == null or fighter == null:
		_finish()
		return
	# The foes are hard to kill, so the list has a target after one spell.
	for f: Combatant in view.battle.cells:
		if f.team == Combatant.TEAM_ENEMY:
			f.hit_points = 40
	_put_two_beside(view.battle, wizard)

	# The wizard opens the list with K.
	_turn(view, wizard)
	_key(view, KEY_K)
	_expect(view._spell_open, "K opens the spell list")
	_expect(view.get_node("%SpellPanel").visible, "the list is on the screen")
	var list_text := String(view.get_node("%Spells").text)
	_expect(list_text.contains("Ray of Frost"), "the list names the wizard's spells")
	_expect(list_text.contains("cantrip"), "the list says which spells are cantrips")
	_expect(view._spell_target != null, "the list picks a target")
	_expect(String(view._hint.text).contains("Target:"), "the hint names the target")
	# The glide starts at speed and slows near the end, so the board comes to rest.
	view._process(0.05)
	var early: float = view._shift
	view._process(0.05)
	_expect(view._shift - early < early, "the glide starts fast and slows near its end")
	# Escape and K again a moment later: the board carries on from where it stands.
	view._process(1.0)
	_key(view, KEY_ESCAPE)
	view._process(0.1)
	var out: float = view._canvas().position.x
	_expect(out < view._gutter() * 0.5, "a shut list takes the board most of the way back")
	_key(view, KEY_K)
	view._process(0.01)
	var back: float = view._canvas().position.x
	_expect(
		back > out and back - out < view._gutter() * 0.3,
		"the glide carries on from where it stands",
	)
	# The rest of the glide, so the cells stand where they settle.
	view._process(1.0)
	_expect(not _list_covers(view), "the open list covers no cell of the board")
	var first := String(view._spells[view._spell_at].display_name)
	_key(view, KEY_DOWN)
	var second := String(view._spells[view._spell_at].display_name)
	_expect(second != first or view._spells.size() == 1, "Down picks the next spell")
	_expect(String(view.get_node("%Spells").text).contains("> " + second), "the picked spell is marked")

	# Tab moves the target when there are two.
	var before_target: Combatant = view._spell_target
	_key(view, KEY_TAB)
	_expect(view._spell_target != null, "Tab keeps a target")
	_expect(view._spell_target != before_target or view._spell_target == null, "Tab picks another target")

	# Escape closes the list and spends nothing.
	_key(view, KEY_ESCAPE)
	_expect(not view._spell_open, "Escape closes the list")
	_expect(view.get_node("%SpellPanel").visible, "the list fades out before it leaves")
	# The fade runs its short time, then the list leaves the screen.
	view._process(0.5)
	_expect(not view.get_node("%SpellPanel").visible, "the list goes off the screen")
	_int(view.battle.encounter.actions_left(), 3, "closing the list spends no action")

	# A cantrip cast: the actions go, the slot stays.
	_turn(view, wizard)
	_key(view, KEY_K)
	var actions_before: int = view.battle.encounter.actions_left()
	var slots_before := int(wizard.character.slots.get(1, 0))
	_key(view, KEY_ENTER)
	_expect(not view._spell_open, "the cast closes the list")
	_expect(view.battle.encounter.actions_left() < actions_before, "the cast spends its actions")
	_int(int(wizard.character.slots.get(1, 0)), slots_before, "a cantrip spends no slot")
	_expect(_said("casts"), "the log says the spell was cast")

	# A first-rank spell spends one slot.
	_turn(view, wizard)
	_key(view, KEY_K)
	_pick_rank_one(view)
	slots_before = int(wizard.character.slots.get(1, 0))
	_expect(slots_before > 0, "the wizard has a first-rank slot")
	_key(view, KEY_ENTER)
	_int(int(wizard.character.slots.get(1, 0)), slots_before - 1, "a first-rank cast spends one slot")
	_expect(_said("casts"), "the log says the second spell was cast")

	# An area spell hits the foes in its fan, and the log names each one.
	_turn(view, wizard)
	_put_two_beside(view.battle, wizard)
	_key(view, KEY_K)
	_pick_named(view, "Burning Hands")
	_expect(view._spell_open, "the wizard opens the list for a fan")
	_expect(String(view.get_node("%Spells").text).contains("fan"), "the list says the fan hits more than one foe")
	if view._spell_open and String(view._current_spell().display_name) == "Burning Hands":
		# The board and the hint show the fan and its foes before the cast.
		var fan: Array = view._area_cells(wizard)
		_expect(not fan.is_empty(), "the board shows the fan cells before the cast")
		var caught: Array = view._area_targets(wizard)
		_expect(not caught.is_empty(), "the board names the foes in the fan")
		_expect(String(view._hint.text).contains("The fan catches"), "the hint says what the fan catches")
		view._process(1.0)
		_expect(not _list_covers_cells(view, fan), "the list covers none of the fan cells")
		var all_inside := true
		for foe: Combatant in caught:
			if not fan.has(view.battle.cell_of(foe)):
				all_inside = false
		_expect(all_inside, "a caught foe stands on a fan cell")
		var lines_before: int = _lines.size()
		var foes_before := _foe_hit_points(view.battle)
		_key(view, KEY_ENTER)
		_expect(_said("in a fan"), "the log says the spell is a fan")
		_expect(_lines.size() - lines_before >= 2, "the log says what each foe in the fan took")
		_expect(_foe_hit_points(view.battle) < foes_before, "the fan takes hit points off the foes")
		_expect(view._area_cells(wizard).is_empty(), "the fan cells go off the board after the cast")

	# A fighter has no spell list.
	_turn(view, fighter)
	_key(view, KEY_K)
	_expect(not view._spell_open, "a fighter opens no spell list")
	_expect(_said("casts no spells"), "the log says the fighter casts no spells")

	# The cleric casts Heal on a hurt ally.
	_turn(view, cleric)
	var ally: Combatant = wizard
	ally.hit_points = maxi(ally.max_hit_points - 6, 1)
	_put_beside(view.battle, ally, cleric)
	_key(view, KEY_K)
	_pick_named(view, "Heal")
	_expect(view._spell_open, "the cleric opens the spell list")
	if view._spell_open:
		_expect(String(view._spells[view._spell_at].display_name) == "Heal", "the cleric picks Heal")
		_key(view, KEY_ENTER)
		_expect(ally.hit_points > maxi(ally.max_hit_points - 6, 1), "the heal brings hit points back")
		_expect(_said("hit points back"), "the log says what the heal gave")

	# A heal burst shows the cells round the caster and the hurt allies it will catch.
	_turn(view, cleric)
	ally.hit_points = maxi(ally.max_hit_points - 6, 1)
	_put_beside(view.battle, ally, cleric)
	_key(view, KEY_K)
	_pick_named(view, "Heal Burst")
	if view._spell_open and String(view._current_spell().display_name) == "Heal Burst":
		var ring: Array = view._area_cells(cleric)
		_expect(not ring.is_empty(), "the board shows the heal burst cells")
		_expect(ring.has(view.battle.cell_of(cleric)), "a heal burst covers the caster's own cell")
		var caught: Array = view._area_targets(cleric)
		_expect(caught.has(ally), "the heal burst catches the hurt ally")
		_expect(String(view._hint.text).contains("The burst catches"), "the hint says what the burst catches")
		view._process(1.0)
		_expect(not _list_covers_cells(view, ring), "the list covers none of the burst cells")
	_key(view, KEY_ESCAPE)
	_expect(view._area_cells(cleric).is_empty(), "the burst cells go off the board on Escape")

	# A buff on the caster, then the same buff again: the log says the second
	# cast gives nothing more.
	_turn(view, cleric)
	var ward: int = cleric.buff_ac
	var first_buff: int = _lines.size()
	_key(view, KEY_K)
	_pick_named(view, "Shield")
	_expect(view._spell_open, "the cleric opens the spell list for Shield")
	if view._spell_open and String(view._current_spell().display_name) == "Shield":
		_key(view, KEY_ENTER)
		_int(cleric.buff_ac, ward + 1, "the first Shield adds 1 to the armour class")
		_expect(_line(first_buff).contains("armour class"), "the log says what the first Shield gave")
		var second_buff: int = _lines.size()
		_turn(view, cleric)
		_key(view, KEY_K)
		_pick_named(view, "Shield")
		_key(view, KEY_ENTER)
		_int(cleric.buff_ac, ward + 1, "a second Shield adds no armour class")
		_expect(
			_line(second_buff).contains("gives nothing more"),
			"a buff already on says the second cast gives nothing more",
		)

	_finish()


func _finish() -> void:
	_clear()
	print("")
	if _failures == 0:
		print("CAST CHECK PASSED")
		quit(0)
	else:
		print("CAST CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## A wizard, a cleric, a fighter and a rogue, each with its key ability high.
func _party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var names := ["Mira", "Dorun", "Bran", "Pip"]
	var jobs := ["Wizard", "Cleric", "Fighter", "Rogue"]
	var keys := ["intelligence", "wisdom", "strength", "dexterity"]
	for i in 4:
		var job := _class(classes, jobs[i])
		var ancestry: AncestryData = ancestries[i % ancestries.size()]
		var weapon := load("res://content/items/staff.tres") as ItemData
		if jobs[i] == "Fighter":
			weapon = load("res://content/items/longsword.tres") as ItemData
		elif jobs[i] == "Rogue":
			weapon = load("res://content/items/shortsword.tres") as ItemData
		var hero := builder.add(ancestry, null, job, names[i], weapon, null, null)
		hero.strength = 12
		hero.dexterity = 14
		hero.constitution = 12
		hero.intelligence = 10
		hero.wisdom = 12
		hero.charisma = 10
		_set_score(hero, keys[i], 16)
		hero.prepare()
	return builder.members


func _class(classes: Array[ClassData], wanted: String) -> ClassData:
	for job in classes:
		if job.display_name == wanted:
			return job
	return classes[0]


func _set_score(hero: Character, key: String, value: int) -> void:
	match key:
		"dexterity":
			hero.dexterity = value
		"intelligence":
			hero.intelligence = value
		"wisdom":
			hero.wisdom = value
		"charisma":
			hero.charisma = value
		_:
			hero.strength = value


## Two foes stand beside the caster, so a spell has more than one target.
func _put_two_beside(battle: Battle, caster: Combatant) -> void:
	var count := 0
	for fighter: Combatant in battle.cells:
		if fighter.team != Combatant.TEAM_ENEMY or fighter.is_down():
			continue
		_put_beside(battle, fighter, caster)
		count += 1
		if count >= 2:
			return


func _put_beside(battle: Battle, fighter: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	for step in Battle.STEPS:
		var cell: Vector2i = here + step
		if battle.is_open(cell) and battle.standing_at(cell) == null:
			battle.cells[fighter] = cell
			return


func _turn(view: Node, fighter: Combatant) -> void:
	var at: int = view.battle.encounter.order.find(fighter)
	if at < 0:
		return
	view.battle.encounter.turn = at
	view.battle.encounter.actions = Encounter.ACTIONS_PER_TURN


## Presses Down until the picked spell is of the first rank.
func _pick_rank_one(view: Node) -> void:
	for i in 20:
		if view._spells.is_empty() or view._current_spell().rank == 1:
			return
		_key(view, KEY_DOWN)


func _pick_named(view: Node, wanted: String) -> void:
	for i in 20:
		if view._spells.is_empty() or String(view._current_spell().display_name) == wanted:
			return
		_key(view, KEY_DOWN)


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


## The hit points of every foe still up, added up.
func _foe_hit_points(battle: Battle) -> int:
	var total := 0
	for fighter: Combatant in battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			total += fighter.hit_points
	return total


func _said(fragment: String) -> bool:
	for line in _lines:
		if line.contains(fragment):
			return true
	return false


## The log line at that count, or an empty text when the cast said nothing.
func _line(at: int) -> String:
	return "" if at >= _lines.size() else _lines[at]


## True when the open spell list covers a cell of the board.
func _list_covers(view: Node) -> bool:
	var battle: Battle = view.battle
	for y in battle.height:
		for x in battle.width:
			if view.list_hides(Vector2i(x, y)):
				return true
	return false


## True when the open spell list covers one of these cells.
func _list_covers_cells(view: Node, cells: Array) -> bool:
	for cell: Vector2i in cells:
		if view.list_hides(cell):
			return true
	return false


func _clear() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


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
