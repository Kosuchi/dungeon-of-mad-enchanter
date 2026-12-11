class_name Skills
extends RefCounted
## The Pathfinder 2e skills, and Perception (PLAN.md, M5). Pure: numbers out.
##
## A skill check is d20 + the ability modifier of the skill + proficiency. The
## background and the class train a hero in some skills. Every other skill stays
## untrained, which adds the ability modifier only, as Pathfinder 2e does.
##
## Perception is not a skill in the rulebook, but every hero is trained in it, so
## it lives on this list and works the same way.

const PERCEPTION := "Perception"
const CRAFTING := "Crafting"
const STEALTH := "Stealth"

## Skill -> the ability score it works from, by its lower-case name.
const ABILITY := {
	"Acrobatics": "dexterity",
	"Arcana": "intelligence",
	"Athletics": "strength",
	"Crafting": "intelligence",
	"Deception": "charisma",
	"Diplomacy": "charisma",
	"Intimidation": "charisma",
	"Medicine": "wisdom",
	"Nature": "wisdom",
	"Occultism": "intelligence",
	"Performance": "charisma",
	"Perception": "wisdom",
	"Religion": "wisdom",
	"Society": "intelligence",
	"Stealth": "dexterity",
	"Survival": "wisdom",
	"Thievery": "dexterity",
}

## Every skill name, in the order the roster shows them.
const NAMES := [
	"Acrobatics", "Arcana", "Athletics", "Crafting", "Deception", "Diplomacy",
	"Intimidation", "Medicine", "Nature", "Occultism", "Performance", "Perception",
	"Religion", "Society", "Stealth", "Survival", "Thievery",
]


## True when the game knows this skill.
static func known(skill: String) -> bool:
	return ABILITY.has(skill)


## The ability modifier the skill works from.
static func ability_modifier(hero: Character, skill: String) -> int:
	match String(ABILITY.get(skill, "strength")):
		"dexterity":
			return hero.dexterity_modifier()
		"constitution":
			return hero.constitution_modifier()
		"intelligence":
			return Stats.ability_modifier(hero.intelligence)
		"wisdom":
			return Stats.ability_modifier(hero.wisdom)
		"charisma":
			return Stats.ability_modifier(hero.charisma)
		_:
			return Stats.ability_modifier(hero.strength)


## The rank the background and the class give the hero. Perception is trained for
## every hero, as in Pathfinder 2e.
static func rank(hero: Character, skill: String) -> Stats.Rank:
	if skill == PERCEPTION:
		return Stats.Rank.TRAINED
	if hero.background != null and hero.background.trained_skills.has(skill):
		return Stats.Rank.TRAINED
	if hero.class_data != null and hero.class_data.trained_skills.has(skill):
		return Stats.Rank.TRAINED
	return Stats.Rank.UNTRAINED


## d20 + ability modifier + proficiency.
static func modifier(hero: Character, skill: String) -> int:
	return ability_modifier(hero, skill) + Progression.proficiency_at(hero.xp, rank(hero, skill))


## The skills the hero is trained in, in NAMES order.
static func trained(hero: Character) -> Array[String]:
	var list: Array[String] = []
	for skill in NAMES:
		if rank(hero, skill) != Stats.Rank.UNTRAINED:
			list.append(skill)
	return list


## One skill check against a DC. Returns what Check.roll returns.
static func check(hero: Character, skill: String, dc: int, dice: Dice) -> Dictionary:
	return Check.roll(dice, modifier(hero, skill), dc)
