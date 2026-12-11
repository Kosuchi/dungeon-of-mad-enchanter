class_name Stealth
extends RefCounted
## Sneaking at the start of a fight (PLAN.md, M5). Pure: the caller reads the
## result.
##
## The best Stealth in the party rolls against the foes' Perception DC. A success
## puts every hero before every foe in round 1, so the party gets the first turn.
## A monster's Perception comes from its creature file, so a watchful foe is
## harder to sneak past than a blind one.

## The Perception DC of the foes: 10 plus the best Perception modifier among them.
static func dc_of(foes: Array[Combatant]) -> int:
	var best := -99
	for foe in foes:
		if foe.is_down():
			continue
		best = maxi(best, foe.perception)
	return 10 + maxi(best, 0)


## The hero with the best Stealth, or null when no hero is on its feet.
static func best_sneak(heroes: Array[Combatant]) -> Character:
	var best: Character = null
	var best_modifier := -99
	for fighter in heroes:
		if fighter.character == null or fighter.is_down():
			continue
		var modifier := Skills.modifier(fighter.character, Skills.STEALTH)
		if modifier > best_modifier:
			best_modifier = modifier
			best = fighter.character
	return best


## One attempt. Returns the check and whether the party acts first.
static func attempt(
	heroes: Array[Combatant],
	foes: Array[Combatant],
	dice: Dice,
) -> Dictionary:
	var hero := best_sneak(heroes)
	if hero == null or foes.is_empty():
		return {}
	var target := dc_of(foes)
	var check := Check.roll(dice, Skills.modifier(hero, Skills.STEALTH), target)
	var degree: int = check["degree"]
	var surprise := degree == Check.Degree.SUCCESS or degree == Check.Degree.CRIT_SUCCESS
	var text := ""
	if surprise:
		text = "%s leads the party in quietly: Stealth %d against Perception DC %d. The party acts first." % [
			hero.display_name, int(check["total"]), target,
		]
	else:
		text = "%s tries to sneak: Stealth %d against Perception DC %d. A foe hears the party." % [
			hero.display_name, int(check["total"]), target,
		]
	return {
		"hero": hero,
		"degree": degree,
		"total": check["total"],
		"dc": target,
		"surprise": surprise,
		"text": text,
	}
