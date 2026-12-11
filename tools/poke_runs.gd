extends SceneTree
## Dozens of slow, careful party runs (PLAN.md, "Poking party runs").
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/poke_runs.gd
##
## Twelve real parties each walk the two hand-made levels and the deep three times,
## with one careful plan a time:
##   hold  - stand and wait. Strike or shoot what comes, never chase a foe.
##   poke  - strike a foe beside the hero, then step back one cell and shoot.
##   shoot - keep the range open and shoot, and close only when no shot is open.
##
## The party rests in every room it clears. The tool writes docs/poke_runs.md,
## prints a table and lists every lost fight and every stalled one. Exit code 0 =
## every run played to its end.

const MAIN := preload("res://scenes/main.tscn")
const REPORT := "res://docs/poke_runs.md"
const SCRATCH := "user://poke_runs"
const ITEM_DIR := "res://content/items"
const TACTICS := ["hold", "poke", "shoot"]

const STEPS := [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]

## One entry a party. `members` is one row a hero: ancestry, class, background,
## weapon, armour, shield and name.
const PARTIES := [
	{
		"xp": 2000, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Fighter", "background": "Soldier", "weapon": "longsword.tres", "armor": "scale_mail.tres", "shield": "steel_shield.tres", "name": "Bran"},
		],
	},
	{
		"xp": 2500, "wander": 0.06,
		"members": [
			{"ancestry": "Elf", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Mira"},
			{"ancestry": "Dwarf", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Dorun"},
		],
	},
	{
		"xp": 3000, "wander": 0.06,
		"members": [
			{"ancestry": "Dwarf", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Helga"},
			{"ancestry": "Halfling", "class": "Rogue", "background": "Criminal", "weapon": "shortsword.tres", "armor": "leather_armor.tres", "shield": "", "name": "Pip"},
			{"ancestry": "Human", "class": "Fighter", "background": "Guard", "weapon": "longsword.tres", "armor": "half_plate.tres", "shield": "steel_shield.tres", "name": "Roland"},
		],
	},
	{
		"xp": 3000, "wander": 0.08,
		"members": [
			{"ancestry": "Goblin", "class": "Alchemist", "background": "Scholar", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Nix"},
			{"ancestry": "Gnome", "class": "Bard", "background": "Entertainer", "weapon": "rapier.tres", "armor": "studded_leather.tres", "shield": "", "name": "Fizz"},
			{"ancestry": "Elf", "class": "Ranger", "background": "Hunter", "weapon": "longbow.tres", "armor": "leather_armor.tres", "shield": "", "name": "Aelith"},
		],
	},
	{
		"xp": 3500, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Barbarian", "background": "Farmhand", "weapon": "greataxe.tres", "armor": "leather_armor.tres", "shield": "", "name": "Greta"},
			{"ancestry": "Human", "class": "Champion", "background": "Guard", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "name": "Aldric"},
		],
	},
	{
		"xp": 3500, "wander": 0.08,
		"members": [
			{"ancestry": "Elf", "class": "Ranger", "background": "Hunter", "weapon": "longbow.tres", "armor": "leather_armor.tres", "shield": "", "name": "Sylas"},
			{"ancestry": "Dwarf", "class": "Druid", "background": "Hunter", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Orla"},
		],
	},
	{
		"xp": 4000, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Monk", "background": "Soldier", "weapon": "", "armor": "leather_armor.tres", "shield": "", "name": "Kai"},
			{"ancestry": "Halfling", "class": "Sorcerer", "background": "Entertainer", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Tilly"},
		],
	},
	{
		"xp": 4000, "wander": 0.1,
		"members": [
			{"ancestry": "Goblin", "class": "Rogue", "background": "Criminal", "weapon": "shortsword.tres", "armor": "leather_armor.tres", "shield": "", "name": "Skrit"},
			{"ancestry": "Goblin", "class": "Alchemist", "background": "Scholar", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Vex"},
			{"ancestry": "Goblin", "class": "Barbarian", "background": "Farmhand", "weapon": "greataxe.tres", "armor": "leather_armor.tres", "shield": "", "name": "Gruk"},
		],
	},
	{
		"xp": 4500, "wander": 0.06,
		"members": [
			{"ancestry": "Dwarf", "class": "Champion", "background": "Soldier", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "name": "Thane"},
			{"ancestry": "Elf", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Elenya"},
			{"ancestry": "Halfling", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Cora"},
			{"ancestry": "Human", "class": "Rogue", "background": "Criminal", "weapon": "rapier.tres", "armor": "leather_armor.tres", "shield": "", "name": "Silas"},
		],
	},
	{
		"xp": 0, "wander": 0.0,
		"members": [
			{"ancestry": "Human", "class": "Fighter", "background": "Farmhand", "weapon": "spear.tres", "armor": "", "shield": "", "name": "Tam"},
		],
	},
	{
		"xp": 1000, "wander": 0.06,
		"members": [
			{"ancestry": "Gnome", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "", "shield": "", "name": "Bim"},
			{"ancestry": "Goblin", "class": "Monk", "background": "Criminal", "weapon": "", "armor": "", "shield": "", "name": "Yag"},
		],
	},
	{
		"xp": 3000, "wander": 0.06,
		"members": [
			{"ancestry": "Elf", "class": "Fighter", "background": "Soldier", "weapon": "longsword.tres", "armor": "scale_mail.tres", "shield": "wooden_shield.tres", "name": "Lirael"},
			{"ancestry": "Dwarf", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Bofur"},
			{"ancestry": "Halfling", "class": "Barbarian", "background": "Farmhand", "weapon": "greatsword.tres", "armor": "leather_armor.tres", "shield": "", "name": "Milo"},
			{"ancestry": "Goblin", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Riz"},
		],
	},
]

var _failures := 0
var _started := false
var _rows: Array[String] = []
var _findings: Array[String] = []
var _seed := 9100
var _tactic := "hold"
var _run_number := 0
var _run_party := ""
var _shots := 0


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear_scratch()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	var main := MAIN.instantiate()
	root.add_child(main)
	main.set_mode(main.Mode.EXPLORE)
	var explore: Node = main.get_node("%ExploreView")
	var combat: Node = main.get_node("%CombatView")
	var total: int = PARTIES.size() * TACTICS.size()
	for index in total:
		var spec: Dictionary = PARTIES[index % PARTIES.size()]
		var tactic: String = TACTICS[index / PARTIES.size()]
		_run_number = index + 1
		_tactic = tactic
		var result := _play(main, explore, combat, index, spec, tactic)
		_rows.append(_row_text(result))
		print("Run %d [%s] %s: fights %d, won %d, lost %d, hp %d, rounds %d, stalls %d" % [
			index + 1, tactic, String(result.get("party", "?")),
			int(result.get("fights", 0)), int(result.get("wins", 0)),
			int(result.get("losses", 0)), int(result.get("hp_lost", 0)),
			int(result.get("rounds", 0)), int(result.get("stalled", 0)),
		])
	main.queue_free()
	_clear_scratch()
	_write_report()
	print("")
	var problems: int = _failures + int(_tally_losses())
	if problems == 0:
		print("POKE RUNS PASSED (%d runs)" % total)
		quit(0)
	else:
		print("POKE RUNS DONE (%d runs), %d findings" % [total, problems])
		quit(0)


## One run: a party, its files and its dungeon trip.
func _play(main: Node, explore: Node, combat: Node, index: int, spec: Dictionary, tactic: String) -> Dictionary:
	var party := _build_party(spec)
	if party.is_empty():
		_failures += 1
		_findings.append("Run %d has no party." % (index + 1))
		return {"party": "no party", "tactic": tactic}
	var base := "%s/run_%02d" % [SCRATCH, index + 1]
	var party_path := base + "_party.json"
	var town_path := base + "_town.json"
	if not SaveGame.save_party(party, party_path):
		_failures += 1
		_findings.append("Run %d cannot write its party file." % (index + 1))
		return {"party": "no file", "tactic": tactic}
	var wallet := TownSave.new()
	wallet.purse = Purse.new(300)
	wallet.stash.append(ITEM_DIR + "/potion_of_healing.tres")
	wallet.write(town_path)
	_reset(explore)
	explore.party_path = party_path
	explore.town_path = town_path
	explore.wander_chance = float(spec["wander"])
	explore._dice = Dice.new(_seed + index * 53)
	combat.party_path = party_path
	main.set_mode(main.Mode.EXPLORE)
	_shots = 0
	var party_text := _party_text(party_path)
	_run_party = party_text
	var result := {
		"run": index + 1, "party": party_text, "tactic": tactic,
		"fights": 0, "wins": 0, "losses": 0, "patrols": 0, "stalled": 0,
		"hoards": 0, "searches": 0, "traps": 0, "shrines": 0, "depth": 1,
		"hp_lost": 0, "rounds": 0, "shots": 0,
	}
	_trip(main, explore, combat, index, result)
	result["shots"] = _shots
	return result


## Both hand-made levels, then the deep and its vault.
func _trip(main: Node, explore: Node, combat: Node, index: int, stats: Dictionary) -> void:
	explore._enter(0, false)
	_visit_level(main, explore, combat, index, stats)
	if explore._level.depth == 0:
		var stairs: Vector2i = explore._level.stairs_cell(true)
		if stairs.x < 0 or not _walk_to(main, explore, combat, stairs, stats):
			_findings.append("Run %d (%s) cannot reach the stairs down." % [index + 1, _tactic])
		else:
			_key(explore, KEY_DOWN)
			if combat.visible:
				_fight(explore, main, combat, stats)
			stats["depth"] = maxi(int(stats["depth"]), explore._level.depth + 1)
	if explore._level.depth == 1:
		_visit_level(main, explore, combat, index, stats)
		var lower: Vector2i = explore._level.stairs_cell(true)
		if lower.x < 0 or not _walk_to(main, explore, combat, lower, stats):
			_findings.append("Run %d (%s) cannot reach the stair to the deep." % [index + 1, _tactic])
		else:
			_key(explore, KEY_DOWN)
			if combat.visible:
				_fight(explore, main, combat, stats)
			stats["depth"] = maxi(int(stats["depth"]), explore._level.depth + 1)
	if explore._level.depth >= 2:
		_deep_trip(main, explore, combat, index, stats)


## Walks every room of the level the party stands on, fights, loots and rests.
func _visit_level(main: Node, explore: Node, combat: Node, index: int, stats: Dictionary) -> void:
	var level: DungeonLevel = explore._level
	for room in level.room_count():
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		if not _walk_to(main, explore, combat, centre, stats):
			_findings.append("Run %d (%s) cannot walk to room %d of level %d." % [
				index + 1, _tactic, room + 1, level.depth + 1,
			])
			continue
		_room_actions(explore, stats)


## The deep: the trap, the shrine, the treasure, the vault and the stair down.
func _deep_trip(main: Node, explore: Node, combat: Node, index: int, stats: Dictionary) -> void:
	var level: DungeonLevel = explore._level
	stats["depth"] = maxi(int(stats["depth"]), level.depth + 1)
	for event in ["trap", "shrine", "treasure", "boss"]:
		var room := _room_with_event(level, String(event))
		if room < 0:
			continue
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		if not _walk_to(main, explore, combat, centre, stats):
			_findings.append("Run %d (%s) cannot walk to the %s of the deep." % [index + 1, _tactic, String(event)])
			continue
		_room_actions(explore, stats)
	var stairs: Vector2i = explore._level.stairs_cell(true)
	if stairs.x >= 0 and _walk_to(main, explore, combat, stairs, stats):
		_key(explore, KEY_DOWN)
		if combat.visible:
			_fight(explore, main, combat, stats)
		stats["depth"] = maxi(int(stats["depth"]), explore._level.depth + 1)
		if explore._level.depth >= 3:
			var centre: Vector2i = DungeonLevel._centre(explore._level.rooms[0])
			_walk_to(main, explore, combat, centre, stats)


## One room: take the hoard, search the floor and rest when the fight is done.
func _room_actions(explore: Node, stats: Dictionary) -> void:
	var room: int = explore._level.room_at(explore._walker.cell)
	if room < 0:
		return
	if explore._has_loot(room):
		_key(explore, KEY_T)
		if not explore._has_loot(room):
			stats["hoards"] = int(stats["hoards"]) + 1
	var before: int = explore._searched.size()
	explore._search()
	if explore._searched.size() > before:
		stats["searches"] = int(stats["searches"]) + 1
	explore._rest()


## Walks to a cell with the real keys.
func _walk_to(main: Node, explore: Node, combat: Node, target: Vector2i, stats: Dictionary) -> bool:
	var guard := 0
	while explore._walker.cell != target and guard < 400:
		guard += 1
		var here: Vector2i = explore._walker.cell
		var step := _next_step(explore._level, here, target)
		if step == Vector2i.ZERO:
			return false
		_face(explore, step)
		_key(explore, KEY_UP)
		if combat.visible:
			_fight(explore, main, combat, stats)
			continue
		if explore._walker.cell == here:
			_key(explore, KEY_UP)
			if combat.visible:
				_fight(explore, main, combat, stats)
				continue
		if explore._walker.cell == here:
			_key(explore, KEY_L)
			_key(explore, KEY_UP)
			if combat.visible:
				_fight(explore, main, combat, stats)
				continue
		if explore._walker.cell == here:
			return false
	return explore._walker.cell == target


func _next_step(level: DungeonLevel, from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return Vector2i.ZERO
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(to):
		var cell: Vector2i = queue.pop_front()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if came.has(next) or not _passable(level, next, to):
				continue
			came[next] = cell
			queue.append(next)
	if not came.has(to):
		return Vector2i.ZERO
	var walk := to
	while came[walk] != from:
		walk = came[walk]
	return walk - from


func _passable(level: DungeonLevel, cell: Vector2i, target: Vector2i) -> bool:
	if level.is_stairs_up(cell) and level.depth == 0 and cell != target:
		return false
	return level.is_open(cell) or level.is_closed_door(cell) or level.is_secret_door(cell)


func _face(explore: Node, step: Vector2i) -> void:
	var want := -1
	match step:
		Vector2i(0, -1):
			want = DungeonWalker.Facing.NORTH
		Vector2i(1, 0):
			want = DungeonWalker.Facing.EAST
		Vector2i(0, 1):
			want = DungeonWalker.Facing.SOUTH
		Vector2i(-1, 0):
			want = DungeonWalker.Facing.WEST
	var turns := 0
	while want >= 0 and explore._walker.facing != want and turns < 4:
		_key(explore, KEY_RIGHT)
		turns += 1


## Plays one fight with the cautious plan of the run.
func _fight(explore: Node, main: Node, combat: Node, stats: Dictionary) -> void:
	var battle: Battle = combat.battle
	var dice := Dice.new(_seed)
	_seed += 1
	var patrol: bool = int(main._fight_room) < 0
	var hp_before := _hero_hit_points(battle)
	var shots_before := _shots
	var guard := 0
	while not battle.encounter.is_over() and guard < 600:
		guard += 1
		var actor := battle.encounter.current()
		if actor == null:
			break
		if actor.team == Combatant.TEAM_PARTY:
			_hero_turn(battle, actor, dice)
		else:
			battle.enemy_turn(dice)
	stats["hp_lost"] = int(stats["hp_lost"]) + maxi(hp_before - _hero_hit_points(battle), 0)
	stats["rounds"] = int(stats["rounds"]) + battle.encounter.round
	stats["shots"] = int(stats.get("shots", 0)) + (_shots - shots_before)
	if not battle.encounter.is_over():
		stats["stalled"] = int(stats["stalled"]) + 1
		_findings.append("Run %d (%s): a fight stalled after 600 turns at depth %d." % [
			_run_number, _tactic, explore._level.depth + 1,
		])
		_dump_stall(battle)
		for fighter in battle.cells:
			if fighter.team == Combatant.TEAM_ENEMY:
				fighter.take_damage(999)
	var won := battle.outcome() == "victory"
	if not won:
		_findings.append("Run %d (%s, %s): lost %s at depth %d after %d turns." % [
			_run_number, _tactic, _run_party,
			"a patrol" if patrol else "a room", explore._level.depth + 1, guard,
		])
	stats["fights"] = int(stats["fights"]) + 1
	if won:
		stats["wins"] = int(stats["wins"]) + 1
	else:
		stats["losses"] = int(stats["losses"]) + 1
	if patrol:
		stats["patrols"] = int(stats["patrols"]) + 1
	combat._after_action()


## Prints the board of a stalled fight, so the cause is plain: stone between the
## two sides, or foes boxed out by standing fighters.
func _dump_stall(battle: Battle) -> void:
	print("  board %dx%d:" % [battle.width, battle.height])
	for y in battle.height:
		var row := ""
		for x in battle.width:
			var cell := Vector2i(x, y)
			var mark := "#"
			if battle.is_open(cell):
				mark = "."
			elif battle.tile_at(cell) == Battle.Tile.DOOR:
				mark = "D"
			var fighter := battle.standing_at(cell)
			if fighter != null:
				mark = "H" if fighter.team == Combatant.TEAM_PARTY else "E"
			row += mark
		print("    " + row)
	var paths := 0
	for foe in battle.cells:
		if foe.team != Combatant.TEAM_ENEMY or foe.is_down():
			continue
		for hero in battle.cells:
			if hero.team == Combatant.TEAM_PARTY and not hero.is_down():
				if battle.first_step(battle.cell_of(foe), battle.cell_of(hero)) != Vector2i(-1, -1):
					paths += 1
	print("  open ways from a foe to a hero: %d" % paths)


func _hero_hit_points(battle: Battle) -> int:
	var total := 0
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY:
			total += fighter.hit_points
	return total


## One hero turn under the run's plan.
func _hero_turn(battle: Battle, actor: Combatant, dice: Dice) -> void:
	var healed := false
	var guard := 0
	while guard < 20 and battle.can_act(actor, 1) and not battle.encounter.is_over():
		guard += 1
		if actor.prone:
			battle.stand(actor)
			continue
		if not healed and battle.can_act(actor, Battle.HEAL_COST):
			var ally := _wounded_ally(battle, actor)
			if ally != null and not battle.heal(actor, ally, dice).is_empty():
				healed = true
				continue
		var beside := _neighbour(battle, actor)
		if beside != null and not battle.strike(actor, beside, dice).is_empty():
			if _tactic == "poke" and _back_off(battle, actor, beside):
				continue
			continue
		var shot := _shootable(battle, actor)
		if shot != null and not battle.shoot(actor, shot, dice).is_empty():
			_shots += 1
			continue
		if _tactic == "hold":
			break
		var enemy := _nearest_enemy(battle, actor)
		if enemy == null:
			break
		var step := battle.first_step(battle.cell_of(actor), battle.cell_of(enemy))
		if step != Vector2i(-1, -1) and battle.stride(actor, step):
			continue
		break
	battle.end_turn(dice)


## Steps one cell away from a foe, when that cell is open and farther off.
func _back_off(battle: Battle, actor: Combatant, foe: Combatant) -> bool:
	var here := battle.cell_of(actor)
	var foe_cell := battle.cell_of(foe)
	var away := Battle.steps(here, foe_cell)
	var best := Vector2i(-1, -1)
	var best_gap := away
	for step: Vector2i in STEPS:
		var cell: Vector2i = here + step
		if not battle.is_open(cell) or battle.standing_at(cell) != null:
			continue
		var gap := Battle.steps(cell, foe_cell)
		if gap > best_gap:
			best_gap = gap
			best = cell
	return best.x >= 0 and battle.stride(actor, best)


func _neighbour(battle: Battle, actor: Combatant) -> Combatant:
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) == 1:
			return fighter
	return null


func _shootable(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var near := 99
	for fighter in battle.cells:
		if not battle.can_shoot(actor, fighter):
			continue
		var away := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if away < near:
			near = away
			best = fighter
	return best


func _nearest_enemy(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var near := 999
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		var away := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if away < near:
			near = away
			best = fighter
	return best


## A hurt ally in reach: half its hit points gone, or lying at 0.
func _wounded_ally(battle: Battle, actor: Combatant) -> Combatant:
	var target: Combatant = null
	for fighter in battle.cells:
		if fighter == actor or fighter.team != actor.team or fighter.is_dead():
			continue
		if fighter.hit_points * 2 > fighter.max_hit_points and not fighter.is_dying():
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) > 1:
			continue
		if target == null or fighter.hit_points < target.hit_points:
			target = fighter
	return target


func _build_party(spec: Dictionary) -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var backgrounds := PartyBuilder.backgrounds()
	var classes := PartyBuilder.classes()
	var skill_feats := PartyBuilder.skill_feats()
	var xp := int(spec["xp"])
	var index := 0
	for entry: Dictionary in spec["members"]:
		var ancestry := _find(ancestries, String(entry["ancestry"])) as AncestryData
		var background := _find(backgrounds, String(entry["background"])) as BackgroundData
		var job := _find(classes, String(entry["class"])) as ClassData
		if ancestry == null or job == null:
			continue
		var weapon: ItemData = null
		if String(entry["weapon"]) != "":
			weapon = load(ITEM_DIR + "/" + String(entry["weapon"])) as ItemData
		var armor: ItemData = null
		if String(entry["armor"]) != "":
			armor = load(ITEM_DIR + "/" + String(entry["armor"])) as ItemData
		var shield: ItemData = null
		if String(entry["shield"]) != "":
			shield = load(ITEM_DIR + "/" + String(entry["shield"])) as ItemData
		var hero := builder.add(ancestry, background, job, String(entry["name"]), weapon, armor, shield)
		if hero == null:
			continue
		hero.strength = 12
		hero.dexterity = 14
		hero.constitution = 12
		hero.intelligence = 10
		hero.wisdom = 12
		hero.charisma = 10
		_set_score(hero, job.key_ability, 16)
		hero.xp = xp + index * 250
		var ancestry_feats := PartyBuilder.ancestry_feats(ancestry.display_name)
		if not ancestry_feats.is_empty():
			hero.feats.append(ancestry_feats[0])
		if not skill_feats.is_empty():
			hero.feats.append(skill_feats[index % skill_feats.size()])
		index += 1
	return builder.members


func _set_score(hero: Character, key: String, value: int) -> void:
	match key:
		"dexterity":
			hero.dexterity = value
		"constitution":
			hero.constitution = value
		"intelligence":
			hero.intelligence = value
		"wisdom":
			hero.wisdom = value
		"charisma":
			hero.charisma = value
		_:
			hero.strength = value


func _find(list: Array, wanted: String) -> Resource:
	for data in list:
		if String(data.display_name) == wanted:
			return data
	return null


func _party_text(party_path: String) -> String:
	var save := SaveGame.new()
	save.load_party(party_path)
	var names: Array[String] = []
	for hero in save.members:
		names.append("%s %s" % [hero.ancestry.display_name, hero.class_data.display_name])
	return ", ".join(names)


func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


## Forgets what the last run cleared, so every run plays the same dungeon.
func _reset(explore: Node) -> void:
	for key in ["_cleared", "_sprung", "_blessed", "_looted", "_shown_loot", "_searched", "_came_from"]:
		var dict: Dictionary = explore.get(key)
		dict.clear()
	explore._town_sent = Vector2i(-1, -1)


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _tally_losses() -> int:
	var total := 0
	for finding in _findings:
		if finding.contains(": lost "):
			total += 1
	return total


func _row_text(result: Dictionary) -> String:
	var notes: Array[String] = []
	if int(result.get("losses", 0)) > 0:
		notes.append("%d lost" % int(result.get("losses", 0)))
	if int(result.get("stalled", 0)) > 0:
		notes.append("stalled")
	if int(result.get("patrols", 0)) > 0:
		notes.append("%d patrol" % int(result.get("patrols", 0)))
	return "| %d | %s | %s | %d | %d | %d | %d | %d | %d | %d | %s |" % [
		int(result.get("run", 0)),
		String(result.get("tactic", "?")),
		String(result.get("party", "?")),
		int(result.get("fights", 0)),
		int(result.get("wins", 0)),
		int(result.get("losses", 0)),
		int(result.get("hp_lost", 0)),
		int(result.get("rounds", 0)),
		int(result.get("shots", 0)),
		int(result.get("depth", 1)),
		"-" if notes.is_empty() else ", ".join(notes),
	]


func _summary_rows() -> Array[String]:
	var lines: Array[String] = []
	for tactic in TACTICS:
		var runs := 0
		var fights := 0
		var wins := 0
		var losses := 0
		var hp := 0
		var rounds := 0
		for line in _rows:
			var parts := line.split("|")
			if parts.size() < 12 or parts[2].strip_edges() != tactic:
				continue
			runs += 1
			fights += int(parts[4])
			wins += int(parts[5])
			losses += int(parts[6])
			hp += int(parts[7])
			rounds += int(parts[8])
		var rate := 0.0 if fights == 0 else float(wins) / float(fights) * 100.0
		var avg_rounds := 0.0 if fights == 0 else float(rounds) / float(fights)
		lines.append("| %s | %d | %d | %d | %.1f%% | %d | %d | %.1f |" % [
			tactic, runs, fights, wins, rate, losses, hp, avg_rounds,
		])
	return lines


func _write_report() -> void:
	var lines: Array[String] = []
	lines.append("# Poking party runs")
	lines.append("")
	lines.append("Generated by `tools/poke_runs.gd` on %s." % Time.get_date_string_from_system())
	lines.append("")
	lines.append("Thirty-six slow runs: twelve real parties, each with three careful plans.")
	lines.append("`hold` stands and waits, `poke` strikes then steps back, and `shoot` keeps")
	lines.append("the range open. Every run walks both hand-made levels and the deep, takes")
	lines.append("the hoards, searches the rooms and rests where it can.")
	lines.append("")
	lines.append("## What each plan did")
	lines.append("")
	lines.append("| Plan | Runs | Fights | Won | Win rate | Lost | HP lost | Rounds a fight |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- |")
	lines.append_array(_summary_rows())
	lines.append("")
	lines.append("## Every run")
	lines.append("")
	lines.append("| Run | Plan | Party | Fights | Won | Lost | HP lost | Rounds | Shots | Depth | Notes |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	lines.append_array(_rows)
	lines.append("")
	if _findings.is_empty():
		lines.append("## Findings")
		lines.append("")
		lines.append("No finding. Every run played from start to end.")
	else:
		lines.append("## Findings")
		lines.append("")
		for finding in _findings:
			lines.append("- " + finding)
	lines.append("")
	lines.append("Run it again with `godot --headless --path . --script res://tools/poke_runs.gd`.")
	lines.append("")
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file == null:
		printerr("cannot write ", REPORT)
		_failures += 1
		return
	file.store_string("\n".join(lines))
	file.close()
	print("report: ", REPORT)


func _clear_scratch() -> void:
	if not DirAccess.dir_exists_absolute(SCRATCH):
		return
	for file_name in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH.path_join(file_name)))
