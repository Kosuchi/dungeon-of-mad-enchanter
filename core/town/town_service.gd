class_name TownService
extends RefCounted
## What a building does besides selling (PLAN.md, M4).
##
## A temple mends the party, an inn beds it, and the tavern, the hall, the quay
## and the stable give a line of news or work. Pure: it names the action, its
## price and the line it says. The view moves the coin and the hit points.

## One gold piece a hero for a mending, two silver a hero for a bed.
const MEND_PER_HERO := 100
const BED_PER_HERO := 20

## A shift on the quay pays 1 sp 1 cp to 2 sp, and one shift is all a day.
const SHIFT_BASE := 10
const SHIFT_RANGE := 10
const MAX_SHIFTS := 1
## The armoury charges 2 gp a hero for a day's drill, and the drill sets a guard
## of 1 armour class that holds until the next fight.
const TRAIN_PER_HERO := 200
const TRAIN_GUARD := 1
## The tavern's wager: a gold piece a throw. 15 or better pays 3 gp, 10 or better
## pays the stake back, and anything lower loses it.
const STAKE := 100
const WAGER_WIN := 15
const WAGER_PUSH := 10
const WAGER_WIN_PAY := 300
const WAGER_PUSH_PAY := 100

## The rumour and work lines, picked by a seeded roll so a visit repeats.
const RUMOURS := [
	"The cellar of the Hidden Store keeps its door shut after dark.",
	"A wagon came up from the quay empty and went back loaded.",
	"The enchanter's glass men walk the deep. They do not knock.",
	"Two of the council have not been seen since the seal was broke.",
	"Sister Maren mends for a coin, but she asks what hurt you.",
]
## The notices the city hall puts up, one at a time. The pay is in copper pieces
## and rises with the depth the notice asks about.
const BOUNTIES := [
		{"text": "Clear the goblin nest in the Hidden Store cellar.", "reward": 2000},
	{"text": "Bring back the seal the Wardens broke, from the vault.", "reward": 5000},
	{"text": "Find the wagon that went down to the deep and never came back.", "reward": 3500},
	{"text": "Put the enchanter's glass servants down, at any depth.", "reward": 6000},
	{"text": "Map the fourth level below the Hidden Store.", "reward": 4000},
	{"text": "Bring proof that the Simulacrum is dead.", "reward": 8000},
]
const JOBS := [
	"The council pays for the enchanter's head. Fifty gold, and a writ.",
	"A clerk copies the bounty: the vault below the Hidden Store.",
	"Work is thin. The council wants the deep cleared, and soon.",
]
const QUAY_LINES := [
	"Captain Sela will sail at dawn. The harbour road goes inland.",
	"Boats come from the salt towns with news and no answers.",
	"Water slaps the pilings. The quay is quiet today.",
]
const STABLE_LINES := [
	"A mule costs a gold a day, and it will not go below.",
	"Tomas knows every road above the ground. The deep is not his trade.",
	"The horses are fed. The road east is open.",
]


## The label of the building's one action. Empty when it only sells.
static func action(kind: int) -> String:
	match kind:
		TownMap.Kind.TEMPLE:
			return "Mend the party"
		TownMap.Kind.INN:
			return "Take a room"
		TownMap.Kind.TAVERN:
			return "Ask for news"
		TownMap.Kind.CITY_HALL:
			return "Ask for work"
		TownMap.Kind.DOCKS:
			return "Ask about a boat"
		TownMap.Kind.STABLE:
			return "Ask about a horse"
		_:
			return ""


## The second action of a counter: work, drill or a wager. Empty when the counter
## has only the one.
static func action2(kind: int) -> String:
	match kind:
		TownMap.Kind.DOCKS:
			return "Work a shift (pays %s to %s)" % [
				Treasure.coins_text(SHIFT_BASE + 1), Treasure.coins_text(SHIFT_BASE + SHIFT_RANGE),
			]
		TownMap.Kind.ARMOURY:
			return "Train the party (%s a hero)" % Treasure.coins_text(TRAIN_PER_HERO)
		TownMap.Kind.TAVERN:
			return "Lay a wager (%s a throw)" % Treasure.coins_text(STAKE)
		_:
			return ""


## What the party must know before it takes the second action, as a tooltip on the
## button: when a new shift comes, what the drill gives, how a wager pays.
static func second_tip(kind: int) -> String:
	match kind:
		TownMap.Kind.DOCKS:
			return (
				"One shift a day. A shift is a day of work, so the clock turns and the shops "
				+ "pay your shares. A new shift comes after a trip to the dungeon."
			)
		TownMap.Kind.ARMOURY:
			return "Every hero gets +%d armour class from the drill. It holds until the next fight." % TRAIN_GUARD
		TownMap.Kind.TAVERN:
			return "%d or better pays %s. %d or better pays the stake back." % [
				WAGER_WIN, Treasure.coins_text(WAGER_WIN_PAY), WAGER_PUSH,
			]
		_:
			return ""


