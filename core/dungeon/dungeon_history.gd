class_name DungeonHistory
extends RefCounted
## The history of one deep level (CC0).
##
## A dungeon is not new. Someone dug it, someone else took it, and the rooms show
## what each of them did with it: traps, shrines, hoards, homes, workshops and
## markets. This class rolls that history from the same seed as the level, so the
## story and the rooms always agree, and the same seed tells the same story.
##
## The result is plain data: the peoples, the chronicle the party hears when it
## arrives, and one line per room (its role, its holder, its name and its text).
## No node, no scene, so the checks can read a thousand histories headless.

## The creature file of the master, and the servant the deep court adds.
const MASTER_CREATURE := "res://content/creatures/alchemist_simulacrum.tres"
const SERVANT := "res://content/creatures/skeleton_servant.tres"

## The master of the deep. It is always there: the level exists because of it.
const MASTER := {
	"name": "the Simulacrum",
	"short": "Simulacrum",
	"kind": "copy",
	"fight": "res://content/encounters/simulacrum.tres",
	"line": "A copy of the enchanter, made of glass and wax, woke in the flooded laboratory and called the deep its own.",
}

## The peoples that came after it. Two of them hold the level with the master.
const PEOPLES := [
	{
		"name": "the Ash Goblin clan",
		"short": "Ash Goblin",
		"kind": "goblin",
		"fight": "res://content/encounters/deep_goblins.tres",
		"line": "The Ash Goblin clan break in through a collapsed shaft, looking for iron and glass.",
	},
	{
		"name": "the Drowned Choir",
		"short": "Choir",
		"kind": "cult",
		"fight": "res://content/encounters/deep_ghouls.tres",
		"line": "The Drowned Choir come down the well and sing to the black water.",
	},
	{
		"name": "the Salt Folk",
		"short": "Salt Folk",
		"kind": "dwarf",
		"fight": "res://content/encounters/deep_spiders.tres",
		"line": "The Salt Folk cut the first halls and leave when the salt runs out.",
	},
	{
		"name": "the Glass Wardens",
		"short": "Warden",
		"kind": "statue",
		"fight": "res://content/encounters/deep_wraiths.tres",
		"line": "The Glass Wardens walk out of the laboratory and count what they guard.",
	},
	{
		"name": "the Ooze Colony",
		"short": "Ooze",
		"kind": "ooze",
		"fight": "res://content/encounters/deep_jellies.tres",
		"line": "The Ooze Colony seeps through the cracks and eats what the others leave.",
	},
]

## What a people builds in a room it holds. The rooms of a level take these in
## turn, so a level has a trap, a shrine, a home and a market in some order.
const BUILDS := [
	{
		"role": DungeonGen.Role.TRAP,
		"event": DungeonGen.Event.TRAP,
		"event_id": "trap",
		"name": "%s Trap Gallery",
		"text": "%s set needles in the floor here. Their marks are still fresh.",
	},
	{
		"role": DungeonGen.Role.SHRINE,
		"event": DungeonGen.Event.LORE_TEXT,
		"event_id": "shrine",
		"name": "Shrine of the %s",
		"text": "%s raised this shrine. A stone face watches the door.",
	},
	{
		"role": DungeonGen.Role.HOME,
		"event": DungeonGen.Event.NONE,
		"event_id": "home",
		"name": "%s Warren",
		"text": "%s live here. Bedrolls, bones and a cold hearth fill the room.",
	},
	{
		"role": DungeonGen.Role.WORKSHOP,
		"event": DungeonGen.Event.NONE,
		"event_id": "workshop",
		"name": "%s Workshop",
		"text": "%s work here. Benches, tools and half-made things line the walls.",
	},
	{
		"role": DungeonGen.Role.TRADE,
		"event": DungeonGen.Event.NONE,
		"event_id": "trade",
		"name": "%s Market",
		"text": "%s trade here. Empty crates and a chalk board of debts remain.",
	},
	{
		"role": DungeonGen.Role.GUARDROOM,
		"event": DungeonGen.Event.FIXED_ENCOUNTER,
		"event_id": "guardroom",
		"name": "%s Watch",
		"text": "%s keep a watch here. A horn hangs by the door.",
	},
]


