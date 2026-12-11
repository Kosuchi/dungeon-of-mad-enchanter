class_name RoomData
extends Resource
## One room of the dungeon (PLAN.md, M4). Data only, no rules.
##
## The room's name and text, and the fight waiting in it. A quiet room leaves
## `encounter` empty.
##
## .tres files go in content/dungeon/level_1/ or content/dungeon/level_2/.

@export var display_name: String = ""
@export var text: String = ""
## The fight that starts when the party walks in, or null for a quiet room.
@export var encounter: EncounterData = null
## Who holds the room, from the history of a deep level. Empty for a hand-made
## room.
@export var holder: String = ""
## What the room holds beyond its fight: "trap", "treasure", "shrine", "home",
## "workshop", "trade", "guardroom" or "boss". Empty for a plain room.
@export var event: String = ""
