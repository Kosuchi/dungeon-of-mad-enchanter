class_name PartyBuilder
extends RefCounted
## Builds a party of up to four characters from the content files (PLAN.md, M1).
##
## It holds no nodes, so the headless tests drive the real thing. The screen only
## shows what this class builds.
##
## The content files are listed by hand instead of read from the folder. An exported
## build names a text resource "human.tres.remap" in the folder listing, so a scan
## finds nothing there; a fixed path loads in the editor and in the game alike.
## `tools/content_check.gd` fails when a file in a content folder is not listed here.

const MAX_SIZE := 4
const ANCESTRY_DIR := "res://content/ancestries"
const BACKGROUND_DIR := "res://content/backgrounds"
const CLASS_DIR := "res://content/classes"
const ITEM_DIR := "res://content/items"
const FEAT_DIR := "res://content/feats"
const SPELL_DIR := "res://content/spells"

const ANCESTRIES := [
	ANCESTRY_DIR + "/dwarf.tres",
	ANCESTRY_DIR + "/elf.tres",
	ANCESTRY_DIR + "/gnome.tres",
	ANCESTRY_DIR + "/goblin.tres",
	ANCESTRY_DIR + "/halfling.tres",
	ANCESTRY_DIR + "/human.tres",
]
const BACKGROUNDS := [
	BACKGROUND_DIR + "/acolyte.tres",
	BACKGROUND_DIR + "/criminal.tres",
	BACKGROUND_DIR + "/entertainer.tres",
	BACKGROUND_DIR + "/farmhand.tres",
	BACKGROUND_DIR + "/guard.tres",
	BACKGROUND_DIR + "/hunter.tres",
	BACKGROUND_DIR + "/scholar.tres",
	BACKGROUND_DIR + "/soldier.tres",
]
const CLASSES := [
	CLASS_DIR + "/alchemist.tres",
	CLASS_DIR + "/barbarian.tres",
	CLASS_DIR + "/bard.tres",
	CLASS_DIR + "/champion.tres",
	CLASS_DIR + "/cleric.tres",
	CLASS_DIR + "/druid.tres",
	CLASS_DIR + "/fighter.tres",
	CLASS_DIR + "/monk.tres",
	CLASS_DIR + "/ranger.tres",
	CLASS_DIR + "/rogue.tres",
	CLASS_DIR + "/sorcerer.tres",
	CLASS_DIR + "/wizard.tres",
]
## Every item in the folder: weapons, armour, shields, gear, potions, scrolls,
## magic and treasure. The party pickers keep the kind they ask for, so a potion
## never shows up as a weapon.
const ITEMS := [
	ITEM_DIR + "/acid_flask.tres",
	ITEM_DIR + "/alchemists_fire.tres",
	ITEM_DIR + "/armor_potency_rune.tres",
	ITEM_DIR + "/backpack.tres",
	ITEM_DIR + "/bag_of_holding.tres",
	ITEM_DIR + "/belt_pouch.tres",
	ITEM_DIR + "/brass_urn.tres",
	ITEM_DIR + "/chain_mail.tres",
	ITEM_DIR + "/chalk.tres",
	ITEM_DIR + "/climbing_kit.tres",
	ITEM_DIR + "/cloak_of_elvenkind.tres",
	ITEM_DIR + "/crowbar.tres",
	ITEM_DIR + "/dagger.tres",
	ITEM_DIR + "/elixir_of_life.tres",
	ITEM_DIR + "/full_plate.tres",
	ITEM_DIR + "/gold_ring.tres",
	ITEM_DIR + "/greater_striking_rune.tres",
	ITEM_DIR + "/greataxe.tres",
	ITEM_DIR + "/greatsword.tres",
	ITEM_DIR + "/half_plate.tres",
	ITEM_DIR + "/healers_toolkit.tres",
	ITEM_DIR + "/holy_water.tres",
	ITEM_DIR + "/ivory_statuette.tres",
	ITEM_DIR + "/lantern.tres",
	ITEM_DIR + "/leather_armor.tres",
	ITEM_DIR + "/longbow.tres",
	ITEM_DIR + "/longsword.tres",
	ITEM_DIR + "/mace.tres",
	ITEM_DIR + "/manacles.tres",
	ITEM_DIR + "/oil.tres",
	ITEM_DIR + "/pearl.tres",
	ITEM_DIR + "/potency_rune.tres",
	ITEM_DIR + "/potion_of_healing.tres",
	ITEM_DIR + "/rapier.tres",
	ITEM_DIR + "/rations.tres",
	ITEM_DIR + "/ring_of_protection.tres",
	ITEM_DIR + "/repair_kit.tres",
	ITEM_DIR + "/rope.tres",
	ITEM_DIR + "/ruby.tres",
	ITEM_DIR + "/scale_mail.tres",
	ITEM_DIR + "/scroll_of_fear.tres",
	ITEM_DIR + "/scroll_of_heal.tres",
	ITEM_DIR + "/shortsword.tres",
	ITEM_DIR + "/silver_necklace.tres",
	ITEM_DIR + "/smokestick.tres",
	ITEM_DIR + "/spear.tres",
	ITEM_DIR + "/staff.tres",
	ITEM_DIR + "/staff_of_healing.tres",
	ITEM_DIR + "/steel_shield.tres",
	ITEM_DIR + "/striking_rune.tres",
	ITEM_DIR + "/studded_leather.tres",
	ITEM_DIR + "/thieves_toolkit.tres",
	ITEM_DIR + "/torch.tres",
	ITEM_DIR + "/wand_of_magic_missile.tres",
	ITEM_DIR + "/waterskin.tres",
	ITEM_DIR + "/wooden_shield.tres",
	ITEM_DIR + "/ale.tres",
	ITEM_DIR + "/bedroll.tres",
	ITEM_DIR + "/brass_candlestick.tres",
	ITEM_DIR + "/greater_healing_potion.tres",
	ITEM_DIR + "/halberd.tres",
	ITEM_DIR + "/handaxe.tres",
	ITEM_DIR + "/iron_spikes.tres",
	ITEM_DIR + "/lesser_healing_potion.tres",
	ITEM_DIR + "/old_coin.tres",
	ITEM_DIR + "/scroll_of_magic_missile.tres",
	ITEM_DIR + "/scroll_of_shield.tres",
	ITEM_DIR + "/scroll_of_soothe.tres",
	ITEM_DIR + "/silver_cup.tres",
	ITEM_DIR + "/stew.tres",
	ITEM_DIR + "/tinderbox.tres",
	ITEM_DIR + "/warhammer.tres",
	ITEM_DIR + "/whetstone.tres",
]

