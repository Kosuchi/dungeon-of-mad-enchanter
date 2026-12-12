class_name Loot
extends RefCounted
## What the fallen leave behind (PLAN.md, M7).
##
## Pathfinder 2e pays a party for a won fight with coin and goods, and a creature
## may carry a little of its own. So a fight pays coin by its worth, one creature
## now and then drops a small thing, and a fight now and then leaves a hoard.
##
## Worth is the experience the creatures are worth, and every band below says what
## a fight of that worth pays. The bands climb like the treasure table of the
## rulebook, so a deep fight pays more than a first one. The dice come from a seed,
## so a check can play a fight twice and read the same drop.

## A fight pays the last band its worth reaches.
##   xp: the experience the fight is worth
##   copper: the coin it pays
##   cap: the price of the dearest item it may drop
const BANDS := [
	{"xp": 0, "copper": 15, "cap": 50},
	{"xp": 60, "copper": 50, "cap": 100},
	{"xp": 150, "copper": 150, "cap": 200},
	{"xp": 300, "copper": 400, "cap": 400},
	{"xp": 600, "copper": 900, "cap": 1000},
	{"xp": 1200, "copper": 2000, "cap": 2000},
	{"xp": 2500, "copper": 5000, "cap": 5000},
]

## The chance a fight leaves a hoard of one thing.
const HOARD_CHANCE := 0.45
## The chance one creature carries a small thing of its own.
const CARRY_CHANCE := 0.3
## A carried thing is worth this part of the hoard's cap.
const CARRY_SHARE := 0.4
## A dropped thing is worth handing out when it is priced at least this high, in
## copper pieces. A cheaper thing is a scrap: the log names it and the party walks on.
const HAND_OUT_VALUE := 100


## What one won fight leaves: `copper`, `items` as item file paths, and one line
## of text for the log. Empty when the fight holds no creature.
static func fight(encounter: EncounterData, seed_value: int) -> Dictionary:
	var worth := worth_of(encounter)
	if worth <= 0:
		return _empty()
	var row := band(worth)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var copper := int(round(float(row["copper"]) * rng.randf_range(0.8, 1.2)))
	# Whole silver pieces read better in a purse than a stray copper piece.
	copper = maxi(int(round(float(copper) / 10.0)) * 10, 10)
	var cap := int(row["cap"])
	var items: Array[String] = []
	if rng.randf() < HOARD_CHANCE:
		var hoard := pick(rng, cap, items)
		if hoard != "":
			items.append(hoard)
	for creature in encounter.creatures:
		if not creature is CreatureData:
			continue
		if rng.randf() >= CARRY_CHANCE:
			continue
		var carried := pick(rng, maxi(int(round(float(cap) * CARRY_SHARE)), 1), items)
		if carried != "":
			items.append(carried)
	return {"copper": copper, "items": items, "text": text_of(copper, items)}


## True when the drop holds something the party would hand to a hero: an item priced
## at HAND_OUT_VALUE or more. Coin alone does not count, because the purse takes it
## without a sheet, and a drop of scraps writes the log line only.
static func worth_handing(drop: Dictionary) -> bool:
	for path in drop.get("items", []):
		var item := load(String(path)) as ItemData
		if item != null and item.price_cp >= HAND_OUT_VALUE:
			return true
	return false


## The experience the creatures of a fight are worth. 0 when there are none.
static func worth_of(encounter: EncounterData) -> int:
	if encounter == null:
		return 0
	var total := 0
	for creature in encounter.creatures:
		if creature is CreatureData:
			total += creature.xp_value
	return total


## The band a fight of this worth pays.
static func band(worth: int) -> Dictionary:
	var row: Dictionary = BANDS[0]
	for entry in BANDS:
		if worth >= int(entry["xp"]):
			row = entry
	return row


## One item path the drop can hold: priced at or under `cap` and not already in
## the drop. Empty when the pool has nothing new to give.
static func pick(rng: RandomNumberGenerator, cap: int, taken: Array[String]) -> String:
	var pool := Treasure.items_under(cap)
	if pool.is_empty():
		return ""
	for _try in 12:
		var entry: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var path := String(entry["path"])
		if not taken.has(path):
			return path
	return ""


## The line the log reads when the party takes the drop.
static func text_of(copper: int, items: Array[String]) -> String:
	var parts: Array[String] = []
	if copper > 0:
		parts.append(Treasure.coins_text(copper))
	for path in items:
		var item := load(path) as ItemData
		if item != null:
			parts.append(item.display_name)
	if parts.is_empty():
		return ""
	return "You take %s from the fallen." % list_text(parts)


## "a", "a and b", "a, b and c".
static func list_text(parts: Array[String]) -> String:
	if parts.size() <= 1:
		return "" if parts.is_empty() else parts[0]
	var head := parts.slice(0, parts.size() - 1)
	return "%s and %s" % [", ".join(head), parts[parts.size() - 1]]


static func _empty() -> Dictionary:
	return {"copper": 0, "items": [], "text": ""}
