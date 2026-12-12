extends VBoxContainer
## The combat screen (PLAN.md, M3).
##
## The party and a few goblins take turns on a small isometric grid, in the style of
## the Gold Box battles. Arrow keys or WASD stride one cell for one action, and Q, E,
## Z, C stride diagonally; Enter or Space ends the turn. A goblin closes in on the nearest hero by itself, so
## the player only ever waits for a hero turn.

signal message(text: String, kind: int)
## The fight is decided, one time, so the caller can go back to where it came from.
signal fight_over()

## The keys that stride one cell, and which way each one goes.
const STRIDE_STEPS := {
	KEY_UP: Vector2i(0, -1),
	KEY_W: Vector2i(0, -1),
	KEY_DOWN: Vector2i(0, 1),
	KEY_S: Vector2i(0, 1),
	KEY_LEFT: Vector2i(-1, 0),
	KEY_A: Vector2i(-1, 0),
	KEY_RIGHT: Vector2i(1, 0),
	KEY_D: Vector2i(1, 0),
	KEY_Q: Vector2i(-1, -1),
	KEY_E: Vector2i(1, -1),
	KEY_Z: Vector2i(-1, 1),
	KEY_C: Vector2i(1, 1),
}

## The grid is drawn as diamonds: two pixels across for every one down. This is the
## cell at a zoom of one; `_fit()` scales it so every room fills the panel.
const TILE_W := 52.0
const TILE_H := 26.0
const SPRITE_SCALE := 1.4
## How far the cells may grow or shrink to fill the panel. A small room stops before
## its tiles look like a different game, and a great hall stops before it overflows.
const ZOOM_MIN := 0.55
const ZOOM_MAX := 1.7
## Room above the top row for the sprites that stand on it, and the gap the board
## keeps from the edge of its panel.
const HEAD_ROOM := 44.0
const PANEL_MARGIN := Vector2(24.0, 24.0)
## The time, in seconds, in which the glide covers most of the way to its place.
## The glide slows as it nears the place, so it never stops hard.
const LIST_GLIDE := 0.06

const BACKDROP_COLOR := Color("121317")
const TILE_COLOR := Color("3b3730")
const TILE_LIGHT := Color("6a6252")
const TILE_EDGE := Color("14130f")
const TURN_COLOR := Color("e8e2d4")
## The line and the ring that show a shot that the stone or a shut door stopped.
const SHOT_COLOR := Color("d2553f")
## The ring round the cell of the foe the picked spell will hit.
const SPELL_COLOR := Color("6fa8ff")
## The cells a fan or a burst covers from the picked aim, and the thick ring round
## every fighter it will catch, so the player sees the shape before the cast.
const AREA_COLOR := Color(0.85, 0.55, 0.2, 0.3)
const AREA_EDGE := Color(0.95, 0.72, 0.32, 0.9)
const AREA_HIT := Color(0.95, 0.45, 0.25)

const HERO_ICONS := [
	preload("res://art/battle/hero_1.png"),
	preload("res://art/battle/hero_2.png"),
	preload("res://art/battle/hero_3.png"),
	preload("res://art/battle/hero_4.png"),
]
## The enemy picture for a creature that carries no art of its own.
const MONSTER_ICON := preload("res://art/battle/goblin.png")
## The battlefield tiles: stone, a closed door and an open archway.
const WALL_TILE := preload("res://art/battle/dungeon/wall.png")
const DOOR_TILE := preload("res://art/battle/dungeon/door.png")
const ARCH_TILE := preload("res://art/battle/dungeon/arch.png")
## The battlefield tiles are 32 x 32 pixels.
const TILE_ART := 32.0

@onready var _board: Control = %Board
@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _roster: Label = %Roster
@onready var _spell_list: Label = %Spells
@onready var _spell_panel: PanelContainer = %SpellPanel
@onready var _spell_scroll: ScrollContainer = %SpellScroll

var battle := Battle.new()
## Combatant -> Texture2D.
var _icons := {}
var _dice := Dice.random()
## True once the end of the fight is in the log, so it is said only one time.
var _announced := false
## The last shot that was stopped: "from" and "to" cells and the "block" cell that
## stopped it. Empty when no line is on the board.
var _shot_mark := {}
## How much the cells are stretched to fill the panel, and the cell size that gives.
var _zoom := 1.0
var _tile := Vector2(TILE_W, TILE_H)
## Where the party is kept. Tests point this at a scratch file.
var party_path := SaveGame.PATH
## The spell list the player opened with K, and the row it points at.
var _spells: Array[SpellData] = []
var _spell_at := 0
## The fighter the picked spell will hit. The board rings its cell.
var _spell_target: Combatant = null
var _spell_open := false
## How far the cells have glided beside the spell list: zero with the list closed
## and one with the list open. The list fades on the same value.
var _shift := 0.0


func _ready() -> void:
	_board.draw.connect(_paint)