## What the second action costs up front. A shift costs nothing, and a wager
## costs the stake.
static func cost2(kind: int, heroes: int) -> int:
	match kind:
		TownMap.Kind.ARMOURY:
			return TRAIN_PER_HERO * maxi(heroes, 0)
		TownMap.Kind.TAVERN:
			return STAKE
		_:
			return 0


## What one shift pays for a die roll of 1 to 10: 11 cp to 20 cp.
static func shift_pay(roll: int) -> int:
	return SHIFT_BASE + clampi(roll, 1, SHIFT_RANGE)


## True when every hero already has the drill's guard, so a second drill would
## take the coin and give nothing. An empty party is never drilled.
static func drilled(members: Array) -> bool:
	if members.is_empty():
		return false
	for hero in members:
		if hero.guard < TRAIN_GUARD:
			return false
	return true


## True while the party may still work today. The way home from the dungeon
## starts a new day.
static func can_work(wallet: TownSave) -> bool:
	return wallet.shifts < MAX_SHIFTS


## A shift on the quay. A shift is a day of work in town, so the town clock turns
## and the trades pay the party its share of the day's takings. Returns
##   done    true when the party worked
##   pay     the coin the shift brought
##   shares  the coin the day's trading brought
##   text    the line for the counter and the log
static func work(wallet: TownSave, roll: int) -> Dictionary:
	if not can_work(wallet):
		return {"done": false, "text": "The gang boss shakes her head. One shift a day is enough."}
	var pay := shift_pay(roll)
	wallet.purse.add(pay)
	wallet.shifts += 1
	# The shift is a day: the clock turns it and pays the shares with it.
	var turned := TownClock.turn(wallet)
	var text := "You work the quay from dawn to dusk. The pay is %s." % Treasure.coins_text(pay)
	var shares := int(turned.get("paid", 0))
	if shares > 0:
		text += " The day turns, and your shares pay %s." % Treasure.coins_text(shares)
	return {"done": true, "pay": pay, "shares": shares, "text": text}


## One throw of the tavern's dice, against a roll of 1 to 20. The stake leaves the
## purse and the winning goes back in. Returns
##   done  true when the party made the throw
##   roll  the die
##   win   the coin the throw made, less the stake when it lost
##   text  the line for the counter and the log
static func wager(wallet: TownSave, roll: int) -> Dictionary:
	if not wallet.purse.can_pay(STAKE):
		return {"done": false, "text": "A wager costs %s. The purse is short." % Treasure.coins_text(STAKE)}
	wallet.purse.spend(STAKE)
	if roll >= WAGER_WIN:
		wallet.purse.add(WAGER_WIN_PAY)
		return {
			"done": true,
			"roll": roll,
			"win": WAGER_WIN_PAY - STAKE,
			"text": "You roll %d. Odo pays out %s, so the throw leaves you %s up." % [
				roll, Treasure.coins_text(WAGER_WIN_PAY), Treasure.coins_text(WAGER_WIN_PAY - STAKE),
			],
		}
	if roll >= WAGER_PUSH:
		wallet.purse.add(WAGER_PUSH_PAY)
		return {
			"done": true,
			"roll": roll,
			"win": 0,
			"text": "You roll %d. Odo pushes the stake back across the table." % roll,
		}
	return {
		"done": true,
		"roll": roll,
		"win": -STAKE,
		"text": "You roll %d. Odo sweeps the gold piece into his apron." % roll,
	}


## What the action costs. A hero count of 0 costs nothing, so a mending with no
## party never charges.
static func cost(kind: int, heroes: int) -> int:
	var count := maxi(heroes, 0)
	match kind:
		TownMap.Kind.TEMPLE:
			return MEND_PER_HERO * count
		TownMap.Kind.INN:
			return BED_PER_HERO * count
		_:
			return 0


## The line the action says. `rng` picks a rumour, so the same visit repeats.
static func line(kind: int, rng: RandomNumberGenerator) -> String:
	match kind:
		TownMap.Kind.TAVERN:
			return RUMOURS[rng.randi_range(0, RUMOURS.size() - 1)]
		TownMap.Kind.CITY_HALL:
			return JOBS[rng.randi_range(0, JOBS.size() - 1)]
		TownMap.Kind.DOCKS:
			return QUAY_LINES[rng.randi_range(0, QUAY_LINES.size() - 1)]
		TownMap.Kind.STABLE:
			return STABLE_LINES[rng.randi_range(0, STABLE_LINES.size() - 1)]
		_:
			return ""


## True when the action heals the party to full: the temple and the inn.
static func mends(kind: int) -> bool:
	return kind == TownMap.Kind.TEMPLE or kind == TownMap.Kind.INN


## The notice with this number. The list comes round again after the last one.
static func bounty(index: int) -> Dictionary:
	return BOUNTIES[posmod(index, BOUNTIES.size())]


## The pay of a notice, in copper pieces.
static func bounty_reward(index: int) -> int:
	return int(bounty(index)["reward"])


## The number of the notice after this one.
static func next_bounty(index: int) -> int:
	return posmod(index + 1, BOUNTIES.size())


## How many notices the hall has.
static func bounty_count() -> int:
	return BOUNTIES.size()
