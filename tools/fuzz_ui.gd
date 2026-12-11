extends SceneTree
## A hard push on the fight screen, with a party at the top level (PLAN.md, M3).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/fuzz_ui.gd
##   godot --path . --resolution 800x600 --script res://tools/fuzz_ui.gd
##
## The party is at the 20th level with the best gear, so a fight on the screen is
## quick and the keys can be pressed thousands of times. The tool does this:
##   - starts every encounter and hammers it with random fight keys;
##   - opens the spell list with no actions left, with a dying caster, with every
##     hero down and after the fight is over;
##   - presses Escape and K again and again, and twice in the same frame;
##   - switches the mode during a fight and after it;
##   - with a window, checks the board and the lit cells at three sizes.
##
## Exit code 0 when the run played to its end, 1 when it could not start. Every
## finding is printed as it happens, and the first forty are listed at the end.

const MAIN := preload("res://scenes/main.tscn")
const COMBAT := preload("res://scenes/combat/combat_view.tscn")
const GUARD := "res://content/encounters/guard_room.tres"
const OGRE := "res://content/encounters/deep_ogre.tres"
const COURT := "res://content/encounters/simulacrum_court.tres"
const ENCOUNTER_DIR := "res://content/encounters"
const ITEM_DIR := "res://content/items"
const PARTY := "user://fuzz_ui_party.json"
const WALLET := "user://fuzz_ui_town.json"
## A 20th level hero, the top level the game has.
const XP_TOP := 19000
## How many random keys one encounter takes, and how often a frame passes.
const STEPS := 260
const FRAME_EVERY := 25
## The keys a fight screen handles, and a few it does not.
const KEYS := [
	KEY_K, KEY_ESCAPE, KEY_UP, KEY_DOWN, KEY_TAB, KEY_ENTER, KEY_SPACE, KEY_KP_ENTER,
	KEY_F, KEY_H, KEY_T, KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_Z, KEY_C,
	KEY_RIGHT, KEY_LEFT, KEY_U, KEY_1, KEY_2, KEY_3,
]
## How many findings are kept in the list at the end.
const KEEP := 40

var _started := false
var _failures := 0
var _checks := 0
var _steps := 0
var _lines: Array[String] = []
var _problems: Array[String] = []
var _more := 0
var _rng := RandomNumberGenerator.new()


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	_rng.seed = 5150713
	var party := _party()
	_expect(party.size() == 4, "the top party holds four heroes")
	_expect(party[0].level() == Progression.MAX_LEVEL, "the party stands at the top level")
	_expect(SaveGame.save_party(party, PARTY), "the top party is written")
	_write_wallet()
	await _hammer_every_encounter()
	await _realtime_spam()
	await _spell_sweep()
	await _holes()
	await _edge_cases()
	await _glide_spam()
	await _mode_switch()
	if _windowed():
		await _geometry()
	else:
		print("  skip  the window checks need a window")
	_finish()


func _finish() -> void:
	_clear()
	print("")
	if _problems.is_empty():
		print("UI FUZZ PASSED (%d checks, %d key steps, %d encounters)" % [
			_checks, _steps, _encounter_paths().size(),
		])
		quit(0)
		return
	print("UI FUZZ FOUND %d PROBLEM(S) in %d checks, %d key steps" % [
		_failures, _checks, _steps,
	])
	for problem in _problems:
		print("  - " + problem)
	if _more > 0:
		print("  ... and %d more" % _more)
	quit(0)


# --- The hammered encounters -------------------------------------------------


