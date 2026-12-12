class_name Sheet
extends RefCounted
## One hero's character sheet as text (PLAN.md, M7).
##
## Stats, skills, talents, spells and the gear in hand, in the words the player
## reads. Pure: one Character in, text out, so a check can read a sheet headless.

## How many skills share one line before the list wraps to the next.
const SKILLS_PER_LINE := 4


## The whole sheet for one hero, a line at a time.
static func text(hero: Character) -> String:
	if hero == null:
		return "There is no hero here."
	var lines: Array[String] = [
		heading(hero),
		"Experience %d, next level at %d. Hit points %d of %d. Armour class %d."
		% [
			hero.xp,
			Progression.xp_for_level(mini(hero.level() + 1, Progression.MAX_LEVEL)),
			hero.current_hit_points(),
			hero.max_hit_points(),
			hero.armor_class(),
		],
		"Saves Fortitude %s, Reflex %s, Will %s. Perception %s."
		% [
			signed(hero.saving_throw("fortitude")),
			signed(hero.saving_throw("reflex")),
			signed(hero.saving_throw("will")),
			signed(Skills.modifier(hero, Skills.PERCEPTION)),
		],
		"",
		"Abilities",
		abilities_line(hero),
		"",
		"Skills",
		skills_text(hero),
		"",
		"Talents",
		talents_text(hero),
		"",
		"Spells",
		spells_text(hero),
	]
	return "\n".join(lines)


## The line the loot sheet shows over the bag: what the fallen left, so the party can
## hand each thing to a hero at once. The tail fits the drop: only a weapon, armour or
## shield offers Equip, coin alone goes to the purse.
static func loot_text(copper: int, items: Array[String]) -> String:
	var parts: Array[String] = []
	var goods := 0
	var wearable := false
	if copper > 0:
		parts.append(Treasure.coins_text(copper))
	for path in items:
		var item := load(path) as ItemData
		if item == null:
			continue
		parts.append(item.display_name)
		goods += 1
		wearable = wearable or Equipment.can_wear(item)
	if parts.is_empty():
		return ""
	var tail := "Press Drop to leave it."
	if goods == 0:
		tail = "The coins go to the purse."
	elif wearable:
		tail = "Equip it, or press Drop to leave it."
	return "The fallen left %s. %s" % [Loot.list_text(parts), tail]


## The line over the sheet: the name, the ancestry and the class.
static func heading(hero: Character) -> String:
	if hero == null:
		return ""
	var ancestry := "no ancestry" if hero.ancestry == null else hero.ancestry.display_name
	var job := "no class" if hero.class_data == null else hero.class_data.display_name
	return "%s - %s %s %d" % [hero.display_name, ancestry, job, hero.level()]


## The gear the hero wears, with the numbers it gives, one line a slot.
static func gear_text(hero: Character) -> String:
	if hero == null:
		return ""
	var lines: Array[String] = [
		"Weapon   %s" % _weapon_text(hero),
		"Armour   %s" % _armour_text(hero),
		"Shield   %s" % _shield_text(hero),
	]
	var runes := runes_text(hero)
	if runes != "":
		lines.append("Runes    %s" % runes)
	lines.append(
		"Strike   %s to hit, %s damage"
		% [signed(hero.strike_attack()), hero.strike_dice()]
	)
	return "\n".join(lines)


## The talents, one line each: the name, the kind and the rules sentence.
static func talents_text(hero: Character) -> String:
	if hero.feats.is_empty():
		return "No feat yet."
	var lines: Array[String] = []
	for feat in hero.feats:
		lines.append("%s (%s): %s" % [feat.display_name, feat.kind, feat.text])
	return "\n".join(lines)


## The spells by rank, with the slots left today. A hero with no tradition casts
## none.
static func spells_text(hero: Character) -> String:
	if not hero.is_caster():
		return "No spells: this class casts none."
	var spells := hero.ready_spells()
	if spells.is_empty():
		return "No spell is ready."
	var cantrips: Array[String] = []
	var ranks := {}
	for spell in spells:
		if spell.rank <= 0:
			cantrips.append(spell.display_name)
		else:
			var key := spell.rank
			if not ranks.has(key):
				ranks[key] = []
			ranks[key].append(spell.display_name)
	var lines: Array[String] = []
	if not cantrips.is_empty():
		lines.append("Cantrips: %s." % ", ".join(cantrips))
	var numbers: Array = ranks.keys()
	numbers.sort()
	for rank in numbers:
		lines.append(
			"Rank %d (%d of %d left): %s."
			% [
				int(rank),
				int(hero.slots.get(rank, 0)),
				hero.max_slots(int(rank)),
				", ".join(ranks[rank]),
			]
		)
	return "\n".join(lines)


## The six scores with their modifiers: "Str +2 (14)".
static func abilities_line(hero: Character) -> String:
	var parts: Array[String] = []
	var names := [
		["Str", hero.strength],
		["Dex", hero.dexterity],
		["Con", hero.constitution],
		["Int", hero.intelligence],
		["Wis", hero.wisdom],
		["Cha", hero.charisma],
	]
	for pair in names:
		parts.append("%s %s (%d)" % [pair[0], signed(Stats.ability_modifier(int(pair[1]))), int(pair[1])])
	return "  ".join(parts)


## Every skill with its modifier, marked "T" when the hero is trained in it.
static func skills_text(hero: Character) -> String:
	var lines: Array[String] = []
	var line: Array[String] = []
	for skill in Skills.NAMES:
		var mark := " T" if Skills.rank(hero, skill) != Stats.Rank.UNTRAINED else ""
		line.append("%s %s%s" % [skill, signed(Skills.modifier(hero, skill)), mark])
		if line.size() >= SKILLS_PER_LINE:
			lines.append(", ".join(line))
			line = []
	if not line.is_empty():
		lines.append(", ".join(line))
	return "\n".join(lines)


## A number with its sign, as the sheet shows it: "+2", "+0", "-1".
static func signed(value: int) -> String:
	return "+%d" % value if value >= 0 else str(value)


static func _weapon_text(hero: Character) -> String:
	if hero.weapon == null:
		return "Empty hand (%s)" % hero.unarmed_dice()
	var notes: Array[String] = []
	if hero.weapon_potency > 0:
		notes.append("+%d to hit" % hero.weapon_potency)
	if hero.weapon_striking > 0:
		notes.append("striking")
	var tail := "" if notes.is_empty() else " (%s)" % ", ".join(notes)
	return "%s%s" % [hero.weapon.display_name, tail]


static func _armour_text(hero: Character) -> String:
	if hero.worn_armor == null:
		return "None"
	var bonus := int(hero.worn_armor.armor_stats.get("item_bonus", 0))
	var tail := "" if bonus == 0 else " (+%d armour class)" % bonus
	if hero.armor_potency > 0:
		tail += " (rune +%d)" % hero.armor_potency
	return "%s%s" % [hero.worn_armor.display_name, tail]


static func _shield_text(hero: Character) -> String:
	if hero.shield == null:
		return "None"
	return "%s (+%d)" % [hero.shield.display_name, hero.shield.shield_bonus]


## The runes on the hero's gear, in words. Empty when nothing is etched.
static func runes_text(hero: Character) -> String:
	var parts: Array[String] = []
	if hero.weapon_potency > 0:
		parts.append("+%d weapon potency" % hero.weapon_potency)
	if hero.weapon_striking > 0:
		parts.append("striking %d" % hero.weapon_striking)
	if hero.armor_potency > 0:
		parts.append("+%d armour potency" % hero.armor_potency)
	return ", ".join(parts)
