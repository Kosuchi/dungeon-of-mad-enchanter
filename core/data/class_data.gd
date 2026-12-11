class_name ClassData
extends Resource
## One class (PLAN.md, section 4.3). Data only, no rules.
##
## .tres files go in content/classes/.

@export var display_name: String = ""
## Hit points this class adds at 1st level and at every level after.
@export var hit_points: int = 8
## The ability score the class works from, by its lower-case name. A new hero
## gets one boost there.
@export var key_ability: String = "strength"
## Armour category ("unarmored", "light", "medium", "heavy") -> rank name
## ("trained", "expert", ...). Rank names match Stats.Rank, so the data stays
## readable and no enum number is stored in a file. A missing category is
## untrained.
@export var armor_ranks: Dictionary = {}

## The skills the class trains at 1st level, by name. Skills.rank reads this.
@export var trained_skills: Array = []

## The magic tradition the class casts from: "arcane", "divine", "occult" or
## "primal". Empty means the class has no spells.
@export var tradition: String = ""

## How the class gets its spells: "prepared" (the day's list is readied at rest)
## or "spontaneous" (it casts from its whole list). Empty for a class with no
## spells.
@export var casting: String = ""

## True when the class strikes with its own body as a finesse weapon, as a monk
## does: an unarmed strike uses the better of Strength and Dexterity.
@export var finesse_strikes: bool = false

## The damage of the class's fist. A monk's Lethal Fist (Powerful Fist in the
## rulebook) makes it 1d6, while a knee, an elbow or a head butt stay at 1d4 for
## every class. A value that is not XdY falls back to 1d4.
@export var fist_dice: String = "1d4"


func armor_rank(category: String) -> int:
	var rank_name := String(armor_ranks.get(category, "untrained"))
	return int(Stats.Rank.get(rank_name.to_upper(), Stats.Rank.UNTRAINED))