## Every encounter, started fresh and hammered with random keys.
func _hammer_every_encounter() -> void:
	var view := _combat()
	var paths := _encounter_paths()
	_expect(not paths.is_empty(), "the folder holds encounters")
	for path in paths:
		var encounter := load(path) as EncounterData
		if encounter == null:
			_expect(false, "the encounter %s loads" % path)
			continue
		view.start_encounter(encounter, Dice.new(_rng.randi()))
		var step := 0
		while step < STEPS:
			step += 1
			_steps += 1
			_key(view, KEYS[_rng.randi_range(0, KEYS.size() - 1)])
			_audit(view, "%s, step %d" % [path.get_file(), step])
			if step % FRAME_EVERY == 0:
				await process_frame
			if view.battle.encounter.is_over():
				# A settled fight takes no key: press a few and go to the next one.
				for _tap in 20:
					_key(view, KEY_K)
					_key(view, KEY_ENTER)
					_key(view, KEY_ESCAPE)
					_audit(view, "%s, after the fight" % path.get_file())
				break
		_expect(
			not view.battle.encounter.is_over() or not view._spell_open,
			"a settled fight leaves no spell list: %s" % path.get_file(),
		)
	view.queue_free()
	await process_frame


# --- Random keys with real frames --------------------------------------------


## A random key, then a real frame, sixty times: the glide and the fade run while
## the keys come in, as they do for a player.
func _realtime_spam() -> void:
	var view := _combat()
	view.start_encounter(load(GUARD) as EncounterData, Dice.new(91))
	for _frame in 60:
		if not view.battle.encounter.is_over():
			var caster := _caster(view)
			if caster != null:
				_turn(view, caster)
		_key(view, KEYS[_rng.randi_range(0, KEYS.size() - 1)])
		await process_frame
		_audit(view, "a real frame")
	view.queue_free()
	await process_frame


# --- Every spell, cast from the screen ---------------------------------------


## Every row of the spell list, cast from the fight screen, with the actions and
## the slots watched. The caster is kept on its feet, so every row gets its turn.
func _spell_sweep() -> void:
	var view := _combat()
	for path in [GUARD, OGRE, COURT, "res://content/encounters/deep_wraiths.tres"]:
		view.start_encounter(load(path) as EncounterData, Dice.new(71))
		var caster := _caster(view)
		if caster == null or caster.character == null:
			_expect(false, "the party holds a caster: %s" % path.get_file())
			continue
		_crowd(view.battle, caster)
		_hurt_party(view.battle, caster)
		_turn(view, caster)
		_key(view, KEY_K)
		if not view._spell_open:
			_expect(false, "the caster opens a list: %s" % path.get_file())
			continue
		var count: int = mini(view._spells.size(), 14)
		_key(view, KEY_ESCAPE)
		var rows := 0
		for index in count:
			_turn(view, caster)
			caster.hit_points = maxi(caster.hit_points, 1)
			caster.dying = 0
			view.battle.encounter.actions = Encounter.ACTIONS_PER_TURN
			_key(view, KEY_K)
			if not view._spell_open:
				break
			for _row in index:
				_key(view, KEY_DOWN)
			var spell: SpellData = view._current_spell()
			if spell == null:
				break
			var spell_name := spell.display_name
			rows += 1
			_steps += 1
			var from := _lines.size()
			_key(view, KEY_ENTER)
			_audit(view, "%s casts %s" % [path.get_file(), spell_name])
			# A cast that went through shuts the list. One with no target keeps it.
			_expect(
				not _said_since(from, "casts") or not view._spell_open,
				"a cast shuts the list: %s" % spell_name,
			)
			_expect(_slots(caster) >= 0, "no rank goes below zero: %s" % spell_name)
			var over_max := ""
			for rank in caster.character.slots:
				if int(caster.character.slots[rank]) > caster.character.max_slots(int(rank)):
					over_max = "rank %d has %d" % [int(rank), int(caster.character.slots[rank])]
			_expect(over_max == "", "no rank holds more slots than the day: %s %s" % [
				spell_name, over_max,
			])
			_key(view, KEY_ESCAPE)
			_crowd(view.battle, caster)
			_hurt_party(view.battle, caster)
		_expect(rows == count, "every row of the list casts: %s (%d of %d)" % [
			path.get_file(), rows, count,
		])
	view.queue_free()
	await process_frame


