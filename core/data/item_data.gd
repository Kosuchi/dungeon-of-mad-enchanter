class_name ItemData
extends Resource
## One item (PLAN.md, section 4.3). Data only, no rules.
##
## An item is exactly one kind, and each kind sets only its own fields:
##   armour  -> kind "", armor_category and armor_stats
##   shield  -> kind "", shield_bonus above 0
##   weapon  -> kind "", damage
##   other   -> kind "gear", "potion", "scroll", "magic" or "treasure", and no
##              combat fields at all
## The item tests in tools/rules_check.gd enforce that, so a half-written or
## mixed-up file fails the run instead of loading quietly.
##
## Every item has a price in copper pieces, so a shop can sell it, and a
## description, so a shop can name it on the counter.
##
## .tres files go in content/items/.

## The kinds of item that are not a weapon, a shield or body armour.
const KINDS := ["gear", "potion", "scroll", "magic", "treasure"]

@export var display_name: String = ""

## "" for a weapon, a shield or body armour, else one of KINDS.
@export var kind: String = ""

## What a shop asks for it, in copper pieces. 1 gp = 100 cp and 1 sp = 10 cp, so
## every price is a whole number.
@export var price_cp: int = 0

## One line the shop shows under the name.
@export var description: String = ""

## Potion only. Hit points it mends.
@export var heal: int = 0

## Armour only. "" for anything that is not body armour, else "light", "medium"
## or "heavy".
@export var armor_category: String = ""
## Armour only. Handed straight to Stats.armor_class: "item_bonus" and an optional
## "dex_cap". No "dex_cap" key means the armour does not limit the Dex bonus.
@export var armor_stats: Dictionary = {}

## Shield only. The bonus applies while the shield is raised.
@export var shield_bonus: int = 0

## Weapon only. Damage dice, for example "1d8".
@export var damage: String = ""

## Weapon only. True for a weapon that shoots, such as a bow. Only such a weapon
## can make a ranged Strike, so a sword cannot hit a foe six cells away.
@export var ranged: bool = false

## Weapon only. A finesse weapon strikes with the better of Strength and
## Dexterity: a dagger, a rapier and a shortsword are finesse in Pathfinder 2e.
@export var finesse: bool = false

## Gear only. True for a toolkit. A toolkit in the bag lets a hero work the forge
## from the party screen, with the same Crafting check the smith's counter rolls.
@export var toolkit: bool = false

## Rune only. What the rune does when it is etched on gear: "weapon_potency"
## adds to the attack roll, "striking" adds a damage die, and "armor_potency"
## adds to armour class. Empty for everything that is not a rune.
@export var rune_kind: String = ""

## Rune only. The size of the rune: 1 for the first potency rune, 2 for a greater
## striking rune, which adds two damage dice.
@export var rune_value: int = 1

## Bulk, for every kind of item. 0.1 is light Bulk, 1 or 2 is normal Bulk.
@export var bulk: float = 0.0