## Every spell in the folder. Spells.SPELLS holds the same list for the rules.
const SPELLS := [
	SPELL_DIR + "/bless.tres",
	SPELL_DIR + "/burning_hands.tres",
	SPELL_DIR + "/daze.tres",
	SPELL_DIR + "/divine_lance.tres",
	SPELL_DIR + "/electric_arc.tres",
	SPELL_DIR + "/fear.tres",
	SPELL_DIR + "/grease.tres",
	SPELL_DIR + "/guidance.tres",
	SPELL_DIR + "/heal.tres",
	SPELL_DIR + "/mage_armor.tres",
	SPELL_DIR + "/magic_missile.tres",
	SPELL_DIR + "/ray_of_frost.tres",
	SPELL_DIR + "/shield.tres",
	SPELL_DIR + "/soothe.tres",
	SPELL_DIR + "/telekinetic_projectile.tres",
]

const FEATS := [
	FEAT_DIR + "/assurance.tres",
	FEAT_DIR + "/cat_fall.tres",
	FEAT_DIR + "/charming_liar.tres",
	FEAT_DIR + "/dwarven_lore.tres",
	FEAT_DIR + "/elven_lore.tres",
	FEAT_DIR + "/forager.tres",
	FEAT_DIR + "/gnome_obsession.tres",
	FEAT_DIR + "/goblin_song.tres",
	FEAT_DIR + "/halfling_luck.tres",
	FEAT_DIR + "/hobnobber.tres",
	FEAT_DIR + "/multilingual.tres",
	FEAT_DIR + "/natural_ambition.tres",
	FEAT_DIR + "/quick_identification.tres",
	FEAT_DIR + "/streetwise.tres",
]

var members: Array[Character] = []


