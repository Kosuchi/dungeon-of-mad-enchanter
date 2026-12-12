extends Control
## Root scene and mode switcher (PLAN.md, M0).
##
## The game is always in exactly one mode and shows exactly one view: Party (character
## creation), Town or Dungeon. Combat is not a mode and has no key: a fight comes
## from the Dungeon (and later the Town), holds the screen until it is decided, and
## then gives it back. Everything that changes mode goes through set_mode().

enum Mode { PARTY, TOWN, EXPLORE }

## The only place that ties a mode to its view and its name. The node paths are
## unique names, so the child order in the scene never matters.
const MODES := {
	Mode.PARTY: {"view": "%PartyView", "name": "Party"},
	Mode.TOWN: {"view": "%TownView", "name": "Town"},
	Mode.EXPLORE: {"view": "%ExploreView", "name": "Dungeon"},
}

var mode: Mode = Mode.PARTY
## Where the saved game lives. Tests point this at a scratch file.
var game_path := GameSave.PATH
## True while the options screen holds the game.
var _options_open := false
## True while the character sheet holds the game.
var _sheet_open := false
## The room the party is fighting in, or -1 when no fight came from the dungeon.
var _fight_room := -1
## The fight on the board, kept so a win can pay what the fallen leave behind.
var _fight_encounter: EncounterData = null
## True while a fight holds the screen. The fight always comes from the Dungeon, so
## that is the mode it goes back to.
var _fighting := false

@onready var _log: MessageLog = %MessageLog

# mode -> Control. Built in _ready() from MODES.
var _views := {}


## The Dungeon view speaks as soon as it is ready, so this runs before the views.
func _enter_tree() -> void:
	# Finish a pair write that the last run stopped, before a view reads the files.
	GameSave.repair(get_node("%PartyView").save_path, get_node("%PartyView").town_path)
	var log_node := get_node("%MessageLog")
	get_node("%ExploreView").message.connect(log_node.add_line)
	get_node("%TownView").message.connect(log_node.add_line)
	get_node("%TownView").dungeon_gate.connect(_on_dungeon_gate)
	get_node("%CombatView").message.connect(log_node.add_line)
	get_node("%ExploreView").fight_found.connect(_on_fight_found)
	get_node("%ExploreView").town_gate.connect(_on_town_gate)
	get_node("%CombatView").fight_over.connect(_on_fight_over)


func _ready() -> void:
	for m in MODES:
		_views[m] = get_node(MODES[m].view)

	%PartyView.message.connect(_log.add_line)
	%PartyView.start_requested.connect(_on_start_requested)
	%PartyView.load_requested.connect(_on_load_requested)
	%OptionsView.rest_requested.connect(_options_rest)
	%OptionsView.save_requested.connect(_save_game)
	%OptionsView.load_requested.connect(_load_game)
	%OptionsView.quit_requested.connect(_quit_game)
	%OptionsView.closed.connect(_close_options)
	%SheetView.party_path = %PartyView.save_path
	%SheetView.town_path = %PartyView.town_path
	%SheetView.closed.connect(_close_sheet)
	%SheetView.message.connect(_log.add_line)

	_log.add_line("Dungeon of the Mad Enchanter - test build", MessageLog.Kind.SYSTEM)
	_log.add_line("Press Escape for the options screen, and C for the character sheet.", MessageLog.Kind.INFO)
	_apply_mode()


## The party screen asks for the game to begin: the party comes ashore at the docks
## and the town opens.
func _on_start_requested() -> void:
	set_mode(Mode.TOWN)
	_log.add_line("The party comes ashore at the docks.", MessageLog.Kind.SYSTEM)


## The party walked out of town by the Mad Enchanter's Gate: the dungeon opens.
func _on_dungeon_gate() -> void:
	set_mode(Mode.EXPLORE)
	get_node("%ExploreView").enter_from_town()
	_log.add_line("The party leaves town by the Mad Enchanter's Gate.", MessageLog.Kind.SYSTEM)


## The party walked up the entry stairs: the town opens at the Mad Enchanter's Gate.
func _on_town_gate() -> void:
	set_mode(Mode.TOWN)
	var view: Node = get_node("%TownView")
	view.enter_at(TownMap.dungeon_gate_cell())
	_log.add_line("The party comes back through the Mad Enchanter's Gate.", MessageLog.Kind.SYSTEM)
	# A ground the council gave still unbuilt is worth pointing out on the way home,
	# so a party that earned it in the dungeon knows where to go.
	var wallet := TownSave.new()
	wallet.load_town(view.town_path)
	# A trip below is a day of work at the frontier: the store fills and the rent
	# comes in, less the upkeep of every building that stands. The clock turns the
	# day, whether a building stands or not, and pays the party its share of every
	# trade it has put coin into. A new day means a new shift at the docks.
	var work := Frontier.work(wallet)
	var turned := TownClock.turn(wallet)
	wallet.shifts = 0
	wallet.write(view.town_path)
	view.refresh_wallet()
	if bool(work.get("done", false)):
		_log.add_line(String(work.get("text", "")), MessageLog.Kind.INFO)
	if String(turned.get("text", "")) != "":
		_log.add_line(String(turned.get("text", "")), MessageLog.Kind.INFO)
	var said := Frontier.pointer(wallet)
	if said != "":
		_log.add_line(said, MessageLog.Kind.INFO)