## Builds a fight from an encounter content file, against the saved party or two
## made-up heroes when the party is empty. The callers are the dungeon, through
## `scenes/main.gd`, and the tests. Random dice unless a seed is given, so a test
## can replay a fight.
func start_encounter(encounter: EncounterData, dice: Dice = null, shape = null) -> void:
	battle = Battle.new()
	_icons.clear()
	_announced = false
	_shot_mark.clear()
	var heroes := _heroes()
	var party: Array[Combatant] = []
	var spent := false
	for i in heroes.size():
		var fighter := Combatant.hero(heroes[i])
		party.append(fighter)
		_icons[fighter] = HERO_ICONS[i % HERO_ICONS.size()]
		# A shrine's guard holds until this fight, and no longer.
		if heroes[i].guard > 0:
			heroes[i].guard = 0
			spent = true
	if spent:
		SaveGame.save_party(heroes, party_path)
	var foes := encounter.fighters()
	battle.load_shape(_fight_board(encounter, shape, heroes.size() + foes.size()))
	var art := encounter.icons()
	for i in foes.size():
		_icons[foes[i]] = art[i] if i < art.size() and art[i] != null else MONSTER_ICON
	_dice = Dice.random() if dice == null else dice
	# Random cells on each side, so a room does not open the same way twice.
	battle.spawn(party, foes, _dice)
	battle.start(_dice)
	if battle.sneak_note != "":
		message.emit(battle.sneak_note, MessageLog.Kind.INFO)
	message.emit(
		"A battle starts: %d %s against %d %s." % [
			heroes.size(),
			"hero" if heroes.size() == 1 else "heroes",
			foes.size(),
			"foe" if foes.size() == 1 else "foes",
		],
		MessageLog.Kind.SYSTEM,
	)
	_take_enemy_turns()
	_after_action()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var actor := battle.encounter.current()
	if actor == null or battle.encounter.is_over():
		return
	if actor.team != Combatant.TEAM_PARTY:
		return
	# The spell list holds every key while it is open, so the arrows choose a
	# spell instead of striding.
	if _spell_open:
		_spell_key(actor, key.keycode)
		get_viewport().set_input_as_handled()
		return
	# Any new action takes the old shot line off the board.
	_shot_mark.clear()
	var step = STRIDE_STEPS.get(key.keycode)
	if step != null:
		_stride(actor, battle.cell_of(actor) + step)
		get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_F:
			_strike_beside(actor)
		KEY_H:
			_heal_ally(actor)
		KEY_K:
			_open_spells(actor)
		KEY_T:
			_stand(actor)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_end_turn()
		_:
			return
	get_viewport().set_input_as_handled()


func _stride(actor: Combatant, to: Vector2i) -> void:
	if battle.stride(actor, to):
		message.emit("%s strides." % actor.display_name, MessageLog.Kind.INFO)
	else:
		message.emit("There is no room that way.", MessageLog.Kind.INFO)
	_after_action()


## Strikes the nearest enemy that stands next to the acting hero. With no enemy in
## reach, the hero shoots the nearest one in line instead.
func _strike_beside(actor: Combatant) -> void:
	var result := {}
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) == 1:
			result = battle.strike(actor, fighter, _dice)
			break
	if not result.get("done", false):
		_shoot(actor)
		return
	_say_strike(actor, result)
	_after_action()


## Shoots the nearest enemy in line. The stone and the range decide which ones can
## be hit, so the message says when none can.
func _shoot(actor: Combatant) -> void:
	if not actor.ranged:
		message.emit("%s has no weapon that shoots." % actor.display_name, MessageLog.Kind.INFO)
		return
	var target: Combatant = null
	var nearest := Battle.SHOT_RANGE + 1
	for fighter in battle.cells:
		if not battle.can_shoot(actor, fighter):
			continue
		var away := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if away < nearest:
			nearest = away
			target = fighter
	if target == null:
		message.emit(_shot_blocked(actor), MessageLog.Kind.INFO)
		# The board repaints, so the line of a stopped shot is on it at once.
		_refresh()
		return
	var result := battle.shoot(actor, target, _dice)
	if not result.get("done", false):
		message.emit("A shot costs one action.", MessageLog.Kind.INFO)
		return
	_say_strike(actor, result)
	_after_action()


## The log line when no enemy can be shot: it names the nearest enemy and the real
## reason. Distance comes first, because a foe too far away is out of reach even when
## stone or a door stands in the line as well.
func _shot_blocked(actor: Combatant) -> String:
	var nearest: Combatant = null
	var away := 99
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		var gap := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if gap < away:
			away = gap
			nearest = fighter
	if nearest == null:
		return "No enemy stands within a shot, and no shot is clear."
	if away > Battle.SHOT_RANGE:
		return "%s stands %d cells away, and a shot reaches %d." % [
			nearest.display_name, away, Battle.SHOT_RANGE,
		]
	# In range and stopped: keep the line, so the board shows what the log says.
	var here := battle.cell_of(actor)
	var there := battle.cell_of(nearest)
	var block := battle.line_block_cell(here, there)
	if block.x < 0:
		return "No shot to %s is clear." % nearest.display_name
	_shot_mark = {"from": here, "to": there, "block": block}
	if battle.tile_at(block) == Battle.Tile.DOOR:
		return "A shut door stops the shot at %s." % nearest.display_name
	return "Stone stops the shot at %s." % nearest.display_name


## Heals the ally in reach who needs it most: the one with the fewest hit points,
## so a hero lying at 0 comes back first.
func _heal_ally(actor: Combatant) -> void:
	var target: Combatant = null
	for fighter in battle.cells:
		if fighter == actor or fighter.team != actor.team or fighter.is_dead():
			continue
		if fighter.hit_points >= fighter.max_hit_points:
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) > 1:
			continue
		if target == null or fighter.hit_points < target.hit_points:
			target = fighter
	if target == null:
		message.emit("No wounded ally is in reach.", MessageLog.Kind.INFO)
		return
	var result := battle.heal(actor, target, _dice)
	if not result.get("done", false):
		var reason := battle.heal_refusal(actor, target)
		message.emit(_heal_refused_text(actor, target, reason), MessageLog.Kind.INFO)
		return
	_say_heal(result)
	_after_action()