## What a shrine gives a party, by the kind of people that raised it. A shrine
## mends wounds or sets a guard, in the way of the people who built it: the Choir
## heals the most, the Wardens set a guard instead of healing.
const BLESSINGS := {
	"cult": {
		"heal": 8, "guard": 0,
		"word": "The Choir's song closes the wounds.",
	},
	"dwarf": {
		"heal": 6, "guard": 0,
		"word": "The Salt Folk's stone drinks the pain.",
	},
	"goblin": {
		"heal": 4, "guard": 0,
		"word": "The clan's shrine gives back a little.",
	},
	"ooze": {
		"heal": 2, "guard": 0,
		"word": "The colony's wet stone closes a little.",
	},
	"statue": {
		"heal": 0, "guard": 2,
		"word": "The Wardens count the party as theirs, and set a guard on them.",
	},
}


## The blessing of the shrine a people raised, by the holder's name.
static func blessing(holder: String) -> Dictionary:
	var plain := {"heal": 4, "guard": 0, "word": ""}
	for people: Dictionary in PEOPLES:
		if String(people["name"]) != holder:
			continue
		var kind := String(people["kind"])
		if not BLESSINGS.has(kind):
			return plain
		var found: Dictionary = BLESSINGS[kind]
		return found
	return plain


## The boss fight by band of depth. The first vault holds the Simulacrum and two
## skeleton servants; deeper vaults hold the same master with a guard, then with a
## whole court, so a deep level is harder and does not repeat the same three foes.
const BOSS_FIGHTS := [
	"res://content/encounters/simulacrum.tres",
	"res://content/encounters/simulacrum_guard.tres",
	"res://content/encounters/simulacrum_court.tres",
]


## The boss fight file of a depth: 2 and 3 keep the plain vault, 4 and 5 add the
## guard, 6 and deeper bring the court.
static func boss_fight(depth: int) -> String:
	var band := clampi(floori(float(depth - 2) / 2.0), 0, BOSS_FIGHTS.size() - 1)
	return String(BOSS_FIGHTS[band])


## The boss fight of a depth, made fresh so a deeper vault stays harder than a
## mid one: the master gains 4 hit points for every depth past 2 and a point of
## armour class every 4, and each two depths past 6 add a servant to its court.
static func boss_fight_data(depth: int) -> EncounterData:
	var base := load(boss_fight(depth)) as EncounterData
	if base == null:
		return null
	var fight := base.duplicate() as EncounterData
	var creatures: Array = base.creatures.duplicate()
	if not creatures.is_empty():
		creatures[0] = _master(depth)
	for i in extra_servants(depth):
		creatures.append(court_servant(depth))
	fight.creatures = creatures
	return fight


## A servant the deep court adds. It is tougher the deeper the vault, so a deep
## court is harder in quality as well as in count: 2 hit points for every depth
## past 6, a point of armour class every 4, and a point of attack every 6.
static func court_servant(depth: int) -> CreatureData:
	var copy := (load(SERVANT) as CreatureData).duplicate() as CreatureData
	var steps := maxi(depth - 6, 0)
	copy.hit_points += 2 * steps
	copy.armor_class += mini(floori(float(steps) / 4.0), 4)
	copy.attack_bonus += mini(floori(float(steps) / 6.0), 3)
	copy.xp_value += 10 * steps
	return copy


## The Simulacrum of a depth, tougher than the one in the file.
static func _master(depth: int) -> CreatureData:
	var copy := (load(MASTER_CREATURE) as CreatureData).duplicate() as CreatureData
	var steps := maxi(depth - 2, 0)
	copy.hit_points += 4 * steps
	copy.armor_class += mini(floori(float(steps) / 4.0), 4)
	copy.xp_value += 25 * steps
	return copy


## Servants the court adds past depth 6: one for every two depths, up to six.
static func extra_servants(depth: int) -> int:
	if depth <= 6:
		return 0
	return mini(floori(float(depth - 6) / 2.0), 6)


## Every fight a deep room can use, so the content check knows they are not
## orphans: the boss room and the guard posts.
static func fights() -> Array[String]:
	var list: Array[String] = []
	for path in BOSS_FIGHTS:
		list.append(String(path))
	for people: Dictionary in PEOPLES:
		var path := String(people["fight"])
		if not list.has(path):
			list.append(path)
	return list