## A fight won in the dungeon is the work a notice at the city hall asks for: the
## clerk reads the town file and marks the notice as earned.
func _note_work_done() -> void:
	var view: Node = get_node("%TownView")
	var wallet := TownSave.new()
	wallet.load_town(view.town_path)
	if wallet.bounty_ready:
		return
	wallet.bounty_ready = true
	wallet.write(view.town_path)


## The party walked into a room with a fight in it: say so, then fight it.
func _on_fight_found(room: int, encounter: EncounterData, shape: Array = []) -> void:
	_fight_room = room
	_fight_encounter = encounter
	_fighting = true
	_log.add_line(encounter.line, MessageLog.Kind.WARN)
	%CombatView.start_encounter(encounter, null, shape)
	_apply_mode()


## The fight is decided: the room is clear of goblins, and the party walks on. The
## fallen leave their coin and their goods, and the party takes them.
func _on_fight_over() -> void:
	var won: bool = %CombatView.won()
	var encounter := _fight_encounter
	_fight_encounter = null
	if _fight_room >= 0:
		%ExploreView.clear_room(_fight_room)
		_fight_room = -1
		_note_work_done()
	_fighting = false
	mode = Mode.EXPLORE
	Sound.play("won")
	_apply_mode()
	_log.add_line("Mode: %s" % MODES[mode].name, MessageLog.Kind.SYSTEM)
	if won:
		var drop := _pay_loot(encounter)
		# A fight that leaves only scraps writes the log line and walks on.
		if Loot.worth_handing(drop):
			_show_loot(drop)


## What the fallen leave behind goes into the purse and the bag (PLAN.md, M7). Hands
## back the drop, so the loot sheet can name it.
func _pay_loot(encounter: EncounterData) -> Dictionary:
	if encounter == null:
		return {}
	var drop := Loot.fight(encounter, randi())
	var items: Array = drop.get("items", [])
	if int(drop.get("copper", 0)) <= 0 and items.is_empty():
		return drop
	var wallet := TownSave.new()
	wallet.load_town(%PartyView.town_path)
	wallet.purse.add(int(drop.get("copper", 0)))
	for path in items:
		wallet.stash.append(String(path))
	wallet.write(%PartyView.town_path)
	_log.add_line(String(drop.get("text", "")), MessageLog.Kind.INFO)
	return drop


## The fallen left goods: the sheet opens as the loot sheet, so the party hands each
## thing to a hero at once. C closes it, as the plain sheet.
func _show_loot(drop: Dictionary) -> void:
	_sheet_open = true
	%SheetView.open_loot(int(drop.get("copper", 0)), drop.get("items", []))
	_apply_mode()
	_log.add_line(
		"Loot sheet. Press 1 to 4 for a hero, then Equip. C closes it.", MessageLog.Kind.INFO
	)


func set_mode(new_mode: Mode) -> void:
	if _fighting or _options_open or _sheet_open or new_mode == mode:
		return
	mode = new_mode
	_apply_mode()
	_log.add_line("Mode: %s" % MODES[mode].name, MessageLog.Kind.SYSTEM)


func _apply_mode() -> void:
	var covered := _fighting or _options_open or _sheet_open
	for m in MODES:
		_views[m].visible = not covered and m == mode
	%CombatView.visible = _fighting
	%OptionsView.visible = _options_open
	%SheetView.visible = _sheet_open
	# The music follows the screen: a fight has its own, the deep has its own.
	if _fighting:
		Sound.music("battle")
	elif mode == Mode.EXPLORE:
		Sound.music("dungeon")
	else:
		Sound.music("tavern")


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# C opens the character sheet and closes it again. The sheet takes its own keys
	# while it stands open, so this only opens it.
	if key.keycode == KEY_C:
		_open_sheet()
		get_viewport().set_input_as_handled()
		return
	# Escape opens the options screen. The town counter takes Escape first when it
	# is open, so the counter closes before the screen opens.
	if key.keycode == KEY_ESCAPE:
		_open_options()
		get_viewport().set_input_as_handled()


## The character sheet shows every hero of the party, and the bag the party owns.
## It needs a game that runs, and no fight on the screen.
## A player's C while the sheet is open is taken by the sheet itself, which closes it.
## The sheet also closes here, so a caller that hands the key straight to main sees the
## same toggle.
func _open_sheet() -> void:
	if _sheet_open:
		_close_sheet()
		return
	if _fighting or _options_open or mode == Mode.PARTY:
		return
	_sheet_open = true
	%SheetView.open()
	_apply_mode()


func _close_sheet() -> void:
	if not _sheet_open:
		return
	_sheet_open = false
	_apply_mode()


