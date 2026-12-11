class_name Search
extends RefCounted
## Searching a room for a hidden cache (PLAN.md, M5). Pure: the caller moves the
## coin.
##
## The party searches a room once. The best Perception in the party rolls against
## the room's DC: a success finds the cache, a critical success finds twice as
## much, and a failure finds nothing but dust.

const BASE_DC := 14


## The DC of a room's cache: 14 on the first level, one more for each level down.
static func dc(depth: int) -> int:
	return BASE_DC + maxi(depth, 0)


## The coin in the cache: 1 gp a level, plus a seeded extra so two rooms differ.
## The same room always hides the same cache.
static func coins(depth: int, seed_value: int, room: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 13 + room * 7 + depth * 101
	return 100 + maxi(depth, 0) * 100 + rng.randi_range(0, 99)


## The hero with the best Perception, or null for an empty party.
static func best_eye(members: Array[Character]) -> Character:
	var best: Character = null
	var best_modifier := -99
	for hero in members:
		var modifier := Skills.modifier(hero, Skills.PERCEPTION)
		if modifier > best_modifier:
			best_modifier = modifier
			best = hero
	return best


## One search. Returns the check, the coin found and the line for the log.
static func search(
	hero: Character,
	depth: int,
	room: int,
	seed_value: int,
	dice: Dice,
) -> Dictionary:
	if hero == null:
		return {}
	var target := dc(depth)
	var check := Check.roll(dice, Skills.modifier(hero, Skills.PERCEPTION), target)
	var degree: int = check["degree"]
	var found := 0
	if degree == Check.Degree.SUCCESS:
		found = coins(depth, seed_value, room)
	elif degree == Check.Degree.CRIT_SUCCESS:
		found = coins(depth, seed_value, room) * 2
	var text := ""
	if found > 0:
		text = "%s searches the room: Perception %d against DC %d. A loose stone hides %s." % [
			hero.display_name, int(check["total"]), target, Treasure.coins_text(found),
		]
	else:
		text = "%s searches the room: Perception %d against DC %d. Nothing but dust." % [
			hero.display_name, int(check["total"]), target,
		]
	return {
		"hero": hero,
		"degree": degree,
		"total": check["total"],
		"dc": target,
		"copper": found,
		"text": text,
	}