## Opens the spell list of the acting caster: the cantrips and the spells that
## still have a slot. A class without spells says so and nothing opens.
func _open_spells(actor: Combatant) -> void:
	if actor.character == null or not actor.character.is_caster():
		message.emit("%s casts no spells." % actor.display_name, MessageLog.Kind.INFO)
		return
	_spells.clear()
	for spell in actor.character.ready_spells():
		if spell.rank <= 0 or int(actor.character.slots.get(spell.rank, 0)) > 0:
			_spells.append(spell)
	if _spells.is_empty():
		message.emit("No spell is ready today.", MessageLog.Kind.INFO)
		return
	_spell_open = true
	_spell_at = 0
	_spell_target = _first_target(actor, _spells[0])
	_say_spells(actor)
	_refresh()


## The keys of the open spell list: up and down choose a spell, Tab picks the
## next target, Enter casts and Escape closes the list.
func _spell_key(actor: Combatant, code: Key) -> void:
	match code:
		KEY_UP, KEY_W:
			_move_spell(actor, -1)
		KEY_DOWN, KEY_S:
			_move_spell(actor, 1)
		KEY_TAB:
			_cycle_target(actor)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_cast_picked(actor)
		KEY_ESCAPE:
			_close_spells()
			_refresh()


## Closes the list. Its rows fade out during the glide back, and `_process` drops
## them when the fade ends.
func _close_spells() -> void:
	_spell_open = false
	_spells.clear()
	_spell_at = 0
	_spell_target = null


func _current_spell() -> SpellData:
	if _spell_at < 0 or _spell_at >= _spells.size():
		return null
	return _spells[_spell_at]


func _move_spell(actor: Combatant, step: int) -> void:
	if _spells.is_empty():
		return
	_spell_at = (_spell_at + step + _spells.size()) % _spells.size()
	_spell_target = _first_target(actor, _current_spell())
	_say_spells(actor)
	_refresh()


func _cycle_target(actor: Combatant) -> void:
	var targets := _spell_targets(actor, _current_spell())
	if targets.size() < 2:
		message.emit("No other target is in reach of this spell.", MessageLog.Kind.INFO)
		return
	var at := targets.find(_spell_target)
	_spell_target = targets[(at + 1) % targets.size()]
	_say_spells(actor)
	_refresh()


## Every fighter the spell may hit now, the nearest first.
func _spell_targets(actor: Combatant, spell: SpellData) -> Array[Combatant]:
	var list: Array[Combatant] = []
	if spell == null:
		return list
	for fighter in battle.cells:
		if battle.can_cast_spell(actor, spell, fighter):
			list.append(fighter)
	list.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		return Battle.steps(battle.cell_of(actor), battle.cell_of(a)) < Battle.steps(battle.cell_of(actor), battle.cell_of(b)))
	return list


func _first_target(actor: Combatant, spell: SpellData) -> Combatant:
	var targets := _spell_targets(actor, spell)
	return null if targets.is_empty() else targets[0]


## Casts the picked spell at the picked target, then says what happened.
func _cast_picked(actor: Combatant) -> void:
	var spell := _current_spell()
	var target := _spell_target
	if spell == null:
		return
	if target == null:
		message.emit("No target is in reach of %s." % spell.display_name, MessageLog.Kind.INFO)
		return
	var result := battle.cast(actor, spell, target, _dice)
	_close_spells()
	if result.is_empty():
		message.emit("The spell cannot be cast now.", MessageLog.Kind.INFO)
		_after_action()
		return
	_say_spell(result)
	_after_action()


## The spell list: one row a spell, the picked one marked, with its rank and cost.
func _say_spells(actor: Combatant) -> void:
	var lines: Array[String] = []
	for i in _spells.size():
		var spell: SpellData = _spells[i]
		var mark := "> " if i == _spell_at else "  "
		lines.append(mark + _spell_row(actor, spell))
	_spell_list.text = "\n".join(lines)
	_spell_panel.visible = true
	# The picked row stays in sight when the list is longer than its panel. The
	# label changes size on the next frame, so the scroll runs again after layout.
	_scroll_to_picked()
	_scroll_soon()


## Scrolls again on the frames that follow: the label and the panel take their
## size then, so the first scroll cannot reach the end of a long list.
func _scroll_soon() -> void:
	for _frame in 3:
		await get_tree().process_frame
		_scroll_to_picked()


## Scrolls the spell list so the picked row is the first row in sight. The list
## clamps the value at its end, so a row near the bottom stays visible.
func _scroll_to_picked() -> void:
	if not _spell_open:
		return
	var line := maxi(_spell_list.get_line_height(), 1)
	_spell_scroll.scroll_vertical = maxi(_spell_at * line, 0)