## Every ancestry on the list, sorted by name.
static func ancestries() -> Array[AncestryData]:
	var list: Array[AncestryData] = []
	for path in ANCESTRIES:
		var data := load(path) as AncestryData
		if data != null:
			list.append(data)
	list.sort_custom(func(a: AncestryData, b: AncestryData) -> bool:
		return a.display_name < b.display_name)
	return list


## Every background on the list, sorted by name.
static func backgrounds() -> Array[BackgroundData]:
	var list: Array[BackgroundData] = []
	for path in BACKGROUNDS:
		var data := load(path) as BackgroundData
		if data != null:
			list.append(data)
	list.sort_custom(func(a: BackgroundData, b: BackgroundData) -> bool:
		return a.display_name < b.display_name)
	return list


## Every class on the list, sorted by name.
static func classes() -> Array[ClassData]:
	var list: Array[ClassData] = []
	for path in CLASSES:
		var data := load(path) as ClassData
		if data != null:
			list.append(data)
	list.sort_custom(func(a: ClassData, b: ClassData) -> bool:
		return a.display_name < b.display_name)
	return list


## Every 1st-level feat on the list, sorted by name.
static func feats() -> Array[FeatData]:
	var list: Array[FeatData] = []
	for path in FEATS:
		var data := load(path) as FeatData
		if data != null and data.level <= 1:
			list.append(data)
	list.sort_custom(func(a: FeatData, b: FeatData) -> bool:
		return a.display_name < b.display_name)
	return list


## The ancestry feats an ancestry may take at 1st level.
static func ancestry_feats(ancestry_name: String) -> Array[FeatData]:
	var list: Array[FeatData] = []
	for data in feats():
		if data.kind == "ancestry" and data.fits(ancestry_name):
			list.append(data)
	return list


## The skill feats anyone may take at 1st level.
static func skill_feats() -> Array[FeatData]:
	var list: Array[FeatData] = []
	for data in feats():
		if data.kind == "skill":
			list.append(data)
	return list


## Every item on the list that is a weapon, sorted by name.
static func weapons() -> Array[ItemData]:
	return _items_with(func(item: ItemData) -> bool:
		return Strike.parse_dice(item.damage) != Vector2i.ZERO)


## Every item on the list that is body armour, sorted by name.
static func armors() -> Array[ItemData]:
	return _items_with(func(item: ItemData) -> bool:
		return item.armor_category != "")


## Every item on the list that is a shield, sorted by name.
static func shields() -> Array[ItemData]:
	return _items_with(func(item: ItemData) -> bool:
		return item.shield_bonus > 0)


static func _items_with(keep: Callable) -> Array[ItemData]:
	var list: Array[ItemData] = []
	for path in ITEMS:
		var item := load(path) as ItemData
		if item != null and keep.call(item):
			list.append(item)
	list.sort_custom(func(a: ItemData, b: ItemData) -> bool:
		return a.display_name < b.display_name)
	return list


## Adds a hero with every ability score at 10. Returns null when the party is full.
## The caller sets ability scores on the returned hero before play.
func add(
	ancestry: AncestryData,
	background: BackgroundData,
	class_data: ClassData,
	display_name: String,
	weapon: ItemData = null,
	armor: ItemData = null,
	shield: ItemData = null,
) -> Character:
	if members.size() >= MAX_SIZE:
		return null
	var hero := Character.new()
	hero.display_name = display_name
	hero.ancestry = ancestry
	hero.background = background
	hero.class_data = class_data
	hero.weapon = weapon
	hero.worn_armor = armor
	hero.shield = shield
	# A caster starts with its spells ready, so a new hero can cast at once.
	hero.prepare()
	members.append(hero)
	return hero


## Gives every hero `amount` XP. XP never drops below 0. Returns the heroes whose
## level went up, so the caller can tell the player about them.
func award_xp(amount: int) -> Array[Character]:
	var leveled: Array[Character] = []
	for hero in members:
		var before := hero.level()
		hero.xp = maxi(hero.xp + amount, 0)
		if hero.level() > before:
			leveled.append(hero)
	return leveled


## Drops the newest hero.
func remove_last() -> void:
	if not members.is_empty():
		members.remove_at(members.size() - 1)