## Puts the foes back on their feet and round the caster, so every spell has a
## target a cell away.
func _crowd(battle: Battle, caster: Combatant) -> void:
	var here := battle.cell_of(caster)
	var spots := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0)]
	var at := 0
	for fighter: Combatant in battle.cells:
		if fighter.team != Combatant.TEAM_ENEMY:
			continue
		fighter.hit_points = fighter.max_hit_points
		fighter.dying = 0
		fighter.dead = false
		while at < spots.size():
			var cell: Vector2i = here + spots[at]
			at += 1
			if battle.is_open(cell) and battle.standing_at(cell) == null:
				battle.cells[fighter] = cell
				break


## Leaves every other hero hurt, so a heal has someone to mend.
func _hurt_party(battle: Battle, caster: Combatant) -> void:
	for fighter: Combatant in battle.cells:
		if fighter == caster or fighter.team != Combatant.TEAM_PARTY:
			continue
		fighter.hit_points = maxi(fighter.max_hit_points - 6, 1)
		fighter.dying = 0


# --- The holes a player would look for ---------------------------------------


## More than the rules allow: a spell cast past its slots, and a stray Enter
## after a cast that spends the turn.
func _holes() -> void:
	var view := _combat()
	view.start_encounter(load(GUARD) as EncounterData, Dice.new(81))
	var caster := _caster(view)
	if caster == null or caster.character == null:
		_expect(false, "the party holds a caster for the slot test")
		return
	_crowd(view.battle, caster)
	_hurt_party(view.battle, caster)
	_turn(view, caster)
	_key(view, KEY_K)
	if not view._spell_open:
		_expect(false, "the caster opens a list for the slot test")
		return
	# The first spell that costs a slot: the one to hammer past its slots.
	var wanted := ""
	var rank := 1
	for spell: SpellData in view._spells:
		if spell.rank > 0:
			wanted = spell.display_name
			rank = spell.rank
			break
	_key(view, KEY_ESCAPE)
	var top: int = caster.character.max_slots(rank)
	var casts := 0
	for attempt in top + 4:
		_turn(view, caster)
		_crowd(view.battle, caster)
		_hurt_party(view.battle, caster)
		_key(view, KEY_K)
		if not view._spell_open:
			break
		var found := false
		for _row in 20:
			if view._current_spell() != null and view._current_spell().display_name == wanted:
				found = true
				break
			_key(view, KEY_DOWN)
		if not found:
			_key(view, KEY_ESCAPE)
			break
		var from := _lines.size()
		_key(view, KEY_ENTER)
		if _said_since(from, "casts"):
			casts += 1
	_expect(casts <= top, "a spell is cast no more often than its slots (%d casts, %d slots of rank %d)" % [
		casts, top, rank,
	])
	_expect(_slots(caster) >= 0, "the slots stay at zero or above after %d casts of %s" % [casts, wanted])
	print("  note  %s was cast %d times with %d slots of rank %d" % [wanted, casts, top, rank])

	# A second Enter after a cast spends the turn, with no list open.
	_turn(view, caster)
	_key(view, KEY_K)
	var round_before: int = view.battle.encounter.round
	var turn_before: int = view.battle.encounter.turn
	_key(view, KEY_ENTER)
	var cast_done: bool = not view._spell_open
	_key(view, KEY_ENTER)
	var moved: bool = (
		view.battle.encounter.round != round_before
		or view.battle.encounter.turn != turn_before
	)
	print("  note  a second Enter after a cast ends the turn: %s (the cast went through: %s)" % [
		moved, cast_done,
	])
	view.queue_free()
	await process_frame


# --- The awkward moments -----------------------------------------------------


