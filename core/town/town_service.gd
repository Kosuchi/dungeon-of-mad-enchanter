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