## The history of a level, with the entrance, the boss room and the treasure room
## already placed by the generator. `ways` holds how many ways in each room has
## and `near` how many grid steps it lies from the entrance: the history uses them
## to put its deeds where the map says they belong.
static func make(
	seed_: int,
	ways: Array,
	near: Array,
	entrance: int,
	boss: int,
	treasure: int,
) -> Dictionary:
	var rooms := ways.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 31 + 5
	var peoples: Array = [MASTER]
	var pool: Array = PEOPLES.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	peoples.append(pool[0])
	peoples.append(pool[1])

	var lines: Array = []
	for i in rooms:
		lines.append({
			"role": DungeonGen.Role.HALL,
			"event": DungeonGen.Event.NONE,
			"event_id": "",
			"holder": "",
			"name": "Bare Chamber",
			"text": "A chamber cut from the living rock, empty and cold.",
			"fight": "",
		})
	if entrance >= 0 and entrance < rooms:
		lines[entrance] = {
			"role": DungeonGen.Role.ENTRANCE,
			"event": DungeonGen.Event.NONE,
			"event_id": "",
			"holder": String(MASTER["name"]),
			"name": "The Simulacrum's Gate",
			"text": "Cold air climbs the stairwell. The Simulacrum's mark is cut into the lintel.",
			"fight": "",
		}
	if boss >= 0 and boss < rooms:
		lines[boss] = {
			"role": DungeonGen.Role.BOSS,
			"event": DungeonGen.Event.BOSS,
			"event_id": "boss",
			"holder": String(MASTER["name"]),
			"name": "Vault of the Simulacrum",
			"text": "A copy of the enchanter waits here. It has waited a long time.",
			"fight": String(MASTER["fight"]),
		}
	var keeper: Dictionary = peoples[1 + rng.randi_range(0, 1)]
	if treasure >= 0 and treasure < rooms:
		lines[treasure] = {
			"role": DungeonGen.Role.TREASURE,
			"event": DungeonGen.Event.TREASURE,
			"event_id": "treasure",
			"holder": String(keeper["name"]),
			"name": "%s Hoard" % String(keeper["short"]),
			"text": "%s keep their takings here, behind a false wall." % _cap(String(keeper["name"])),
			"fight": "",
		}

	# The history shapes the map, not only the labels. A trap sits where the ways
	# of the level cross (two ways in, so every party that passes must go through
	# it), a shrine stands at a dead end (one way in), and the homes lie near the
	# entrance, where the people lived and could flee.
	var free: Array[int] = []
	for index in rooms:
		if index != entrance and index != boss and index != treasure:
			free.append(index)
	# One people builds the trap and the other raises the shrine, so both of them
	# hold a room of their own and the chronicle has a place to tell each year.
	var trap_by := 1 + rng.randi_range(0, 1)
	if not free.is_empty():
		var trap_at := _with_ways(ways, free, 2, rng)
		if trap_at < 0:
			trap_at = free[rng.randi_range(0, free.size() - 1)]
		free.erase(trap_at)
		_place(lines, trap_at, BUILDS[0], peoples[trap_by])
	# A shrine is always raised: a people's year is told there, so every level has
	# a place for it. A dead end suits a shrine best, then a quiet pass-through.
	if not free.is_empty():
		var shrine_at := _with_ways(ways, free, 1, rng)
		if shrine_at < 0:
			shrine_at = _with_ways(ways, free, 2, rng)
		if shrine_at < 0:
			shrine_at = free[rng.randi_range(0, free.size() - 1)]
		free.erase(shrine_at)
		_place(lines, shrine_at, BUILDS[1], peoples[3 - trap_by])
	# Two homes, as near the gate as the map allows.
	for i in mini(2, free.size()):
		var home_at := _nearest(near, free, rng)
		if home_at < 0:
			break
		free.erase(home_at)
		_place(lines, home_at, BUILDS[2], peoples[1 + rng.randi_range(0, 1)])
	# The rest are shuffled, so the level is a mix of hands and not one clan's work.
	if not free.is_empty():
		var order: Array = []
		for i in range(3, BUILDS.size()):
			order.append(BUILDS[i])
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = order[i]
			order[i] = order[j]
			order[j] = swap
		for i in free.size():
			_place(lines, free[i], order[i % order.size()], peoples[1 + (i % 2)])

	return {
		"peoples": peoples,
		"rooms": lines,
		"story": _chronicle(rng, peoples, lines, entrance, boss, treasure),
	}