## One spell row: its name, its rank, its actions and the slots left. An area
## spell says the shape it hits.
func _spell_row(actor: Combatant, spell: SpellData) -> String:
	var rank := "cantrip"
	if not spell.is_cantrip():
		var left := int(actor.character.slots.get(spell.rank, 0))
		rank = "rank %d, %d slot%s left" % [spell.rank, left, "" if left == 1 else "s"]
	var shape := _spell_shape(spell)
	if shape != "":
		shape = ", " + shape
	return "%s - %s, %d action%s%s" % [
		spell.display_name, rank, spell.actions, "" if spell.actions == 1 else "s", shape,
	]


## The shape of an area spell in a word, or "" for a spell of one target.
func _spell_shape(spell: SpellData) -> String:
	if spell.area == "cone":
		return "fan"
	if spell.area == "burst":
		return "burst %d" % maxi(spell.area_cells, 1)
	return ""


## The log line for one cast: what was rolled, the save or the armour class, the
## damage or the healing, and any condition.
func _say_spell(result: Dictionary) -> void:
	var spell: SpellData = result["spell"]
	var caster: Combatant = result["caster"]
	var target: Combatant = result["target"]
	var head := "%s casts %s on %s" if bool(result.get("heal", false)) else "%s casts %s at %s"
	head = head % [caster.display_name, spell.display_name, target.display_name]
	# A buff cast says what it gave, or says the buff was already on.
	if result.has("buffs"):
		if not bool(result["buffs"]):
			message.emit("%s: the buff is already on %s, so it gives nothing more." % [
				head, target.display_name,
			], MessageLog.Kind.INFO)
			return
		var notes: Array[String] = []
		if spell.buff_ac > 0:
			notes.append("+%d armour class" % spell.buff_ac)
		if spell.buff_attack > 0:
			notes.append("+%d on attack rolls" % spell.buff_attack)
		message.emit("%s: %s until the fight ends." % [head, " and ".join(notes)], MessageLog.Kind.INFO)
		return
	if result.has("area"):
		_say_area_spell(result)
		return
	if bool(result.get("heal", false)):
		message.emit("%s: %d hit points back." % [head, int(result["gained"])], MessageLog.Kind.INFO)
		return
	if not result.has("die"):
		message.emit("%s: %d damage, and it always hits." % [head, int(result["damage"])], MessageLog.Kind.INFO)
		return
	var defense := "AC" if spell.defense == "ac" else String(spell.defense).capitalize() + " save"
	head += ": %d vs %s %d" % [int(result["total"]), defense, int(result.get("dc", 0))]
	match int(result["degree"]):
		Check.Degree.CRIT_SUCCESS:
			head += ", a critical success" if spell.defense != "ac" else ", a critical hit for %d damage" % int(result["damage"])
		Check.Degree.SUCCESS:
			head += ", a success" if spell.defense != "ac" else ", a hit for %d damage" % int(result["damage"])
		Check.Degree.CRIT_FAIL:
			head += ", a critical failure for %d damage" % int(result["damage"])
		_:
			head += ", a failure for %d damage" % int(result["damage"])
	message.emit(head + ".", MessageLog.Kind.INFO)
	if target.frightened > 0 and spell.condition == "frightened":
		message.emit("%s is frightened %d." % [target.display_name, target.frightened], MessageLog.Kind.INFO)
	if result.get("down", false):
		if target.is_dying():
			message.emit("%s goes down: dying %d." % [target.display_name, target.dying], MessageLog.Kind.SYSTEM)
		else:
			message.emit("%s goes down." % target.display_name, MessageLog.Kind.SYSTEM)


## The log lines of one area cast: the shape, then a line for each fighter it hit.
func _say_area_spell(result: Dictionary) -> void:
	var spell: SpellData = result["spell"]
	var caster: Combatant = result["caster"]
	var entries: Array = result["targets"]
	var shape := "a fan" if String(result["area"]) == "cone" else "a burst"
	var word := "ally" if bool(result.get("heal", false)) else "foe"
	message.emit("%s casts %s in %s: %d %s%s." % [
		caster.display_name, spell.display_name, shape, entries.size(), word,
		"" if entries.size() == 1 else "s",
	], MessageLog.Kind.INFO)
	for raw in entries:
		var entry: Dictionary = raw
		var fighter: Combatant = entry["target"]
		message.emit("  %s: %s." % [fighter.display_name, _spell_hit_text(spell, entry)], MessageLog.Kind.INFO)
		if not bool(entry.get("down", false)):
			continue
		if fighter.is_dying():
			message.emit("  %s goes down: dying %d." % [fighter.display_name, fighter.dying], MessageLog.Kind.SYSTEM)
		else:
			message.emit("  %s goes down." % fighter.display_name, MessageLog.Kind.SYSTEM)


## What one fighter of an area spell took: the healing, the sure damage, or the
## save, its result and the condition.
func _spell_hit_text(spell: SpellData, hit: Dictionary) -> String:
	if spell.heals:
		return "%d hit points back" % int(hit["gained"])
	if not hit.has("die"):
		return "%d damage, and it always hits" % int(hit["damage"])
	var defense := "AC" if spell.defense == "ac" else String(spell.defense).capitalize() + " save"
	var line := "%d vs %s %d" % [int(hit["total"]), defense, int(hit.get("dc", 0))]
	match int(hit["degree"]):
		Check.Degree.CRIT_SUCCESS:
			line += ", a critical success" if spell.defense != "ac" else ", a critical hit for %d damage" % int(hit["damage"])
		Check.Degree.SUCCESS:
			line += ", a success" if spell.defense != "ac" else ", a hit for %d damage" % int(hit["damage"])
		Check.Degree.CRIT_FAIL:
			line += ", a critical failure for %d damage" % int(hit["damage"])
		_:
			line += ", a failure for %d damage" % int(hit["damage"])
	if int(hit.get("frightened", 0)) > 0:
		line += " and frightened %d" % int(hit["frightened"])
	return line


