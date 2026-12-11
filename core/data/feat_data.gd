class_name FeatData
extends Resource
## One ancestry or skill feat (PLAN.md, M4). Data only, no rules.
##
## Pathfinder 2e gives a 1st-level hero one ancestry feat and one skill feat. The
## text is the rules sentence the player reads; the game keeps the feat on the hero
## so the roster, the save file and a later skill system all know it.
##
## .tres files go in content/feats/.

@export var display_name: String = ""

## "ancestry" or "skill".
@export var kind: String = ""

## Ancestry feats only: the ancestry that may take the feat. Empty means any
## ancestry may.
@export var ancestry: String = ""

## The level the feat needs. Every feat here is 1st level.
@export var level: int = 1

## The rules sentence, in the words Pathfinder 2e uses.
@export var text: String = ""


## True when this hero's ancestry may take the feat.
func fits(ancestry_name: String) -> bool:
	return ancestry == "" or ancestry == ancestry_name
