extends SceneTree
## Headless report of the vault fight at depth 2, 6 and 12 (PLAN.md, M4).
##
## Four heroes, each at the level of the depth, fight the Simulacrum's vault many
## times with real dice and a plain plan. The check prints who wins and how the
## fight goes, so the deeper courts can be judged: are they survivable, very hard,
## or impossible for a party of that level?
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/vault_check.gd
## Exit code 0 = every fight ended and the first vault is winnable, 1 = one of
## those two does not hold.

const DEPTHS := [2, 6, 12]
## Fights per depth. Enough for a rate, few enough to run in a few seconds.
const RUNS := 30
## A fight that runs past this round is counted at this round, so one odd fight
## cannot hang the report.
const ROUND_CAP := 40
const STEP_CAP := 4000
## The first vault must be won at least this often by a party of its level.
const MIN_SHALLOW_RATE := 0.5

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	print("The vault of the Simulacrum, four heroes at the level of the depth, %d fights each" % RUNS)
	print("")
	var rates := {}
	for depth in DEPTHS:
		var encounter := DungeonHistory.boss_fight_data(depth)
		var heroes := _party(depth)
		var sample := Combatant.hero(heroes[0])
		var party_hp := 0
		for hero in heroes:
			party_hp += hero.max_hit_points()
		# The fight itself pays XP to the heroes, so each run starts from the same
		# level and the same healthy party.
		var base_xp := heroes[0].xp
		var dice := Dice.new(4200 + depth)
		var wins := 0
		var rounds := 0
		var standing := 0
		var left := 0
		var hung := false
		for i in RUNS:
			var result := _fight(encounter, heroes, dice)
			if bool(result["win"]):
				wins += 1
			rounds += int(result["rounds"])
			standing += int(result["standing"])
			left += int(result["hp"])
			if not bool(result["ended"]):
				hung = true
			for hero in heroes:
				hero.xp = base_xp
				hero.damage_taken = 0
				hero.guard = 0
		var rate := float(wins) / RUNS
		rates[depth] = rate
		print("depth %d: %d heroes of level %d (AC %d, %d hit points each) against %d foes (%d hit points)" % [
			depth, heroes.size(), heroes[0].level(), sample.armor_class, party_hp / heroes.size(),
			encounter.size(), _foe_hp(encounter),
		])
		print("  heroes win %d of %d (%d%%), %.1f rounds, %.1f heroes standing, %d%% hit points left - %s" % [
			wins, RUNS, int(round(rate * 100.0)), float(rounds) / RUNS,
			float(standing) / RUNS, int(round(100.0 * float(left) / maxi(party_hp * RUNS, 1))),
			_verdict(rate),
		])
		if hung:
			_failures += 1
			printerr("  FAIL  the depth %d vault never ended" % depth)
		if depth == DEPTHS[0] and rate < MIN_SHALLOW_RATE:
			_failures += 1
			printerr(
				"  FAIL  a normal party wins the depth %d vault only %d%% of the time"
				% [depth, int(round(rate * 100.0))]
			)

	print("")
	print("shallow %d%% -> deep %d%%" % [
		int(round(float(rates[DEPTHS[0]]) * 100.0)),
		int(round(float(rates[DEPTHS[DEPTHS.size() - 1]]) * 100.0)),
	])
	if _failures == 0:
		print("VAULT CHECK PASSED")
		quit(0)
	else:
		print("VAULT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Plain words for a win rate, so the report reads without a chart.
func _verdict(rate: float) -> String:
	if rate <= 0.0:
		return "impossible for this party"
	if rate < 0.5:
		return "very hard"
	if rate < 0.9:
		return "hard"
	return "survivable"


## A normal party of four, at the level of the depth: a fighter, a cleric, a rogue
## and a wizard, with the gear each class would carry.
func _party(level: int) -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestry := _by_name(PartyBuilder.ancestries(), "Human") as AncestryData
	var background := _by_name(PartyBuilder.backgrounds(), "Soldier") as BackgroundData
	var plan := [
		{"name": "Fighter", "weapon": "Longsword", "armor": "Leather armor", "shield": "Steel shield"},
		{"name": "Cleric", "weapon": "Mace", "armor": "Scale mail", "shield": "Steel shield"},
		{"name": "Rogue", "weapon": "Dagger", "armor": "Studded leather", "shield": ""},
		{"name": "Wizard", "weapon": "Staff", "armor": "", "shield": ""},
	]
	for job in plan:
		var class_data := _by_name(PartyBuilder.classes(), String(job["name"])) as ClassData
		var hero := builder.add(
			ancestry,
			background,
			class_data,
			String(job["name"]),
			_item(String(job["weapon"])),
			_item(String(job["armor"])),
			_item(String(job["shield"])),
		)
		if hero == null:
			continue
		AbilityBuild.apply(
			hero, ancestry, background, class_data, _ancestry_free(class_data), _free(class_data)
		)
	builder.award_xp(Progression.XP_PER_LEVEL * (level - 1))
	return builder.members


## The ancestry's two free boosts: the class key ability and Constitution.
func _ancestry_free(class_data: ClassData) -> Array[String]:
	var picks: Array[String] = [class_data.key_ability]
	if class_data.key_ability != "constitution":
		picks.append("constitution")
	else:
		picks.append("strength")
	return picks


## The four free boosts: the key ability, then what a hero always wants.
func _free(class_data: ClassData) -> Array[String]:
	var picks: Array[String] = []
	for ability in [
		class_data.key_ability, "constitution", "dexterity", "wisdom", "intelligence", "strength", "charisma",
	]:
		if picks.size() >= AbilityBuild.FREE_BOOSTS:
			break
		if picks.has(ability):
			continue
		picks.append(ability)
	return picks


## One fight from the depth's vault. `win`, `rounds`, the heroes left standing and
## their hit points are the answer. `ended` is false only when the step cap ran out.
func _fight(encounter: EncounterData, heroes: Array[Character], dice: Dice) -> Dictionary:
	var battle := Battle.new()
	battle.load_shape(encounter.battle_shape)
	var party: Array[Combatant] = []
	for hero in heroes:
		party.append(Combatant.hero(hero))
	battle.spawn(party, encounter.fighters(), dice)
	battle.start(dice)
	var steps := 0
	while not battle.encounter.is_over() and steps < STEP_CAP:
		steps += 1
		var actor := battle.encounter.current()
		if actor == null or battle.encounter.round > ROUND_CAP:
			break
		if actor.team == Combatant.TEAM_ENEMY:
			battle.enemy_turn(dice)
		else:
			_take_turn(battle, actor, dice)
	var left := 0
	var standing := 0
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY and not fighter.is_down():
			left += fighter.hit_points
			standing += 1
	return {
		"win": battle.outcome() == "victory",
		"rounds": mini(battle.encounter.round, ROUND_CAP),
		"hp": left,
		"standing": standing,
		"ended": steps < STEP_CAP,
	}


## A hero turn: heal a badly hurt ally in reach, strike a foe in reach, else stride
## at the nearest foe. Ends with the turn.
func _take_turn(battle: Battle, actor: Combatant, dice: Dice) -> void:
	while not battle.encounter.is_over() and battle.encounter.actions_left() > 0:
		var target := _nearest_foe(battle, actor)
		if target == null:
			break
		var hurt := _hurt_ally(battle, actor)
		if hurt != null and battle.heal_refusal(actor, hurt) == "":
			battle.heal(actor, hurt, dice)
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(target)) == 1:
			battle.strike(actor, target, dice)
			continue
		if not _step_towards(battle, actor, battle.cell_of(target)):
			break
	battle.end_turn(dice)


