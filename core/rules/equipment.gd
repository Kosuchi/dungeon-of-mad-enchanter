class_name Equipment
extends RefCounted
## What a bag item does to a hero (PLAN.md, M4).
##
## A weapon goes in the hand, armour on the back and a shield on the arm, and a
## potion is drunk. Pure rules: the caller moves the coin, the bag and the file.
## One item belongs to one slot, so the same item can never fill two. Armour that
## the class does not train is still allowed, but over_trained() says so, so the
## player hears a warning.

enum Slot { NONE, WEAPON, ARMOR, SHIELD, POTION, RUNE }


## The slot an item fills. NONE for gear, treasure and anything else that is not
## worn, drunk or etched.
static func slot_of(item: ItemData) -> int:
	if item == null:
		return Slot.NONE
	if item.rune_kind != "":
		return Slot.RUNE
	if item.kind == "potion" and item.heal > 0:
		return Slot.POTION
	if item.damage != "":
		return Slot.WEAPON
	if item.armor_category != "":
		return Slot.ARMOR
	if item.shield_bonus > 0:
		return Slot.SHIELD
	return Slot.NONE


## True when the item can be worn: a weapon, armour or a shield.
static func can_wear(item: ItemData) -> bool:
	var slot := slot_of(item)
	return slot == Slot.WEAPON or slot == Slot.ARMOR or slot == Slot.SHIELD


## True when the hero's class gives no training in the armour's category. Any hero
## may still wear it, as in Pathfinder 2e, but the class adds no armour training,
## so the caller warns the player.
static func over_trained(hero: Character, item: ItemData) -> bool:
	if slot_of(item) != Slot.ARMOR or hero.class_data == null:
		return false
	return hero.class_data.armor_rank(item.armor_category) == Stats.Rank.UNTRAINED


## Puts the item on the hero and hands back what it replaced, so the caller can put
## the old piece in the bag. Null when the hero carried nothing in that slot.
static func equip(hero: Character, item: ItemData) -> ItemData:
	var old: ItemData = null
	match slot_of(item):
		Slot.WEAPON:
			old = hero.weapon
			hero.weapon = item
		Slot.ARMOR:
			old = hero.worn_armor
			hero.worn_armor = item
		Slot.SHIELD:
			old = hero.shield
			hero.shield = item
		_:
			return null
	return old


## Takes the piece in `slot` off the hero and hands it back, so the caller can put
## it in the bag and another hero can take it. Null when the slot is empty.
static func take_off(hero: Character, slot: int) -> ItemData:
	if hero == null:
		return null
	var old: ItemData = null
	match slot:
		Slot.WEAPON:
			old = hero.weapon
			hero.weapon = null
		Slot.ARMOR:
			old = hero.worn_armor
			hero.worn_armor = null
		Slot.SHIELD:
			old = hero.shield
			hero.shield = null
	return old


## The hero puts on the bag item at `index`, and the piece it replaces goes back
## in the bag at the same place. False, with nothing moved, when the item cannot
## be worn. The caller saves the party and the bag.
static func wear_from_bag(hero: Character, bag: Array[String], index: int) -> bool:
	if hero == null or index < 0 or index >= bag.size():
		return false
	var item := load(bag[index]) as ItemData
	if item == null or not can_wear(item):
		return false
	bag.remove_at(index)
	var old := equip(hero, item)
	if old != null and old.resource_path != "":
		bag.insert(index, old.resource_path)
	return true


## What a rune adds, in words, for the bag row.
static func rune_note(item: ItemData) -> String:
	match item.rune_kind:
		"weapon_potency":
			return "+%d to hit" % item.rune_value
		"striking":
			return "%d more damage dice" % item.rune_value
		"armor_potency":
			return "+%d armour class" % item.rune_value
		_:
			return "no enchantment"


## Etches a rune on the hero's gear. A potency rune needs a weapon in hand, an
## armour potency rune needs armour on the back, and a striking rune needs a
## weapon. A rune never goes down: a weaker rune of the same kind does nothing.
## Returns true when the hero's numbers changed, so the caller keeps the rune only
## on a true.
static func apply_rune(hero: Character, item: ItemData) -> bool:
	if hero == null or item == null:
		return false
	match item.rune_kind:
		"weapon_potency":
			if hero.weapon == null or hero.weapon_potency >= item.rune_value:
				return false
			hero.weapon_potency = item.rune_value
		"striking":
			if hero.weapon == null or hero.weapon_striking >= item.rune_value:
				return false
			hero.weapon_striking = item.rune_value
		"armor_potency":
			if hero.worn_armor == null or hero.armor_potency >= item.rune_value:
				return false
			hero.armor_potency = item.rune_value
		_:
			return false
	return true


## Drinks a potion and heals up to the damage the hero has taken. Returns the hit
## points healed; 0 means the potion was not drunk, so it stays in the bag.
static func drink(hero: Character, item: ItemData) -> int:
	if slot_of(item) != Slot.POTION:
		return 0
	var healed := mini(item.heal, hero.damage_taken)
	hero.damage_taken -= healed
	return healed
