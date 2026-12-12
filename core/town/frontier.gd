class_name Frontier
extends RefCounted
## The frontier in the Shadow Woods (PLAN.md, M5). Pure: the caller moves the coin.
##
## The council grants the clearing after a job, with settlers to work it. The party
## spends coin and settlers on buildings. A building can need another one first,
## and every woodcutter's hut makes the next building cheaper.
##
## A day passes each time the party comes back from the dungeon, and the day itself
## turns in `TownClock.turn`, never here. Every building that stands then brings its
## material and its rent, and pays its upkeep. The
## material waits in the store until the party loads the cart and sells the load
## in town.

## The settlers who come with the deed.
const SETTLERS := 4
## What one lodgings adds to the settlers.
const LODGINGS_SETTLERS := 2
## What one woodcutter's hut takes off the next building.
const WOODCUTTER_DISCOUNT := 1000
## No building costs less than this, however many huts stand.
const CHEAPEST := 1000
## What the cart holds in one load, in units of material.
const CART_LOAD := 20

## What the frontier stores, and what the town pays for a unit of it.
const MATERIALS := {
	"timber": {"name": "Timber", "price": 30},
	"meat": {"name": "Meat", "price": 50},
	"grain": {"name": "Grain", "price": 20},
	"stone": {"name": "Stone", "price": 40},
}

## One building: its id, name, cost in copper, settlers it needs, the building it
## needs first, what it brings in a day (`makes` and `rate`), its `tax` and its
## `upkeep` in copper a day, and the line the panel shows.
const BUILDINGS := [
	{
		"id": "palisade",
		"name": "Palisade",
		"cost": 6000,
		"settlers": 0,
		"needs": "",
		"makes": "",
		"rate": 0,
		"tax": 0,
		"upkeep": 30,
		"text": "A wall of stakes round the clearing.",
	},
	{
		"id": "lodgings",
		"name": "Lodgings",
		"cost": 4000,
		"settlers": 0,
		"needs": "palisade",
		"makes": "",
		"rate": 0,
		"tax": 120,
		"upkeep": 60,
		"text": "Beds for the settlers: two more join, and the rent brings 1 gp 2 sp a day.",
	},
	{
		"id": "woodcutter",
		"name": "Woodcutter's hut",
		"cost": 3000,
		"settlers": 1,
		"needs": "palisade",
		"makes": "timber",
		"rate": 4,
		"tax": 0,
		"upkeep": 40,
		"text": "Cut timber: 4 timber a day, and every later building costs 10 gp less.",
	},
	{
		"id": "hunters_lodge",
		"name": "Hunter's lodge",
		"cost": 3500,
		"settlers": 1,
		"needs": "palisade",
		"makes": "meat",
		"rate": 2,
		"tax": 0,
		"upkeep": 50,
		"text": "Meat and rest: 2 meat a day, and the party heals when it comes in.",
	},
	{
		"id": "farm",
		"name": "Farm",
		"cost": 3000,
		"settlers": 1,
		"needs": "palisade",
		"makes": "grain",
		"rate": 4,
		"tax": 0,
		"upkeep": 40,
		"text": "Fields of rye: 4 grain a day.",
	},
	{
		"id": "quarry",
		"name": "Quarry",
		"cost": 5000,
		"settlers": 1,
		"needs": "palisade",
		"makes": "stone",
		"rate": 2,
		"tax": 0,
		"upkeep": 80,
		"text": "Cut stone from the scarp: 2 stone a day.",
	},
]


## The council's gift: the clearing and the settlers who work it. A job done at the
## city hall or a deep level cleared at its boss earns it once. Returns the line to
## log, or "" when the party already holds the ground.
static func grant(wallet: TownSave) -> String:
	if wallet.deed:
		return ""
	wallet.deed = true
	wallet.followers = SETTLERS
	return "The council grants you the clearing in the Shadow Woods, and %d settlers to work it." % SETTLERS


## The line that points the party at the ground the council gave it, or "" when
## there is nothing to point at: no deed, or a frontier already built.
static func pointer(wallet: TownSave) -> String:
	if not wallet.deed or count(wallet.built) > 0:
		return ""
	return "The clearing beyond the Shadow Woods Gate is yours. The settlers wait there."


## One building by id, or an empty dictionary.
static func building(id: String) -> Dictionary:
	for entry in BUILDINGS:
		if String(entry["id"]) == id:
			return entry
	return {}


## One material by id, or an empty dictionary.
static func material(id: String) -> Dictionary:
	return MATERIALS.get(id, {})


## True when the building stands.
static func is_built(built: Array, id: String) -> bool:
	return built.has(id)


## How many buildings stand.
static func count(built: Array) -> int:
	return built.size()


## The settlers at work in the buildings that stand.
static func workers(built: Array) -> int:
	var total := 0
	for id in built:
		total += int(building(String(id)).get("settlers", 0))
	return total


## The settlers with no work yet.
static func free_settlers(followers: int, built: Array) -> int:
	return maxi(followers - workers(built), 0)


## What a building costs now: its price less 10 gp for every woodcutter's hut, and
## never under 10 gp.
static func cost(id: String, built: Array) -> int:
	var base := int(building(id).get("cost", 0))
	var huts := 0
	for entry in built:
		if String(entry) == "woodcutter":
			huts += 1
	return maxi(base - huts * WOODCUTTER_DISCOUNT, CHEAPEST)


## The building that must stand first, or "" when nothing is needed.
static func missing(built: Array, id: String) -> String:
	var needs := String(building(id).get("needs", ""))
	if needs == "" or is_built(built, needs):
		return ""
	return needs


