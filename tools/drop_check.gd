extends SceneTree
## Headless test: what the fallen leave behind after a won fight (PLAN.md, M7).
##
## Run from the project folder:
##   godot --headless --script res://tools/drop_check.gd
##
## It reads the worth of a fight, checks that a seed pays the same drop twice,
## that a deeper fight pays more than a first one, that an item drop loads, and
## that a fight with no creature pays nothing. Exit code 0 = pass, 1 = a failure.

const GUARD := "res://content/encounters/guard_room.tres"
const DEEP := "res://content/encounters/simulacrum_court.tres"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	print("")
	if _failures == 0:
		print("DROP CHECK PASSED")
		quit(0)
	else:
		print("DROP CHECK FAILED: %d problem(s)" % _failures)
		quit(1)
	return true


func _run() -> void:
	var guard := load(GUARD) as EncounterData
	var deep := load(DEEP) as EncounterData
	_expect(guard != null and deep != null, "the two encounters load")

	# A fight is worth the experience of its creatures.
	_int(Loot.worth_of(guard), 90, "three goblins are worth 90 experience")
	_expect(Loot.worth_of(deep) > Loot.worth_of(guard), "the deep court is worth more than the guard room")
	_int(Loot.worth_of(null), 0, "no encounter is worth nothing")

	# The same seed pays the same drop, so a check can read it twice.
	var first := Loot.fight(guard, 1234)
	var again := Loot.fight(guard, 1234)
	_int(int(first["copper"]), int(again["copper"]), "a seed pays the same coin twice")
	_expect(str(first["items"]) == str(again["items"]), "a seed pays the same goods twice")

	# The drop itself is sound.
	_expect(int(first["copper"]) > 0, "a won fight pays coin")
	_expect(String(first["text"]).begins_with("You take "), "the drop says what the party takes")
	_expect(String(first["text"]).ends_with(" from the fallen."), "the drop names the fallen")
	for path in first["items"]:
		var item := load(String(path)) as ItemData
		_expect(item != null and item.display_name != "", "a dropped item loads: %s" % str(path))

	# Coin climbs with the worth of the fight.
	_expect(
		int(Loot.band(3000)["copper"]) > int(Loot.band(0)["copper"]),
		"a deep fight pays more coin than a first one",
	)
	var guard_coin := 0
	var deep_coin := 0
	for seed_value in 40:
		guard_coin += int(Loot.fight(guard, seed_value)["copper"])
		deep_coin += int(Loot.fight(deep, seed_value)["copper"])
	_expect(deep_coin > guard_coin * 2, "the deep pays much more than the guard room")

	# Random loot: some fights leave goods, and some do not.
	var with_goods := 0
	for seed_value in 100:
		var drop := Loot.fight(guard, seed_value)
		if not (drop["items"] as Array).is_empty():
			with_goods += 1
	_expect(with_goods > 0, "some fights leave goods")
	_expect(with_goods < 100, "not every fight leaves goods")

	# Scraps and goods split: only a thing worth handing out opens the loot sheet.
	var cheap := ""
	var dear := ""
	for entry in Treasure.items_under(5000):
		var item := load(String(entry["path"])) as ItemData
		if item == null:
			continue
		if cheap == "" and item.price_cp < Loot.HAND_OUT_VALUE:
			cheap = item.resource_path
		if dear == "" and item.price_cp >= Loot.HAND_OUT_VALUE:
			dear = item.resource_path
	_expect(cheap != "", "the catalogue holds a cheap thing")
	_expect(dear != "", "the catalogue holds a thing worth handing out")
	_expect(not Loot.worth_handing({"copper": 50, "items": []}), "coin alone calls for no sheet")
	_expect(not Loot.worth_handing({"copper": 50, "items": [cheap]}), "a scrap calls for no sheet")
	_expect(Loot.worth_handing({"copper": 0, "items": [dear]}), "a good thing calls for the sheet")
	_expect(
		Loot.worth_handing({"copper": 0, "items": [cheap, dear]}),
		"one good thing among scraps is enough"
	)
	_expect(not Loot.worth_handing({}), "an empty drop calls for no sheet")

	# A first fight can leave scraps only, and a deep fight leaves goods.
	var scraps := 0
	for seed_value in 60:
		var drop := Loot.fight(guard, seed_value)
		if not (drop["items"] as Array).is_empty() and not Loot.worth_handing(drop):
			scraps += 1
	_expect(scraps > 0, "a first fight can leave scraps only")
	var goods := 0
	for seed_value in 60:
		if Loot.worth_handing(Loot.fight(deep, seed_value)):
			goods += 1
	_expect(goods > 0, "a deep fight leaves something worth handing out")

	# A fight with no creature pays nothing and says nothing.
	var empty := EncounterData.new()
	var nothing := Loot.fight(empty, 7)
	_int(int(nothing["copper"]), 0, "a fight with no creature pays no coin")
	_expect((nothing["items"] as Array).is_empty(), "a fight with no creature drops no goods")
	_expect(String(nothing["text"]) == "", "a fight with no creature says nothing")
	var none := Loot.fight(null, 7)
	_expect(String(none["text"]) == "", "no encounter says nothing")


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
