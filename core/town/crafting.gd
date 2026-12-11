class_name Crafting
extends RefCounted
## Making an item or a rune from materials (PLAN.md, M5). Pure: the caller moves
## the coin and the bag.
##
## A recipe names the item file and the Crafting DC. The materials cost half the
## item's price, as Pathfinder 2e asks. The hero pays the materials, rolls
## Crafting, and gets the item on a success. A failure ruins the materials, and a
## critical success makes no coin come back: the forge is work, not a trade, so a
## hero can never turn coin into more coin at the anvil.

## One recipe: the item file and the Crafting DC. The cost comes from the price.
const RECIPES := [
	{"item": "res://content/items/dagger.tres", "dc": 14},
	{"item": "res://content/items/spear.tres", "dc": 14},
	{"item": "res://content/items/shortsword.tres", "dc": 15},
	{"item": "res://content/items/mace.tres", "dc": 15},
	{"item": "res://content/items/leather_armor.tres", "dc": 15},
	{"item": "res://content/items/potion_of_healing.tres", "dc": 15},
	{"item": "res://content/items/longsword.tres", "dc": 16},
	{"item": "res://content/items/studded_leather.tres", "dc": 16},
	{"item": "res://content/items/steel_shield.tres", "dc": 16},
	{"item": "res://content/items/scale_mail.tres", "dc": 17},
	{"item": "res://content/items/longbow.tres", "dc": 18},
	{"item": "res://content/items/potency_rune.tres", "dc": 20},
	{"item": "res://content/items/armor_potency_rune.tres", "dc": 20},
	{"item": "res://content/items/striking_rune.tres", "dc": 22},
	{"item": "res://content/items/greater_striking_rune.tres", "dc": 26},
]


## Every recipe, cheapest first.
static func recipes() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for recipe in RECIPES:
		list.append(recipe)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return cost(a) < cost(b)
	)
	return list


## The materials of a recipe: half the item's price, rounded up. 0 when the item
## file is missing or has no price.
static func cost(recipe: Dictionary) -> int:
	var item := load(String(recipe.get("item", ""))) as ItemData
	if item == null or item.price_cp <= 0:
		return 0
	return ceili(float(item.price_cp) / 2.0)


## The hero with the best Crafting modifier, or null for an empty party.
static func best_crafter(members: Array[Character]) -> Character:
	var best: Character = null
	var best_modifier := -99
	for hero in members:
		var modifier := Skills.modifier(hero, Skills.CRAFTING)
		if modifier > best_modifier:
			best_modifier = modifier
			best = hero
	return best


## The log line of one attempt, so both screens say the same thing.
static func say(hero: Character, result: Dictionary) -> String:
	if result.is_empty() or not bool(result.get("done", false)):
		return "The materials cost %s. The purse is short." % Treasure.coins_text(int(result.get("cost", 0)))
	if bool(result["made"]):
		var line := "%s works the forge: %d against DC %d, and the %s comes out." % [
			hero.display_name, int(result["total"]), int(result["dc"]), (result["item"] as ItemData).display_name,
		]
		if int(result["degree"]) == Check.Degree.CRIT_SUCCESS:
			line += " The work goes clean."
		return line
	return "%s works the forge: %d against DC %d. The materials are ruined." % [
		hero.display_name, int(result["total"]), int(result["dc"]),
	]


## One attempt at a recipe. The materials are paid first. Returns what happened:
##   done    false when the purse is short, true when the work was tried
##   made    true when the item came out
##   item    the item resource, and path its file
##   cost    the materials paid
##   dc, die, total, degree   the Crafting check
static func craft(hero: Character, recipe: Dictionary, purse: Purse, dice: Dice) -> Dictionary:
	var item := load(String(recipe.get("item", ""))) as ItemData
	if item == null or hero == null or purse == null:
		return {}
	var materials := cost(recipe)
	if not purse.spend(materials):
		return {"done": false, "short": true, "cost": materials}
	var dc := int(recipe.get("dc", 15))
	var check := Skills.check(hero, Skills.CRAFTING, dc, dice)
	var degree: int = check["degree"]
	var made := degree == Check.Degree.SUCCESS or degree == Check.Degree.CRIT_SUCCESS
	return {
		"done": true,
		"made": made,
		"item": item,
		"path": item.resource_path,
		"cost": materials,
		"dc": dc,
		"die": check["die"],
		"total": check["total"],
		"degree": degree,
	}