## An ally in reach that needs the heal: one that is dying, or one with few hit
## points left. Null when nobody does.
func _hurt_ally(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	for fighter in battle.cells:
		if fighter.team != Combatant.TEAM_PARTY or fighter.is_dead():
			continue
		if fighter.hit_points >= fighter.max_hit_points:
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) > 1:
			continue
		if not (fighter.is_dying() or fighter.hit_points <= 6):
			continue
		if best == null or fighter.hit_points < best.hit_points:
			best = fighter
	return best


func _nearest_foe(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var best_gap := 1000
	for fighter in battle.cells:
		if fighter.team != Combatant.TEAM_ENEMY or fighter.is_down():
			continue
		var gap := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if gap < best_gap:
			best_gap = gap
			best = fighter
	return best


## One stride along the open way to the target. False when the way is shut.
func _step_towards(battle: Battle, actor: Combatant, target: Vector2i) -> bool:
	var step := battle.first_step(battle.cell_of(actor), target)
	return step != Vector2i(-1, -1) and battle.stride(actor, step)


## The hit points of a fight together.
func _foe_hp(encounter: EncounterData) -> int:
	var total := 0
	for fighter in encounter.fighters():
		total += fighter.max_hit_points
	return total


## The entry of a list with this name, or null.
func _by_name(list: Array, wanted: String) -> Resource:
	for entry in list:
		if entry.display_name == wanted:
			return entry
	return null


## The item with this display name, or null for an empty slot.
func _item(wanted: String) -> ItemData:
	if wanted == "":
		return null
	for list in [PartyBuilder.weapons(), PartyBuilder.armors(), PartyBuilder.shields()]:
		for item in list:
			if item.display_name == wanted:
				return item
	return null