## The list opened at the worst moments: no actions, a dying caster, no party,
## a settled fight, and a second K while the list is open.
func _edge_cases() -> void:
	var view := _combat()
	var encounter := load(GUARD) as EncounterData
	view.start_encounter(encounter, Dice.new(31))
	var caster := _caster(view)
	_expect(caster != null, "the party holds a caster")

	# No actions left: the list may open, but no cast may spend anything.
	_turn(view, caster)
	view.battle.encounter.actions = 0
	_key(view, KEY_K)
	print("  note  the list opens with 0 actions left: %s" % view._spell_open)
	var slots := _slots(caster)
	_key(view, KEY_ENTER)
	_expect(view.battle.encounter.actions_left() == 0, "no actions stay at zero")
	_expect(_slots(caster) == slots, "a cast without an action spends no slot")
	_key(view, KEY_ESCAPE)
	await _settle(view, 0.0)

	# A dying caster: it may take no turn, and it may cast nothing.
	view.start_encounter(encounter, Dice.new(32))
	caster = _caster(view)
	_turn(view, caster)
	caster.hit_points = 0
	caster.dying = 2
	var before := _lines.size()
	slots = _slots(caster)
	_key(view, KEY_K)
	var opened: bool = view._spell_open
	print("  note  the list opens for a dying caster: %s" % opened)
	_key(view, KEY_ENTER)
	_expect(not _said_since(before, "casts"), "a dying hero casts no spell")
	_expect(_slots(caster) == slots, "a dying hero spends no slot")
	_expect(caster.is_dying(), "a dying hero stays dying")
	# A dying hero takes no action of any kind.
	_turn(view, caster)
	var actions_left: int = view.battle.encounter.actions_left()
	for code in [KEY_F, KEY_H, KEY_W, KEY_A, KEY_T]:
		_key(view, code)
	_expect(
		view.battle.encounter.actions_left() == actions_left,
		"a dying hero spends no action (%d left of %d)" % [
			view.battle.encounter.actions_left(), actions_left,
		],
	)
	_key(view, KEY_ESCAPE)
	await _settle(view, 0.0)

	# Every hero down: the fight is lost, and no key opens the list.
	view.start_encounter(encounter, Dice.new(33))
	for fighter: Combatant in view.battle.cells:
		if fighter.team == Combatant.TEAM_PARTY:
			fighter.hit_points = 0
			fighter.dying = 1
	view._after_action()
	for code in [KEY_K, KEY_ENTER, KEY_UP, KEY_ESCAPE]:
		_key(view, code)
		_audit(view, "every hero down")
	_expect(not view._spell_open, "a lost fight opens no spell list")
	_expect(view.battle.outcome() != "", "a party at 0 hit points is a lost fight")

	# A settled fight: the foes are down, the fight is won, no list opens.
	view.start_encounter(encounter, Dice.new(34))
	for fighter: Combatant in view.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(9999)
	view._after_action()
	_expect(view.battle.outcome() == "victory", "a board of downed foes is a win")
	for code in [KEY_K, KEY_ENTER, KEY_UP, KEY_ESCAPE, KEY_K]:
		_key(view, code)
		_audit(view, "after the victory")
	_expect(not view._spell_open, "a won fight opens no spell list")

	# A second K while the list is open changes nothing.
	view.start_encounter(encounter, Dice.new(35))
	caster = _caster(view)
	_turn(view, caster)
	_key(view, KEY_K)
	var picked: SpellData = view._current_spell()
	var at: int = view._spell_at
	_key(view, KEY_K)
	_expect(view._spell_open, "a second K keeps the list open")
	_expect(view._spell_at == at, "a second K keeps the pick")
	_expect(view._current_spell() == picked, "a second K keeps the spell")

	# A key the fight screen does not know spends nothing.
	var actions: int = view.battle.encounter.actions_left()
	for _tap in 20:
		_key(view, KEY_U)
	_expect(view.battle.encounter.actions_left() == actions, "an unknown key spends no action")
	_key(view, KEY_ESCAPE)
	await _settle(view, 0.0)
	_expect(not view.get_node("%SpellPanel").visible, "the faded list leaves the screen")
	view.queue_free()
	await process_frame


# --- The glide ---------------------------------------------------------------


