class_name Check
extends RefCounted
## One d20 check with Pathfinder 2e degrees of success (PLAN.md, section 4.1).
##
## resolve() holds the whole rule and takes the die face as an argument, so a test
## can feed it a 1, a 20 or any other face without touching the random generator.

enum Degree { CRIT_FAIL, FAIL, SUCCESS, CRIT_SUCCESS }


## Rolls a d20 and resolves it. Returns {"die": int, "total": int, "degree": int}.
static func roll(dice: Dice, modifier: int, dc: int) -> Dictionary:
	return resolve(dice.d20(), modifier, dc)


## total = die + modifier. Beat the DC = success, beat it by 10+ = critical success,
## miss it by 10+ = critical failure. A natural 20 moves the result one step up,
## a natural 1 one step down.
static func resolve(die: int, modifier: int, dc: int) -> Dictionary:
	var total := die + modifier
	var degree: int = _degree(total, dc)
	if die == 20:
		degree = mini(degree + 1, Degree.CRIT_SUCCESS)
	elif die == 1:
		degree = maxi(degree - 1, Degree.CRIT_FAIL)
	return {"die": die, "total": total, "degree": degree}


static func _degree(total: int, dc: int) -> int:
	if total >= dc + 10:
		return Degree.CRIT_SUCCESS
	if total >= dc:
		return Degree.SUCCESS
	if total <= dc - 10:
		return Degree.CRIT_FAIL
	return Degree.FAIL