## Stands a prone hero up, for one action.
func _stand(actor: Combatant) -> void:
	if battle.stand(actor):
		message.emit("%s stands up." % actor.display_name, MessageLog.Kind.INFO)
	else:
		message.emit("The hero is already on its feet.", MessageLog.Kind.INFO)
	_after_action()


## The log line for one heal.
func _say_heal(result: Dictionary) -> void:
	var healer: Combatant = result["healer"]
	var target: Combatant = result["target"]
	var line := "%s heals %s: %d hit points back" % [
		healer.display_name, target.display_name, result["gained"],
	]
	if result["dying_before"] > 0 and result["dying"] == 0:
		line += ", and the hero is no longer dying."
	else:
		line += "."
	message.emit(line, MessageLog.Kind.INFO)


## Why the heal did not happen, in the words of the log.
static func _heal_refused_text(healer: Combatant, target: Combatant, reason: String) -> String:
	match reason:
		"spent":
			return "%s can heal only once a fight." % healer.display_name
		"held":
			return "A fighter on its feet stands over %s, so there is no room to raise it." % target.display_name
		"actions":
			return "A heal costs two actions."
		"full":
			return "%s is not hurt." % target.display_name
		"reach":
			return "%s is out of reach." % target.display_name
	return "The heal cannot help %s." % target.display_name


func _say_strike(attacker: Combatant, result: Dictionary) -> void:
	var target: Combatant = result["target"]
	var verb := "shoots at" if result.get("shot", false) else "strikes"
	var head := "%s %s %s: %d vs AC %d" % [
		attacker.display_name,
		verb,
		target.display_name,
		result["total"],
		result.get("target_ac", target.armor_class),
	]
	var notes: Array[String] = []
	if result.get("penalty", 0) < 0:
		notes.append(_map_text(result["penalty"]))
	if attacker.prone:
		notes.append("prone, -2")
	if attacker.frightened > 0:
		notes.append("frightened %d, -%d" % [attacker.frightened, attacker.frightened])
	if target.flat_footed or target.prone:
		notes.append("flat-footed")
	var cover: int = result.get("cover", 0)
	if cover > 0:
		notes.append("cover +%d" % cover)
	elif cover < 0:
		notes.append("in an archway, -1")
	if not notes.is_empty():
		head += " (" + ", ".join(notes) + ")"
	match result["degree"]:
		Check.Degree.CRIT_SUCCESS:
			message.emit("%s, a critical hit for %d damage." % [head, result["damage"]], MessageLog.Kind.INFO)
			Sound.play("hit")
		Check.Degree.SUCCESS:
			message.emit("%s, a hit for %d damage." % [head, result["damage"]], MessageLog.Kind.INFO)
			Sound.play("hit")
		Check.Degree.CRIT_FAIL:
			message.emit("%s, a fumble." % head, MessageLog.Kind.INFO)
		_:
			message.emit("%s, a miss." % head, MessageLog.Kind.INFO)
	if result.get("down", false):
		if target.is_dying():
			message.emit(
				"%s goes down: dying %d." % [target.display_name, target.dying],
				MessageLog.Kind.SYSTEM,
			)
		else:
			message.emit("%s goes down." % target.display_name, MessageLog.Kind.SYSTEM)


## The log line for one recovery check of a dying hero, and the death when it comes.
func _say_recovery(check: Dictionary) -> void:
	var fighter: Combatant = check["fighter"]
	var head := "%s's recovery check: %d vs DC %d" % [
		fighter.display_name, check["total"], check["dc"],
	]
	var tail := ""
	match check["degree"]:
		Check.Degree.CRIT_SUCCESS:
			tail = "a critical success. Dying %d." % check["dying"]
		Check.Degree.SUCCESS:
			tail = "a success. Dying %d." % check["dying"]
		Check.Degree.CRIT_FAIL:
			tail = "a critical failure."
		_:
			tail = "a failure. Dying %d." % check["dying"]
	message.emit("%s, %s" % [head, tail], MessageLog.Kind.INFO)
	if check["dead"]:
		message.emit("%s dies." % fighter.display_name, MessageLog.Kind.SYSTEM)


## How the log names a strike that took the multiple attack penalty.
static func _map_text(penalty: int) -> String:
	match penalty:
		-5:
			return "second attack, -5"
		-10:
			return "third attack, -10"
	return str(penalty)


## Runs after anything that can end the fight: say the end once, then draw.
func _after_action() -> void:
	_check_end()
	if battle.encounter.is_over():
		_close_spells()
	_refresh()


## The battle pays the XP itself. Here the end is said in the log one time, and the
## paid XP goes into the party file.
func _check_end() -> void:
	if _announced:
		return
	var outcome := battle.outcome()
	if outcome == "":
		return
	_announced = true
	if outcome != "victory":
		message.emit("Defeat. Every hero is down.", MessageLog.Kind.SYSTEM)
		fight_over.emit()
		return
	message.emit("Victory. Every foe is down.", MessageLog.Kind.SYSTEM)
	var paid := battle.settle()
	if paid > 0:
		message.emit("The party gains %d experience points." % paid, MessageLog.Kind.SYSTEM)
		_save_party()
	fight_over.emit()