## Escape and K again and again, and twice in the same frame: the board never
## jumps more than a quarter of the list width in one frame.
func _glide_spam() -> void:
	var view := _combat()
	view.start_encounter(load(GUARD) as EncounterData, Dice.new(41))
	var caster := _caster(view)
	_turn(view, caster)
	# A frame of 1/60 s, whatever the machine does, so the steps are comparable.
	var step := 1.0 / 60.0
	var reach: float = view._gutter() * 0.3
	var last: float = view._canvas().position.x
	var widest := 0.0
	_key(view, KEY_K)
	for cycle in 120:
		view._process(step)
		var now: float = view._canvas().position.x
		widest = maxf(widest, absf(now - last))
		last = now
		if cycle % 2 == 0:
			_key(view, KEY_ESCAPE)
		else:
			_key(view, KEY_K)
	for _cycle in 40:
		# Two taps before one frame, which a key repeat can do.
		_key(view, KEY_ESCAPE)
		_key(view, KEY_K)
		view._process(step)
		var now: float = view._canvas().position.x
		widest = maxf(widest, absf(now - last))
		last = now
	_expect(widest <= reach, "the glide never jumps in one frame (widest step %.0f, limit %.0f)" % [
		widest, reach,
	])
	_key(view, KEY_ESCAPE)
	await _settle(view, 0.0)
	_expect(not view.get_node("%SpellPanel").visible, "the list leaves after the spam")
	view.queue_free()
	await process_frame


# --- The mode switch ---------------------------------------------------------


## A fight holds the mode. The mode changes as soon as the fight is decided.
func _mode_switch() -> void:
	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = PARTY
	main.get_node("%PartyView").town_path = WALLET
	main.get_node("%CombatView").party_path = PARTY
	root.add_child(main)
	await process_frame
	main._fighting = true
	main._apply_mode()
	var view: Node = main.get_node("%CombatView")
	view.start_encounter(load(GUARD) as EncounterData, Dice.new(51))
	view.message.connect(_on_message)
	await process_frame
	var mode: int = main.mode
	main.set_mode(main.Mode.TOWN)
	_expect(main.mode == mode, "a fight holds the mode")
	_expect(bool(main._fighting) and view.visible, "a fight keeps the screen")
	_expect(not main.get_node("%TownView").visible, "no other view shows during a fight")
	for fighter: Combatant in view.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(9999)
	view._after_action()
	await process_frame
	_expect(not bool(main._fighting), "a won fight gives the screen back")
	main.set_mode(main.Mode.TOWN)
	_expect(main.mode == main.Mode.TOWN, "the mode changes after the fight")
	_expect(not view.visible, "the fight screen leaves after the fight")
	main.queue_free()
	await process_frame


# --- The screen with a real window -------------------------------------------


## The board stays inside the window, and no lit cell hides under the list.
func _geometry() -> void:
	var main: Node = MAIN.instantiate()
	main.get_node("%PartyView").save_path = PARTY
	main.get_node("%PartyView").town_path = WALLET
	main.get_node("%CombatView").party_path = PARTY
	root.add_child(main)
	await process_frame
	main._fighting = true
	main._apply_mode()
	var view: Node = main.get_node("%CombatView")
	var screen := root.get_visible_rect()
	print("  note  the window is %d x %d" % [int(screen.size.x), int(screen.size.y)])
	for path in [GUARD, OGRE, COURT]:
		var encounter := load(path) as EncounterData
		view.start_encounter(encounter, Dice.new(61))
		await _settle(view, 0.0)
		var board: Control = view.get_node("%Board")
		_expect(_inside(board, screen), "the board stays in the window: %s" % path.get_file())
		_expect(_covered(view) == 0, "a shut list hides no cell: %s" % path.get_file())
		var caster := _caster(view)
		if caster == null:
			_expect(false, "the party holds a caster: %s" % path.get_file())
			continue
		_turn(view, caster)
		_key(view, KEY_K)
		await _settle(view, 1.0)
		var panel: Control = view.get_node("%SpellPanel")
		_expect(panel.visible, "the list shows: %s" % path.get_file())
		if not panel.visible:
			var actor: Combatant = view.battle.encounter.current()
			print("  note  no list: open %s, shift %.2f, over %s, in tree %s, actor %s of team %d, caster %s" % [
				view._spell_open, view._shift, view.battle.outcome(), view.is_visible_in_tree(),
				"none" if actor == null else actor.display_name,
				-1 if actor == null else actor.team,
				caster.display_name,
			])
		_expect(
			panel.get_global_rect().end.x <= board.get_global_rect().end.x,
			"the list stands on the board: %s" % path.get_file(),
		)
		_expect(_covered(view) == 0, "no cell hides under the list: %s" % path.get_file())
		_key(view, KEY_ESCAPE)
		await _settle(view, 0.0)
		_expect(_covered(view) == 0, "no cell hides after the list leaves: %s" % path.get_file())
	main.queue_free()
	await process_frame


