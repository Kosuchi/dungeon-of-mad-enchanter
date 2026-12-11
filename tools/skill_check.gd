extends SceneTree
## Checks the skills, the forge and the runes.
##
## Run headless: godot --headless --path . --script res://tools/skill_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const CREATE := preload("res://scenes/menus/char_create.tscn")
const MAIN := preload("res://scenes/main.tscn")
const PARTY := "user://skill_check_party.json"
const WALLET := "user://skill_check_town.json"

const LONGSWORD := "res://content/items/longsword.tres"
const LEATHER := "res://content/items/leather_armor.tres"
const STRIKING := "res://content/items/striking_rune.tres"
const GREATER := "res://content/items/greater_striking_rune.tres"
const POTENCY := "res://content/items/potency_rune.tres"
const ARMOR_RUNE := "res://content/items/armor_potency_rune.tres"
const REPAIR_KIT := "res://content/items/repair_kit.tres"
const DAGGER := "res://content/items/dagger.tres"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	_test_skills()
	_test_crafting()
	_test_runes()
	_test_perception()
	_test_stealth()
	await _test_screen()
	await _test_search_action()
	await _test_forge_in_bag()
	_clear()
	print("")
	if _failures == 0:
		print("SKILL CHECK PASSED")
		quit(0)
	else:
		print("SKILL CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## The skill list, the ranks the background and the class give, and the modifier.
func _test_skills() -> void:
	_expect(Skills.NAMES.size() == 17, "there are 17 skills (%d)" % Skills.NAMES.size())
	var abilities := ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
	var sound := true
	for skill in Skills.NAMES:
		if not Skills.known(skill) or not abilities.has(String(Skills.ABILITY.get(skill, ""))):
			sound = false
	_expect(sound, "every skill works from a real ability score")
	_expect(Skills.known(Skills.PERCEPTION), "Perception is on the list")

	var soldier := _hero("Soldier", "Fighter", LONGSWORD)
	_expect(Skills.rank(soldier, "Athletics") == Stats.Rank.TRAINED, "a soldier is trained in Athletics")
	_expect(Skills.rank(soldier, "Intimidation") == Stats.Rank.TRAINED, "a soldier is trained in Intimidation")
	_expect(Skills.rank(soldier, "Stealth") == Stats.Rank.UNTRAINED, "a soldier is not trained in Stealth")
	_expect(Skills.rank(soldier, "Perception") == Stats.Rank.TRAINED, "every hero is trained in Perception")
	var alchemist := _hero("Scholar", "Alchemist", LONGSWORD)
	_expect(Skills.rank(alchemist, "Crafting") == Stats.Rank.TRAINED, "an alchemist is trained in Crafting")
	_expect(Skills.rank(soldier, "Crafting") == Stats.Rank.UNTRAINED, "a fighter is not trained in Crafting")

	# Intelligence 16 is +3, and trained at 1st level is +3 more.
	alchemist.intelligence = 16
	_expect(Skills.modifier(alchemist, "Crafting") == 6, "trained Crafting with Int 16 is +6 (%+d)" % Skills.modifier(alchemist, "Crafting"))
	soldier.intelligence = 16
	_expect(Skills.modifier(soldier, "Crafting") == 3, "untrained Crafting with Int 16 is +3 (%+d)" % Skills.modifier(soldier, "Crafting"))
	alchemist.xp = 1000
	_expect(Skills.modifier(alchemist, "Crafting") == 7, "a level raises a trained skill (%+d)" % Skills.modifier(alchemist, "Crafting"))
	_expect(Skills.modifier(soldier, "Crafting") == 3, "a level does not raise an untrained skill")
	var trained := Skills.trained(alchemist)
	_expect(trained.has("Crafting") and trained.has("Perception"), "the trained list holds the class and Perception")

	var check := Skills.check(soldier, "Athletics", 10, Dice.new(7))
	_expect(
		check["total"] == int(check["die"]) + Skills.modifier(soldier, "Athletics"),
		"a skill check adds the modifier (%d)" % check["total"],
	)


## The forge: the recipes, the materials and the Crafting check.
func _test_crafting() -> void:
	var recipes := Crafting.recipes()
	_expect(recipes.size() >= 10, "the forge has ten or more recipes (%d)" % recipes.size())
	var sound := true
	var cheapest := 0
	for recipe in recipes:
		var item := load(String(recipe["item"])) as ItemData
		if item == null or Crafting.cost(recipe) <= 0 or int(recipe["dc"]) <= 0:
			sound = false
		if cheapest == 0 or Crafting.cost(recipe) < cheapest:
			cheapest = Crafting.cost(recipe)
	_expect(sound, "every recipe names an item, a DC and a material cost")
	_expect(Crafting.cost(recipes[0]) == cheapest, "the recipes come cheapest first")
	var dagger := _recipe("res://content/items/dagger.tres")
	_expect(Crafting.cost(dagger) == 10, "a dagger costs 10 cp in materials (%d)" % Crafting.cost(dagger))

	var smith := _hero("Scholar", "Alchemist", LONGSWORD)
	smith.intelligence = 40
	var purse := Purse.new(1000)
	var made := Crafting.craft(smith, dagger, purse, Dice.new(5))
	_expect(bool(made.get("made", false)), "a good Crafting roll makes the dagger")
	_expect(purse.copper == 990, "the materials leave the purse (%d cp left)" % purse.copper)
	_expect(String(made.get("path", "")) == "res://content/items/dagger.tres", "the dagger is the item that came out")

	var poor := Purse.new(5)
	var short := Crafting.craft(smith, dagger, poor, Dice.new(5))
	_expect(not bool(short.get("done", true)), "a short purse cannot start the work")
	_expect(poor.copper == 5, "a short purse keeps its coin")

	var clumsy := _hero("Scholar", "Fighter", LONGSWORD)
	clumsy.intelligence = 1
	var lost := Purse.new(30000)
	var failed := Crafting.craft(clumsy, _recipe(GREATER), lost, Dice.new(5))
	_expect(not bool(failed.get("made", true)), "a bad Crafting roll makes nothing")
	_expect(lost.copper == 30000 - Crafting.cost(_recipe(GREATER)), "a failure loses the materials")

	var master := _hero("Scholar", "Alchemist", LONGSWORD)
	master.intelligence = 100
	var rich := Purse.new(1000)
	var crit := Crafting.craft(master, dagger, rich, Dice.new(5))
	_expect(int(crit.get("degree", 0)) == Check.Degree.CRIT_SUCCESS, "a huge roll is a critical success")
	_expect(not crit.has("refund"), "a critical success pays no coin back")
	_expect(rich.copper == 990, "the materials leave the purse on a critical success too (%d cp)" % rich.copper)


## The runes: what they add to the attack roll, the damage and the armour class.
func _test_runes() -> void:
	var striking := _item(STRIKING)
	_expect(Equipment.slot_of(striking) == Equipment.Slot.RUNE, "a rune is a rune, not gear")
	var hero := _hero("Soldier", "Fighter", LONGSWORD)
	hero.worn_armor = _item(LEATHER)
	hero.strength = 16
	var attack_before := hero.strike_attack()
	var ac_before := hero.armor_class()
	_expect(Equipment.apply_rune(hero, striking), "a striking rune goes on a weapon")
	_expect(hero.strike_dice() == "2d8", "a striking longsword rolls 2d8 (%s)" % hero.strike_dice())
	var dice := Dice.new(11)
	var expected := dice.roll(8) + dice.roll(8) + hero.strike_modifier()
	_expect(hero.strike_damage(Dice.new(11)) == expected, "a striking strike rolls two dice (%d)" % expected)
	_expect(not Equipment.apply_rune(hero, striking), "a second striking rune does nothing")
	_expect(Equipment.apply_rune(hero, _item(GREATER)), "a greater striking rune goes over a striking one")
	_expect(hero.strike_dice() == "3d8", "a greater striking longsword rolls 3d8 (%s)" % hero.strike_dice())
	_expect(not Equipment.apply_rune(hero, striking), "a weaker rune never lowers the weapon")

	_expect(Equipment.apply_rune(hero, _item(POTENCY)), "a potency rune goes on a weapon")
	_expect(hero.strike_attack() == attack_before + 1, "a potency rune adds 1 to hit (%+d)" % (hero.strike_attack() - attack_before))
	_expect(Equipment.apply_rune(hero, _item(ARMOR_RUNE)), "an armour potency rune goes on armour")
	_expect(hero.armor_class() == ac_before + 1, "an armour potency rune adds 1 to armour class")

	var bare := _hero("Soldier", "Fighter", "")
	_expect(not Equipment.apply_rune(bare, _item(POTENCY)), "a potency rune needs a weapon")
	_expect(not Equipment.apply_rune(bare, _item(ARMOR_RUNE)), "an armour potency rune needs armour")

	# The fight uses the runes too.
	var fighter := Combatant.hero(hero)
	_expect(fighter.damage_dice == "3d8", "a fight rolls the runed dice (%s)" % fighter.damage_dice)
	_expect(fighter.attack_bonus == hero.strike_attack(), "a fight rolls the runed attack bonus")

	# The runes live in the party file.
	SaveGame.save_party([hero], PARTY)
	var loaded := SaveGame.new()
	loaded.load_party(PARTY)
	_expect(loaded.members.size() == 1, "the party file loads")
	if loaded.members.size() == 1:
		var back := loaded.members[0]
		_expect(back.weapon_potency == 1 and back.weapon_striking == 2 and back.armor_potency == 1, "the runes come back from the file")
		_expect(back.strike_dice() == "3d8", "the loaded hero still rolls 3d8")


## The party screen: a rune in the bag is etched on a hero, and the row shows it.
func _test_screen() -> void:
	var hero := _hero("Soldier", "Fighter", LONGSWORD)
	hero.display_name = "Borin"
	SaveGame.save_party([hero], PARTY)
	var wallet := TownSave.new()
	wallet.purse = Purse.new(0)
	wallet.stash = [STRIKING]
	wallet.write(WALLET)

	var view: Node = CREATE.instantiate()
	view.save_path = PARTY
	view.town_path = WALLET
	root.add_child(view)
	await process_frame
	view._use(STRIKING, 0, "Etch")
	await process_frame
	var etched: Character = view._builder.members[0]
	_expect(etched.weapon_striking == 1, "the bag etches the rune on the hero")
	var after := TownSave.new()
	after.load_town(WALLET)
	_expect(after.stash.is_empty(), "the rune leaves the bag")
	var roster: VBoxContainer = view.get_node("%Roster")
	var row := (roster.get_child(0) as Label).text
	_expect(row.contains("Strike 2d8"), "the roster shows the runed strike (%s)" % row)
	_expect(row.contains("Longsword striking"), "the roster shows the rune on the weapon")
	_expect(row.contains("Trained: "), "the roster shows the trained skills")
	view.queue_free()
	await process_frame


## Perception: a search of the room finds a hidden cache.
func _test_perception() -> void:
	_expect(Search.dc(0) == 14, "a first-level room has DC 14 (%d)" % Search.dc(0))
	_expect(Search.dc(2) == 16, "a third-level room has DC 16 (%d)" % Search.dc(2))
	var cache := Search.coins(0, 1234, 2)
	_expect(cache > 0, "a cache holds coin (%d cp)" % cache)
	_expect(Search.coins(0, 1234, 2) == cache, "the same room hides the same cache")
	_expect(Search.coins(0, 1234, 3) != cache, "another room hides another cache")

	var scout := _hero("Hunter", "Ranger", LONGSWORD)
	scout.wisdom = 40
	var found := Search.search(scout, 0, 2, 1234, Dice.new(9))
	_expect(int(found["copper"]) == cache * 2, "a huge Perception roll finds twice the coin (%d)" % int(found["copper"]))
	_expect(String(found["text"]).contains("loose stone"), "the search line names the cache")

	var plain := _hero("Soldier", "Fighter", LONGSWORD)
	plain.wisdom = 10
	var miss := Search.search(plain, 10, 1, 1234, Dice.new(9))
	_expect(int(miss["copper"]) == 0, "a failed search finds nothing")
	_expect(String(miss["text"]).contains("Nothing"), "a failed search says so")
	_expect(Search.best_eye([plain, scout]) == scout, "the best Perception does the search")


## Stealth: a sneaky party acts first in round 1.
func _test_stealth() -> void:
	var rogue := _hero("Criminal", "Rogue", LONGSWORD)
	rogue.dexterity = 40
	var party: Array[Combatant] = [Combatant.hero(rogue)]
	var foes: Array[Combatant] = [Combatant.monster("Goblin", 6, 15, 12, 5, "1d6", 1, 5)]
	_expect(Stealth.dc_of(foes) == 15, "the foes' Perception DC is 10 plus their Perception (%d)" % Stealth.dc_of(foes))

	# The DC comes from Perception, not from the attack bonus.
	var blind: Array[Combatant] = [Combatant.monster("Blind Ooze", 12, 8, 6, 20, "1d8", 2, -2)]
	_expect(Stealth.dc_of(blind) == 10, "a blind foe is easy to sneak past (%d)" % Stealth.dc_of(blind))
	var goblin := load("res://content/creatures/goblin_warrior.tres") as CreatureData
	_expect(goblin.perception == 4, "the goblin warrior has Perception +4 (%d)" % goblin.perception)
	var goblin_fighter := Combatant.from_creature(goblin)
	_expect(goblin_fighter.perception == 4, "a fight carries the creature's Perception")
	_expect(Stealth.dc_of([goblin_fighter]) == 14, "the goblin's Perception DC is 14 (%d)" % Stealth.dc_of([goblin_fighter]))
	var hero_fighter := Combatant.hero(rogue)
	_expect(
		hero_fighter.perception == Skills.modifier(rogue, Skills.PERCEPTION),
		"a hero's Perception comes from its skills (%+d)" % hero_fighter.perception,
	)
	var files := DirAccess.get_files_at("res://content/creatures")
	var all_set := true
	for file_name in files:
		if not String(file_name).ends_with(".tres"):
			continue
		var creature := load("res://content/creatures/" + String(file_name)) as CreatureData
		if creature == null or creature.perception == 0:
			all_set = false
	_expect(all_set, "every creature file sets a Perception (%d files)" % files.size())
	var sneak := Stealth.attempt(party, foes, Dice.new(3))
	_expect(bool(sneak.get("surprise", false)), "a sneaky party gets the first turn")
	_expect(String(sneak.get("text", "")).contains("acts first"), "the sneak line says the party acts first")

	var battle := Battle.new()
	battle.add(party[0], Vector2i(0, 0))
	battle.add(foes[0], Vector2i(9, 0))
	battle.start(Dice.new(3))
	_expect(battle.surprise, "a fight starts with the party's surprise")
	_expect(battle.encounter.order[0].team == Combatant.TEAM_PARTY, "the first turn belongs to a hero")
	_expect(battle.encounter.order[battle.encounter.order.size() - 1].team == Combatant.TEAM_ENEMY, "every foe comes after every hero")

	# A clumsy party against a watchful foe gets no surprise.
	var clumsy := _hero("Soldier", "Fighter", LONGSWORD)
	clumsy.dexterity = 1
	var loud: Array[Combatant] = [Combatant.hero(clumsy)]
	var watchful: Array[Combatant] = [Combatant.monster("Guard", 20, 18, 12, 20, "1d8", 0, 20)]
	var heard := Stealth.attempt(loud, watchful, Dice.new(3))
	_expect(not bool(heard.get("surprise", true)), "a clumsy party is heard")
	var plain_fight := Battle.new()
	plain_fight.add(loud[0], Vector2i(0, 0))
	plain_fight.add(watchful[0], Vector2i(9, 0))
	plain_fight.start(Dice.new(3))
	_expect(not plain_fight.surprise, "a heard party gets no surprise")


## The dungeon: F searches the room, and the coin lands in the purse once.
func _test_search_action() -> void:
	var scout := _hero("Hunter", "Ranger", LONGSWORD)
	scout.display_name = "Anya"
	scout.wisdom = 100
	SaveGame.save_party([scout], PARTY)
	var wallet := TownSave.new()
	wallet.purse = Purse.new(0)
	wallet.write(WALLET)
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var explore: Node = main.get_node("%ExploreView")
	explore.party_path = PARTY
	explore.town_path = WALLET
	explore._search()
	await process_frame
	var after := TownSave.new()
	after.load_town(WALLET)
	_expect(after.purse.copper > 0, "a search puts coin in the purse (%d cp)" % after.purse.copper)
	var first := after.purse.copper
	explore._search()
	await process_frame
	after.load_town(WALLET)
	_expect(after.purse.copper == first, "a room is searched once")
	main.queue_free()
	await process_frame


## The party screen: a toolkit in the bag shows the forge, and a hero crafts there
## with the same Crafting check the smith's counter rolls.
func _test_forge_in_bag() -> void:
	var smith := _hero("Scholar", "Alchemist", LONGSWORD)
	smith.display_name = "Vess"
	# Int 100 keeps the roll a success even on a natural 1, so the test is steady.
	smith.intelligence = 100
	SaveGame.save_party([smith], PARTY)
	var wallet := TownSave.new()
	wallet.purse = Purse.new(1000)
	wallet.stash = [REPAIR_KIT]
	wallet.write(WALLET)

	var view: Node = CREATE.instantiate()
	view.save_path = PARTY
	view.town_path = WALLET
	root.add_child(view)
	await process_frame
	var bag: VBoxContainer = view.get_node("%Bag")
	var texts: Array[String] = []
	_collect_text(bag, texts)
	_expect(texts.has("Work the forge: a toolkit in the bag is enough."), "the bag shows the forge")
	var listed := false
	for text in texts:
		if text.begins_with("Dagger - Crafting against DC 14"):
			listed = true
	_expect(listed, "the forge lists the recipes")

	view._craft(_recipe(DAGGER), 0)
	await process_frame
	var after := TownSave.new()
	after.load_town(WALLET)
	# 10 cp of materials, and a critical success gives half of them back.
	_expect(
		after.purse.copper >= 990 and after.purse.copper <= 995,
		"the materials leave the purse (%d cp)" % after.purse.copper,
	)
	_expect(after.stash.has(DAGGER), "the dagger lands in the bag")
	view.queue_free()
	await process_frame

	# Without a toolkit the forge is gone, and a craft refuses.
	var bare := TownSave.new()
	bare.purse = Purse.new(1000)
	bare.write(WALLET)
	var second: Node = CREATE.instantiate()
	second.save_path = PARTY
	second.town_path = WALLET
	root.add_child(second)
	await process_frame
	var empty := TownSave.new()
	empty.load_town(WALLET)
	_expect(not second._has_toolkit(empty), "no toolkit, no forge")
	second._craft(_recipe(DAGGER), 0)
	await process_frame
	after.load_town(WALLET)
	_expect(after.purse.copper == 1000, "no toolkit, no craft (%d cp)" % after.purse.copper)
	second.queue_free()
	await process_frame


## Every label text under a node, so a row inside a box still counts.
func _collect_text(node: Node, into: Array[String]) -> void:
	for child in node.get_children():
		if child is Label:
			into.append((child as Label).text)
		_collect_text(child, into)


func _recipe(path: String) -> Dictionary:
	for recipe in Crafting.RECIPES:
		if String(recipe["item"]) == path:
			return recipe
	return {}


func _hero(background: String, wanted_class: String, weapon: String) -> Character:
	var builder := PartyBuilder.new()
	var backgrounds := PartyBuilder.backgrounds().filter(
		func(data: BackgroundData) -> bool: return data.display_name == background
	)
	var classes := PartyBuilder.classes().filter(
		func(data: ClassData) -> bool: return data.display_name == wanted_class
	)
	return builder.add(
		PartyBuilder.ancestries()[0],
		backgrounds[0] if not backgrounds.is_empty() else PartyBuilder.backgrounds()[0],
		classes[0] if not classes.is_empty() else PartyBuilder.classes()[0],
		"Test",
		_item(weapon) if weapon != "" else null,
	)


func _item(path: String) -> ItemData:
	return load(path) as ItemData


func _clear() -> void:
	for path in [PARTY, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
