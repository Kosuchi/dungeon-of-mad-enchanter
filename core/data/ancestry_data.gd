class_name AncestryData
extends Resource
## One ancestry (PLAN.md, section 4.3). Data only, no rules.
##
## The boosts and flaws are Pathfinder 2e ability score changes: a boost adds 1
## to a score, a flaw takes 1 away, and a score never passes 18 at 1st level.
## AbilityBuild applies them.
##
## .tres files go in content/ancestries/.

@export var display_name: String = ""
@export var hit_points: int = 8
## Ability scores this ancestry boosts, by their lower-case name.
@export var boosts: Array = []
## Ability scores this ancestry lowers, by their lower-case name.
@export var flaws: Array = []
## Free boosts the ancestry grants on top of the named ones.
@export var free_boosts: int = 1