## True when the fight on the board was won, so the caller can pay what the fallen
## leave behind.
func won() -> bool:
	return battle != null and battle.outcome() == "victory"


## Keeps the XP the battle paid, so it survives a restart.
func _save_party() -> void:
	var members: Array[Character] = []
	for fighter in battle.encounter.order:
		if fighter.character != null:
			members.append(fighter.character)
	if not members.is_empty():
		SaveGame.save_party(members, party_path)


func _end_turn() -> void:
	for check in battle.end_turn(_dice):
		_say_recovery(check)
	_take_enemy_turns()
	_after_action()


## Enemy turns run straight away, so the player always comes back to a hero turn.
func _take_enemy_turns() -> void:
	var guard := 0
	while guard < 100 and not battle.encounter.is_over():
		var actor := battle.encounter.current()
		if actor == null or actor.team == Combatant.TEAM_PARTY:
			break
		var from := battle.cell_of(actor)
		var result := battle.enemy_turn(_dice)
		for cast: Dictionary in result.get("casts", []):
			_say_spell(cast)
		var strikes: Array = result.get("strikes", [])
		for hit: Dictionary in strikes:
			_say_strike(actor, hit)
		if strikes.is_empty() and battle.cell_of(actor) != from:
			message.emit("%s closes in." % actor.display_name, MessageLog.Kind.INFO)
		for check in result.get("recovery", []):
			_say_recovery(check)
		guard += 1


func _refresh() -> void:
	_board.queue_redraw()
	_roster.text = _roster_text()
	# The list fades in and out on the same curve as the glide of the cells.
	_spell_panel.visible = _list_shown()
	_spell_panel.modulate.a = _shift
	var outcome := battle.outcome()
	if outcome != "":
		_title.text = "The heroes win." if outcome == "victory" else "The party is down."
		_hint.text = "The fight is over."
		return
	var actor := battle.encounter.current()
	_title.text = "Round %d - %s" % [battle.encounter.round, actor.display_name]
	if _spell_open:
		var target_text := "no target in reach" if _spell_target == null else _spell_target.display_name
		_hint.text = ("%d actions left. Up or Down: spell. Tab: target. "
			+ "Enter: cast. Escape: close. Target: %s.%s") % [
			battle.encounter.actions_left(), target_text, _caught_text(actor),
		]
		return
	var penalty := battle.map_penalty(actor)
	var penalty_text := "" if penalty == 0 else " (next strike %d)" % penalty
	var fight_key := "F: strike or shoot" if actor.ranged else "F: strike"
	var heal_key := "H: heal used." if actor.heal_used else "H: heal."
	var cast_key := " K: spells." if actor.character != null and actor.character.is_caster() else ""
	_hint.text = ("%d actions left. Arrows, WASD or QEZC: stride. %s%s. "
		+ "%s T: stand.%s Enter or Space: end turn.") % [
			battle.encounter.actions_left(), fight_key, penalty_text, heal_key, cast_key,
		]


func _roster_text() -> String:
	var parts: Array[String] = []
	for fighter in battle.encounter.order:
		var mark := "%d/%d" % [fighter.hit_points, fighter.max_hit_points]
		if fighter.is_dead():
			mark = "dead"
		elif fighter.is_dying():
			mark = "dying %d" % fighter.dying
		elif fighter.is_down():
			mark = "down"
		var marks: Array[String] = []
		if fighter.prone:
			marks.append("prone")
		elif fighter.flat_footed:
			marks.append("flat-footed")
		if fighter.frightened > 0:
			marks.append("frightened %d" % fighter.frightened)
		var extra := "" if marks.is_empty() else " " + ", ".join(marks)
		parts.append("%s %s%s" % [fighter.display_name, mark, extra])
	return "   ".join(parts)


## Where the spell list stands on the board. The panel takes its real size only
## after a layout pass, so the least it can take stands in until then.
func _list_rect() -> Rect2:
	return Rect2(_spell_panel.position, _spell_panel.get_combined_minimum_size())


## How far the cells stand to the right of the board: the whole spell list and its
## gap. The board stays at least 800 pixels wide, so the list always leaves room.
func _gutter() -> float:
	return _list_rect().end.x + PANEL_MARGIN.x


## The part of the board the cells may use. While the spell list is open the cells
## keep to its right, so the fan or the burst stays in plain sight.
func _canvas() -> Rect2:
	var start := _gutter() * _shift
	return Rect2(Vector2(start, 0.0), Vector2(_board.size.x - start, _board.size.y))


## True when the open spell list covers the cell, so the player cannot read the
## lit cells of the shape. The checks use it once the glide has ended.
func list_hides(cell: Vector2i) -> bool:
	if not _spell_open:
		return false
	_fit()
	var top := _to_screen(cell) + Vector2(-_tile.x * 0.5, 0.0)
	return Rect2(top, _tile).intersects(_list_rect())


