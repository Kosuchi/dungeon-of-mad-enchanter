class_name Enterprise
extends RefCounted
## A share of a town business (PLAN.md, M4).
##
## A business takes in a small sum each day. The party can buy a tenth of one, up
## to half of it, and takes its share of that sum in copper when it comes back
## from the dungeon. Pure: the caller moves the coin, as the frontier does.
##
## The money comes back slowly on purpose: a tenth costs twenty days of the whole
## takings, so a share is a long game and not a way to make coin fast.

## One purchase is a tenth of the business.
const STEP := 10
## The party never owns more than half of a business.
const MAX_SHARE := 50
## A tenth costs this many days of the whole takings.
const PAYBACK := 20

## What a whole business takes in a day, in copper. A stall keeps small books.
## The temple and the city hall take no coin for their work, so they are no trade.
const TAKINGS := {
	TownMap.Kind.SMITH: 160,
	TownMap.Kind.ARMOURY: 140,
	TownMap.Kind.GENERAL: 90,
	TownMap.Kind.ALCHEMIST: 120,
	TownMap.Kind.TAVERN: 100,
	TownMap.Kind.INN: 90,
	TownMap.Kind.DOCKS: 70,
	TownMap.Kind.WIZARD: 110,
	TownMap.Kind.ENCHANTER: 150,
	TownMap.Kind.PAWN: 70,
	TownMap.Kind.MARKET: 100,
	TownMap.Kind.STABLE: 60,
}


## True when this counter is a trade the party can buy into.
static func can_invest(kind: int) -> bool:
	return TAKINGS.has(kind)


## What the whole business takes in a day, in copper. 0 for a counter that is no
## trade.
static func takings(kind: int) -> int:
	return int(TAKINGS.get(kind, 0))


## What a tenth costs.
static func step_price(kind: int) -> int:
	return takings(kind) * PAYBACK


## How much of the business the party owns, in percent. 0 for a counter it has put
## no coin into.
static func owned(shares: Dictionary, kind: int) -> int:
	return maxi(int(shares.get(str(kind), 0)), 0)


## What the party's share pays in a day. A tenth of a shop that takes 1 gp 6 sp a
## day pays 1 sp 6 cp, so the coin is small.
static func day_pay(shares: Dictionary, kind: int) -> int:
	var held := owned(shares, kind)
	if held <= 0:
		return 0
	return floori(float(takings(kind)) * float(held) / 100.0)


## True when the party can buy one more tenth: the counter is a trade, the party
## holds less than half and the purse holds the price.
static func can_buy(shares: Dictionary, kind: int, purse: Purse) -> bool:
	if not can_invest(kind) or purse == null:
		return false
	if owned(shares, kind) + STEP > MAX_SHARE:
		return false
	return purse.can_pay(step_price(kind))


## Buys one tenth of the business. Returns what happened:
##   done   true when the party owns more of the trade now
##   cost   the coin paid
##   share  what the party owns after the purchase, in percent
##   text   the line for the counter and the log
static func buy(shares: Dictionary, purse: Purse, kind: int, name: String) -> Dictionary:
	if not can_buy(shares, kind, purse):
		return {"done": false}
	var cost := step_price(kind)
	if not purse.spend(cost):
		return {"done": false}
	var now := owned(shares, kind) + STEP
	shares[str(kind)] = now
	return {
		"done": true,
		"cost": cost,
		"share": now,
		"text": "You buy a tenth of %s for %s. You own %d%% of it." % [
			name, Treasure.coins_text(cost), now,
		],
	}


## A day's takings, paid on the party's shares. The caller writes the wallet.
## Returns
##   paid  the copper that came in
##   text  the line for the log, or "" when the party owns no share
static func day(wallet: TownSave) -> Dictionary:
	var paid := 0
	var parts: Array[String] = []
	for key in wallet.shares:
		var kind := str(key).to_int()
		var pay := day_pay(wallet.shares, kind)
		if pay <= 0:
			continue
		paid += pay
		parts.append("%s from the %s" % [Treasure.coins_text(pay), TownShops.kind_name(kind).to_lower()])
	if paid <= 0:
		return {"paid": 0, "text": ""}
	wallet.purse.add(paid)
	return {
		"paid": paid,
		"text": "Your shares pay %s: %s." % [Treasure.coins_text(paid), _join_words(parts)],
	}


## "a", "a and b", or "a, b and c".
static func _join_words(parts: Array[String]) -> String:
	if parts.size() <= 1:
		return "" if parts.is_empty() else parts[0]
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[parts.size() - 1]
