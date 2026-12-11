class_name Spells
extends RefCounted
## The spell list, the slots and the heightening rule (PLAN.md, section 4.3).
## Pure: no nodes, no dice.
##
## A hero knows every spell of its class tradition. A prepared caster (cleric,
## wizard) readies them at rest, and a spontaneous caster (sorcerer) casts from
## its whole list; for now both hold the same list, so a rest can fill the slots
## without a choosing screen. A cantrip grows one damage die for every two levels
## of the caster above the 1st, as Pathfinder 2e heightens it. A spell of a rank
## grows a die every two levels above the level its rank arrived.

const SPELL_DIR := "res://content/spells"
## The highest spell rank the game has: the 1st, the 2nd and the 3rd.
const MAX_RANK := 3
## Every spell in the folder, by hand, as PartyBuilder does for its content: an
## exported build lists "file.tres.remap", so a folder scan finds nothing.
const SPELLS := [
	SPELL_DIR + "/acid_arrow.tres",
	SPELL_DIR + "/acid_splash.tres",
	SPELL_DIR + "/bless.tres",
	SPELL_DIR + "/burning_hands.tres",
	SPELL_DIR + "/chill_touch.tres",
	SPELL_DIR + "/daze.tres",
	SPELL_DIR + "/divine_lance.tres",
	SPELL_DIR + "/electric_arc.tres",
	SPELL_DIR + "/fear.tres",
	SPELL_DIR + "/fireball.tres",
	SPELL_DIR + "/forbidding_ward.tres",
	SPELL_DIR + "/grease.tres",
	SPELL_DIR + "/guidance.tres",
	SPELL_DIR + "/harm.tres",
	SPELL_DIR + "/heal.tres",
	SPELL_DIR + "/heal_burst.tres",
	SPELL_DIR + "/heroism.tres",
	SPELL_DIR + "/mage_armor.tres",
	SPELL_DIR + "/magic_missile.tres",
	SPELL_DIR + "/magic_weapon.tres",
	SPELL_DIR + "/produce_flame.tres",
	SPELL_DIR + "/ray_of_frost.tres",
	SPELL_DIR + "/searing_light.tres",
	SPELL_DIR + "/shield.tres",
	SPELL_DIR + "/shocking_grasp.tres",
	SPELL_DIR + "/soothe.tres",
	SPELL_DIR + "/spiritual_weapon.tres",
	SPELL_DIR + "/telekinetic_projectile.tres",
	SPELL_DIR + "/web.tres",
]


## Every spell on the list, sorted by rank and then by name.
static func all() -> Array[SpellData]:
	var list: Array[SpellData] = []
	for path in SPELLS:
		var spell := load(path) as SpellData
		if spell != null:
			list.append(spell)
	list.sort_custom(func(a: SpellData, b: SpellData) -> bool:
		if a.rank != b.rank:
			return a.rank < b.rank
		return a.display_name < b.display_name)
	return list


## The spells a tradition holds, sorted as `all()` sorts them.
static func for_tradition(tradition: String) -> Array[SpellData]:
	var list: Array[SpellData] = []
	for spell in all():
		if spell.in_tradition(tradition):
			list.append(spell)
	return list


## The spells a tradition holds, by their file paths, for the party file.
static func paths_for(tradition: String) -> Array[String]:
	var paths: Array[String] = []
	for spell in for_tradition(tradition):
		paths.append(spell.resource_path)
	return paths


## The spell with this name, or null.
static func by_name(spell_name: String) -> SpellData:
	for spell in all():
		if spell.display_name == spell_name:
			return spell
	return null


## The spell with this file path, or null.
static func from_path(path: String) -> SpellData:
	for spell in all():
		if spell.resource_path == path:
			return spell
	return null


## The level a caster first holds a rank: the 1st rank at the 1st level, the 2nd
## at the 3rd and the 3rd at the 5th, as a full caster gains a rank every other
## level.
static func rank_level(rank: int) -> int:
	return maxi(2 * rank - 1, 1)


## Slots of one rank a caster has in a day: two at the level the rank arrives,
## three a level later, four at the level after that. A caster below the rank's
## level has none.
static func slots_for(level: int, rank: int) -> int:
	if rank < 1 or rank > MAX_RANK:
		return 0
	var arrives := rank_level(rank)
	if level < arrives:
		return 0
	return mini(2 + (level - arrives + 1) / 2, 4)


## Extra damage dice a caster of this level adds: one die for every two levels
## above the 1st, or above the level the spell's rank arrived. A cantrip at the
## 1st level, and a spell at the level of its rank, roll their base dice only.
static func heightened_dice(spell: SpellData, level: int) -> int:
	if spell == null or spell.heighten_dice <= 0:
		return 0
	var from := 1 if spell.is_cantrip() else rank_level(spell.rank)
	return spell.heighten_dice * maxi(level - from, 0) / 2
