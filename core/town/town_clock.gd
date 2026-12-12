class_name TownClock
extends RefCounted
## The town's clock (PLAN.md, M4).
##
## Every day change goes through `turn`, so the day counts once a step, whether the
## party worked a shift at the docks, slept, or walked home from the dungeon. The
## turn also pays the party its share of every trade it has put coin into, so the
## shares gather on the same clock as the day.

## Turns the day over. The caller writes the wallet. Returns
##   day   the day after the turn
##   paid  the coin the shares brought that day
##   text  the line for the log, or "" when no share paid
static func turn(wallet: TownSave) -> Dictionary:
	wallet.day += 1
	var shared := Enterprise.day(wallet)
	return {
		"day": wallet.day,
		"paid": int(shared.get("paid", 0)),
		"text": String(shared.get("text", "")),
	}