## The options screen: sound, window, save, load, quit and a rest where the party
## can sleep. Escape opens it, and it closes itself on Escape.
func _open_options() -> void:
	if _options_open or _fighting:
		return
	# Before a game runs the screen still sets the sound and the window, but it
	# cannot save or load, and the party is not camping yet.
	var running := mode != Mode.PARTY
	# The party may sleep only where it is safe: in a cleared room of the dungeon.
	var can_rest: bool = mode == Mode.EXPLORE and get_node("%ExploreView").can_rest()
	%OptionsView.open(can_rest, running)
	_options_open = true
	_apply_mode()
	if not running:
		_log.add_line("The game has not started yet.", MessageLog.Kind.INFO)


func _close_options() -> void:
	if not _options_open:
		return
	_options_open = false
	_apply_mode()


## The Rest button: the party sleeps where it stands.
func _options_rest() -> void:
	if mode != Mode.EXPLORE:
		return
	%OptionsView.say(String(get_node("%ExploreView")._rest()))


## Saves the party's place, its town and its frontier in the saved game file.
func _save_game() -> void:
	var state := {"mode": "town" if mode == Mode.TOWN else "dungeon"}
	if mode == Mode.EXPLORE:
		state.merge(get_node("%ExploreView").snapshot())
	else:
		state.merge(get_node("%TownView").snapshot())
	# The party, the purse, the bag and the frontier go in the same file, so a
	# load brings them back as they are now and not as the files look later.
	var party_file := SaveGame.new()
	party_file.load_party(%PartyView.save_path)
	state["party"] = SaveGame.data_of(party_file.members)
	var wallet := TownSave.new()
	wallet.load_town(%PartyView.town_path)
	state["town"] = wallet.data()
	if GameSave.save_game(state, game_path):
		%OptionsView.say("The game is saved.")
		_log.add_line("The game is saved.", MessageLog.Kind.SYSTEM)
	else:
		%OptionsView.say("The game could not be saved.")


## Loads the saved game at the options screen, and stays on the screen when it fails.
func _load_game() -> void:
	var save := GameSave.new()
	save.load_game(game_path)
	if save.status != GameSave.Status.OK:
		%OptionsView.say(save.reason())
		return
	if not _resume(save.state):
		%OptionsView.say("The saved place cannot be opened. The game you had is kept.")
		return
	_log.add_line("The game is loaded.", MessageLog.Kind.SYSTEM)


## The party asked for the saved game on the creation screen.
func _on_load_requested() -> void:
	var save := GameSave.new()
	save.load_game(game_path)
	if save.status != GameSave.Status.OK:
		_log.add_line(save.reason(), MessageLog.Kind.WARN)
		return
	if not _resume(save.state):
		_log.add_line("The saved place cannot be opened.", MessageLog.Kind.WARN)


## Opens the world a saved game describes: the town, or the dungeon room the
## party saved in. The save holds the party, the purse, the bag and the frontier
## as they were, so they are written back first, and the views then read them.
func _resume(state: Dictionary) -> bool:
	var party_path: String = %PartyView.save_path
	var town_path: String = %PartyView.town_path
	%ExploreView.party_path = party_path
	%ExploreView.town_path = town_path
	%CombatView.party_path = party_path
	%TownView.party_path = party_path
	%TownView.town_path = town_path
	# Check the whole save first. A bad save must not write over the party and the
	# town the player has now.
	var saved_mode := String(state.get("mode", "town"))
	if saved_mode != "town" and saved_mode != "dungeon":
		_log.add_line("The saved game holds no place.", MessageLog.Kind.WARN)
		return false
	if saved_mode == "dungeon" and not get_node("%ExploreView").can_resume(state):
		_log.add_line("The saved place cannot be opened. The game you had is kept.", MessageLog.Kind.WARN)
		return false
	if saved_mode == "town" and not %TownView.can_resume(state):
		_log.add_line("The saved place cannot be opened. The game you had is kept.", MessageLog.Kind.WARN)
		return false
	var members := SaveGame.from_data(state.get("party", {}))
	if members.is_empty():
		_log.add_line("The saved game holds no party. The game you had is kept.", MessageLog.Kind.WARN)
		return false
	var town_data = state.get("town", {})
	if typeof(town_data) != TYPE_DICTIONARY:
		_log.add_line("The saved game holds no purse. The game you had is kept.", MessageLog.Kind.WARN)
		return false
	var wallet := TownSave.new()
	wallet.from_data(town_data)
	# Both files change together, so a failed write keeps the pair the player has.
	if not GameSave.write_files(SaveGame.data_text(members), wallet.text(), party_path, town_path):
		_log.add_line("The party files cannot be written. The game you had is kept.", MessageLog.Kind.WARN)
		return false
	_options_open = false
	if saved_mode == "dungeon":
		if not get_node("%ExploreView").resume(state):
			return false
		mode = Mode.EXPLORE
	else:
		%TownView.resume(state)
		mode = Mode.TOWN
	_apply_mode()
	_log.add_line("The saved game opens.", MessageLog.Kind.SYSTEM)
	return true


func _quit_game() -> void:
	get_tree().quit()
