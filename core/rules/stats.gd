class_name Stats
extends RefCounted
## Derived character numbers (PLAN.md, section 4.1).
##
## Pure math: scores in, numbers out. No nodes, no data files, no dice.

## Pathfinder 2e proficiency ranks. Each rank is a bonus on top of the level.
## Untrained adds nothing at all, not even the level.
enum Rank { UNTRAINED, TRAINED, EXPERT, MASTER, LEGENDARY }

const RANK_BONUS := {
	Rank.UNTRAINED: 0,
	Rank.TRAINED: 2,
	Rank.EXPERT: 4,
	Rank.MASTER: 6,
	Rank.LEGENDARY: 8,
}


## (score - 10) / 2, rounded down. Score 10 is +0, score 8 is -1, score 1 is -5.
static func ability_modifier(score: int) -> int:
	return floori((score - 10) / 2.0)


## Level + rank bonus. Untrained is always 0, whatever the level.
static func proficiency(level: int, rank: Rank) -> int:
	if rank == Rank.UNTRAINED:
		return 0
	return level + RANK_BONUS[rank]


## AC = 10 + Dex modifier + armour item bonus + proficiency + shield.
##
## `armor` is empty when there is no armour. It has two optional keys:
##   "item_bonus" (int, default 0)         the armour's own bonus to AC
##   "dex_cap"    (int, default no limit)  the largest Dex bonus the armour allows
## With no armour there is no cap, so the full Dex modifier counts.
static func armor_class(
	dex_modifier: int,
	proficiency_bonus: int,
	armor: Dictionary = {},
	shield_bonus: int = 0,
) -> int:
	var item_bonus: int = armor.get("item_bonus", 0)
	var dex: int = mini(dex_modifier, armor.get("dex_cap", dex_modifier))
	return 10 + dex + item_bonus + proficiency_bonus + shield_bonus


## 1st level: ancestry HP + class HP + Con modifier.
## Each level after the 1st: class HP + Con modifier.
static func max_hit_points(ancestry_hp: int, class_hp: int, con_modifier: int, level: int) -> int:
	return ancestry_hp + class_hp + con_modifier + (level - 1) * (class_hp + con_modifier)
