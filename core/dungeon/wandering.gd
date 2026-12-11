class_name Wandering
extends RefCounted
## Wandering monsters of the deep (PLAN.md, "The deep").
##
## A deep level is not safe to cross. Every step can wake a patrol, and the patrol
## gets worse the deeper the party goes. The table is data: a depth and a fight
## file. The caller rolls the dice, so the same level seed and the same steps give
## the same patrols.
##
## No node, no scene: the check reads the table and the fights headless.

## The fight files a patrol can come from, and the depth each one starts at. A
## level uses the deepest group it has reached.
const TABLE := [
	{"depth": 2, "fight": "res://content/encounters/deep_kobolds.tres"},
	{"depth": 2, "fight": "res://content/encounters/deep_goblins.tres"},
	{"depth": 2, "fight": "res://content/encounters/deep_spiders.tres"},
	{"depth": 4, "fight": "res://content/encounters/deep_ghouls.tres"},
	{"depth": 4, "fight": "res://content/encounters/deep_gnolls.tres"},
	{"depth": 4, "fight": "res://content/encounters/deep_jellies.tres"},
	{"depth": 6, "fight": "res://content/encounters/deep_ogre.tres"},
	{"depth": 6, "fight": "res://content/encounters/deep_wraiths.tres"},
]


## Every fight a patrol can use, so the content check knows they are not orphans.
static func fights() -> Array[String]:
	var list: Array[String] = []
	for entry in TABLE:
		var path := String(entry["fight"])
		if not list.has(path):
			list.append(path)
	return list


## A patrol for a level at `depth`, or null when the table has nothing that deep.
static func make(depth: int, rng: RandomNumberGenerator) -> EncounterData:
	var best := 0
	for entry in TABLE:
		if int(entry["depth"]) <= depth:
			best = maxi(best, int(entry["depth"]))
	if best == 0:
		return null
	var pool: Array[String] = []
	for entry in TABLE:
		if int(entry["depth"]) == best:
			pool.append(String(entry["fight"]))
	if pool.is_empty():
		return null
	return load(pool[rng.randi_range(0, pool.size() - 1)]) as EncounterData