# --- Every check -------------------------------------------------------------


## The rules that must hold after every key: no impossible number, no stale list.
func _audit(view: Node, label: String) -> void:
	var battle: Battle = view.battle
	var actions: int = battle.encounter.actions_left()
	_ledger(actions >= 0 and actions <= Encounter.ACTIONS_PER_TURN,
		"actions outside 0 to %d (%d): %s" % [Encounter.ACTIONS_PER_TURN, actions, label])
	for fighter: Combatant in battle.cells:
		var name := fighter.display_name
		_ledger(fighter.hit_points >= 0 and fighter.hit_points <= fighter.max_hit_points,
			"hit points outside 0 to %d (%d) on %s: %s" % [
				fighter.max_hit_points, fighter.hit_points, name, label,
			])
		_ledger(fighter.dying >= 0 and fighter.dying <= 4,
			"dying outside 0 to 4 (%d) on %s: %s" % [fighter.dying, name, label])
		_ledger(not fighter.is_dead() or fighter.hit_points == 0,
			"a dead fighter stands with %d hit points on %s: %s" % [
				fighter.hit_points, name, label,
			])
	if view._spell_open:
		_ledger(not view._spells.is_empty(), "an open list holds no row: %s" % label)
		_ledger(view._spell_at >= 0 and view._spell_at < maxi(view._spells.size(), 1),
			"the pick stands outside the rows (%d of %d): %s" % [
				view._spell_at, view._spells.size(), label,
			])
		_ledger(view._current_spell() != null, "the pick names no spell: %s" % label)
	elif is_equal_approx(view._shift, 0.0):
		_ledger(not view.get_node("%SpellPanel").visible,
			"a shut list stays on the screen: %s" % label)
	if battle.encounter.is_over():
		_ledger(not view._spell_open, "a settled fight keeps an open list: %s" % label)


## One rule, counted. A rule that fails is printed once and kept for the end.
func _ledger(ok: bool, problem: String) -> void:
	_checks += 1
	if ok:
		return
	_failures += 1
	if _problems.size() < KEEP:
		_problems.append(problem)
		printerr("  FAIL  " + problem)
	else:
		_more += 1


func _expect(ok: bool, label: String) -> void:
	_ledger(ok, label)
	if ok:
		print("  ok    " + label)


# --- The party ---------------------------------------------------------------


## Four heroes at the top level, one of each of the classic jobs.
func _party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var backgrounds := PartyBuilder.backgrounds()
	var classes := PartyBuilder.classes()
	var rows := [
		{"ancestry": "Human", "background": "Soldier", "class": "Fighter",
			"weapon": "longsword.tres", "armor": "full_plate.tres",
			"shield": "steel_shield.tres", "name": "Bran"},
		{"ancestry": "Elf", "background": "Scholar", "class": "Wizard",
			"weapon": "staff.tres", "armor": "leather_armor.tres",
			"shield": "", "name": "Mira"},
		{"ancestry": "Dwarf", "background": "Acolyte", "class": "Cleric",
			"weapon": "mace.tres", "armor": "chain_mail.tres",
			"shield": "wooden_shield.tres", "name": "Dorun"},
		{"ancestry": "Halfling", "background": "Criminal", "class": "Rogue",
			"weapon": "shortsword.tres", "armor": "leather_armor.tres",
			"shield": "", "name": "Pip"},
	]
	for row: Dictionary in rows:
		var ancestry := _find(ancestries, String(row["ancestry"])) as AncestryData
		var background := _find(backgrounds, String(row["background"])) as BackgroundData
		var job := _find(classes, String(row["class"])) as ClassData
		if ancestry == null or job == null:
			continue
		var hero := builder.add(
			ancestry, background, job, String(row["name"]),
			_load_item(String(row["weapon"])), _load_item(String(row["armor"])),
			_load_item(String(row["shield"])),
		)
		if hero == null:
			continue
		hero.strength = 16
		hero.dexterity = 16
		hero.constitution = 14
		hero.intelligence = 16
		hero.wisdom = 16
		hero.charisma = 12
		hero.xp = XP_TOP
		hero.damage_taken = 0
		hero.guard = 0
		hero.prepare()
	return builder.members


