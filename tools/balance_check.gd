extends SceneTree
## Headless balance report of the whole trip (PLAN.md, M5).
##
## Plays the dungeon from its first fight to its last, many times over, with real
## dice and a plain hero plan: heal a badly hurt ally, strike a foe in reach, else
## stride at the nearest foe. A fighter and a cleric in leather fight, the smallest
## party the game takes into the dungeon, and their wounds carry from one fight to
## the next.
##
## The same trip is played twice: once with a rest after every won fight, which the
## resting rule allows in a cleared room, and once with no rest at all, to show what
## the rule is worth.
##
## Run from the project folder:
##   godot --headless --script res://tools/balance_check.gd
## Exit code 0 = the trip can be won with rests, cannot be won without them, and no
## rested fight drags, 1 = one of those three does not hold. The rounds are judged
## on the rested trip: the no-rest column is there to show the cost of a wound that
## is never healed, not to set the pace of a fight.

const TRIPS := 200
## A trip won less often than this fails the check.
const MIN_TRIP_RATE := 0.75
## A fight that needs more rounds than this on average drags.
const MAX_ROUNDS := 7.0
## A fight that runs longer than this is counted at this round, so one odd fight
## cannot hang the report.
const ROUND_CAP := 30
const STEP_CAP := 4000

var _failures := 0
var _started := false
## What the party can take in all, for the hit point column.
var _party_hp := 1


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var dice := Dice.random()
	var sample := Combatant.hero(_party()[0])
	for hero in _party():
		_party_hp += hero.max_hit_points()
	_party_hp -= 1
	print("%d heroes of %d hit points: AC %d, attack %+d, %s, %d trips" % [
		_party().size(), sample.max_hit_points, sample.armor_class, sample.attack_bonus,
		sample.damage_dice, TRIPS,
	])

	var order := _order()
	var rested := _play(order, dice, true)
	var bare := _play(order, dice, false)
	_report("with a rest after every won fight", order, rested)
	_report("with no rest at all", order, bare)

	if float(rested["wins"]) / TRIPS < MIN_TRIP_RATE:
		_failures += 1
		printerr(
			"  FAIL  the trip is won %.1f%% of the time even with rests"
			% (100.0 * float(rested["wins"]) / TRIPS)
		)
	if float(bare["wins"]) / TRIPS >= MIN_TRIP_RATE:
		_failures += 1
		printerr(
			"  FAIL  the trip is won %.1f%% of the time with no rest, so a rest is not needed"
			% (100.0 * float(bare["wins"]) / TRIPS)
		)
	print("")
	if _failures == 0:
		print("BALANCE CHECK PASSED")
		quit(0)
	else:
		print("BALANCE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Prints one trip's numbers: how often it is won, how far it gets, and each fight.
func _report(title: String, order: Array, trip: Dictionary) -> void:
	var per: Array = trip["per"]
	print("")
	print("%s: %d of %d trips won, %.1f fights cleared on average" % [
		title, trip["wins"], TRIPS, float(trip["cleared"]) / TRIPS,
	])
	print("%-24s %9s %8s %7s" % ["fight", "reached", "won", "rounds"])
	for i in order.size():
		var fought: int = per[i]["reached"]
		var gained: int = per[i]["won"]
		var rate := 100.0 * float(gained) / maxi(fought, 1)
		var rounds := float(per[i]["rounds"]) / maxi(fought, 1)
		print("%-24s %9d %7.1f%% %7.2f" % [
			order[i]["name"], fought, rate, rounds,
		])
		if trip["rests"] and rate < 100.0 * MIN_TRIP_RATE:
			_failures += 1
			printerr("  FAIL  %s is won %.1f%% of the time" % [order[i]["name"], rate])
		if trip["rests"] and rounds > MAX_ROUNDS:
			_failures += 1
			printerr("  FAIL  %s takes %.1f rounds on average" % [order[i]["name"], rounds])


## The fights of both levels in the order the party meets them.
func _order() -> Array:
	var list := []
	for depth in DungeonLevel.ROOM_FILES.size():
		var level := DungeonLevel.new(depth)
		for room in level.room_count():
			var encounter := level.encounter_at(room)
			if encounter != null:
				list.append({"name": level.room_name(room), "encounter": encounter})
	return list


## Plays the whole trip `TRIPS` times. A party that is beaten stops there. With
## `rest` the party heals to full after every won fight, as a cleared room allows.
func _play(order: Array, dice: Dice, rest: bool) -> Dictionary:
	var per: Array = []
	for _i in order.size():
		per.append({"reached": 0, "won": 0, "rounds": 0})
	var wins := 0
	var cleared := 0
	for _trip in TRIPS:
		var heroes := _party()
		var alive := true
		for i in order.size():
			per[i]["reached"] += 1
			var result := _fight(order[i]["encounter"], heroes, dice)
			per[i]["rounds"] += result["rounds"]
			if not result["win"]:
				alive = false
				break
			per[i]["won"] += 1
			cleared += 1
			if rest:
				for hero in heroes:
					hero.damage_taken = 0
		if alive:
			wins += 1
	return {"wins": wins, "cleared": cleared, "per": per, "rests": rest}


## One fight from the encounter file. `win`, `rounds` and the hit points the party
## has left are the answer.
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
	for fighter in battle.cells:
		if fighter.team == Combatant.TEAM_PARTY and not fighter.is_down():
			left += fighter.hit_points
	return {
		"win": battle.outcome() == "victory",
		"rounds": mini(battle.encounter.round, ROUND_CAP),
		"hp": left,
	}


## A hero turn: heal first when someone is badly hurt, then strike what is in
## reach, then close on the nearest foe. Ends with the turn.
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


## An ally within reach that needs the heal: one that is dying, or one with few
## hit points left. Null when nobody does.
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


## The stand-in party: a fighter and a cleric in leather armour. A foe spends all
## three actions now, so the guard needs a party a player would make, not copies of
## the first class on the list. Leather leaves the two hurt often enough that a rest
## still earns its place.
func _party() -> Array[Character]:
	var party := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var backgrounds := PartyBuilder.backgrounds()
	var classes := PartyBuilder.classes()
	var rows := [
		["Human", "Soldier", "Fighter", "longsword.tres", "leather_armor.tres", "steel_shield.tres"],
		["Dwarf", "Acolyte", "Cleric", "mace.tres", "leather_armor.tres", "wooden_shield.tres"],
	]
	var members: Array[Character] = []
	for row in rows:
		var hero := party.add(
			_find(ancestries, String(row[0])) as AncestryData,
			_find(backgrounds, String(row[1])) as BackgroundData,
			_find(classes, String(row[2])) as ClassData,
			"Hero %d" % (members.size() + 1),
			_item(String(row[3])),
			_item(String(row[4])),
			_item(String(row[5])),
		)
		if hero == null:
			continue
		hero.strength = 12
		hero.dexterity = 14
		hero.constitution = 12
		hero.intelligence = 10
		hero.wisdom = 12
		hero.charisma = 10
		_set_score(hero, hero.class_data.key_ability, 16)
		members.append(hero)
	return members


func _item(file_name: String) -> ItemData:
	if file_name == "":
		return null
	return load(PartyBuilder.ITEM_DIR + "/" + file_name) as ItemData


func _find(list: Array, wanted: String) -> Resource:
	for data in list:
		if String(data.display_name) == wanted:
			return data
	return null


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
