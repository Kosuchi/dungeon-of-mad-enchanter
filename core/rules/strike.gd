class_name Strike
extends RefCounted
## Damage for one weapon hit (PLAN.md, section 4.1). Pure math, no nodes.
##
## A Strike deals the weapon's damage dice plus the Strength modifier. The result
## is never below 0: a weak hit does nothing, it does not heal.

## Reads damage notation such as "1d8" and returns Vector2i(count, sides).
## Anything that is not XdY with both numbers above 0 returns Vector2i.ZERO, so
## the item tests can reject a typo before combat ever rolls it.
static func parse_dice(notation: String) -> Vector2i:
	if notation.count("d") != 1:
		return Vector2i.ZERO
	var parts := notation.split("d", false)
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	var count := int(parts[0])
	var sides := int(parts[1])
	if count < 1 or sides < 1:
		return Vector2i.ZERO
	return Vector2i(count, sides)


## Damage from the weapon's dice plus the ability modifier of the strike (Strength,
## or the better of Strength and Dexterity for a finesse strike). A hero with no
## weapon in hand strikes with `unarmed`, which is 1d4 unless a class feature raises
## the fist. `dice_count` repeats the dice, which is what a striking rune does.
static func damage(
	dice: Dice,
	weapon: ItemData,
	strength_modifier: int,
	unarmed: String = "1d4",
	dice_count: int = 1,
) -> int:
	var roll := parse_dice(unarmed if weapon == null else weapon.damage)
	var total := 0
	for i in roll.x * maxi(dice_count, 1):
		total += dice.roll(roll.y)
	return maxi(total + strength_modifier, 0)
