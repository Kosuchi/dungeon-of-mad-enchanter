extends SceneTree
## Checks the ancestry and skill feats, and the finesse strike rule.
##
## Run headless: godot --headless --path . --script res://tools/feat_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const CREATE := preload("res://scenes/menus/char_create.tscn")
const PARTY := "user://feat_check_party.json"
const WALLET := "user://feat_check_town.json"

const DAGGER := "res://content/items/dagger.tres"
const RAPIER := "res://content/items/rapier.tres"
const SHORTSWORD := "res://content/items/shortsword.tres"
const LONGSWORD := "res://content/items/longsword.tres"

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
	_test_catalogue()
	_test_finesse()
	_test_fist()
	await _test_screen()
	_clear()
	print("")
	if _failures == 0:
		print("FEAT CHECK PASSED")
		quit(0)
	else:
		print("FEAT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## The list: one ancestry feat an ancestry, and the 1st-level skill feats.
func _test_catalogue() -> void:
	var all := PartyBuilder.feats()
	_expect(all.size() >= 14, "the game carries the 1st-level feats (%d)" % all.size())
	var complete := true
	for feat in all:
		if feat.display_name == "" or feat.text == "" or feat.level > 1:
			complete = false
	_expect(complete, "every feat has a name, rules text and level 1")
	var ancestries := ["Dwarf", "Elf", "Gnome", "Goblin", "Halfling", "Human"]
	var one_each := true
	for ancestry in ancestries:
		var list := PartyBuilder.ancestry_feats(ancestry)
		if list.size() != 1:
			one_each = false
	_expect(one_each, "each ancestry has one feat to take")
	var dwarf := PartyBuilder.ancestry_feats("Dwarf")
	_expect(
		not dwarf.is_empty() and dwarf[0].display_name == "Dwarven Lore",
		"a dwarf takes Dwarven Lore",
	)
	var elf := PartyBuilder.ancestry_feats("Elf")
	_expect(
		not elf.is_empty() and elf[0].display_name == "Elven Lore",
		"an elf takes Elven Lore, not the dwarf one",
	)
	var skills := PartyBuilder.skill_feats()
	_expect(skills.size() >= 8, "there are eight or more skill feats (%d)" % skills.size())
	var kinds_ok := true
	for feat in skills:
		if feat.kind != "skill":
			kinds_ok = false
	_expect(kinds_ok, "every skill feat is a skill feat")


## Finesse: the better of Strength and Dexterity, for a finesse weapon and for a
## monk's unarmed strike.
func _test_finesse() -> void:
	var hero := _hero("Fighter", DAGGER)
	hero.strength = 10
	hero.dexterity = 16
	_expect(hero.strike_modifier() == 3, "a dagger with Dex 16 strikes at +3 (%+d)" % hero.strike_modifier())
	hero.weapon = _item(RAPIER)
	_expect(hero.strike_modifier() == 3, "a rapier is finesse too")
	hero.weapon = _item(SHORTSWORD)
	_expect(hero.strike_modifier() == 3, "a shortsword is finesse too")
	hero.weapon = _item(LONGSWORD)
	_expect(hero.strike_modifier() == 0, "a longsword strikes with Strength (%+d)" % hero.strike_modifier())
	hero.strength = 18
	hero.dexterity = 16
	hero.weapon = _item(DAGGER)
	_expect(hero.strike_modifier() == 4, "a strong hero still uses the better modifier (%+d)" % hero.strike_modifier())

	var monk := _hero("Monk", "")
	monk.strength = 10
	monk.dexterity = 16
	_expect(monk.strike_modifier() == 3, "a monk's unarmed strike uses Dexterity (%+d)" % monk.strike_modifier())
	monk.weapon = _item(LONGSWORD)
	_expect(monk.strike_modifier() == 0, "a monk with a longsword strikes with Strength")
	var fighter := _hero("Fighter", "")
	fighter.strength = 10
	fighter.dexterity = 16
	_expect(fighter.strike_modifier() == 0, "an unarmed fighter strikes with Strength")

	# The unarmed strike is 1d4 and a finesse strike adds its modifier to damage.
	var hand := Strike.damage(Dice.new(4), null, 3)
	_expect(hand == Dice.new(4).roll(4) + 3, "an unarmed strike deals 1d4 plus the modifier (%d)" % hand)
	var punch := _hero("Fighter", DAGGER)
	punch.strength = 10
	punch.dexterity = 16
	var fighter_in_fight := Combatant.hero(punch)
	_expect(fighter_in_fight.damage_modifier == 3, "a fight adds the finesse modifier to damage")
	_expect(
		fighter_in_fight.attack_bonus == Progression.proficiency_at(0, Stats.Rank.TRAINED) + 3,
		"a fight rolls the finesse modifier to hit (%+d)" % fighter_in_fight.attack_bonus,
	)


## Lethal Fist: the monk's fist is 1d6, while a knee, an elbow or a head butt stay
## at 1d4 for every class.
func _test_fist() -> void:
	var monk := _hero("Monk", "")
	_expect(monk.unarmed_dice() == "1d6", "a monk's fist deals 1d6 (%s)" % monk.unarmed_dice())
	_expect(monk.body_dice() == "1d4", "a monk's knee and elbow stay at 1d4")
	var fighter := _hero("Fighter", "")
	_expect(fighter.unarmed_dice() == "1d4", "a fighter's fist deals 1d4")
	monk.strength = 10
	monk.dexterity = 16
	var fist := monk.strike_damage(Dice.new(4))
	_expect(fist == Dice.new(4).roll(6) + 3, "a monk's fist rolls 1d6 and adds the better modifier (%d)" % fist)
	_expect(Combatant.hero(monk).damage_dice == "1d6", "a fight rolls 1d6 for a monk's fist")
	monk.weapon = _item(DAGGER)
	_expect(monk.strike_damage(Dice.new(4)) == Dice.new(4).roll(4) + 3, "a monk with a dagger uses the dagger")
	_expect(Combatant.hero(monk).damage_dice == "1d4", "a monk with a dagger rolls the dagger dice")
	var odd := _hero("Fighter", "")
	var broken := ClassData.new()
	broken.fist_dice = "big"
	odd.class_data = broken
	_expect(odd.unarmed_dice() == "1d4", "a bad fist value falls back to 1d4")


## The creation screen: the ancestry feat list follows the ancestry, and both feats
## land on the hero and in the file.
func _test_screen() -> void:
	var view: Node = CREATE.instantiate()
	view.save_path = PARTY
	view.town_path = WALLET
	root.add_child(view)
	await process_frame
	var ancestry: OptionButton = view.get_node("%AncestryOption")
	var ancestry_feat: OptionButton = view.get_node("%AncestryFeatOption")
	var skill_feat: OptionButton = view.get_node("%SkillFeatOption")
	_select(ancestry, "Dwarf")
	_expect(
		ancestry_feat.item_count == 1 and ancestry_feat.get_item_text(0) == "Dwarven Lore",
		"choosing a dwarf offers Dwarven Lore",
	)
	_select(ancestry, "Elf")
	_expect(
		ancestry_feat.item_count == 1 and ancestry_feat.get_item_text(0) == "Elven Lore",
		"choosing an elf offers Elven Lore",
	)
	_select(ancestry, "Dwarf")
	_select(skill_feat, "Assurance")
	view.get_node("%NameEdit").text = "Durin"
	view.get_node("%AddButton").pressed.emit()
	await process_frame
	var roster: VBoxContainer = view.get_node("%Roster")
	_expect(roster.get_child_count() == 1, "the hero is in the roster")
	var row := (roster.get_child(0) as Label).text
	_expect(
		row.contains("Feats: Dwarven Lore, Assurance"),
		"the roster shows both feats (%s)" % row,
	)
	var saved := SaveGame.new()
	saved.load_party(PARTY)
	_expect(saved.status == SaveGame.Status.OK, "the party file loads")
	_expect(saved.members.size() == 1, "the file holds the hero")
	if saved.members.size() == 1:
		_expect(saved.members[0].feats.size() == 2, "both feats are in the file")
		_expect(
			saved.members[0].feat_names() == "Dwarven Lore, Assurance",
			"the feats come back in order (%s)" % saved.members[0].feat_names(),
		)
	view.queue_free()
	await process_frame


## A hero of a class, with an item in hand when a path is given.
func _hero(wanted_class: String, weapon: String) -> Character:
	var builder := PartyBuilder.new()
	var classes := PartyBuilder.classes()
	var wanted := classes.filter(func(data: ClassData) -> bool: return data.display_name == wanted_class)
	var hero := builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		wanted[0] if not wanted.is_empty() else classes[0],
		"Test",
		_item(weapon) if weapon != "" else null,
	)
	return hero


func _item(path: String) -> ItemData:
	return load(path) as ItemData


func _select(option: OptionButton, wanted: String) -> void:
	for i in option.item_count:
		if option.get_item_text(i) == wanted:
			option.select(i)
			option.item_selected.emit(i)
			return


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
