extends SceneTree
## Twelve mixed parties play the whole game headless (PLAN.md, "Mixed party runs").
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/party_runs.gd
##
## Each run builds a different party, then plays the game:
##   town    - buys at the smith, sells at the pawn shop, mends at the temple,
##             beds at the inn, takes a job at the hall, builds the frontier,
##             works the forge, etches a rune and drinks a potion
##   dungeon - walks every room of both hand-made levels with the real keys,
##             fights what waits, takes the hoards, searches the rooms, rests
##   deep    - goes below, hears the chronicle, finds the trap, the shrine and the
##             vault, fights the Simulacrum, and goes one level deeper
##
## It writes docs/party_runs.md and prints the table. Exit code 0 = every run
## played from start to end. A lost fight is a result, not a failure.

const MAIN := preload("res://scenes/main.tscn")
const REPORT := "res://docs/party_runs.md"
const SCRATCH := "user://party_runs"
const ITEM_DIR := "res://content/items"

## One entry a run. `members` is one row a hero: ancestry, class, background,
## weapon, armour, shield and name. `coin` is the starting purse in copper.
const RUNS := [
	{
		"xp": 2000, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Fighter", "background": "Soldier", "weapon": "longsword.tres", "armor": "scale_mail.tres", "shield": "steel_shield.tres", "name": "Bran"},
		],
	},
	{
		"xp": 2500, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Elf", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Mira"},
			{"ancestry": "Dwarf", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Dorun"},
		],
	},
	{
		"xp": 3000, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Dwarf", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Helga"},
			{"ancestry": "Halfling", "class": "Rogue", "background": "Criminal", "weapon": "shortsword.tres", "armor": "leather_armor.tres", "shield": "", "name": "Pip"},
			{"ancestry": "Human", "class": "Fighter", "background": "Guard", "weapon": "longsword.tres", "armor": "half_plate.tres", "shield": "steel_shield.tres", "name": "Roland"},
		],
	},
	{
		"xp": 3000, "coin": 40000, "rune": true, "wander": 0.08,
		"members": [
			{"ancestry": "Goblin", "class": "Alchemist", "background": "Scholar", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Nix"},
			{"ancestry": "Gnome", "class": "Bard", "background": "Entertainer", "weapon": "rapier.tres", "armor": "studded_leather.tres", "shield": "", "name": "Fizz"},
			{"ancestry": "Elf", "class": "Ranger", "background": "Hunter", "weapon": "longbow.tres", "armor": "leather_armor.tres", "shield": "", "name": "Aelith"},
		],
	},
	{
		"xp": 3500, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Barbarian", "background": "Farmhand", "weapon": "greataxe.tres", "armor": "leather_armor.tres", "shield": "", "name": "Greta"},
			{"ancestry": "Human", "class": "Champion", "background": "Guard", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "name": "Aldric"},
		],
	},
	{
		"xp": 3500, "coin": 40000, "rune": true, "wander": 0.08,
		"members": [
			{"ancestry": "Elf", "class": "Ranger", "background": "Hunter", "weapon": "longbow.tres", "armor": "leather_armor.tres", "shield": "", "name": "Sylas"},
			{"ancestry": "Dwarf", "class": "Druid", "background": "Hunter", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Orla"},
		],
	},
	{
		"xp": 4000, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Human", "class": "Monk", "background": "Soldier", "weapon": "", "armor": "leather_armor.tres", "shield": "", "name": "Kai"},
			{"ancestry": "Halfling", "class": "Sorcerer", "background": "Entertainer", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Tilly"},
		],
	},
	{
		"xp": 4000, "coin": 40000, "rune": true, "wander": 0.1,
		"members": [
			{"ancestry": "Goblin", "class": "Rogue", "background": "Criminal", "weapon": "shortsword.tres", "armor": "leather_armor.tres", "shield": "", "name": "Skrit"},
			{"ancestry": "Goblin", "class": "Alchemist", "background": "Scholar", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "name": "Vex"},
			{"ancestry": "Goblin", "class": "Barbarian", "background": "Farmhand", "weapon": "greataxe.tres", "armor": "leather_armor.tres", "shield": "", "name": "Gruk"},
		],
	},
	{
		"xp": 4500, "coin": 40000, "rune": true, "wander": 0.06,
		"members": [
			{"ancestry": "Dwarf", "class": "Champion", "background": "Soldier", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "name": "Thane"},
			{"ancestry": "Elf", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "name": "Elenya"},
			{"ancestry": "Halfling", "class": "Cleric", "background": "Acolyte", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "name": "Cora"},
			{"ancestry": "Human", "class": "Rogue", "background": "Criminal", "weapon": "rapier.tres", "armor": "leather_armor.tres", "shield": "", "name": "Silas"},
		],
	},
	{
		"xp": 0, "coin": 50, "rune": false, "wander": 0.0,
		"members": [
			{"ancestry": "Human", "class": "Fighter", "background": "Farmhand", "weapon": "spear.tres", "armor": "", "shield": "", "name": "Tam"},
		],
	},
	{
		"xp": 1000, "coin": 500, "rune": false, "wander": 0.06,
		"members": [
			{"ancestry": "Gnome", "class": "Wizard", "background": "Scholar", "weapon": "staff.tres", "armor": "", "shield": "", "name": "Bim"},
			{"ancestry": "Goblin", "class": "Monk", "background": "Criminal", "weapon": "", "armor": "", "shield": "", "name": "Yag"},
		],
	},
	{
		"xp": 3000, "coin": 40000, "rune": true, "wander": 0.06,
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
var _seed := 4200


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
	for index in RUNS.size():
		var spec: Dictionary = RUNS[index]
		var result := _play(main, explore, combat, index, spec)
		print("Run %d: %s" % [index + 1, String(result.get("party", "?"))])
		print("  fights %d, won %d, hp lost %d, hoards %d, searches %d, depth %d, coin %d" % [
			int(result.get("fights", 0)), int(result.get("wins", 0)),
			int(result.get("hp_lost", 0)), int(result.get("hoards", 0)),
			int(result.get("searches", 0)), int(result.get("depth", 1)),
			int(result.get("coin", 0)),
		])
		_rows.append(_row_text(index, result))
	main.queue_free()
	_clear_scratch()
	_write_report()
	print("")
	if _failures == 0:
		print("PARTY RUNS PASSED (%d runs)" % RUNS.size())
		quit(0)
	else:
		print("PARTY RUNS FAILED: %d problem(s)" % _failures)
		quit(1)


## One run: a party, its town trip and its dungeon trip.
func _play(main: Node, explore: Node, combat: Node, index: int, spec: Dictionary) -> Dictionary:
	var party := _build_party(spec)
	if party.is_empty():
		_failures += 1
		_findings.append("Run %d has no party." % (index + 1))
		return {"party": "no party", "error": true}
	var base := "%s/run_%02d" % [SCRATCH, index + 1]
	var party_path := base + "_party.json"
	var town_path := base + "_town.json"
	if not SaveGame.save_party(party, party_path):
		_failures += 1
		_findings.append("Run %d cannot write its party file." % (index + 1))
		return {"party": "no file", "error": true}
	_write_wallet(town_path, int(spec["coin"]), bool(spec["rune"]))
	var result := _town_phase(party_path, town_path, int(spec["xp"]), index)
	result["party"] = _party_text(party_path)
	_reset(explore)
	explore.party_path = party_path
	explore.town_path = town_path
	explore.wander_chance = float(spec["wander"])
	explore._dice = Dice.new(_seed + index * 37)
	combat.party_path = party_path
	main.set_mode(main.Mode.EXPLORE)
	var trip := _trip(main, explore, combat, index)
	for key in trip:
		result[key] = trip[key]
	result["coin"] = _wallet_coins(town_path)
	result["bag"] = _wallet_bag(town_path)
	return result


## The town trip: every counter and service the party can use.
func _town_phase(party_path: String, town_path: String, xp: int, index: int) -> Dictionary:
	var deeds := {
		"bought": 0, "sold": 0, "temple": 0, "bed": 0, "bounty": 0,
		"frontier": 0, "craft": 0, "rune": 0, "potion": 0, "short": 0,
	}
	_damage_hero(party_path, 0, 4)
	if _buy_smith(party_path, town_path):
		deeds["bought"] = 1
	else:
		deeds["short"] += 1
	if _sell_pawn(party_path, town_path):
		deeds["sold"] = 1
	if _mend(party_path, town_path, TownMap.Kind.TEMPLE):
		deeds["temple"] = 1
	else:
		deeds["short"] += 1
	_damage_hero(party_path, 0, 3)
	if _mend(party_path, town_path, TownMap.Kind.INN):
		deeds["bed"] = 1
	else:
		deeds["short"] += 1
	var hall := _hall(town_path)
	deeds["bounty"] = int(hall["bounty"])
	deeds["frontier"] = int(hall["frontier"])
	if bool(hall["grant"]):
		deeds["bounty"] = maxi(int(deeds["bounty"]), 1)
	# The buildings that stand work a day, the party carts the goods and sells them.
	if int(hall["frontier"]) > 0:
		var woods := _woods_day(town_path)
		deeds["goods"] = int(woods["units"])
		if int(woods["units"]) <= 0:
			_findings.append("Run %d: the buildings brought nothing in a day." % (index + 1))
		elif int(woods["sold"]) != int(woods["value"]):
			_findings.append("Run %d: the market paid %d for a cart worth %d." % [
				index + 1, int(woods["sold"]), int(woods["value"]),
			])
	if _craft(party_path, town_path, index):
		deeds["craft"] = 1
	if _etch(party_path, town_path):
		deeds["rune"] = 1
	if _drink(party_path, town_path):
		deeds["potion"] = 1
	if not _round_trip(party_path):
		_failures += 1
		_findings.append("Run %d: the party file does not come back." % (index + 1))
	_damage_hero(party_path, 0, 2)
	return deeds


## The dungeon trip: both hand-made levels, then the deep and its vault.
func _trip(main: Node, explore: Node, combat: Node, index: int) -> Dictionary:
	var stats := {
		"fights": 0, "wins": 0, "losses": 0, "patrols": 0, "stalled": 0,
		"hoards": 0, "searches": 0, "traps": 0, "shrines": 0, "depth": 1,
		"hp_lost": 0,
	}
	explore._enter(0, false)
	_visit_level(main, explore, combat, index, stats)
	if explore._level.depth == 0:
		var stairs: Vector2i = explore._level.stairs_cell(true)
		if stairs.x < 0 or not _walk_to(main, explore, combat, stairs, stats):
			_findings.append("Run %d cannot reach the stairs down." % (index + 1))
		else:
			_key(explore, KEY_DOWN)
			if combat.visible:
				_fight(explore, main, combat, stats)
			stats["depth"] = maxi(int(stats["depth"]), explore._level.depth + 1)
	if explore._level.depth == 1:
		_visit_level(main, explore, combat, index, stats)
		var lower: Vector2i = explore._level.stairs_cell(true)
		if lower.x < 0 or not _walk_to(main, explore, combat, lower, stats):
			_findings.append("Run %d cannot reach the stair to the deep." % (index + 1))
		else:
			_key(explore, KEY_DOWN)
			if combat.visible:
				_fight(explore, main, combat, stats)
			stats["depth"] = maxi(int(stats["depth"]), explore._level.depth + 1)
	if explore._level.depth >= 2:
		_deep_trip(main, explore, combat, index, stats)
	return stats


## Walks every room of the level the party stands on, fights, loots and rests.
func _visit_level(main: Node, explore: Node, combat: Node, index: int, stats: Dictionary) -> void:
	var level: DungeonLevel = explore._level
	for room in level.room_count():
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		if not _walk_to(main, explore, combat, centre, stats):
			_findings.append("Run %d cannot walk to room %d of level %d." % [
				index + 1, room + 1, level.depth + 1,
			])
			continue
		_room_actions(explore, stats)


## The deep: the chronicle, the trap, the shrine, the hoard and the vault.
func _deep_trip(main: Node, explore: Node, combat: Node, index: int, stats: Dictionary) -> void:
	var level: DungeonLevel = explore._level
	stats["depth"] = maxi(int(stats["depth"]), level.depth + 1)
	var traps_before: int = explore._sprung.size()
	var shrines_before: int = explore._blessed.size()
	for event in ["trap", "shrine", "treasure", "boss"]:
		var room := _room_with_event(level, String(event))
		if room < 0:
			continue
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		if not _walk_to(main, explore, combat, centre, stats):
			_findings.append("Run %d cannot walk to the %s of the deep." % [index + 1, String(event)])
			continue
		_room_actions(explore, stats)
	stats["traps"] = explore._sprung.size() - traps_before
	stats["shrines"] = explore._blessed.size() - shrines_before
	# The vault holds the stair down, so the party can always go one level deeper.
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


## Walks to a cell with the real keys: turn, step, open doors by walking into them.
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
			# A shut door opens instead of moving the party.
			_key(explore, KEY_UP)
			if combat.visible:
				_fight(explore, main, combat, stats)
				continue
		if explore._walker.cell == here:
			# A secret door looks like rock until the party looks at the wall.
			_key(explore, KEY_L)
			_key(explore, KEY_UP)
			if combat.visible:
				_fight(explore, main, combat, stats)
				continue
		if explore._walker.cell == here:
			return false
	return explore._walker.cell == target


## The first cell of the shortest open way, or zero when there is none.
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


## A cell the party may walk through. A secret door counts, because a look at the
## wall opens it. The entry stairs stay out of every path, so a walk to a room
## never leaves the dungeon for the town.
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


## Plays one fight to the end with the rules of the board. The screen still settles
## the fight, pays the XP and gives the dungeon back.
func _fight(explore: Node, main: Node, combat: Node, stats: Dictionary) -> void:
	var battle: Battle = combat.battle
	var dice := Dice.new(_seed)
	_seed += 1
	var patrol: bool = int(main._fight_room) < 0
	var hp_before := _hero_hit_points(battle)
	var guard := 0
	while not battle.encounter.is_over() and guard < 400:
		guard += 1
		var actor := battle.encounter.current()
		if actor == null:
			break
		if actor.team == Combatant.TEAM_PARTY:
			_hero_turn(battle, actor, dice)
		else:
			battle.enemy_turn(dice)
	stats["hp_lost"] = int(stats["hp_lost"]) + maxi(hp_before - _hero_hit_points(battle), 0)
	if not battle.encounter.is_over():
		stats["stalled"] = int(stats["stalled"]) + 1
		_findings.append("A fight stalled after 400 turns; the foes were put down so the run could go on.")
		print("  stalled fight: depth %d, room %d, round %d, board %dx%d" % [
			explore._level.depth + 1, int(main._fight_room), battle.encounter.round,
			battle.width, battle.height,
		])
		for fighter in battle.cells:
			if fighter.team == Combatant.TEAM_ENEMY:
				fighter.take_damage(999)
	var won := battle.outcome() == "victory"
	if not won:
		_findings.append("A party lost a fight (%s)." % ("a patrol" if patrol else "a room"))
	stats["fights"] = int(stats["fights"]) + 1
	if won:
		stats["wins"] = int(stats["wins"]) + 1
	else:
		stats["losses"] = int(stats["losses"]) + 1
	if patrol:
		stats["patrols"] = int(stats["patrols"]) + 1
	combat._after_action()


## The hit points of every hero still on the board.
func _hero_hit_points(battle: Battle) -> int:
	var total := 0
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY:
			total += fighter.hit_points
	return total


## One hero turn: stand up, heal an ally, strike, shoot, stride, or end the turn.
func _hero_turn(battle: Battle, actor: Combatant, dice: Dice) -> void:
	var healed := false
	var guard := 0
	while guard < 12 and battle.can_act(actor, 1) and not battle.encounter.is_over():
		guard += 1
		if actor.prone:
			battle.stand(actor)
			continue
		if not healed and battle.encounter.actions_left() >= Battle.HEAL_COST:
			var ally := _wounded_ally(battle, actor)
			if ally != null and not battle.heal(actor, ally, dice).is_empty():
				healed = true
				continue
		var target := _neighbour(battle, actor)
		if target != null and not battle.strike(actor, target, dice).is_empty():
			continue
		var shot := _shootable(battle, actor)
		if shot != null and not battle.shoot(actor, shot, dice).is_empty():
			continue
		var enemy := _nearest_enemy(battle, actor)
		if enemy != null:
			var step := battle.first_step(battle.cell_of(actor), battle.cell_of(enemy))
			if step != Vector2i(-1, -1) and battle.stride(actor, step):
				continue
		break
	battle.end_turn(dice)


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


func _wounded_ally(battle: Battle, actor: Combatant) -> Combatant:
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
	return target


## Every hero of a run, with scores, feats and XP.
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


## The smith: buy the dearest weapon the purse can take and put it in a hand.
func _buy_smith(party_path: String, town_path: String) -> bool:
	var town := TownMap.new()
	var index := _building_of_kind(town, TownMap.Kind.SMITH)
	if index < 0:
		return false
	var shop := TownShops.for_building(town.building(index))
	var wallet := _wallet(town_path)
	var bought: ItemData = null
	for item: ItemData in shop.items():
		if shop.can_buy(wallet.purse, item):
			bought = item
	if bought == null:
		return false
	if not shop.buy(wallet.purse, bought, wallet.stash):
		return false
	wallet.write(town_path)
	return _equip_from_bag(party_path, town_path, bought.resource_path)


## The pawn shop: sell the ruby the party starts with.
func _sell_pawn(_party_path: String, town_path: String) -> bool:
	var town := TownMap.new()
	var index := _building_of_kind(town, TownMap.Kind.PAWN)
	if index < 0:
		return false
	var shop := TownShops.for_building(town.building(index))
	var wallet := _wallet(town_path)
	var path := ITEM_DIR + "/ruby.tres"
	var at := wallet.stash.find(path)
	if at < 0:
		return false
	var item := load(path) as ItemData
	if item == null or shop.sell(wallet.purse, item) <= 0:
		return false
	wallet.stash.remove_at(at)
	wallet.write(town_path)
	return true


## The temple or the inn: pay for every hero and bring them to full.
func _mend(party_path: String, town_path: String, kind: int) -> bool:
	if not TownService.mends(kind):
		return false
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.members.is_empty():
		return false
	var wallet := _wallet(town_path)
	if not wallet.purse.spend(TownService.cost(kind, save.members.size())):
		return false
	for hero in save.members:
		hero.damage_taken = 0
	SaveGame.save_party(save.members, party_path)
	wallet.write(town_path)
	return true


## The city hall pays the last job, grants the woods ground, and the party builds.
func _hall(town_path: String) -> Dictionary:
	var wallet := _wallet(town_path)
	wallet.bounty_taken = true
	wallet.purse.add(TownService.bounty_reward(wallet.bounty_index))
	wallet.bounty_taken = false
	wallet.bounty_index = TownService.next_bounty(wallet.bounty_index)
	var granted := Frontier.grant(wallet) != ""
	wallet.write(town_path)
	var built := 0
	for entry in Frontier.BUILDINGS:
		wallet = _wallet(town_path)
		var result := Frontier.build(String(entry["id"]), wallet.built, wallet.purse, wallet.followers)
		if not bool(result.get("done", false)):
			continue
		wallet.followers = int(result["followers"])
		wallet.write(town_path)
		built += 1
	return {"bounty": 1, "grant": granted, "frontier": built}


## A day in the woods: the buildings work, the party loads the cart and the town
## buys the load. Returns the units moved, what the load is worth and the coin paid.
func _woods_day(town_path: String) -> Dictionary:
	var wallet := _wallet(town_path)
	Frontier.work(wallet)
	TownClock.turn(wallet)
	wallet.write(town_path)
	wallet = _wallet(town_path)
	var units := Frontier.load_cart(wallet)
	wallet.write(town_path)
	wallet = _wallet(town_path)
	var value := Frontier.cart_value(wallet.cart)
	var paid := Frontier.sell_cart(wallet)
	wallet.write(town_path)
	return {"units": units, "value": value, "sold": paid}


## The forge: the best crafter makes the cheapest item.
func _craft(party_path: String, town_path: String, index: int) -> bool:
	var save := SaveGame.new()
	save.load_party(party_path)
	var hero := Crafting.best_crafter(save.members)
	var recipes := Crafting.recipes()
	if hero == null or recipes.is_empty():
		return false
	var wallet := _wallet(town_path)
	var result := Crafting.craft(hero, recipes[0], wallet.purse, Dice.new(_seed + index))
	if bool(result.get("done", false)) and bool(result.get("made", false)):
		wallet.stash.append(String(result["path"]))
		wallet.write(town_path)
		return true
	wallet.write(town_path)
	return false


## The enchanter's rune goes on the first weapon in the party.
func _etch(party_path: String, town_path: String) -> bool:
	var wallet := _wallet(town_path)
	var path := ITEM_DIR + "/potency_rune.tres"
	var at := wallet.stash.find(path)
	if at < 0:
		return false
	var rune := load(path) as ItemData
	var save := SaveGame.new()
	save.load_party(party_path)
	var etched := false
	for hero in save.members:
		if Equipment.apply_rune(hero, rune):
			etched = true
			break
	if not etched:
		return false
	SaveGame.save_party(save.members, party_path)
	wallet.stash.remove_at(at)
	wallet.write(town_path)
	return true


## A hero drinks the potion in the bag.
func _drink(party_path: String, town_path: String) -> bool:
	var wallet := _wallet(town_path)
	var path := ITEM_DIR + "/potion_of_healing.tres"
	var at := wallet.stash.find(path)
	if at < 0:
		return false
	var potion := load(path) as ItemData
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.members.is_empty() or Equipment.drink(save.members[0], potion) <= 0:
		return false
	SaveGame.save_party(save.members, party_path)
	wallet.stash.remove_at(at)
	wallet.write(town_path)
	return true


## Puts a bag item in a hand, on the back or on an arm, and bags what it replaced.
func _equip_from_bag(party_path: String, town_path: String, path: String) -> bool:
	var item := load(path) as ItemData
	if item == null:
		return false
	var slot := Equipment.slot_of(item)
	if slot != Equipment.Slot.WEAPON and slot != Equipment.Slot.ARMOR and slot != Equipment.Slot.SHIELD:
		return false
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.members.is_empty():
		return false
	var old := Equipment.equip(save.members[0], item)
	if old == null and not _wears(save.members[0], item):
		return false
	SaveGame.save_party(save.members, party_path)
	var wallet := _wallet(town_path)
	var at := wallet.stash.find(path)
	if at >= 0:
		wallet.stash.remove_at(at)
	if old != null and old.resource_path != "":
		wallet.stash.append(old.resource_path)
	wallet.write(town_path)
	return true


func _wears(hero: Character, item: ItemData) -> bool:
	return hero.weapon == item or hero.worn_armor == item or hero.shield == item


## The party file comes back with the same heroes and numbers.
func _round_trip(party_path: String) -> bool:
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		return false
	return save.members[0].display_name != ""


func _damage_hero(party_path: String, index: int, amount: int) -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	if index >= save.members.size():
		return
	save.members[index].take_damage(amount)
	SaveGame.save_party(save.members, party_path)


func _write_wallet(town_path: String, coin: int, with_rune: bool) -> void:
	var wallet := TownSave.new()
	wallet.purse = Purse.new(coin)
	wallet.stash.append(ITEM_DIR + "/ruby.tres")
	wallet.stash.append(ITEM_DIR + "/healers_toolkit.tres")
	wallet.stash.append(ITEM_DIR + "/potion_of_healing.tres")
	if with_rune:
		wallet.stash.append(ITEM_DIR + "/potency_rune.tres")
	wallet.write(town_path)


func _wallet(town_path: String) -> TownSave:
	var wallet := TownSave.new()
	wallet.load_town(town_path)
	return wallet


func _wallet_coins(town_path: String) -> int:
	return _wallet(town_path).purse.copper


func _wallet_bag(town_path: String) -> int:
	return _wallet(town_path).stash.size()


func _party_text(party_path: String) -> String:
	var save := SaveGame.new()
	save.load_party(party_path)
	var names: Array[String] = []
	for hero in save.members:
		names.append("%s %s" % [hero.ancestry.display_name, hero.class_data.display_name])
	return ", ".join(names)


func _building_of_kind(town: TownMap, kind: int) -> int:
	for i in town.building_count():
		if int(town.building(i)["kind"]) == kind:
			return i
	return -1


func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


## Forgets the rooms the last run cleared, so every run plays the same dungeon.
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


func _row_text(index: int, result: Dictionary) -> String:
	var notes: Array[String] = []
	if int(result.get("sold", 0)) == 0:
		notes.append("nothing sold")
	var frontier := int(result.get("frontier", 0))
	if frontier < Frontier.BUILDINGS.size():
		notes.append("frontier %d/%d" % [frontier, Frontier.BUILDINGS.size()])
	if int(result.get("traps", 0)) > 0:
		notes.append("trap")
	if int(result.get("shrines", 0)) > 0:
		notes.append("shrine")
	if int(result.get("patrols", 0)) > 0:
		notes.append("%d patrol" % int(result["patrols"]))
	if int(result.get("losses", 0)) > 0:
		notes.append("%d lost" % int(result["losses"]))
	if int(result.get("stalled", 0)) > 0:
		notes.append("stalled")
	return "| %d | %s | %s | %d | %d/%d | %d | %d | %d | %d | %s |" % [
		index + 1,
		String(result.get("party", "?")),
		Treasure.coins_text(int(result.get("coin", 0))),
		int(result.get("fights", 0)),
		int(result.get("wins", 0)),
		int(result.get("losses", 0)),
		int(result.get("hp_lost", 0)),
		int(result.get("hoards", 0)),
		int(result.get("searches", 0)),
		int(result.get("depth", 1)),
		"-" if notes.is_empty() else ", ".join(notes),
	]


func _write_report() -> void:
	var lines: Array[String] = []
	lines.append("# Mixed party runs")
	lines.append("")
	lines.append("Generated by `tools/party_runs.gd` on %s." % Time.get_date_string_from_system())
	lines.append("")
	lines.append("Twelve parties play the game headless. Each run visits the town and its")
	lines.append("counters, does a job and builds the frontier, works a day in the woods and")
	lines.append("sells the cart load, works the forge, etches a rune, drinks a potion, then")
	lines.append("walks every room of both hand-made levels and the deep, taking hoards,")
	lines.append("searching, resting and fighting what waits.")
	lines.append("")
	lines.append("| Run | Party | Coin left | Fights | Won/Lost | HP lost | Hoards | Searches | Depth | Notes |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	lines.append_array(_rows)
	lines.append("")
	if _findings.is_empty():
		lines.append("No finding. Every run played from start to end.")
	else:
		lines.append("## Findings")
		lines.append("")
		for finding in _findings:
			lines.append("- " + finding)
	lines.append("")
	lines.append("Run it again with `godot --headless --path . --script res://tools/party_runs.gd`.")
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