## True when the party can put this building up: not already built, the building it
## needs stands, the purse can pay and a settler is free to work it.
static func can_build(id: String, built: Array, purse: Purse, followers: int) -> bool:
	var entry := building(id)
	if entry.is_empty() or is_built(built, id):
		return false
	if missing(built, id) != "":
		return false
	if not purse.can_pay(cost(id, built)):
		return false
	return free_settlers(followers, built) >= int(entry.get("settlers", 0))


## Puts a building up. Returns what happened:
##   done      true when the building stands now
##   cost      the coin paid
##   followers the settlers after the building (lodgings bring two more)
##   text      the line for the log
static func build(id: String, built: Array, purse: Purse, followers: int) -> Dictionary:
	if not can_build(id, built, purse, followers):
		return {"done": false}
	var entry := building(id)
	var paid := cost(id, built)
	purse.spend(paid)
	built.append(id)
	var after := followers
	if id == "lodgings":
		after += LODGINGS_SETTLERS
	return {
		"done": true,
		"cost": paid,
		"followers": after,
		"text": "The %s stands. You pay %s." % [entry["name"], Treasure.coins_text(paid)],
	}


## A day's work at the frontier. Every building with a settler to work it brings
## its material into the store, and every building that stands brings its rent and
## pays its upkeep. The purse pays what it can and never goes below zero. The
## caller turns the day (`TownClock.turn`) and writes the wallet. Returns
##   done      true when at least one building stands
##   brought   material id -> units that came in
##   tax       copper the rent brought
##   upkeep    copper the upkeep asked for
##   paid      copper the purse paid of it
##   text      the line for the log
static func work(wallet: TownSave) -> Dictionary:
	if wallet.built.is_empty():
		return {"done": false}
	var brought := {}
	var tax := 0
	var upkeep := 0
	# One settler works one building. A file with more buildings than settlers, as a
	# hand-edited one may hold, keeps the buildings that came first at work and
	# leaves the rest with nobody to run them: they bring nothing, but they still
	# stand and still ask for their upkeep.
	var hands := maxi(wallet.followers, 0)
	var at_work := 0
	for id in wallet.built:
		var entry := building(String(id))
		tax += int(entry.get("tax", 0))
		upkeep += int(entry.get("upkeep", 0))
		var need := int(entry.get("settlers", 0))
		if need > 0 and at_work + need > hands:
			continue
		at_work += need
		var makes := String(entry.get("makes", ""))
		var rate := int(entry.get("rate", 0))
		if makes == "" or rate <= 0:
			continue
		wallet.stock[makes] = int(wallet.stock.get(makes, 0)) + rate
		brought[makes] = int(brought.get(makes, 0)) + rate
	wallet.purse.add(tax)
	var paid: int = mini(upkeep, wallet.purse.copper)
	wallet.purse.spend(paid)
	return {
		"done": true,
		"brought": brought,
		"tax": tax,
		"upkeep": upkeep,
		"paid": paid,
		"text": _work_text(brought, tax, upkeep, paid),
	}


## The line a day's work makes: what came in, what the rent brought and what the
## upkeep took.
static func _work_text(brought: Dictionary, tax: int, upkeep: int, paid: int) -> String:
	var parts: Array[String] = []
	for id in brought:
		parts.append("%d %s" % [int(brought[id]), String(material(id).get("name", id)).to_lower()])
	var said := ""
	if not parts.is_empty():
		said = "The settlers bring " + _join_words(parts) + "."
	if tax > 0:
		said += " The rent brings %s." % Treasure.coins_text(tax)
	if upkeep > 0:
		said += " The upkeep takes %s." % Treasure.coins_text(paid)
		if paid < upkeep:
			said += " The purse is short by %s." % Treasure.coins_text(upkeep - paid)
	return said.strip_edges()


## "a", "a and b", or "a, b and c".
static func _join_words(parts: Array[String]) -> String:
	if parts.size() <= 1:
		return "" if parts.is_empty() else parts[0]
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[parts.size() - 1]


## Every unit in the store.
static func stock_units(stock: Dictionary) -> int:
	var total := 0
	for id in stock:
		total += maxi(int(stock[id]), 0)
	return total


## Every unit in the cart.
static func cart_units(cart: Dictionary) -> int:
	var total := 0
	for id in cart:
		total += maxi(int(cart[id]), 0)
	return total


## What the town pays for the load in the cart.
static func cart_value(cart: Dictionary) -> int:
	var total := 0
	for id in cart:
		total += maxi(int(cart[id]), 0) * int(material(String(id)).get("price", 0))
	return total


## Moves material from the store into the cart, up to one load. Returns the units
## moved.
static func load_cart(wallet: TownSave) -> int:
	var room: int = CART_LOAD - cart_units(wallet.cart)
	var moved := 0
	for id in MATERIALS:
		if room <= 0:
			break
		var have := int(wallet.stock.get(id, 0))
		var take: int = mini(have, room)
		if take <= 0:
			continue
		wallet.stock[id] = have - take
		wallet.cart[id] = int(wallet.cart.get(id, 0)) + take
		room -= take
		moved += take
	return moved


## Sells the cart load to the town: the coin goes into the purse and the cart
## empties. Returns the coin paid.
static func sell_cart(wallet: TownSave) -> int:
	var paid := cart_value(wallet.cart)
	wallet.purse.add(paid)
	wallet.cart.clear()
	return paid
