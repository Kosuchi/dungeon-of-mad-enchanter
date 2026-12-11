class_name Encounter
extends RefCounted
## Turn order and the three-action turn (PLAN.md, M3).
##
## Initiative is 1d20 plus the Dexterity modifier for now; Perception joins when
## the rules core has it. A tie goes to the higher Dexterity, then to the party.
## Every fighter gets three actions on its turn. No nodes, so the test drives it.

const ACTIONS_PER_TURN := 3

var combatants: Array[Combatant] = []
## The fighters in turn order, highest initiative first.
var order: Array[Combatant] = []
var round := 0
var turn := 0
var actions := 0
## The fighters the last end_turn() skipped, in the order it passed them. A dying
## hero in this list makes its recovery check.
var passed: Array[Combatant] = []


## Rolls initiative for everyone, then starts round 1. With `surprise_team` that
## team goes first, whatever initiative said.
func start(dice: Dice, surprise_team := -1) -> void:
	roll_initiative(dice)
	if surprise_team >= 0:
		surprise(surprise_team)
	round = 1
	turn = 0
	actions = ACTIONS_PER_TURN
	passed.clear()


## One d20 plus the Dexterity modifier for each fighter.
func roll_initiative(dice: Dice) -> void:
	for fighter in combatants:
		fighter.initiative = dice.d20() + fighter.dexterity_modifier
	sort_order()


## Puts one team in front of the other, so a party that sneaks acts before the foes
## in round 1. The order inside each team stays as initiative made it.
func surprise(team: int) -> void:
	var first: Array[Combatant] = []
	var rest: Array[Combatant] = []
	for fighter in order:
		if fighter.team == team:
			first.append(fighter)
		else:
			rest.append(fighter)
	order = first + rest
	turn = 0


## Puts the fighters in turn order: initiative, then Dexterity, then the party.
func sort_order() -> void:
	order = combatants.duplicate()
	order.sort_custom(_goes_first)


## Whose turn it is, or null when nobody fights.
func current() -> Combatant:
	return null if order.is_empty() else order[turn]


func actions_left() -> int:
	return actions


## Spends actions. False when there are not enough, and then nothing is spent.
func spend(count := 1) -> bool:
	if count < 0 or count > actions:
		return false
	actions -= count
	return true


## Ends the current turn and skips fighters that are down. The round goes up after
## the last fighter in the order. Every fighter it skips is kept in `passed`.
func end_turn() -> void:
	passed.clear()
	if order.is_empty():
		return
	for _step in order.size():
		turn = (turn + 1) % order.size()
		if turn == 0:
			round += 1
		if not order[turn].is_down():
			break
		passed.append(order[turn])
	actions = ACTIONS_PER_TURN


func is_over() -> bool:
	return winner() >= 0


## The team that won, or -1 while both teams still have a fighter up. With every
## fighter down on both sides the fight is over and the party has lost: a hero that
## never stood again did not win the fight.
func winner() -> int:
	if order.is_empty():
		return -1
	var party_up := false
	var enemies_up := false
	for fighter in order:
		if fighter.is_down():
			continue
		if fighter.team == Combatant.TEAM_PARTY:
			party_up = true
		else:
			enemies_up = true
	if party_up and enemies_up:
		return -1
	return Combatant.TEAM_PARTY if party_up else Combatant.TEAM_ENEMY


static func _goes_first(a: Combatant, b: Combatant) -> bool:
	if a.initiative != b.initiative:
		return a.initiative > b.initiative
	if a.dexterity_modifier != b.dexterity_modifier:
		return a.dexterity_modifier > b.dexterity_modifier
	return a.team < b.team