## A free room with `count` ways in, at random, or -1 when none has that many.
static func _with_ways(ways: Array, free: Array[int], count: int, rng: RandomNumberGenerator) -> int:
	var pool: Array[int] = []
	for index in free:
		if int(ways[index]) == count:
			pool.append(index)
	if pool.is_empty():
		return -1
	return pool[rng.randi_range(0, pool.size() - 1)]


## The free room nearest the entrance, at random among the rooms at that distance.
static func _nearest(near: Array, free: Array[int], rng: RandomNumberGenerator) -> int:
	var pool: Array[int] = []
	var best := -1
	for index in free:
		var distance := int(near[index])
		if best < 0 or distance < best:
			best = distance
			pool = [index]
		elif distance == best:
			pool.append(index)
	if pool.is_empty():
		return -1
	return pool[rng.randi_range(0, pool.size() - 1)]


## One room takes one build, by the people that made it.
static func _place(lines: Array, index: int, build: Dictionary, people: Dictionary) -> void:
	lines[index] = {
		"role": build["role"],
		"event": build["event"],
		"event_id": build["event_id"],
		"holder": String(people["name"]),
		"name": String(build["name"]) % String(people["short"]),
		"text": String(build["text"]) % _cap(String(people["name"])),
		"fight": String(people["fight"]) if int(build["event"]) == DungeonGen.Event.FIXED_ENCOUNTER else "",
	}


## The years, in order, each tied to the room where the party learns it: the
## founding at the gate, a people's year at its shrine, the seal at the vault.
## The party hears one piece at a time, not the whole story at once.
static func _chronicle(
	rng: RandomNumberGenerator,
	peoples: Array,
	lines: Array,
	entrance: int,
	boss: int,
	treasure: int,
) -> Array:
	var story: Array = []
	var year := 1
	story.append(_year(year, String(MASTER["line"]), entrance))
	year += rng.randi_range(3, 9)
	story.append(_year(year, String(peoples[1]["line"]), _place_of(lines, peoples[1], entrance)))
	year += rng.randi_range(3, 9)
	story.append(_year(year, String(peoples[2]["line"]), _place_of(lines, peoples[2], entrance)))
	year += rng.randi_range(2, 6)
	story.append(_year(
		year,
		"The Simulacrum fills the halls with glass and wax servants, and the water rises.",
		_place_of_event(lines, "treasure", boss),
	))
	year += rng.randi_range(2, 6)
	if rng.randi_range(0, 1) == 0:
		story.append(_year(
			year,
			"%s and %s trade at the market, and cheat each other." % [
				_cap(String(peoples[1]["name"])), String(peoples[2]["name"]),
			],
			_place_of_event(lines, "trade", _place_of_event(lines, "trap", treasure)),
		))
	else:
		story.append(_year(
			year,
			"%s and %s fight over the stair. The marks of that fight are still on the walls." % [
				_cap(String(peoples[1]["name"])), String(peoples[2]["name"]),
			],
			_place_of_event(lines, "trap", _place_of_event(lines, "trade", treasure)),
		))
	year += rng.randi_range(2, 8)
	story.append(_year(
		year,
		"The Simulacrum seals the last stair and waits for the next fool with a torch.",
		boss,
	))
	return story


## One dated line, and the room where it is told.
static func _year(year: int, text: String, place: int) -> Dictionary:
	return {"year": year, "text": "Year %d. %s" % [year, text], "place": place}


## The room where a people's year is told: its shrine first, then any room it
## holds, then `fallback`.
static func _place_of(lines: Array, people: Dictionary, fallback: int) -> int:
	var holder := String(people["name"])
	var any := -1
	for index in lines.size():
		var line: Dictionary = lines[index]
		if String(line["holder"]) != holder:
			continue
		if String(line["event_id"]) == "shrine":
			return index
		if any < 0:
			any = index
	return any if any >= 0 else fallback


## The room with an event, or `fallback`.
static func _place_of_event(lines: Array, event: String, fallback: int) -> int:
	for index in lines.size():
		if String((lines[index] as Dictionary)["event_id"]) == event:
			return index
	return fallback


## The first letter of a sentence, so a name that starts with "the" reads well.
static func _cap(text: String) -> String:
	if text.is_empty():
		return text
	return text.substr(0, 1).to_upper() + text.substr(1)
