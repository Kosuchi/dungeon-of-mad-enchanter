extends SceneTree
## Headless test of the party save file (PLAN.md, M1).
##
## Run from the project folder:
##   godot --headless --script res://tools/save_check.gd
##
## It builds a party, writes it, reads it back and checks every number, then
## deletes its scratch file. Exit code 0 = pass.

const SAVE := "user://save_check.json"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear_save()

	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var builder := PartyBuilder.new()
	var anya := builder.add(
		_by_name(ancestries, "Human") as AncestryData,
		_by_name(PartyBuilder.backgrounds(), "Soldier") as BackgroundData,
		_by_name(classes, "Fighter") as ClassData,
		"Anya",
		_item("longsword.tres"),
	)
	anya.strength = 16
	anya.dexterity = 14
	anya.constitution = 14
	anya.xp = 1000
	anya.take_damage(5)
	var bel := builder.add(
		_by_name(ancestries, "Elf") as AncestryData,
		_by_name(PartyBuilder.backgrounds(), "Scholar") as BackgroundData,
		_by_name(classes, "Wizard") as ClassData,
		"Bel",
		_item("dagger.tres"),
	)
	bel.dexterity = 16
	bel.strength = 8

	_expect(SaveGame.save_party(builder.members, SAVE), "the party is written")

	var save := SaveGame.new()
	save.load_party(SAVE)
	_expect(save.status == SaveGame.Status.OK, "the file is accepted")
	var party := save.members
	_int(party.size(), 2, "two heroes come back")

	var restored := party[0]
	_expect(restored.display_name == "Anya", "the name comes back")
	_expect(restored.ancestry.display_name == "Human", "the ancestry comes back")
	_expect(restored.background.display_name == "Soldier", "the background comes back")
	_expect(restored.class_data.display_name == "Fighter", "the class comes back")
	_expect(restored.weapon.display_name == "Longsword", "the weapon comes back")
	_int(restored.xp, 1000, "the XP comes back")
	_int(restored.level(), 2, "1000 XP is still level 2")
	_int(restored.strength, 16, "Strength comes back")
	_int(restored.armor_class(), 16, "the restored level 2 AC is 16")
	_int(restored.max_hit_points(), 32, "the level 2 maximum is 32")
	_int(restored.current_hit_points(), 27, "the 5 damage comes back")
	_int(restored.strike_damage(Dice.new(11)), Dice.new(11).roll(8) + 3, "the restored Strike adds 3")

	var second := party[1]
	_expect(second.display_name == "Bel", "the second hero comes back")
	_expect(second.ancestry.display_name == "Elf", "the second ancestry comes back")
	_expect(second.class_data.display_name == "Wizard", "the second class comes back")
	_int(second.armor_class(), 16, "the elf wizard has AC 16")
	_int(second.max_hit_points(), 12, "the elf wizard has 12 HP")

	var missing := SaveGame.new()
	missing.load_party("user://no_such_party.json")
	_expect(missing.status == SaveGame.Status.MISSING, "a missing file is reported as missing")
	_int(missing.members.size(), 0, "a missing file gives an empty party")

	var newer_path := "user://save_check_newer.json"
	var newer := FileAccess.open(newer_path, FileAccess.WRITE)
	newer.store_string("{\"version\": 99, \"members\": []}")
	newer.close()
	var blocked := SaveGame.new()
	blocked.load_party(newer_path)
	_expect(blocked.status == SaveGame.Status.NEWER, "a newer version is reported")

	_clear_save()
	print("")
	if _failures == 0:
		print("SAVE CHECK PASSED")
		quit(0)
	else:
		print("SAVE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## The entry with a display name, or null.
func _by_name(list: Array, wanted: String) -> Resource:
	for data in list:
		if data.display_name == wanted:
			return data
	return null


func _item(file_name: String) -> ItemData:
	return load(PartyBuilder.ITEM_DIR.path_join(file_name)) as ItemData


func _clear_save() -> void:
	for path in [SAVE, "user://save_check_newer.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
