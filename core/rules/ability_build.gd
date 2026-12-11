class_name AbilityBuild
extends RefCounted
## Ability scores for a new hero, by the Pathfinder 2e rules (PLAN.md, M1).
##
## Every score starts at 10. A boost adds 2, a flaw takes 2 away, and a score
## never passes 18 at 1st level. The steps are the ones the rules give:
##   ancestry: two fixed boosts, a flaw, and one free boost (a human has two free)
##   background: two boosts
##   class: one boost to the key ability
##   free: four boosts of the player's choice
## Boosts gained at the same step must go to different scores, so the screen keeps
## the pickers apart. The ancestry's free boost also stays off the ancestry's own
## fixed scores.
##
## Pure math: data in, scores out. No nodes, so the creation screen and the
## checks use the same code.

const ABILITIES := [
	"strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma",
]
## Short names for the screen, in the same order as ABILITIES.
const SHORT := ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
const BASE := 10
const BOOST := 2
const FLAW := 2
const CAP := 18
## The four boosts every hero picks at the end, each on a different score.
const FREE_BOOSTS := 4


## The six scores of a hero with these choices. `ancestry_free` holds the picks
## for the ancestry's own free boosts, `free` the four free boosts.
static func scores(
	ancestry: AncestryData,
	background: BackgroundData,
	class_data: ClassData,
	ancestry_free: Array,
	free: Array,
) -> Dictionary:
	var scores := {}
	for ability in ABILITIES:
		scores[ability] = BASE
	if ancestry != null:
		for ability in ancestry.boosts:
			_boost(scores, String(ability))
		for ability in ancestry.flaws:
			_lower(scores, String(ability))
		for ability in ancestry_free:
			_boost(scores, String(ability))
	if background != null:
		for ability in background.boosts:
			_boost(scores, String(ability))
	if class_data != null:
		_boost(scores, class_data.key_ability)
	for ability in free:
		_boost(scores, String(ability))
	return scores


## Writes the scores onto a hero.
static func apply(
	hero: Character,
	ancestry: AncestryData,
	background: BackgroundData,
	class_data: ClassData,
	ancestry_free: Array,
	free: Array,
) -> void:
	var scores := scores(ancestry, background, class_data, ancestry_free, free)
	hero.strength = int(scores["strength"])
	hero.dexterity = int(scores["dexterity"])
	hero.constitution = int(scores["constitution"])
	hero.intelligence = int(scores["intelligence"])
	hero.wisdom = int(scores["wisdom"])
	hero.charisma = int(scores["charisma"])


## The six scores a hero has now.
static func of(hero: Character) -> Dictionary:
	return {
		"strength": hero.strength,
		"dexterity": hero.dexterity,
		"constitution": hero.constitution,
		"intelligence": hero.intelligence,
		"wisdom": hero.wisdom,
		"charisma": hero.charisma,
	}


## The scores as one line for the screen: "STR 16  DEX 14  ...".
static func line(scores: Dictionary) -> String:
	var parts: Array[String] = []
	for i in ABILITIES.size():
		parts.append("%s %d" % [SHORT[i], int(scores[ABILITIES[i]])])
	return "  ".join(parts)


## The order a picker offers its defaults in: the class key ability first, then the
## scores every hero wants.
static func default_order(class_data: ClassData) -> Array[String]:
	var key := "strength" if class_data == null else class_data.key_ability
	var order: Array[String] = [key, "constitution", "dexterity", "wisdom", "strength", "intelligence", "charisma"]
	return order


static func _boost(scores: Dictionary, ability: String) -> void:
	if scores.has(ability):
		scores[ability] = mini(int(scores[ability]) + BOOST, CAP)


static func _lower(scores: Dictionary, ability: String) -> void:
	if scores.has(ability):
		scores[ability] = int(scores[ability]) - FLAW
