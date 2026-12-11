class_name BackgroundData
extends Resource
## One background (PLAN.md, M1). Data only, no rules.
##
## A background is the life a hero had before the adventure. It gives two ability
## boosts, and the two go to different scores. AbilityBuild applies them.
##
## .tres files go in content/backgrounds/.

@export var display_name: String = ""
## The two ability scores this background boosts, by their lower-case name.
@export var boosts: Array = []
## The two skills the background trains, by name. Skills.rank reads this.
@export var trained_skills: Array = []
## One line about the life it stands for.
@export var text: String = ""
