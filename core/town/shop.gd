class_name Shop
extends RefCounted
## One shop or service counter (PLAN.md, M4). Pure: it moves coin and item paths.
##
## `stock` is a list of item file paths, so a shop is plain data a content file or
## the town map can hand over. The shop reads the item resources only when it is
## asked what it sells.

## What the shop is called and who serves behind the counter.
var display_name: String = ""
var keeper: String = ""
var kind: String = ""
## Item file paths, as they sit in content/items/.
var stock: Array[String] = []
## What the shop charges: 1.0 is the book price, 1.1 is a ten percent markup.
var buy_rate: float = 1.0
## What the shop pays for a used item. Half the book price, rounded down.
var sell_rate: float = 0.5


func _init(
	name_: String = "",
	keeper_: String = "",
	kind_: String = "",
	stock_: Array[String] = [],
	buy_rate_: float = 1.0,
	sell_rate_: float = 0.5,
) -> void:
	display_name = name_
	keeper = keeper_
	kind = kind_
	stock = stock_
	buy_rate = buy_rate_
	sell_rate = sell_rate_


## The goods it has, in stock order. A path that does not load is skipped.
func items() -> Array[ItemData]:
	var list: Array[ItemData] = []
	for path in stock:
		if not ResourceLoader.exists(path):
			continue
		var item := load(path) as ItemData
		if item != null:
			list.append(item)
	return list


## What the party pays. 0 when the item has no price.
func price(item: ItemData) -> int:
	if item == null or item.price_cp <= 0:
		return 0
	return ceili(_rate(item.price_cp, buy_rate))


## What the shop pays for a used item: half the book price, unless sell_rate says
## otherwise.
func sell_price(item: ItemData) -> int:
	if item == null or item.price_cp <= 0:
		return 0
	return floori(_rate(item.price_cp, sell_rate))


## The price times a rate, snapped to a hundredth of a copper. Without the snap,
## 100 cp at a 1.1 rate comes out as 110.00000000000001, and ceil lifts it to 111.
func _rate(price_cp: int, rate: float) -> float:
	return round(float(price_cp) * rate * 100.0) / 100.0


## True when the purse holds the shop's price for the item.
func can_buy(purse: Purse, item: ItemData) -> bool:
	var cost := price(item)
	return cost > 0 and purse != null and purse.can_pay(cost)


## Sells the item to the party: the coin leaves the purse and the item path goes
## into `stash`. False, and nothing moves, when the purse is too light.
func buy(purse: Purse, item: ItemData, stash: Array) -> bool:
	if not can_buy(purse, item):
		return false
	if not purse.spend(price(item)):
		return false
	if item.resource_path != "":
		stash.append(item.resource_path)
	return true


## Buys the item back: the coin lands in the purse. Returns what was paid.
func sell(purse: Purse, item: ItemData) -> int:
	var paid := sell_price(item)
	if paid <= 0 or purse == null:
		return 0
	purse.add(paid)
	return paid