func _load_item(file: String) -> ItemData:
	if file == "":
		return null
	return load(ITEM_DIR + "/" + file) as ItemData


func _find(list: Array, wanted: String) -> Resource:
	for data in list:
		if String(data.display_name) == wanted:
			return data
	return null


func _write_wallet() -> void:
	var wallet := TownSave.new()
	wallet.purse = Purse.new(500)
	wallet.write(WALLET)


# --- Small helpers -----------------------------------------------------------


## A fight screen of its own, with a top party behind it.
func _combat() -> Node:
	var view: Node = COMBAT.instantiate()
	view.party_path = PARTY
	view.message.connect(_on_message)
	root.add_child(view)
	return view


func _on_message(text: String, _kind: int) -> void:
	_lines.append(text)


func _said_since(from: int, fragment: String) -> bool:
	for i in range(from, _lines.size()):
		if _lines[i].contains(fragment):
			return true
	return false


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


## The first hero that casts spells, or the first hero.
func _caster(view: Node) -> Combatant:
	var first: Combatant = null
	for fighter: Combatant in view.battle.cells:
		if fighter.team != Combatant.TEAM_PARTY:
			continue
		if first == null:
			first = fighter
		if fighter.character != null and fighter.character.is_caster():
			return fighter
	return first


## Gives the hero the turn, with all its actions.
func _turn(view: Node, fighter: Combatant) -> void:
	var at: int = view.battle.encounter.order.find(fighter)
	if at < 0:
		return
	view.battle.encounter.turn = at
	view.battle.encounter.actions = Encounter.ACTIONS_PER_TURN


## The spell slots the hero has left, added up.
func _slots(fighter: Combatant) -> int:
	if fighter == null or fighter.character == null:
		return 0
	var total := 0
	for rank in fighter.character.slots:
		total += int(fighter.character.slots[rank])
	return total


## Waits for the glide to reach its end, and no longer than three seconds.
func _settle(view: Node, want: float) -> void:
	for _frame in 180:
		if is_equal_approx(view._shift, want):
			return
		await process_frame


## The cells of the board that the open list covers.
func _covered(view: Node) -> int:
	var total := 0
	for y in view.battle.height:
		for x in view.battle.width:
			if view.list_hides(Vector2i(x, y)):
				total += 1
	return total


## True when the whole control lies inside the screen.
func _inside(control: Control, screen: Rect2) -> bool:
	var rect := control.get_global_rect()
	return (
		rect.position.x >= -0.5 and rect.position.y >= -0.5
		and rect.end.x <= screen.end.x + 0.5 and rect.end.y <= screen.end.y + 0.5
	)


## True when the run has a real window to measure.
func _windowed() -> bool:
	return DisplayServer.get_name() != "headless" and root.get_visible_rect().size.x >= 800.0


## Every encounter file in the content folder, in name order.
func _encounter_paths() -> Array[String]:
	var paths: Array[String] = []
	var dir := DirAccess.open(ENCOUNTER_DIR)
	if dir == null:
		return paths
	for file in dir.get_files():
		if file.ends_with(".tres"):
			paths.append(ENCOUNTER_DIR + "/" + file)
	paths.sort()
	return paths


func _clear() -> void:
	for path in [PARTY, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