## Glides the cells beside the spell list and back, and fades the list with them.
## Each step covers a share of the way that is left, so the glide slows as it nears
## its place and carries on from wherever it is when the list opens or shuts again.
func _process(delta: float) -> void:
	var want := 1.0 if _spell_open else 0.0
	if is_equal_approx(_shift, want):
		return
	_shift = lerpf(_shift, want, 1.0 - exp(-delta / LIST_GLIDE))
	if absf(want - _shift) < 0.02:
		_shift = want
	_spell_panel.modulate.a = _shift
	# A list that has faded out leaves the screen and drops its rows.
	if not _spell_open and is_equal_approx(_shift, 0.0):
		_spell_list.text = ""
	_spell_panel.visible = _list_shown()
	_board.queue_redraw()


## True while the list is open, and while it fades out after a close.
func _list_shown() -> bool:
	return _spell_open or not is_equal_approx(_shift, 0.0)


## Stretches the cells so the board fills the room that is free: a small room gets
## bigger cells than a great hall, and the two read at about the same size on screen.
func _fit() -> void:
	var room := _canvas().size - PANEL_MARGIN
	var plane := _plane()
	_zoom = 1.0
	if plane.x > 0.0 and plane.y > 0.0 and room.x > 0.0 and room.y > 0.0:
		# Cells stop shrinking at a floor. While the spell list is open they shrink
		# as far as the free room needs, so the shape never slides under the list.
		var low := 0.1 if _spell_open else ZOOM_MIN
		_zoom = clampf(minf(room.x / plane.x, room.y / plane.y), low, ZOOM_MAX)
	_tile = Vector2(TILE_W, TILE_H) * _zoom


## What the board needs at a zoom of one, head room included.
func _plane() -> Vector2:
	var rows := battle.width + battle.height
	return Vector2(rows * TILE_W * 0.5, rows * TILE_H * 0.5 + HEAD_ROOM)


## What the board takes in the panel now, head room included.
func _span() -> Vector2:
	return _plane() * _zoom


## The top corner of a cell on the screen. The board is an isometric diamond grid,
## so one step east and one step south both move the eye.
func _to_screen(cell: Vector2i) -> Vector2:
	return _origin() + Vector2(
		(cell.x - cell.y) * _tile.x * 0.5,
		(cell.x + cell.y) * _tile.y * 0.5,
	)


## Keeps the board in the middle of its free room, with room above for the sprites.
func _origin() -> Vector2:
	var area := _canvas()
	var offset := area.position + (area.size - _span()) * 0.5
	return offset + Vector2((battle.height - 1) * _tile.x * 0.5, HEAD_ROOM * 0.5 * _zoom)


func _diamond(top: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		top,
		top + Vector2(_tile.x * 0.5, _tile.y * 0.5),
		top + Vector2(0.0, _tile.y),
		top + Vector2(-_tile.x * 0.5, _tile.y * 0.5),
	])


## The diamond's edge, closed so the line joins up at the far corner.
static func _outline(shape: PackedVector2Array) -> PackedVector2Array:
	var line := shape.duplicate()
	line.append(shape[0])
	return line


func _paint() -> void:
	_board.draw_rect(Rect2(Vector2.ZERO, _board.size), BACKDROP_COLOR)
	_fit()
	var cells: Array[Vector2i] = []
	for y in battle.height:
		for x in battle.width:
			cells.append(Vector2i(x, y))
	# Back to front, so a nearer tile covers a farther one.
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x + a.y < b.x + b.y if a.x + a.y != b.x + b.y else a.x < b.x)

	var actor := battle.encounter.current()
	for cell in cells:
		match battle.tile_at(cell):
			Battle.Tile.WALL:
				_draw_tile(cell, WALL_TILE, Color(0.66, 0.62, 0.58))
			Battle.Tile.DOOR:
				_draw_floor(cell)
				_draw_tile(cell, DOOR_TILE, Color.WHITE)
			Battle.Tile.ARCH:
				_draw_floor(cell)
				_draw_tile(cell, ARCH_TILE, Color.WHITE)
			_:
				_draw_floor(cell)

	# The shape of the picked area spell lies on the floor, under the fighters.
	_draw_area(actor)

	for cell in cells:
		# A fighter on its feet hides the body under it, never the other way round.
		var fighter := battle.standing_at(cell)
		if fighter == null:
			fighter = battle.fighter_at(cell)
		if fighter != null:
			_draw_fighter(fighter, cell, actor)

	# Every fighter the picked spell will catch gets a thick ring on its cell.
	for fighter in _area_targets(actor):
		var ring := _diamond(_to_screen(battle.cell_of(fighter)))
		_board.draw_polyline(_outline(ring), AREA_HIT, 3.0)

	_draw_shot_mark()
	if _spell_open and _spell_target != null:
		var shape := _diamond(_to_screen(battle.cell_of(_spell_target)))
		_board.draw_polyline(_outline(shape), SPELL_COLOR, 2.0)


## Lays the cells of the picked area spell on the floor, so the player sees the
## fan or the burst before the cast. A spell of one target paints nothing.
func _draw_area(actor: Combatant) -> void:
	for cell in _area_cells(actor):
		var shape := _diamond(_to_screen(cell))
		_board.draw_colored_polygon(shape, AREA_COLOR)
		_board.draw_polyline(_outline(shape), AREA_EDGE, 1.0)


## The picked spell when it is an area spell with an aim, else null.
func _area_spell(actor: Combatant) -> SpellData:
	if not _spell_open or actor == null or _spell_target == null:
		return null
	var spell := _current_spell()
	if spell == null or not spell.is_area():
		return null
	return spell


