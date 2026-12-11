class_name SpellData
extends Resource
## One spell (PLAN.md, section 4.3). Data only, no rules.
##
## .tres files go in content/spells/. A cantrip has rank 0 and never spends a
## spell slot; a first-rank spell spends one slot of its rank.

@export var display_name: String = ""
## 0 for a cantrip, 1 for a first-rank spell. The game has no higher ranks yet.
@export var rank: int = 0
## The traditions that hold this spell: "arcane", "divine", "occult", "primal".
@export var traditions: Array = []
## The actions a cast costs: 1, 2 or 3.
@export var actions: int = 2
## What the spell rolls against. "ac" is a spell attack, "fortitude", "reflex" and
## "will" are saves, and "" is a spell that always works.
@export var defense: String = "ac"
## How far the spell reaches, in cells. A touch is 1.
@export var range_cells: int = 1
## Damage dice, for example "1d4". Empty when the spell does no damage.
@export var damage: String = ""
## True when the spellcasting ability modifier is added to the damage, once.
@export var add_modifier: bool = false
## A flat damage bonus, such as the +1 of one magic missile.
@export var flat_bonus: int = 0
## Hit points a heal adds to its dice, such as the +8 of a two-action heal.
@export var heal_bonus: int = 0
## True for a spell that heals a living ally instead of harming a foe.
@export var heals: bool = false
## The condition a failed save leaves: "frightened" or "prone".
@export var condition: String = ""
## The shape of the spell: "" for one target, "cone" for a fan from the caster
## and "burst" for a circle. A burst rounds the picked cell, except that a heal
## burst rounds the caster.
@export var area: String = ""
## How wide a burst is, in cells. A fan reaches as far as `range_cells`.
@export var area_cells: int = 0
## True for a spell that helps an ally: it targets the caster or a friend, not a
## foe, and gives a bonus instead of harm.
@export var buffs: bool = false
## The armour class a buff adds to its target, until the fight ends.
@export var buff_ac: int = 0
## The attack roll bonus a buff adds to its target, until the fight ends.
@export var buff_attack: int = 0
## Extra damage dice for every two levels of the caster above the 1st. This is
## the cantrip heightening rule.
@export var heighten_dice: int = 0
@export var description: String = ""


## True when a hero of this tradition may cast the spell.
func in_tradition(tradition: String) -> bool:
	return tradition != "" and traditions.has(tradition)


## True for a cantrip, which never spends a slot.
func is_cantrip() -> bool:
	return rank == 0


## True for a spell that hits every fighter in a shape, not one target.
func is_area() -> bool:
	return area != ""
