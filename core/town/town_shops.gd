class_name TownShops
extends RefCounted
## Every counter in town, built from the item catalogue (PLAN.md, M4).
##
## A shop is stock, a markup and a buy-back rate. Which goods a counter keeps is
## set by its kind: the smith sells weapons, the armoury sells steel, the wizard
## sells scrolls and the enchanter sells runes. The catalogue is read once.

const ITEM_DIR := "res://content/items"
## A counter keeps an item only when its price is at or under this, by kind.
const REACH := 1000000

static var _catalogue: Array = []
static var _loaded := false


## The counter of one building.
static func for_building(building: Dictionary) -> Shop:
	var kind := int(building["kind"])
	return Shop.new(
		String(building["name"]),
		String(building["keeper"]),
		kind_name(kind),
		stock(kind),
		buy_rate(kind),
		sell_rate(kind),
	)


## What a counter charges over the book price.
static func buy_rate(kind: int) -> float:
	match kind:
		TownMap.Kind.ALCHEMIST:
			return 1.1
		TownMap.Kind.WIZARD:
			return 1.15
		TownMap.Kind.ENCHANTER:
			return 1.2
		TownMap.Kind.PAWN:
			return 1.1
		_:
			return 1.0


## What a counter pays for a used item.
static func sell_rate(kind: int) -> float:
	match kind:
		TownMap.Kind.PAWN:
			return 0.4
		TownMap.Kind.MARKET, TownMap.Kind.DOCKS:
			return 0.5
		_:
			return 0.5


## The goods of one kind of counter, as item file paths, cheapest first.
static func stock(kind: int) -> Array[String]:
	var kept: Array = []
	for entry in _items():
		if _keeps(kind, entry):
			kept.append(entry)
	kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["price"]) < int(b["price"])
	)
	var paths: Array[String] = []
	for entry in kept:
		paths.append(String(entry["path"]))
	return paths


## The plain name of a counter, for the title bar.
static func kind_name(kind: int) -> String:
	match kind:
		TownMap.Kind.SMITH:
			return "Smith"
		TownMap.Kind.ARMOURY:
			return "Armoury"
		TownMap.Kind.GENERAL:
			return "General store"
		TownMap.Kind.ALCHEMIST:
			return "Alchemist"
		TownMap.Kind.TEMPLE:
			return "Temple"
		TownMap.Kind.TAVERN:
			return "Tavern"
		TownMap.Kind.INN:
			return "Inn"
		TownMap.Kind.DOCKS:
			return "Docks"
		TownMap.Kind.CITY_HALL:
			return "City hall"
		TownMap.Kind.WIZARD:
			return "Wizard"
		TownMap.Kind.ENCHANTER:
			return "Enchanter"
		TownMap.Kind.PAWN:
			return "Pawn shop"
		TownMap.Kind.MARKET:
			return "Market"
		TownMap.Kind.STABLE:
			return "Stable"
		_:
			return ""


## Does this counter keep this item? A weapon is stock for the smith, armour and
## shields for the armoury, and so on. The price limit keeps a rune out of a
## village stall.
static func _keeps(kind: int, entry: Dictionary) -> bool:
	var price := int(entry["price"])
	var item_kind := String(entry["kind"])
	var weapon := String(entry["damage"]) != ""
	var armour := String(entry["armor"]) != ""
	match kind:
		TownMap.Kind.SMITH:
			return weapon
		TownMap.Kind.ARMOURY:
			return armour
		TownMap.Kind.GENERAL:
			return item_kind == "gear" and price <= 500
		TownMap.Kind.ALCHEMIST:
			return (item_kind == "potion" or item_kind == "gear") and price <= 400
		TownMap.Kind.TEMPLE:
			return item_kind == "potion" or item_kind == "scroll"
		TownMap.Kind.TAVERN, TownMap.Kind.INN:
			return item_kind == "gear" and price <= 60
		TownMap.Kind.WIZARD:
			return item_kind == "scroll" or item_kind == "magic"
		TownMap.Kind.ENCHANTER:
			return item_kind == "magic"
		TownMap.Kind.PAWN:
			return price <= 2000
		TownMap.Kind.MARKET:
			return (item_kind == "gear" or item_kind == "treasure") and price <= 1000
		TownMap.Kind.DOCKS:
			return (item_kind == "gear" or item_kind == "treasure") and price <= 1000
		_:
			return false


## Every item file with a price, read once and kept.
static func _items() -> Array:
	if _loaded:
		return _catalogue
	_loaded = true
	if not DirAccess.dir_exists_absolute(ITEM_DIR):
		return _catalogue
	for file_name in DirAccess.get_files_at(ITEM_DIR):
		if not String(file_name).ends_with(".tres"):
			continue
		var path := ITEM_DIR.path_join(String(file_name))
		var item := load(path) as ItemData
		if item == null or item.price_cp <= 0:
			continue
		_catalogue.append({
			"path": path,
			"price": item.price_cp,
			"kind": item.kind,
			"damage": item.damage,
			"armor": item.armor_category if item.armor_category != "" else (
				"shield" if item.shield_bonus > 0 else ""
			),
		})
	return _catalogue
