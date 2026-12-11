extends SceneTree
## Headless test of the price list, the purse and a shop counter (PLAN.md, M4).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/shop_check.gd
##
## Exit code 0 = pass, 1 = at least one wrong result.

const ITEM_DIR := "res://content/items"
const LONGSWORD := "res://content/items/longsword.tres"
const DAGGER := "res://content/items/dagger.tres"
const FULL_PLATE := "res://content/items/full_plate.tres"
const HOLY_WATER := "res://content/items/holy_water.tres"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_test_catalogue()
	_test_purse()
	_test_counter()
	_test_sell()

	print("")
	if _failures == 0:
		print("SHOP CHECK PASSED")
		quit(0)
	else:
		print("SHOP CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Every item file has a name, a kind, a price and a description.
func _test_catalogue() -> void:
	var items := _load_all()
	_expect(items.size() >= 50, "the catalogue loads (%d items)" % items.size())
	var priced := true
	var described := true
	var kinds_known := true
	var kinds := {}
	for item: ItemData in items:
		if item.price_cp <= 0:
			priced = false
		if item.display_name == "" or item.description == "":
			described = false
		if item.kind != "" and not ItemData.KINDS.has(item.kind):
			kinds_known = false
		kinds[item.kind] = true
	_expect(priced, "every item has a price in copper")
	_expect(described, "every item has a name and a description")
	_expect(kinds_known, "every item kind is a known kind")
	_expect(kinds.has("potion") and kinds.has("treasure"), "the catalogue has potions and treasure")

	var plate := _item(FULL_PLATE)
	_expect(plate != null and plate.price_cp == 3000, "full plate costs 30 gp")
	var draught := _item("res://content/items/potion_of_healing.tres")
	_expect(
		draught != null and draught.kind == "potion" and draught.heal > 0,
		"a potion of healing names its kind and its heal",
	)


func _test_purse() -> void:
	var empty := Purse.new()
	_expect(empty.copper == 0 and empty.text() == "no coin", "an empty purse says no coin")

	var coins := Purse.new(325)
	_expect(coins.text() == "3 gp 2 sp 5 cp", "325 cp reads 3 gp 2 sp 5 cp")
	_expect(Purse.new(100).text() == "1 gp", "100 cp reads 1 gp")
	_expect(Purse.new(10).text() == "1 sp", "10 cp reads 1 sp")

	_expect(coins.can_pay(325), "a purse pays what it holds")
	_expect(not coins.can_pay(326), "a purse cannot pay one coin more")
	_expect(coins.spend(25) and coins.copper == 300, "spending takes the right coin")
	_expect(not coins.spend(301) and coins.copper == 300, "a refused payment moves nothing")
	coins.add(50)
	_expect(coins.copper == 350, "adding puts coin in")
	coins.add(-10)
	_expect(coins.copper == 350, "a negative amount is ignored")


## The counter: the price, the markup, and what a purse can afford.
func _test_counter() -> void:
	var sword := _item(LONGSWORD)
	var dagger := _item(DAGGER)
	var plate := _item(FULL_PLATE)
	var shop := Shop.new("The Anvil", "Grim", "smith", [LONGSWORD, DAGGER] as Array[String])
	_expect(shop.items().size() == 2, "the smith shows its two goods")
	_expect(shop.price(sword) == 100, "the smith asks the book price")
	_expect(shop.price(dagger) == 20, "a dagger costs 2 sp")

	var poor := Purse.new(99)
	_expect(not shop.can_buy(poor, sword), "a purse of 99 cp cannot buy a 1 gp sword")
	var enough := Purse.new(100)
	_expect(shop.can_buy(enough, sword), "a purse of 100 cp can buy a 1 gp sword")
	_expect(shop.can_buy(enough, dagger), "a purse of 100 cp can buy a 2 sp dagger")

	# A shop that marks its goods up charges more than the book price.
	var greedy := Shop.new("The Glove", "Vess", "general", [LONGSWORD] as Array[String], 1.1)
	_expect(greedy.price(sword) == 110, "a ten percent markup makes a sword 110 cp")
	_expect(not greedy.can_buy(enough, sword), "a purse of 100 cp cannot pay 110")

	var stash: Array[String] = []
	var purse := Purse.new(500)
	_expect(shop.buy(purse, sword, stash), "the party buys a sword")
	_expect(purse.copper == 400, "the sword takes its 100 cp")
	_expect(stash.size() == 1 and stash[0] == LONGSWORD, "the bought sword goes in the stash")
	_expect(not shop.buy(purse, plate, stash), "the party cannot buy what it cannot pay")
	_expect(purse.copper == 400 and stash.size() == 1, "a refused sale moves nothing")

	var empty_stock := Shop.new("Empty", "Nobody", "general", ["res://content/items/none.tres"] as Array[String])
	_expect(empty_stock.items().is_empty(), "a shop skips an item path that does not load")
	_expect(empty_stock.price(null) == 0, "an item that is not there has no price")


## Selling back: half the book price, rounded down.
func _test_sell() -> void:
	var flask := _item(HOLY_WATER)
	var shop := Shop.new("Pawn", "Odo", "pawn")
	_expect(flask != null and flask.price_cp == 300, "holy water costs 300 cp")
	_expect(shop.sell_price(flask) == 150, "the shop pays half, 150 cp")
	var odd := ItemData.new()
	odd.display_name = "Odd"
	odd.kind = "treasure"
	odd.price_cp = 101
	odd.description = "A test item."
	_expect(shop.sell_price(odd) == 50, "half of 101 cp rounds down to 50")

	var purse := Purse.new()
	_expect(shop.sell(purse, flask) == 150, "selling holy water pays 150")
	_expect(purse.copper == 150, "the coin lands in the purse")
	_expect(shop.sell(purse, null) == 0 and purse.copper == 150, "selling nothing pays nothing")


## Every item file in content/items/.
func _load_all() -> Array[ItemData]:
	var list: Array[ItemData] = []
	for file in DirAccess.get_files_at(ITEM_DIR):
		if not file.ends_with(".tres"):
			continue
		var item := load(ITEM_DIR.path_join(file)) as ItemData
		if item != null:
			list.append(item)
	return list


func _item(path: String) -> ItemData:
	return load(path) as ItemData


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
