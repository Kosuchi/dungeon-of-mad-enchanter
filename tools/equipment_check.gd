extends SceneTree
## Checks that a bag item changes the game: a weapon, armour or shield goes on a
## hero, a potion heals, and the party screen does both on the real files.
##
## Run headless: godot --headless --path . --script res://tools/equipment_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const CREATE := preload("res://scenes/menus/char_create.tscn")
const PARTY := "user://equipment_check_party.json"
const WALLET := "user://equipment_check_town.json"
const WARN_PARTY := "user://equipment_check_warn_party.json"
const WARN_WALLET := "user://equipment_check_warn_town.json"

const DAGGER := "res://content/items/dagger.tres"
const FULL_PLATE := "res://content/items/full_plate.tres"
const SHORTSWORD := "res://content/items/shortsword.tres"
const LONGSWORD := "res://content/items/longsword.tres"
const LEATHER := "res://content/items/leather_armor.tres"
const SHIELD := "res://content/items/wooden_shield.tres"
const POTION := "res://content/items/potion_of_healing.tres"
const RUBY := "res://content/items/ruby.tres"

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
	_test_slots()
	_test_wear()
	_test_drink()
	_test_training()
	await _test_party_screen()
	await _test_warning()
	_clear()
	print("")
	if _failures == 0:
		print("EQUIPMENT CHECK PASSED")
		quit(0)
	else:
		print("EQUIPMENT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _test_slots() -> void:
	_expect(Equipment.slot_of(_item(DAGGER)) == Equipment.Slot.WEAPON, "a dagger fills the weapon slot")
	_expect(Equipment.slot_of(_item(LEATHER)) == Equipment.Slot.ARMOR, "leather armour fills the armour slot")
	_expect(Equipment.slot_of(_item(SHIELD)) == Equipment.Slot.SHIELD, "a shield fills the shield slot")
	_expect(Equipment.slot_of(_item(POTION)) == Equipment.Slot.POTION, "a potion fills the potion slot")
	_expect(Equipment.slot_of(_item(RUBY)) == Equipment.Slot.NONE, "a ruby fills no slot")
	_expect(Equipment.can_wear(_item(LEATHER)), "armour can be worn")
	_expect(not Equipment.can_wear(_item(POTION)), "a potion is not worn")


## A fighter has a weapon in hand and steel on the back.
func _test_wear() -> void:
	var hero := _hero()
	_expect(hero.weapon == null, "the test hero starts with no weapon")
	var dagger := _item(DAGGER)
	var replaced := Equipment.equip(hero, dagger)
	_expect(hero.weapon == dagger, "the dagger is in the hand")
	_expect(replaced == null, "nothing was replaced in an empty hand")
	var shortsword := _item(SHORTSWORD)
	replaced = Equipment.equip(hero, shortsword)
	_expect(hero.weapon == shortsword, "the shortsword takes the hand")
	_expect(replaced == dagger, "the dagger comes back to be bagged")

	var bare := hero.armor_class()
	Equipment.equip(hero, _item(LEATHER))
	_expect(hero.worn_armor != null, "the leather armour is on")
	_expect(hero.armor_class() == bare + 1, "leather armour adds its 1 point of armour class (%d then %d)" % [bare, hero.armor_class()])
	var before_shield := hero.armor_class()
	var shield := _item(SHIELD)
	Equipment.equip(hero, shield)
	_expect(hero.shield == shield, "the shield is on the arm")
	_expect(
		hero.armor_class() == before_shield + shield.shield_bonus,
		"the shield adds %d to armour class" % shield.shield_bonus,
	)
	_expect(Equipment.equip(hero, _item(RUBY)) == null and hero.weapon == shortsword, "a ruby goes nowhere")


func _test_drink() -> void:
	var hero := _hero()
	var potion := _item(POTION)
	_expect(potion.heal > 0, "the potion says how much it heals (%d)" % potion.heal)
	_expect(Equipment.drink(hero, potion) == 0, "a hero who is not hurt drinks nothing")
	hero.take_damage(10)
	var healed := Equipment.drink(hero, potion)
	_expect(healed == potion.heal, "the potion heals %d" % healed)
	_expect(hero.damage_taken == 10 - potion.heal, "the damage falls to %d" % hero.damage_taken)
	var left := hero.damage_taken
	var rest := Equipment.drink(hero, potion)
	_expect(left > 0 and rest == left, "a second potion heals the last %d hit points" % left)
	_expect(hero.damage_taken == 0, "the hero is at full hit points")
	_expect(Equipment.drink(hero, _item(LONGSWORD)) == 0, "a sword cannot be drunk")
	_expect(Equipment.equip(hero, potion) == null and hero.weapon != potion, "a potion cannot be worn")


## Armour above the class's training: allowed, and warned about.
func _test_training() -> void:
	var fighter := _hero("Fighter")
	var wizard := _hero("Wizard")
	var leather := _item(LEATHER)
	_expect(not Equipment.over_trained(fighter, leather), "a fighter is trained in light armour")
	_expect(not Equipment.over_trained(fighter, _item(FULL_PLATE)), "a fighter is trained in heavy armour")
	_expect(Equipment.over_trained(wizard, leather), "a wizard is not trained in light armour")
	_expect(not Equipment.over_trained(wizard, null), "an empty slot is no warning")
	_expect(not Equipment.over_trained(wizard, _item(DAGGER)), "a weapon is not armour")
	var replaced := Equipment.equip(wizard, leather)
	_expect(replaced == null and wizard.worn_armor == leather, "the wizard wears the leather anyway")
	_expect(
		wizard.class_data.armor_rank("light") == Stats.Rank.UNTRAINED,
		"the class stays untrained in light armour",
	)


## The party screen: equip and drink from the bag on the real party and town files.
func _test_party_screen() -> void:
	var hero := _hero()
	hero.display_name = "Wren"
	SaveGame.save_party([hero], PARTY)
	var wallet := TownSave.new()
	wallet.stash = [DAGGER, POTION]
	wallet.write(WALLET)

	var view: Node = CREATE.instantiate()
	view.save_path = PARTY
	view.town_path = WALLET
	root.add_child(view)
	await process_frame
	_expect(view._builder.members.size() == 1, "the screen loads the party")
	if view._builder.members.is_empty():
		view.queue_free()
		return
	_expect(view._bag.get_child_count() == 2, "the bag lists both items")

	view._use(DAGGER, 0, "Equip")
	var after_weapon := SaveGame.new()
	after_weapon.load_party(PARTY)
	_expect(
		after_weapon.members[0].weapon != null and after_weapon.members[0].weapon.display_name == "Dagger",
		"the equipped dagger is on the saved hero",
	)
	var bag := TownSave.new()
	bag.load_town(WALLET)
	_expect(not bag.stash.has(DAGGER), "the dagger leaves the bag")

	# The hero is hurt, then drinks the potion.
	view._builder.members[0].take_damage(5)
	view._use(POTION, 0, "Drink")
	var after_drink := SaveGame.new()
	after_drink.load_party(PARTY)
	_expect(after_drink.members[0].damage_taken == 0, "the potion heals the saved hero")
	var drunk := TownSave.new()
	drunk.load_town(WALLET)
	_expect(not drunk.stash.has(POTION), "the drunk potion leaves the bag")

	# A sword in the bag takes the hand, and the dagger goes back into the bag.
	drunk.stash.append(LONGSWORD)
	drunk.write(WALLET)
	view._refresh()
	view._use(LONGSWORD, 0, "Equip")
	var swapped := SaveGame.new()
	swapped.load_party(PARTY)
	_expect(
		swapped.members[0].weapon != null and swapped.members[0].weapon.display_name == "Longsword",
		"the longsword takes the hand",
	)
	var back := TownSave.new()
	back.load_town(WALLET)
	_expect(back.stash.has(DAGGER), "the dagger goes back into the bag")

	# A ruby cannot be worn, and the bag keeps it.
	back.stash.append(RUBY)
	back.write(WALLET)
	view._refresh()
	view._use(RUBY, 0, "Equip")
	var kept := TownSave.new()
	kept.load_town(WALLET)
	_expect(kept.stash.has(RUBY), "a ruby stays in the bag")
	view.queue_free()
	await process_frame


func _hero(wanted_class: String = "Fighter") -> Character:
	var builder := PartyBuilder.new()
	var classes := PartyBuilder.classes()
	var wanted := classes.filter(func(data: ClassData) -> bool: return data.display_name == wanted_class)
	return builder.add(
		PartyBuilder.ancestries()[0],
		PartyBuilder.backgrounds()[0],
		wanted[0] if not wanted.is_empty() else classes[0],
		"Wren",
	)


func _item(path: String) -> ItemData:
	return load(path) as ItemData


## The party screen warns when a hero wears armour the class does not train, and
## still wears it.
func _test_warning() -> void:
	var wizard := _hero("Wizard")
	wizard.display_name = "Mira"
	SaveGame.save_party([wizard], WARN_PARTY)
	var wallet := TownSave.new()
	wallet.stash = [LEATHER]
	wallet.write(WARN_WALLET)
	var said: Array = []
	var view: Node = CREATE.instantiate()
	view.save_path = WARN_PARTY
	view.town_path = WARN_WALLET
	view.message.connect(func(text: String, kind: int) -> void: said.append({"text": text, "kind": kind}))
	root.add_child(view)
	await process_frame
	view._use(LEATHER, 0, "Equip")
	var saved := SaveGame.new()
	saved.load_party(WARN_PARTY)
	_expect(
		saved.members[0].worn_armor != null and saved.members[0].worn_armor.display_name == "Leather armor",
		"the untrained armour is worn anyway",
	)
	var warned := false
	for line: Dictionary in said:
		if int(line["kind"]) == MessageLog.Kind.WARN and String(line["text"]).contains("not trained"):
			warned = true
	_expect(warned, "armour above the class's training gives a warning")
	var bag := TownSave.new()
	bag.load_town(WARN_WALLET)
	_expect(not bag.stash.has(LEATHER), "the worn armour leaves the bag")
	view.queue_free()
	await process_frame


func _clear() -> void:
	for path in [PARTY, WALLET, WARN_PARTY, WARN_WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
