extends SceneTree
## Headless test of the rules core: dice and the d20 check.
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/rules_check.gd
##
## Exit code 0 = pass, 1 = at least one wrong result.

const ANCESTRY_DIR := "res://content/ancestries"
const BACKGROUND_DIR := "res://content/backgrounds"
const CLASS_DIR := "res://content/classes"
const ITEM_DIR := "res://content/items"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_test_degrees()
	_test_natural_rolls()
	_test_dice()
	_test_ability_modifiers()
	_test_ability_build()
	_test_blessings()
	_test_boss_fights()
	_test_proficiency()
	_test_armor_class()
	_test_hit_points()
	_test_xp_and_levels()
	_test_character()
	_test_hit_points_and_levels()
	_test_bulk()
	_test_strike_damage()
	_test_party()
	_test_content()

	print("")
	if _failures == 0:
		print("RULES CHECK PASSED")
		quit(0)
	else:
		print("RULES CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _test_degrees() -> void:
	# Plain totals first, with modifier 0.
	_degree(10, 0, 10, Check.Degree.SUCCESS, "total equal to the DC is a success")
	_degree(9, 0, 10, Check.Degree.FAIL, "one under the DC is a failure")
	_degree(12, 8, 10, Check.Degree.CRIT_SUCCESS, "DC + 10 is a critical success")
	_degree(11, 8, 10, Check.Degree.SUCCESS, "one under DC + 10 is a plain success")
	_degree(5, 0, 20, Check.Degree.CRIT_FAIL, "DC - 10 or worse is a critical failure")
	_degree(11, 0, 20, Check.Degree.FAIL, "one above DC - 10 is a plain failure")


func _test_natural_rolls() -> void:
	_degree(20, 0, 25, Check.Degree.SUCCESS, "natural 20 lifts a failure to a success")
	_degree(20, 0, 20, Check.Degree.CRIT_SUCCESS, "natural 20 lifts a success to a critical")
	_degree(20, 20, 10, Check.Degree.CRIT_SUCCESS, "natural 20 cannot pass a critical success")
	_degree(1, 10, 10, Check.Degree.FAIL, "natural 1 drops a success to a failure")
	_degree(1, 0, 30, Check.Degree.CRIT_FAIL, "natural 1 cannot go under a critical failure")


func _test_dice() -> void:
	var first := Dice.new(42)
	var second := Dice.new(42)
	var same := true
	for i in 20:
		if first.d20() != second.d20():
			same = false
	_expect(same, "same seed gives the same sequence")

	var other := Dice.new(43)
	var differs := false
	var seeded := Dice.new(42)
	for i in 20:
		if seeded.d20() != other.d20():
			differs = true
	_expect(differs, "a different seed gives a different sequence")

	var zero_a := Dice.new(0)
	var zero_b := Dice.new(0)
	var zero_same := true
	for i in 20:
		if zero_a.d20() != zero_b.d20():
			zero_same = false
	_expect(zero_same, "seed 0 is a real seed, not a request for random")

	var dice := Dice.random()
	var saved_seed := dice.get_seed()
	var played: Array[int] = []
	var faces := {}
	var in_range := true
	for i in 500:
		var value := dice.d20()
		played.append(value)
		faces[value] = true
		if value < 1 or value > 20:
			in_range = false
	_expect(in_range, "500 d20 rolls stay between 1 and 20")
	_expect(faces.size() == 20, "500 d20 rolls show all 20 faces")

	var replay := Dice.new(saved_seed)
	var replayed := true
	for i in 20:
		if replay.d20() != played[i]:
			replayed = false
	_expect(replayed, "a random dice replays from its saved seed")

	var d6 := Dice.new(7)
	var six_ok := true
	for i in 200:
		var value := d6.roll(6)
		if value < 1 or value > 6:
			six_ok = false
	_expect(six_ok, "200 d6 rolls stay between 1 and 6")


func _test_ability_modifiers() -> void:
	_int(Stats.ability_modifier(10), 0, "score 10 is +0")
	_int(Stats.ability_modifier(18), 4, "score 18 is +4")
	_int(Stats.ability_modifier(8), -1, "score 8 is -1")
	_int(Stats.ability_modifier(7), -2, "score 7 rounds down to -2")
	_int(Stats.ability_modifier(1), -5, "score 1 rounds down to -5")
	_int(Stats.ability_modifier(25), 7, "score 25 is +7")


## The vault grows with depth: a tougher master, a harder court, and no ceiling.
func _test_boss_fights() -> void:
	var shallow := _fight(2)
	var middle := _fight(4)
	var six := _fight(6)
	var eight := _fight(8)
	var ten := _fight(10)
	var twelve := _fight(12)
	_expect(
		not shallow.is_empty() and not middle.is_empty() and not eight.is_empty(),
		"every depth has a boss fight",
	)
	_int(shallow.size(), 3, "the first vault holds the Simulacrum and two servants")
	_expect(
		_hp(middle) > _hp(shallow),
		"the boss fight grows with depth (%d then %d hit points)" % [_hp(shallow), _hp(middle)],
	)
	_expect(
		_hp(eight) > _hp(middle),
		"the deep fight grows again (%d then %d hit points)" % [_hp(middle), _hp(eight)],
	)
	_expect(_names(shallow) != _names(six), "the depth 6 vault does not repeat the first three foes")
	_expect(_names(six).size() > _names(shallow).size(), "the depth 6 vault brings more foes")
	# Past the last band the fight keeps growing, so a very deep vault is harder.
	_expect(
		_hp(twelve) > _hp(six),
		"a depth 12 vault is harder than a depth 6 one (%d then %d hit points)" % [_hp(six), _hp(twelve)],
	)
	_expect(
		_names(twelve).size() > _names(six).size(),
		"a depth 12 vault brings more foes (%d then %d)" % [_names(six).size(), _names(twelve).size()],
	)
	_expect(
		_hp(twelve) > _hp(ten) and _hp(ten) > _hp(eight),
		"every step down adds hit points (%d, %d, %d)" % [_hp(eight), _hp(ten), _hp(twelve)],
	)
	# The added servants are tougher too, not only more numerous.
	var weak := DungeonHistory.court_servant(6)
	var strong := DungeonHistory.court_servant(12)
	_expect(
		strong.hit_points > weak.hit_points,
		"a depth 12 servant has more hit points (%d then %d)" % [weak.hit_points, strong.hit_points],
	)
	_expect(
		strong.armor_class > weak.armor_class,
		"a depth 12 servant has a higher armour class (%d then %d)" % [weak.armor_class, strong.armor_class],
	)
	_expect(
		strong.attack_bonus > weak.attack_bonus,
		"a depth 12 servant hits harder (+%d then +%d)" % [weak.attack_bonus, strong.attack_bonus],
	)
	_expect(
		_names(shallow)[0].begins_with("Enchanter's Simulacrum")
		and _names(twelve)[0].begins_with("Enchanter's Simulacrum"),
		"the Simulacrum leads every vault",
	)
	_expect(DungeonHistory.boss_fight(3) == DungeonHistory.boss_fight(2), "a band holds one fight")
	_expect(DungeonHistory.boss_fight(5) == DungeonHistory.boss_fight(4), "the next band holds one fight")
	_expect(
		DungeonHistory.boss_fight(20) == DungeonHistory.boss_fight(6),
		"the deepest levels share the last file",
	)
	_expect(
		DungeonHistory.fights().has(DungeonHistory.boss_fight(6)),
		"the deepest fight is on the list the content check reads",
	)


## The fighters of a depth's vault.
func _fight(depth: int) -> Array[Combatant]:
	var encounter := DungeonHistory.boss_fight_data(depth)
	if encounter == null:
		var none: Array[Combatant] = []
		return none
	return encounter.fighters()


## The hit points of a fight together.
func _hp(list: Array[Combatant]) -> int:
	var total := 0
	for fighter in list:
		total += fighter.max_hit_points
	return total


## The names of the fighters in order.
func _names(list: Array[Combatant]) -> Array[String]:
	var names: Array[String] = []
	for fighter in list:
		names.append(fighter.display_name)
	return names


## A shrine blesses the party in the way of the people that raised it.
func _test_blessings() -> void:
	var choir := DungeonHistory.blessing("the Drowned Choir")
	var clan := DungeonHistory.blessing("the Ash Goblin clan")
	var wardens := DungeonHistory.blessing("the Glass Wardens")
	_int(int(choir["heal"]), 8, "the Choir's shrine heals 8 hit points")
	_expect(int(choir["heal"]) > int(clan["heal"]), "the Choir heals more than the clan")
	_int(int(clan["heal"]), 4, "the clan's shrine heals 4 hit points")
	_int(int(wardens["heal"]), 0, "the Wardens' shrine gives no healing")
	_int(int(wardens["guard"]), 2, "the Wardens' shrine sets a guard of 2")
	_expect(String(choir["word"]) != "" and String(wardens["word"]) != "", "every blessing has its own words")
	_int(int(DungeonHistory.blessing("nobody")["heal"]), 4, "an unknown people gets the plain blessing")

	var hero := Character.new()
	hero.ancestry = _by_name(PartyBuilder.ancestries(), "Human") as AncestryData
	hero.class_data = _by_name(PartyBuilder.classes(), "Fighter") as ClassData
	var plain := hero.armor_class()
	hero.guard = 2
	_int(hero.armor_class(), plain + 2, "a shrine's guard adds 2 to armour class")
	hero.guard = 0
	_int(hero.armor_class(), plain, "the guard goes away with the fight")


## The Pathfinder 2e ability score steps: ancestry, background, class, free boosts.
func _test_ability_build() -> void:
	var dwarf := _by_name(PartyBuilder.ancestries(), "Dwarf") as AncestryData
	var soldier := _by_name(PartyBuilder.backgrounds(), "Soldier") as BackgroundData
	var fighter := _by_name(PartyBuilder.classes(), "Fighter") as ClassData
	# Dwarf: +2 Con, +2 Wis, -2 Cha, one free boost. Soldier: +2 Str, +2 Dex.
	# Fighter: +2 Str. Free: Str, Dex, Con, Wis.
	var scores := AbilityBuild.scores(
		dwarf, soldier, fighter,
		["strength"],
		["strength", "dexterity", "constitution", "wisdom"],
	)
	_int(int(scores["strength"]), 18, "the ancestry, background, class and free boosts make Str 18")
	_int(int(scores["dexterity"]), 14, "the background and a free boost make Dex 14")
	_int(int(scores["constitution"]), 14, "the dwarf boost and a free boost make Con 14")
	_int(int(scores["wisdom"]), 14, "the dwarf boost and a free boost make Wis 14")
	_int(int(scores["charisma"]), 8, "the dwarf flaw takes 2 off Charisma")
	_int(int(scores["intelligence"]), 10, "a score with no boost stays at 10")

	# A boost adds 2, and the cap holds at 18.
	var high := AbilityBuild.scores(null, null, fighter, [], [
		"strength", "strength", "strength", "strength",
	])
	_int(int(high["strength"]), 18, "boosts stop at 18 at 1st level")

	# A human has two free ancestry boosts and no fixed ones.
	var human := _by_name(PartyBuilder.ancestries(), "Human") as AncestryData
	var plain := AbilityBuild.scores(human, null, null, ["strength", "constitution"], [])
	_int(int(plain["strength"]), 12, "a human free boost adds 2")
	_int(int(plain["constitution"]), 12, "the second human free boost adds 2")
	_int(int(plain["dexterity"]), 10, "a score with no boost stays at 10")

	var hero := Character.new()
	hero.ancestry = dwarf
	hero.background = soldier
	hero.class_data = fighter
	AbilityBuild.apply(
		hero, dwarf, soldier, fighter,
		["wisdom"],
		["strength", "dexterity", "constitution", "wisdom"],
	)
	_int(hero.strength, 16, "the scores land on the hero")
	_int(hero.wisdom, 16, "the ancestry free boost lands on Wisdom")
	_int(hero.charisma, 8, "the flaw lands on the hero")


func _test_proficiency() -> void:
	_int(Stats.proficiency(5, Stats.Rank.UNTRAINED), 0, "untrained adds nothing at level 5")
	_int(Stats.proficiency(1, Stats.Rank.TRAINED), 3, "trained at level 1 is +3")
	_int(Stats.proficiency(5, Stats.Rank.EXPERT), 9, "expert at level 5 is +9")
	_int(Stats.proficiency(10, Stats.Rank.MASTER), 16, "master at level 10 is +16")
	_int(Stats.proficiency(20, Stats.Rank.LEGENDARY), 28, "legendary at level 20 is +28")


func _test_armor_class() -> void:
	# +3 Dex, trained at level 1.
	_int(Stats.armor_class(3, 3), 16, "unarmoured AC is 16")
	# Leather: +1 item bonus and no Dex cap, so the whole +3 counts.
	_int(Stats.armor_class(3, 3, {"item_bonus": 1}), 17, "armour without a Dex cap keeps full Dex")
	# Chain mail: +4 item bonus, Dex cap +1, so +3 Dex counts as +1 only.
	_int(Stats.armor_class(3, 3, {"item_bonus": 4, "dex_cap": 1}), 18, "armour caps the Dex bonus")
	_int(Stats.armor_class(3, 3, {"item_bonus": 4, "dex_cap": 1}, 2), 20, "a raised shield adds 2")
	_int(Stats.armor_class(0, 3, {"item_bonus": 5, "dex_cap": 0}), 18, "plate ignores the Dex bonus")


func _test_hit_points() -> void:
	# Fighter: 10 HP a level, human ancestry 8 HP, +2 Con.
	_int(Stats.max_hit_points(8, 10, 2, 1), 20, "level 1 fighter has 20 HP")
	_int(Stats.max_hit_points(8, 10, 2, 5), 68, "level 5 fighter has 68 HP")
	# Wizard: 6 HP a level, -1 Con.
	_int(Stats.max_hit_points(8, 6, -1, 1), 13, "level 1 wizard has 13 HP")
	_int(Stats.max_hit_points(8, 6, -1, 2), 18, "level 2 wizard gains class HP + Con")


func _test_xp_and_levels() -> void:
	_int(Progression.xp_for_level(1), 0, "level 1 needs 0 XP")
	_int(Progression.xp_for_level(2), 1000, "level 2 needs 1000 XP")
	_int(Progression.xp_for_level(5), 4000, "level 5 needs 4000 XP")
	_int(Progression.xp_for_level(20), 19000, "level 20 needs 19000 XP")

	_int(Progression.level_for_xp(0), 1, "0 XP is level 1")
	_int(Progression.level_for_xp(999), 1, "999 XP is still level 1")
	_int(Progression.level_for_xp(1000), 2, "1000 XP is level 2")
	_int(Progression.level_for_xp(4999), 5, "4999 XP is level 5")
	_int(Progression.level_for_xp(18999), 19, "18999 XP is still level 19")
	_int(Progression.level_for_xp(19000), 20, "19000 XP is level 20")
	_int(Progression.level_for_xp(50000), 20, "extra XP stops at level 20")
	_int(Progression.level_for_xp(-500), 1, "negative XP is level 1")

	_int(Progression.proficiency_at(0, Stats.Rank.TRAINED), 3, "trained at 0 XP is +3")
	_int(Progression.proficiency_at(1000, Stats.Rank.TRAINED), 4, "trained at 1000 XP is +4")
	_int(Progression.proficiency_at(3700, Stats.Rank.EXPERT), 8, "expert at 3700 XP is +8")


func _test_character() -> void:
	var hero := _hero("human", "fighter")
	_int(hero.dexterity_modifier(), 2, "14 Dexterity is +2")
	_int(hero.constitution_modifier(), 2, "14 Constitution is +2")
	_int(hero.armor_proficiency(), 3, "trained armour at level 1 is +3")
	_int(hero.armor_class(), 15, "unarmoured fighter AC is 15")

	hero.worn_armor = _item("chain_mail.tres")
	_int(hero.armor_class(), 18, "chain mail with +2 Dex gives AC 18")

	hero.shield = _item("steel_shield.tres")
	_int(hero.armor_class(), 20, "a raised shield adds 2")

	hero.xp = Progression.xp_for_level(5)
	_int(hero.level(), 5, "4000 XP makes a level 5 fighter")


## Level, maximum HP and damage travel together.
func _test_hit_points_and_levels() -> void:
	var hero := _hero("human", "fighter")
	_int(hero.level(), 1, "0 XP is level 1")
	_int(hero.current_hit_points(), 20, "a fresh fighter has 20 of 20 HP")

	hero.take_damage(5)
	_int(hero.current_hit_points(), 15, "5 damage leaves 15 HP")

	hero.xp = Progression.xp_for_level(5)
	_int(hero.max_hit_points(), 68, "the level up raises the maximum to 68")
	_int(hero.current_hit_points(), 63, "the level up keeps the 5 damage")

	hero.take_damage(100)
	_int(hero.current_hit_points(), 0, "damage past the maximum stops at 0")


## A character built from the .tres files, not from values written in this test.
func _hero(ancestry_file: String, class_file: String) -> Character:
	var hero := Character.new()
	hero.ancestry = load(ANCESTRY_DIR.path_join(ancestry_file + ".tres")) as AncestryData
	hero.class_data = load(CLASS_DIR.path_join(class_file + ".tres")) as ClassData
	hero.dexterity = 14
	hero.constitution = 14
	return hero


## An item loaded from its .tres file.
func _item(file_name: String) -> ItemData:
	return load(ITEM_DIR.path_join(file_name)) as ItemData


func _items(file_names: Array) -> Array[ItemData]:
	var list: Array[ItemData] = []
	for file_name in file_names:
		list.append(_item(file_name))
	return list


func _test_party() -> void:
	var ancestries := PartyBuilder.ancestries()
	_int(ancestries.size(), 6, "six ancestries to choose from")
	_expect(ancestries[0].display_name == "Dwarf", "ancestries are sorted by name")

	var classes := PartyBuilder.classes()
	_int(classes.size(), 12, "twelve classes to choose from")
	_expect(classes[0].display_name == "Alchemist", "classes are sorted by name")

	var weapons := PartyBuilder.weapons()
	_int(weapons.size(), 13, "thirteen weapons to choose from")
	_int(PartyBuilder.armors().size(), 6, "six suits of armour to choose from")
	_int(PartyBuilder.shields().size(), 2, "two shields to choose from")
	_int(PartyBuilder.backgrounds().size(), 8, "eight backgrounds to choose from")
	_expect(PartyBuilder.backgrounds()[0].display_name == "Acolyte", "backgrounds are sorted by name")

	var human := _by_name(ancestries, "Human") as AncestryData
	var fighter := _by_name(classes, "Fighter") as ClassData

	var builder := PartyBuilder.new()
	var hero := builder.add(human, null, fighter, "Anya", _item("longsword.tres"))
	_expect(hero != null, "a human fighter can be added")
	if hero == null:
		return
	_int(hero.armor_class(), 13, "a human fighter starts at AC 13")
	_int(hero.max_hit_points(), 18, "a human fighter starts with 18 HP")
	_int(hero.strike_damage(Dice.new(11)), Dice.new(11).roll(8), "the longsword deals 1d8 with 10 Strength")

	# Ability scores set while creating a hero change that hero's numbers.
	var strong := builder.add(human, null, fighter, "Borin", _item("longsword.tres"))
	strong.strength = 16
	strong.dexterity = 14
	strong.constitution = 14
	_int(strong.armor_class(), 15, "14 Dexterity on a fighter is AC 15")
	_int(strong.max_hit_points(), 20, "14 Constitution on a human fighter is 20 HP")
	_int(strong.strike_damage(Dice.new(11)), Dice.new(11).roll(8) + 3, "16 Strength adds 3 to the longsword")

	builder.add(human, null, fighter, "Cael")
	builder.add(human, null, fighter, "Dara")
	_int(builder.members.size(), 4, "four heroes fit in a party")
	_expect(builder.add(human, null, fighter, "Eve") == null, "a fifth hero is refused")
	_int(builder.members.size(), 4, "the refused hero is not in the party")

	builder.remove_last()
	_int(builder.members.size(), 3, "take back drops the newest hero")

	# XP can be awarded in the game, not only in tests.
	var fenn := builder.add(human, null, fighter, "Fenn")
	var leveled := builder.award_xp(1000)
	_int(leveled.size(), builder.members.size(), "1000 XP lifts every hero in the party")
	_expect(leveled.has(fenn), "the new hero is in the level up list")
	_int(fenn.level(), 2, "Fenn is level 2")
	_expect(builder.award_xp(0).is_empty(), "0 XP levels nobody")


func _test_strike_damage() -> void:
	var longsword := _item("longsword.tres")
	var eight := Dice.new(11).roll(8)
	_int(Strike.damage(Dice.new(11), longsword, 0), eight, "1d8 rolls one die and adds nothing")

	var knife := Dice.new(21).roll(4)
	_int(Strike.damage(Dice.new(21), _item("dagger.tres"), 4), knife + 4, "Strength +4 is added to 1d4")

	_int(Strike.damage(Dice.new(5), longsword, -10), 0, "a weak hit stops at 0, it does not heal")

	# Through a character, with its own Strength score.
	var hero := _hero("human", "fighter")
	hero.strength = 16
	hero.weapon = longsword
	_int(hero.strike_damage(Dice.new(11)), eight + 3, "a 16 Strength fighter adds 3 to 1d8")


func _test_bulk() -> void:
	var none: Array[ItemData] = []
	_int(Bulk.total_tenths(none), 0, "no items is 0 Bulk")
	_int(Bulk.total_tenths(_items(["chain_mail.tres"])), 20, "chain mail is 20 tenths (2 Bulk)")
	_int(Bulk.total_tenths(_items(["dagger.tres"])), 1, "a dagger is 1 tenth (light Bulk)")

	var daggers: Array[ItemData] = []
	for i in 10:
		daggers.append(_item("dagger.tres"))
	_int(Bulk.total_tenths(daggers), 10, "ten light items are exactly 10 tenths")

	_int(Bulk.limit_tenths(0), 50, "Strength +0 carries 50 tenths (5 Bulk)")
	_int(Bulk.limit_tenths(4), 90, "Strength +4 carries 90 tenths (9 Bulk)")
	_int(Bulk.limit_tenths(-1), 40, "Strength -1 carries 40 tenths (4 Bulk)")

	_expect(not Bulk.is_encumbered(50, 0), "exactly at the limit is not encumbered")
	_expect(Bulk.is_encumbered(51, 0), "one tenth over the limit is encumbered")


## An item is exactly one kind, and that kind has the fields it needs. Every item
## has a price and a description, so a shop can sell it and name it. A shop item
## (gear, potion, scroll, magic, treasure) carries no combat fields at all.
func _is_clear_item(item: ItemData) -> bool:
	if item == null or item.display_name == "" or item.description == "":
		return false
	if item.price_cp <= 0:
		return false
	if item.kind != "":
		if not ItemData.KINDS.has(item.kind):
			return false
		return item.armor_category == "" and item.shield_bonus == 0 and item.damage == ""
	var is_armour := item.armor_category != ""
	var is_shield := item.shield_bonus != 0
	var is_weapon := item.damage != ""
	if int(is_armour) + int(is_shield) + int(is_weapon) != 1:
		return false
	if is_armour:
		return not item.armor_stats.is_empty()
	if is_shield:
		return item.shield_bonus > 0
	return Strike.parse_dice(item.damage) != Vector2i.ZERO


func _test_content() -> void:
	var ancestries := _load_dir(ANCESTRY_DIR)
	_int(ancestries.size(), 6, "six ancestry files on disk")
	for res in ancestries:
		var data := res as AncestryData
		_expect(
			data != null and data.display_name != "" and data.hit_points > 0,
			"%s loads with a name and hit points" % res.resource_path.get_file(),
		)

	var backgrounds := _load_dir(BACKGROUND_DIR)
	_int(backgrounds.size(), 8, "eight background files on disk")
	for res in backgrounds:
		var data := res as BackgroundData
		_expect(
			data != null and data.display_name != "" and data.text != "" and data.boosts.size() == 2,
			"%s loads with a name, a text and two boosts" % res.resource_path.get_file(),
		)

	var classes := _load_dir(CLASS_DIR)
	_int(classes.size(), 12, "twelve class files on disk")
	for res in classes:
		var data := res as ClassData
		var known := data != null
		if data != null:
			for category in data.armor_ranks:
				if not Stats.Rank.has(String(data.armor_ranks[category]).to_upper()):
					known = false
		_expect(
			data != null and data.display_name != "" and data.hit_points > 0 and known,
			"%s loads with a name, hit points and known rank names" % res.resource_path.get_file(),
		)

	var item_files := 0
	for file in DirAccess.get_files_at(ITEM_DIR):
		if file.ends_with(".tres"):
			item_files += 1
	var items := _load_dir(ITEM_DIR)
	_int(items.size(), item_files, "every item file on disk loads (%d files)" % item_files)
	_expect(item_files >= 50, "the item catalogue has at least fifty files (%d)" % item_files)
	for res in items:
		var data := res as ItemData
		_expect(
			_is_clear_item(data),
			"%s is exactly one kind and complete" % res.resource_path.get_file(),
		)

	# The check must reject a mixed item, not just pass the good files.
	var mixed := ItemData.new()
	mixed.display_name = "Mixed"
	mixed.armor_category = "medium"
	mixed.damage = "1d8"
	mixed.price_cp = 100
	mixed.description = "A test item."
	_expect(not _is_clear_item(mixed), "a mixed item is rejected")

	var mixed_kind := ItemData.new()
	mixed_kind.display_name = "Mixed kind"
	mixed_kind.kind = "gear"
	mixed_kind.damage = "1d8"
	mixed_kind.price_cp = 100
	mixed_kind.description = "A test item."
	_expect(not _is_clear_item(mixed_kind), "a gear item with a weapon field is rejected")

	var unknown_kind := ItemData.new()
	unknown_kind.display_name = "Unknown"
	unknown_kind.kind = "spaceship"
	unknown_kind.price_cp = 100
	unknown_kind.description = "A test item."
	_expect(not _is_clear_item(unknown_kind), "an unknown kind is rejected")

	var no_price := ItemData.new()
	no_price.display_name = "Free"
	no_price.damage = "1d6"
	no_price.description = "A test item."
	_expect(not _is_clear_item(no_price), "an item with no price is rejected")

	var no_text := ItemData.new()
	no_text.display_name = "Silent"
	no_text.damage = "1d6"
	no_text.price_cp = 100
	_expect(not _is_clear_item(no_text), "an item with no description is rejected")

	# A damage string that is not "XdY" would crash Strike.damage() in combat.
	for bad in ["", "1d", "d8", "8", "1d8+2", "1dd8", "0d8"]:
		var broken := ItemData.new()
		broken.display_name = "Broken " + bad
		broken.damage = bad
		broken.price_cp = 100
		broken.description = "A test item."
		_expect(not _is_clear_item(broken), "damage \"%s\" is rejected" % bad)

	var fine := ItemData.new()
	fine.display_name = "Fine"
	fine.damage = "2d6"
	fine.price_cp = 100
	fine.description = "A test item."
	_expect(_is_clear_item(fine), "damage \"2d6\" is accepted")

	# The rule the files must prove: a wizard is untrained in medium armour, so
	# chain mail gives its item bonus only: 10 + 1 Dex (capped) + 4 + 0 = 15.
	var wizard := _hero("human", "wizard")
	wizard.worn_armor = _item("chain_mail.tres")
	_int(wizard.max_hit_points(), 16, "human wizard from disk has 16 HP")
	_int(wizard.armor_class(), 15, "wizard untrained in medium armour gets 15")


## The entry with a display name, or null.
func _by_name(list: Array, wanted: String) -> Resource:
	for data in list:
		if data.display_name == wanted:
			return data
	return null


func _load_dir(dir_path: String) -> Array[Resource]:
	var found: Array[Resource] = []
	for file in DirAccess.get_files_at(dir_path):
		if file.ends_with(".tres"):
			found.append(load(dir_path.path_join(file)))
	return found


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _degree(die: int, modifier: int, dc: int, want: int, label: String) -> void:
	var result := Check.resolve(die, modifier, dc)
	if result.degree == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (die %d + %d vs DC %d = %d, want degree %d, got %d)" % [
			label, die, modifier, dc, result.total, want, result.degree,
		])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
