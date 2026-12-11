class_name Treasure
extends RefCounted
## What a room of the dungeon holds (PLAN.md, M4).
##
## A hoard is one line of text, the coin behind it and the items in it. A deep
## hoard is worth more, can hold a dearer item, and is more likely to hold one at
## all. The dice come from the depth, the level seed and the room index, so the
## same room gives the same hoard on every visit. No node, no scene: the checks
## can roll ten thousand hoards headless.

const ITEM_DIRS := ["res://content/items", "res://content/treasure"]

## One row a depth, and the last row for every depth below it.
##   count, sides: the dice of the hoard
##   unit: the copper value of one point of the dice
##   cap: the copper price of the dearest item the hoard may hold
##   chance: the chance the hoard holds an item at all
const DEPTHS := [
	{"count": 1, "sides": 10, "unit": 10, "cap": 100, "chance": 0.25},
	{"count": 2, "sides": 10, "unit": 10, "cap": 100, "chance": 0.3},
	{"count": 2, "sides": 6, "unit": 100, "cap": 200, "chance": 0.4},
	{"count": 3, "sides": 6, "unit": 100, "cap": 400, "chance": 0.45},
	{"count": 4, "sides": 6, "unit": 100, "cap": 1000, "chance": 0.55},
	{"count": 6, "sides": 6, "unit": 100, "cap": 2000, "chance": 0.6},
	{"count": 8, "sides": 6, "unit": 100, "cap": 4000, "chance": 0.7},
	{"count": 2, "sides": 6, "unit": 1000, "cap": 10000, "chance": 0.8},
	{"count": 3, "sides": 6, "unit": 1000, "cap": 100000, "chance": 1.0},
]

## What the room pays, on top of the depth. The vault and the master hoard twice,
## a guard room half again, a plain hall once.
const PAYS := {
	DungeonGen.Role.TREASURE: 2.0,
	DungeonGen.Role.BOSS: 2.0,
	DungeonGen.Role.GUARDROOM: 1.5,
	DungeonGen.Role.TRADE: 1.2,
	DungeonGen.Role.HALL: 1.0,
}

## What the hoard is kept in, for the line in the log.
const HOLDERS := {
	DungeonGen.Role.TREASURE: "A locked coffer",
	DungeonGen.Role.BOSS: "The master's strongbox",
	DungeonGen.Role.GUARDROOM: "A guard's chest",
	DungeonGen.Role.TRADE: "A merchant's case",
}

static var _all: Array = []
static var _loaded := false


## The hoard of one room: `copper` in copper pieces, `items` as item file paths,
## and one line of text for the log. Empty when the room holds nothing.
static func hoard(depth: int, seed_value: int, room: int, role: int) -> Dictionary:
	if not has_loot(role, seed_value, room):
		return {"copper": 0, "items": [], "text": ""}
	var row: Dictionary = DEPTHS[clampi(depth, 0, DEPTHS.size() - 1)]
	var rng := _rng(depth, seed_value, room, role)
	var dice := 0
	for _die in int(row["count"]):
		dice += rng.randi_range(1, int(row["sides"]))
	var pays: float = float(PAYS.get(role, 1.0))
	var copper := int(round(float(dice * int(row["unit"])) * pays))
	var cap := int(row["cap"])
	var items: Array[String] = []
	if rng.randf() < float(row["chance"]):
		var first := _pick(rng, cap, items)
		if first != "":
			items.append(first)
	if depth >= 4 and rng.randf() < 0.35:
		var second := _pick(rng, cap, items)
		if second != "":
			items.append(second)
	return {"copper": copper, "items": items, "text": _text(role, copper, items)}


## True when the room holds anything at all. The vault and the master always do,
## a guard room and a trader often, a hall and a trap now and then.
static func has_loot(role: int, seed_value: int, room: int) -> bool:
	match role:
		DungeonGen.Role.TREASURE, DungeonGen.Role.BOSS:
			return true
		DungeonGen.Role.GUARDROOM, DungeonGen.Role.TRADE:
			return _rng(0, seed_value, room, 1).randf() < 0.6
		DungeonGen.Role.HALL, DungeonGen.Role.TRAP:
			return _rng(0, seed_value, room, 2).randf() < 0.35
		_:
			return false


## Copper as plain coin: "12 gp 5 sp", or "4 cp" for small change.
static func coins_text(copper: int) -> String:
	var rest := maxi(copper, 0)
	var gold := floori(float(rest) / 100.0)
	rest -= gold * 100
	var silver := floori(float(rest) / 10.0)
	rest -= silver * 10
	var parts: Array[String] = []
	if gold > 0:
		parts.append("%d gp" % gold)
	if silver > 0:
		parts.append("%d sp" % silver)
	if rest > 0 or parts.is_empty():
		parts.append("%d cp" % rest)
	return " ".join(parts)


## The dice of one hoard. Depth, seed, room and role all count, so a hoard repeats
## on every visit and two rooms of one level never share a roll.
static func _rng(depth: int, seed_value: int, room: int, role: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%d:%d" % [depth, seed_value, room, role])
	return rng


## One item path the hoard can hold: priced at or under `cap`, and not already in
## the hoard.
static func _pick(rng: RandomNumberGenerator, cap: int, taken: Array[String]) -> String:
	var pool := _pool(cap)
	if pool.is_empty():
		return ""
	for _try in 12:
		var entry: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var path := String(entry["path"])
		if not taken.has(path):
			return path
	return ""


## Every item that can be looted, priced at or under `cap`.
static func _pool(cap: int) -> Array:
	var list: Array = []
	for entry in _items():
		if int(entry["price"]) <= cap:
			list.append(entry)
	return list


## Every priced item of the two content folders, read once and kept.
static func _items() -> Array:
	if _loaded:
		return _all
	_loaded = true
	for dir_path in ITEM_DIRS:
		if not DirAccess.dir_exists_absolute(dir_path):
			continue
		for file_name in DirAccess.get_files_at(dir_path):
			if not String(file_name).ends_with(".tres"):
				continue
			var path := String(dir_path).path_join(String(file_name))
			var item := load(path) as ItemData
			if item == null or not _lootable(item):
				continue
			_all.append({"path": path, "name": item.display_name, "price": _price(item)})
	return _all


## An item is loot when it has a price and is a finished item. A price of 0 means
## the content is not written yet, so it is left out rather than given away.
static func _lootable(item: ItemData) -> bool:
	if _price(item) <= 0:
		return false
	var raw = item.get("kind")
	var kind := "" if raw == null else String(raw)
	return kind != "" or item.damage != "" or item.armor_category != "" or item.shield_bonus > 0


## The price in copper pieces. 0 when the item has no price field yet.
static func _price(item: ItemData) -> int:
	var raw = item.get("price_cp")
	if raw == null:
		return 0
	return maxi(int(raw), 0)


static func _text(role: int, copper: int, items: Array[String]) -> String:
	var parts: Array[String] = []
	if copper > 0:
		parts.append(coins_text(copper))
	for path in items:
		parts.append(_name_of(path))
	if parts.is_empty():
		return ""
	var holder: String = String(HOLDERS.get(role, "A dusty chest"))
	return "%s holds %s." % [holder, _join(parts)]


static func _name_of(path: String) -> String:
	var item := load(path) as ItemData
	return "" if item == null else item.display_name


## "a", "a and b", "a, b and c".
static func _join(parts: Array[String]) -> String:
	if parts.size() <= 1:
		return "" if parts.is_empty() else parts[0]
	var head := parts.slice(0, parts.size() - 1)
	return "%s and %s" % [", ".join(head), parts[parts.size() - 1]]
