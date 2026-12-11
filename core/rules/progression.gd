class_name Progression
extends RefCounted
## XP and levels (PLAN.md, section 4.1). Pure math, no nodes, no dice.
##
## Pathfinder 2e charges 1,000 XP for each level, and level 20 is the top.

const XP_PER_LEVEL := 1000
const MAX_LEVEL := 20


## Total XP needed to reach a level between 1 and MAX_LEVEL. Level 1 needs 0.
static func xp_for_level(level: int) -> int:
	return (level - 1) * XP_PER_LEVEL


## The level that `total_xp` buys, from 1 to MAX_LEVEL. Extra XP at the top is lost.
static func level_for_xp(total_xp: int) -> int:
	return clampi(total_xp / XP_PER_LEVEL + 1, 1, MAX_LEVEL)


## The proficiency bonus from XP alone: the level the XP buys, plus the rank.
## Untrained is still 0, because Stats.proficiency() says so.
static func proficiency_at(total_xp: int, rank: Stats.Rank) -> int:
	return Stats.proficiency(level_for_xp(total_xp), rank)