## The cells the picked fan or burst covers now. Empty for a spell of one target.
func _area_cells(actor: Combatant) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var spell := _area_spell(actor)
	if spell == null:
		return cells
	return battle.cells_in_area(actor, spell, _spell_target)


## The fighters the picked fan or burst will catch. Empty for a spell of one target.
func _area_targets(actor: Combatant) -> Array[Combatant]:
	var list: Array[Combatant] = []
	var spell := _area_spell(actor)
	if spell == null:
		return list
	return battle.spell_hits(actor, spell, _spell_target)


## What the picked fan or burst will catch, as the tail of the hint. Empty for a
## spell of one target, so the hint reads as before.
func _caught_text(actor: Combatant) -> String:
	var spell := _area_spell(actor)
	if spell == null:
		return ""
	var shape := "fan" if spell.area == "cone" else "burst"
	var names: Array[String] = []
	for fighter in _area_targets(actor):
		names.append(fighter.display_name)
	if names.is_empty():
		return " The %s catches no one." % shape
	return " The %s catches %d: %s." % [shape, names.size(), ", ".join(names)]


## One diamond of open floor, with a little tone so the cells read apart.
func _draw_floor(cell: Vector2i) -> void:
	var shape := _diamond(_to_screen(cell))
	var tone := 0.80 + 0.30 * float((cell.x * 7 + cell.y * 13) % 5) / 5.0
	_board.draw_colored_polygon(shape, TILE_COLOR * tone)
	_board.draw_polyline(_outline(shape), TILE_EDGE, 1.0)
	_board.draw_line(shape[3], shape[0], TILE_LIGHT, 1.0)
	_board.draw_line(shape[0], shape[1], TILE_LIGHT, 1.0)


## Lays a 32 x 32 dungeon tile flat on the board, in the diamond of its cell: the
## stone of the walls, a closed door or an open archway.
func _draw_tile(cell: Vector2i, texture: Texture2D, tint: Color) -> void:
	var along := Vector2(_tile.x * 0.5, _tile.y * 0.5) / TILE_ART
	var across := Vector2(-_tile.x * 0.5, _tile.y * 0.5) / TILE_ART
	_board.draw_set_transform_matrix(Transform2D(along, across, _to_screen(cell)))
	_board.draw_texture(texture, Vector2.ZERO, tint)
	_board.draw_set_transform_matrix(Transform2D.IDENTITY)


## A stopped shot: a dashed line from the hero to the stone or shut door that stopped
## it, and a red ring on that cell, so the rule reads on the board as well as in the
## log. An empty mark draws nothing.
func _draw_shot_mark() -> void:
	if _shot_mark.is_empty():
		return
	var from: Vector2i = _shot_mark["from"]
	var to: Vector2i = _shot_mark["to"]
	var block: Vector2i = _shot_mark["block"]
	_board.draw_dashed_line(_centre(from), _centre(to), Color(SHOT_COLOR, 0.8), 2.0, 7.0)
	var shape := _diamond(_to_screen(block))
	_board.draw_colored_polygon(shape, Color(SHOT_COLOR, 0.3))
	_board.draw_polyline(_outline(shape), SHOT_COLOR, 2.0)


## The middle of a cell on the screen.
func _centre(cell: Vector2i) -> Vector2:
	return _to_screen(cell) + Vector2(0.0, _tile.y * 0.5)


func _draw_fighter(fighter: Combatant, cell: Vector2i, actor: Combatant) -> void:
	var top := _to_screen(cell)
	var shape := _diamond(top)
	if fighter == actor:
		_board.draw_colored_polygon(shape, Color(0.9, 0.85, 0.6, 0.16))
		_board.draw_polyline(_outline(shape), TURN_COLOR, 2.0)

	var foot := top + Vector2(0.0, _tile.y * 0.5 + 4.0 * _zoom)
	_board.draw_circle(foot + Vector2(0.0, -2.0), 7.0, Color(0, 0, 0, 0.45))

	var icon: Texture2D = _icons.get(fighter)
	if icon == null:
		return
	var size := 32.0 * SPRITE_SCALE * _zoom
	var rect := Rect2(foot - Vector2(size * 0.5, size), Vector2(size, size))
	var tint := Color(0.5, 0.5, 0.5, 0.85) if fighter.is_down() else Color.WHITE
	_board.draw_texture_rect(icon, rect, false, tint)


## The board of a fight: the ground of the room the party crossed when it has a
## free cell for every fighter, else the hand-written shape of the encounter file.
func _fight_board(encounter: EncounterData, shape, need: int) -> Array:
	var rows: Array = []
	if shape != null:
		for row in shape:
			rows.append(String(row))
	if _floor_cells(rows) >= need:
		return rows
	var written: Array = []
	for row in encounter.battle_shape:
		written.append(String(row))
	return written


## The open cells of a board: everything that is not a wall.
func _floor_cells(rows: Array) -> int:
	var count := 0
	for row in rows:
		var line := String(row)
		for i in line.length():
			if line[i] != "#":
				count += 1
	return count


## The party from the save file, or two stand-in heroes before anyone made a party.
func _heroes() -> Array[Character]:
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status == SaveGame.Status.OK and not save.members.is_empty():
		return save.members
	var party := PartyBuilder.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	var weapon := PartyBuilder.weapons()[0]
	for i in 2:
		party.add(ancestry, null, job, "Hero %d" % (i + 1), weapon)
	return party.members
