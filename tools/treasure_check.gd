extends SceneTree
## Headless test of the dungeon hoards (PLAN.md, M4).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/treasure_check.gd
##
## Exit code 0 = pass, 1 = at least one wrong result.

## Vault role: always holds the best hoard of its level.
const VAULT := DungeonGen.Role.TREASURE
const HALL := DungeonGen.Role.HALL
const ROLLS := 200

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	# The same room gives the same hoard, character for character.
	var first := Treasure.hoard(4, 77, 3, VAULT)
	var again := Treasure.hoard(4, 77, 3, VAULT)
	_expect(first == again, "the same room rolls the same hoard")
	_expect(
		String(first["text"]) != "" and int(first["copper"]) > 0,
		"a hoard has coin and a line to read (%s)" % String(first["text"]),
	)
	var seen := {}
	for room in 20:
		seen[int(Treasure.hoard(4, 77, room, VAULT)["copper"])] = true
	_expect(seen.size() >= 10, "rooms of one level roll apart (%d coin values in 20 rooms)" % seen.size())

	# A hoard pays at every depth, and the coin is never a stale 0.
	var poor := ""
	for depth in 10:
		var hoard := Treasure.hoard(depth, 12, 0, VAULT)
		if int(hoard["copper"]) <= 0:
			poor = "depth %d pays nothing" % depth
	_expect(poor == "", "every depth pays coin (%s)" % ("all depths pay" if poor == "" else poor))

	# A deep hoard is worth far more than a shallow one.
	var shallow := _average(0)
	var deep := _average(6)
	_expect(
		float(deep) >= float(shallow) * 20.0,
		"depth 6 pays at least 20 times depth 0 (%d against %d copper)" % [deep, shallow],
	)

	# Items are only ever the priced ones, and a deep hoard can hold a dear one.
	var unpriced := ""
	var deep_dear := false
	var shallow_dear := false
	for depth in 9:
		for room in ROLLS:
			var hoard := Treasure.hoard(depth, 900 + depth, room, VAULT)
			for path: String in hoard["items"]:
				var item := load(path) as ItemData
				if item == null or _price(item) <= 0:
					unpriced = path
				if _price(item) >= 5000:
					if depth == 0:
						shallow_dear = true
					if depth >= 8:
						deep_dear = true
	_expect(unpriced == "", "every looted item has a price (%s)" % ("all priced" if unpriced == "" else unpriced))
	_expect(not shallow_dear, "a first-level hoard never holds an item worth 50 gp or more")
	_expect(deep_dear, "a depth 8 hoard can hold an item worth 50 gp or more")

	# The vault always holds something, and pays better than a plain hall.
	var vault_none := 0
	var hall_none := 0
	for room in ROLLS:
		if not Treasure.has_loot(VAULT, 5, room):
			vault_none += 1
		if not Treasure.has_loot(HALL, 5, room):
			hall_none += 1
	_expect(vault_none == 0, "the vault always holds loot")
	_expect(hall_none > 0, "a plain hall sometimes holds nothing (%d of %d empty)" % [hall_none, ROLLS])
	_expect(
		_average(3, VAULT) > _average(3, HALL) * 3,
		"the vault pays far more than a hall at one depth (%d against %d copper)" % [
			_average(3, VAULT), _average(3, HALL),
		],
	)

	print("")
	if _failures == 0:
		print("TREASURE CHECK PASSED")
		quit(0)
	else:
		print("TREASURE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## The average coin of `ROLLS` vault rooms at one depth.
func _average(depth: int, role: int = VAULT) -> int:
	var total := 0
	for room in ROLLS:
		total += int(Treasure.hoard(depth, 500 + depth, room, role)["copper"])
	return floori(float(total) / float(ROLLS))


func _price(item: ItemData) -> int:
	var raw = item.get("price_cp")
	return 0 if raw == null else int(raw)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
