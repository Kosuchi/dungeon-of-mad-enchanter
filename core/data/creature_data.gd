class_name CreatureData
extends Resource
## One creature (PLAN.md, M4). Data only, no rules.
##
## The numbers are the ones a Combatant needs, so a fight can be built from a file
## instead of constants in a scene.
##
## .tres files go in content/creatures/.

@export var display_name: String = ""
@export var hit_points: int = 1
@export var armor_class: int = 10
## The ability score, not the modifier: the Combatant works out the modifier.
@export var dexterity: int = 10
@export var attack_bonus: int = 0
## The Perception modifier, not the DC. Stealth.dc_of adds 10 to it, so a watchful
## creature is harder to sneak past. Every creature file sets it.
@export var perception: int = 0
## The three saving throws. A spell that asks for a save rolls these against the
## spell DC of the caster.
@export var fortitude: int = 0
@export var reflex: int = 0
@export var will: int = 0
## The spells and spell-like abilities the creature casts, by spell file path.
## Each one works once in a fight and needs no slot.
@export var spells: Array = []
## The DC of those spells. 0 means the creature casts none.
@export var spell_dc: int = 0
## Damage dice, for example "1d6".
@export var damage: String = "1d4"
@export var damage_modifier: int = 0
## What the party earns for putting this creature down.
@export var xp_value: int = 0
## The picture on the battle board. Empty means the stand-in monster picture.
@export var icon: Texture2D = null
