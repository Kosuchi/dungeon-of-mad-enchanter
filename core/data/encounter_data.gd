class_name EncounterData
extends Resource
## One fight's worth of creatures (PLAN.md, M4). Data only, no rules.
##
## A creature that comes twice is listed twice, so the file reads like the room.
## The list is untyped on purpose: a .tres file writes a plain list, and fighters()
## refuses anything that is not a CreatureData.
##
## .tres files go in content/encounters/.

## What the message log says when the fight starts. The room already has a name, so
## the fight does not carry one.
@export var line: String = ""
## The creatures of the fight, one per fighter.
@export var creatures: Array = []
## The battlefield, one string a row: "#" a wall, "D" a door, "A" an archway,
## anything else open floor. Each fight gets the shape of its room. Empty gives the
## plain open board.
@export var battle_shape: PackedStringArray = []


func size() -> int:
	return creatures.size()


## The picture of each fighter, in the same order as fighters(). A creature with no
## picture of its own gives null.
func icons() -> Array[Texture2D]:
	var list: Array[Texture2D] = []
	for creature in creatures:
		if creature is CreatureData:
			list.append(creature.icon)
	return list


## One Combatant per listed creature. An entry that is not a CreatureData is
## skipped, so one bad file cannot stop the fight. Creatures that share a name get
## a number, so three goblins read as "Goblin Warrior 1" to "Goblin Warrior 3".
func fighters() -> Array[Combatant]:
	var counts := {}
	for creature in creatures:
		if creature is CreatureData:
			counts[creature.display_name] = counts.get(creature.display_name, 0) + 1

	var list: Array[Combatant] = []
	var numbers := {}
	for creature in creatures:
		if not creature is CreatureData:
			continue
		var fighter := Combatant.from_creature(creature)
		var number: int = numbers.get(fighter.display_name, 0) + 1
		numbers[fighter.display_name] = number
		if counts[fighter.display_name] > 1:
			fighter.display_name = "%s %d" % [fighter.display_name, number]
		list.append(fighter)
	return list
