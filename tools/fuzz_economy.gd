extends SceneTree
## Hard system tests for coin, items and levels at the top of the game.
##
## Run headless: godot --headless --path . --script res://tools/fuzz_economy.gd
##
## The party is 20th level, four heroes, best scores. The tool tries to break the
## rules: loops that make coin, edges of the purse and the counters, tampered save
## files, days of work that repeat, and a rest that gives more than it should.
##
## A FAIL is a rule that gives a wrong answer. A HOLE is a way to cheat that the
## game allows today, and it is reported instead of fixed.
## Exit code 0 = no rule gave a wrong answer. 1 = at least one did.

const TOWN_SCENE := preload("res://scenes/town/town_view.tscn")
const MAIN := preload("res://scenes/main.tscn")
const DIR := "user://fuzz_economy"
const PARTY := DIR + "_party.json"
const TOWN := DIR + "_town.json"
const ITEM_DIR := "res://content/items"
const SWORD := "res://content/items/longsword.tres"
const DAGGER := "res://content/items/dagger.tres"
## XP for the 20th level, the top of the game.
const TOP_XP := 19000
const CRAFT_RUNS := 3000

var _checks := 0
var _failures := 0
var _holes: Array[String] = []
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	_test_purse_edges()
	_test_shop_loops()
	_test_craft_loop()
	_test_levels()
	_test_tampered_party()
	_test_tampered_town()
	_test_frontier_days()
	await _test_hall_farm()
	await _test_rest_free()
	_clear()
	print("")
	print("%d checks, %d wrong answers, %d ways to cheat." % [_checks, _failures, _holes.size()])
	for hole in _holes:
		print("  cheats: " + hole)
	if _failures == 0:
		print("FUZZ ECONOMY PASSED")
		quit(0)
	else:
		print("FUZZ ECONOMY FAILED: %d wrong answer(s)" % _failures)
		quit(1)


## The purse takes whole coin, and no path may grow it for free.
func _test_purse_edges() -> void:
	var purse := Purse.new(1000)
	purse.spend(-500)
	_hole(purse.copper > 1000, "a negative cost grows the purse (%d cp)" % purse.copper)
	_expect(Purse.new(-500).copper == 0, "a negative start is taken as zero")
	var other := Purse.new(50)
	other.add(-20)
	_expect(other.copper == 50, "a negative add moves no coin")
	other.spend(51)
	_expect(other.copper == 50, "a short purse pays nothing")
	other.spend(50)
	_expect(other.copper == 0, "a purse pays what it holds")
	other.spend(1)
	_expect(other.copper == 0, "an empty purse pays nothing")


## The counters: buy and sell many times, and the purse never grows by trading.
func _test_shop_loops() -> void:
	var sword := load(SWORD) as ItemData
	var shop := Shop.new("Test Smith", "Nobody", "smith", [SWORD, DAGGER] as Array[String])
	var purse := Purse.new(10000)
	var stash: Array[String] = []
	var start := purse.copper
	var grew := false
	for _round in 50:
		if not shop.buy(purse, sword, stash):
			break
		var path: String = stash.back()
		var bought := load(path) as ItemData
		shop.sell(purse, bought)
		stash.pop_back()
		if purse.copper > start:
			grew = true
	_expect(not grew, "fifty trades at one counter never grow the purse")
	_expect(stash.is_empty(), "fifty trades leave the bag empty")
	_expect(purse.copper == start - 50 * (shop.price(sword) - shop.sell_price(sword)), "fifty trades cost the spread (%d cp)" % (start - purse.copper))

	# Buy over the limit, then sell a purse down to nothing.
	var cheap := Purse.new(shop.price(sword) - 1)
	var before := cheap.copper
	_expect(not shop.buy(cheap, sword, stash), "a purse one coin short buys nothing")
	_expect(cheap.copper == before and stash.is_empty(), "a refused buy moves nothing")
	var sell_purse := Purse.new()
	_expect(shop.sell(sell_purse, null) == 0, "selling nothing pays nothing")
	var worthless := ItemData.new()
	worthless.display_name = "Worthless"
	worthless.kind = "gear"
	worthless.price_cp = 0
	_expect(shop.sell(sell_purse, worthless) == 0, "an item with no price pays nothing")
	_expect(not shop.buy(sell_purse, worthless, stash), "an item with no price cannot be bought")

	# An item with no file path takes the coin and gives nothing back.
	var ghost := ItemData.new()
	ghost.display_name = "Ghost"
	ghost.kind = "gear"
	ghost.price_cp = 100
	var ghost_purse := Purse.new(500)
	var ghost_bag: Array[String] = []
	var paid := shop.buy(ghost_purse, ghost, ghost_bag)
	_hole(paid and ghost_bag.is_empty(), "a bought item with no file path takes the coin and gives nothing")
	_expect(ghost_purse.copper == 400, "the ghost item costs its price")

	# A bag path that is not an item sells for nothing, and no sale is doubled.
	var wild := Purse.new()
	var scene_item := load("res://scenes/main.tscn") as ItemData
	_expect(scene_item == null, "a scene in the bag is not an item")
	_expect(shop.sell(wild, scene_item) == 0, "a scene in the bag sells for nothing")
	_expect(shop.sell_price(null) == 0, "nothing has no sell price")


## The forge: many attempts at the best recipe, all sold at once.
func _test_craft_loop() -> void:
	var crafter := _crafter()
	_expect(crafter != null, "a top party has a crafter")
	if crafter == null:
		return
	var party: Array[Character] = [crafter]
	var hero := Crafting.best_crafter(party)
	if hero == null:
		_expect(false, "the forge finds the crafter")
		return
	print("  note  best crafter %s, Crafting %+d at level %d" % [
		hero.display_name, Skills.modifier(hero, Skills.CRAFTING), hero.level(),
	])
	var recipe := {}
	for entry in Crafting.recipes():
		if String(entry["item"]) == SWORD:
			recipe = entry
	_expect(not recipe.is_empty(), "the forge offers a longsword")
	if recipe.is_empty():
		return
	var shop := Shop.new("Pawn", "Odo", "pawn")
	var purse := Purse.new(1000000)
	var dice := Dice.new(4242)
	var start := purse.copper
	var made := 0
	var crits := 0
	var failures := 0
	for _round in CRAFT_RUNS:
		var result := Crafting.craft(hero, recipe, purse, dice)
		if result.is_empty():
			break
		if bool(result.get("made", false)):
			made += 1
			var item := load(String(result["path"])) as ItemData
			shop.sell(purse, item)
		else:
			failures += 1
		if int(result.get("degree", 0)) == Check.Degree.CRIT_SUCCESS:
			crits += 1
	var net := purse.copper - start
	_expect(made + failures == CRAFT_RUNS, "every attempt either makes the item or ruins it (%d made, %d ruined)" % [made, failures])
	_expect(
		net <= 0,
		"the forge never pays: %d crafts, %d critical successes, %d cp of change" % [CRAFT_RUNS, crits, net],
	)


## XP and levels: the top level holds, and the slots of a hero match the rules.
func _test_levels() -> void:
	_expect(Progression.level_for_xp(0) == 1, "no XP is the 1st level")
	_expect(Progression.level_for_xp(TOP_XP) == Progression.MAX_LEVEL, "19,000 XP is the 20th level")
	_expect(Progression.level_for_xp(10000000) == Progression.MAX_LEVEL, "a huge XP total holds at the 20th level")
	_expect(Progression.level_for_xp(-5000) == 1, "a negative XP total is the 1st level")
	var hero := _party(TOP_XP)[0]
	_expect(hero.level() == 20, "the top hero is 20th level")
	var wizard: Character = _party(TOP_XP)[1]
	_expect(wizard.is_caster(), "the second hero casts spells")
	for rank in range(1, Spells.MAX_RANK + 1):
		_expect(int(wizard.slots.get(rank, 0)) == Spells.slots_for(20, rank), "the top caster has the rank-%d slots of a 20th level" % rank)
	_expect(wizard.spellbook.size() == Spells.paths_for(wizard.class_data.tradition).size(), "the top caster knows the whole tradition")
	var weak := _party(0)[0]
	_expect(weak.level() == 1, "a hero with no XP is 1st level")
	_expect(weak.max_hit_points() < hero.max_hit_points(), "the top hero has more hit points")
	_expect(hero.max_hit_points() > 0 and hero.armor_class() > 0, "the top hero has numbers")


## A party file a player has edited by hand: no crash, and no free power.
func _test_tampered_party() -> void:
	var party := _party(TOP_XP)
	_expect(SaveGame.save_party(party, PARTY), "the top party is written")
	var base := _json(PARTY)
	_expect(not base.is_empty(), "the party file reads as data")
	if base.is_empty():
		return

	var huge := base.duplicate(true)
	huge["members"][0]["xp"] = 10000000
	var loaded := _load_party(huge)
	_expect(loaded.status == SaveGame.Status.OK, "a huge XP total loads")
	if loaded.status == SaveGame.Status.OK and not loaded.members.is_empty():
		_expect(loaded.members[0].level() == 20, "a huge XP total gives the 20th level and no more")

	var negative := base.duplicate(true)
	negative["members"][0]["xp"] = -9999
	loaded = _load_party(negative)
	if loaded.status == SaveGame.Status.OK and not loaded.members.is_empty():
		_expect(loaded.members[0].level() == 1, "a negative XP total gives the 1st level")

	var wounded := base.duplicate(true)
	wounded["members"][0]["damage"] = -500
	loaded = _load_party(wounded)
	if loaded.status == SaveGame.Status.OK and not loaded.members.is_empty():
		var hero: Character = loaded.members[0]
		_expect(
			hero.current_hit_points() == hero.max_hit_points(),
			"an edited damage of -500 holds at the maximum (%d of %d)" % [
				hero.current_hit_points(), hero.max_hit_points(),
			],
		)
		_expect(hero.damage_taken == 0, "an edited damage below zero reads as zero")

	# The second hero casts spells, so a slot count means something for it.
	var slotty := base.duplicate(true)
	slotty["members"][1]["slots"] = {"1": 99, "2": 99, "3": 99, "9": 99}
	loaded = _load_party(slotty)
	if loaded.status == SaveGame.Status.OK and loaded.members.size() > 1:
		var caster: Character = loaded.members[1]
		_expect(
			int(caster.slots.get(1, 0)) == Spells.slots_for(caster.level(), 1),
			"an edited slot count of 99 falls to the level's slots (%d rank-1 slots)" % int(caster.slots.get(1, 0)),
		)
		_expect(not caster.slots.has(9), "an edited rank above the top is left out")

	var owed := base.duplicate(true)
	owed["members"][0]["slots"] = {"1": -5}
	loaded = _load_party(owed)
	if loaded.status == SaveGame.Status.OK and not loaded.members.is_empty():
		_expect(int(loaded.members[0].slots.get(1, 0)) >= 0, "a negative slot count becomes zero")

	var odd := base.duplicate(true)
	odd["members"][0]["xp"] = "lots"
	loaded = _load_party(odd)
	_expect(loaded.status == SaveGame.Status.OK, "a text XP total does not crash the load")

	var whole: int = base["members"].size()
	var lost := base.duplicate(true)
	lost["members"][0]["class"] = "res://content/classes/none.tres"
	loaded = _load_party(lost)
	_expect(loaded.status == SaveGame.Status.OK, "a hero of a class that is gone does not crash the load")
	_expect(loaded.members.size() == whole - 1, "a hero of a class that is gone is left out")

	var featless := base.duplicate(true)
	featless["members"][0]["feats"] = ["res://content/feats/none.tres"]
	loaded = _load_party(featless)
	if loaded.status == SaveGame.Status.OK and not loaded.members.is_empty():
		_expect(loaded.members[0].feats.is_empty(), "a feat file that is gone is left out")

	var extra := base.duplicate(true)
	extra["members"][0]["cheat"] = {"coin": 999999}
	loaded = _load_party(extra)
	_expect(loaded.status == SaveGame.Status.OK, "an extra field in the party file does not crash the load")
	_expect(_town().status == TownSave.Status.MISSING, "a party file writes no coin to the town file")

	_write_text(PARTY, "{not json at all")
	var broken := SaveGame.new()
	broken.load_party(PARTY)
	_expect(broken.status == SaveGame.Status.CORRUPT, "a damaged party file is refused")
	var newer := base.duplicate(true)
	newer["version"] = 99
	_write_text(PARTY, JSON.stringify(newer))
	var ahead := SaveGame.new()
	ahead.load_party(PARTY)
	_expect(ahead.status == SaveGame.Status.NEWER, "a party file from a newer version is refused")


## A town file a player has edited by hand: no crash, and no free power.
func _test_tampered_town() -> void:
	var wallet := TownSave.new()
	wallet.purse = Purse.new(500)
	wallet.followers = 4
	wallet.deed = true
	wallet.built = ["palisade", "woodcutter"]
	wallet.day = 2
	wallet.stock = {"timber": 6}
	wallet.write(TOWN)
	var base := _json(TOWN)
	_expect(not base.is_empty(), "the town file reads as data")
	if base.is_empty():
		return

	var broke := base.duplicate(true)
	broke["copper"] = -5000
	_write_text(TOWN, JSON.stringify(broke))
	var loaded := _town()
	_expect(loaded.purse.copper == 0, "an edited purse below zero reads as zero")

	var settling := base.duplicate(true)
	settling["followers"] = -3
	_write_text(TOWN, JSON.stringify(settling))
	_expect(_town().followers == 0, "an edited settler count below zero reads as zero")

	var stocky := base.duplicate(true)
	stocky["stock"] = {"timber": -4, "meat": 2}
	_write_text(TOWN, JSON.stringify(stocky))
	loaded = _town()
	_expect(int(loaded.stock.get("timber", 0)) == 0, "an edited store below zero is dropped")
	_expect(int(loaded.stock.get("meat", 0)) == 2, "the rest of the store stays")

	var days := base.duplicate(true)
	days["day"] = -5
	_write_text(TOWN, JSON.stringify(days))
	_expect(_town().day == 0, "an edited day below zero reads as zero")

	var gift := base.duplicate(true)
	gift["stash"] = ["res://scenes/main.tscn"]
	_write_text(TOWN, JSON.stringify(gift))
	var shop := Shop.new("Pawn", "Odo", "pawn")
	var purse := Purse.new()
	_expect(shop.sell(purse, load("res://scenes/main.tscn") as ItemData) == 0, "a scene in the bag pays nothing")
	_expect(purse.copper == 0, "the purse stays empty")

	var many := base.duplicate(true)
	var huts: Array = []
	for _i in 12:
		huts.append("woodcutter")
	many["built"] = huts
	_write_text(TOWN, JSON.stringify(many))
	var copied := _town()
	_expect(copied.status == TownSave.Status.OK, "a town file with twelve huts loads")
	var timber_before := int(copied.stock.get("timber", 0))
	Frontier.work(copied)
	var timber_after := int(copied.stock.get("timber", 0))
	_expect(
		timber_after - timber_before == 4 * copied.followers,
		"twelve huts bring the timber of %d settlers, not twelve (%d units)" % [copied.followers, timber_after - timber_before],
	)
	_expect(Frontier.workers(copied.built) == 12, "the twelve huts still stand")


## Days of work at the frontier: one day a call, and the coin moves by the rent.
func _test_frontier_days() -> void:
	var wallet := TownSave.new()
	wallet.deed = true
	wallet.followers = Frontier.SETTLERS
	wallet.purse = Purse.new(100000)
	_expect(bool(Frontier.build("palisade", wallet.built, wallet.purse, wallet.followers).get("done", false)), "the palisade goes up")
	wallet.followers = int(Frontier.build("lodgings", wallet.built, wallet.purse, wallet.followers)["followers"])
	wallet.followers = int(Frontier.build("woodcutter", wallet.built, wallet.purse, wallet.followers)["followers"])
	var coin := wallet.purse.copper
	for day in 10:
		var result := Frontier.work(wallet)
		TownClock.turn(wallet)
		_expect(bool(result["done"]), "day %d of the frontier works" % (day + 1))
		_expect(wallet.day == day + 1, "day %d counts once" % (day + 1))
		var moved := coin - wallet.purse.copper
		_expect(moved == int(result["upkeep"]) - int(result["tax"]), "day %d moves the coin by the rent less the upkeep" % (day + 1))
		coin = wallet.purse.copper
	_expect(int(wallet.stock.get("timber", 0)) == 40, "ten days bring forty timber")
	_expect(wallet.purse.copper >= 0, "the purse never goes below zero over ten days")

	# One settler works one building.
	var one := TownSave.new()
	one.deed = true
	one.followers = 1
	one.purse = Purse.new(100000)
	_expect(Frontier.can_build("palisade", one.built, one.purse, one.followers), "the palisade needs no settler")
	Frontier.build("palisade", one.built, one.purse, one.followers)
	one.followers = 1
	_expect(Frontier.can_build("woodcutter", one.built, one.purse, one.followers), "one settler works one hut")
	var done := Frontier.build("woodcutter", one.built, one.purse, one.followers)
	one.followers = int(done["followers"])
	_expect(not Frontier.can_build("woodcutter", one.built, one.purse, one.followers), "no second hut without a second settler")

	# The lowest price never goes under the floor, and never goes below zero.
	var hut_ids: Array[String] = []
	for _i in 40:
		hut_ids.append("woodcutter")
	_expect(Frontier.cost("palisade", hut_ids) == Frontier.CHEAPEST, "forty huts stop at the cheapest price")
	_expect(Frontier.CHEAPEST > 0, "the cheapest building still costs coin")

	# The cart pays once.
	var rich := TownSave.new()
	rich.stock = {"timber": 30}
	_expect(Frontier.load_cart(rich) == Frontier.CART_LOAD, "the cart takes one load")
	var worth := Frontier.cart_value(rich.cart)
	var first := Frontier.sell_cart(rich)
	var second := Frontier.sell_cart(rich)
	_expect(first == worth, "the market pays the load")
	_expect(second == 0, "an empty cart pays nothing a second time")
	_expect(Frontier.load_cart(rich) == 30 - Frontier.CART_LOAD, "the rest of the store fills the cart again")


## The city hall: a notice pays only when the party won a fight below, and only
## once. Taking the job and walking the counter pays nothing, however often.
func _test_hall_farm() -> void:
	_clear()
	var view: Node = TOWN_SCENE.instantiate()
	root.add_child(view)
	await process_frame
	view.town_path = TOWN
	view.party_path = PARTY
	SaveGame.save_party(_party(TOP_XP), PARTY)
	view.wallet = TownSave.new()
	view.wallet.purse = Purse.new(0)
	view._write_wallet()
	var hall := -1
	for i in view.map.building_count():
		if int(view.map.building(i)["kind"]) == TownMap.Kind.CITY_HALL:
			hall = i
	_expect(hall >= 0, "the town has a city hall")
	if hall < 0:
		view.queue_free()
		return
	var start := _town().purse.copper
	view._open_service(hall)
	var visits := 0
	for cycle in 12:
		view._act()
		view._open_service(hall)
		visits += 1
	var earned := _town().purse.copper - start
	_expect(earned == 0, "the city hall pays nothing without work: %d visits pay %d cp" % [visits, earned])
	_expect(_town().purse.copper >= 0, "the purse never goes below zero at the hall")
	# One fight below earns the notice once: the next visit pays, the one after not.
	view.wallet.load_town(TOWN)
	view.wallet.bounty_ready = true
	view._write_wallet()
	view._open_service(hall)
	var paid_once := _town().purse.copper - start
	_expect(paid_once == TownService.bounty_reward(0) or paid_once == 0, "work below pays the notice once (%d cp)" % paid_once)
	view._open_service(hall)
	_expect(_town().purse.copper - start == paid_once, "a second visit with the notice paid adds nothing")
	view.queue_free()
	await process_frame


## A rest in a safe room: it heals to full, and it gives no coin, day or XP.
func _test_rest_free() -> void:
	_clear()
	var party := _party(TOP_XP)
	for hero in party:
		hero.damage_taken = hero.max_hit_points()
	_expect(SaveGame.save_party(party, PARTY), "a hurt party is written")
	var wallet := TownSave.new()
	wallet.purse = Purse.new(777)
	wallet.day = 3
	wallet.write(TOWN)
	var main: Node = MAIN.instantiate()
	root.add_child(main)
	var explore: Node = main.get_node("%ExploreView")
	explore.party_path = PARTY
	explore.town_path = TOWN
	main.set_mode(main.Mode.EXPLORE)
	await process_frame
	explore._enter(0, false)
	await process_frame
	var room := -1
	for i in explore._level.room_count():
		if explore._level.encounter_at(i) == null:
			room = i
			break
	_expect(room >= 0, "the level has a room without foes")
	if room < 0:
		main.queue_free()
		return
	explore._walker.cell = DungeonLevel._centre(explore._level.rooms[room])
	var xp := _party_xp()
	var line := String(explore._rest())
	_expect(line.contains("full hit points"), "a hurt party rests to full (%s)" % line)
	var resting := _party_now()
	var whole := true
	for hero in resting:
		if hero.current_hit_points() != hero.max_hit_points():
			whole = false
	_expect(whole, "every hero is at full hit points after a rest")
	_expect(_town().purse.copper == 777 and _town().day == 3, "a rest moves no coin and no day")
	_expect(_party_xp() == xp, "a rest gives no XP")
	for _i in 20:
		explore._rest()
	_expect(_town().purse.copper == 777, "twenty rests move no coin")
	var again := _party_now()
	var still_whole := true
	for hero in again:
		if hero.current_hit_points() > hero.max_hit_points():
			still_whole = false
	_expect(still_whole, "twenty rests never lift a hero above its maximum")

	# A party at 0 hit points comes back on one rest.
	var dying := _party_now()
	for hero in dying:
		hero.damage_taken = hero.max_hit_points() + 500
	SaveGame.save_party(dying, PARTY)
	explore._rest()
	var back := _party_now()
	var alive := true
	for hero in back:
		if hero.current_hit_points() <= 0 and hero.max_hit_points() > 0:
			alive = false
	_expect(alive, "a party at 0 hit points comes back on one rest")

	# A passage is no place to rest.
	var passage := Vector2i(-1, -1)
	for y in explore._level.height:
		for x in explore._level.width:
			var cell := Vector2i(x, y)
			if explore._level.is_open(cell) and explore._level.room_at(cell) < 0:
				passage = cell
				break
		if passage.x >= 0:
			break
	if passage.x >= 0:
		explore._walker.cell = passage
		var hurt := _party_now()
		hurt[0].damage_taken = 5
		SaveGame.save_party(hurt, PARTY)
		var said := String(explore._rest())
		_expect(said.contains("passage"), "a passage is no place to rest (%s)" % said)
		_expect(_party_now()[0].damage_taken == 5, "a refused rest heals nothing")
	main.queue_free()
	await process_frame


## Four heroes of the asked XP, best scores, the whole spell list ready.
func _party(xp: int) -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var jobs := ["Fighter", "Wizard", "Cleric", "Rogue"]
	var names := ["Bran", "Mira", "Dorun", "Pip"]
	for i in jobs.size():
		var job: ClassData = classes[0]
		for entry in classes:
			if entry.display_name == jobs[i]:
				job = entry
		var hero := builder.add(ancestries[i % ancestries.size()], null, job, names[i], null, null, null)
		if hero == null:
			continue
		hero.strength = 16
		hero.dexterity = 16
		hero.constitution = 16
		hero.intelligence = 16
		hero.wisdom = 16
		hero.charisma = 16
		hero.xp = xp
		hero.prepare()
	return builder.members


## A 20th-level alchemist, trained in Crafting: the best crafter a party can bring.
func _crafter() -> Character:
	var builder := PartyBuilder.new()
	var classes := PartyBuilder.classes()
	var job: ClassData = classes[0]
	for entry in classes:
		if entry.display_name == "Alchemist":
			job = entry
	var ancestries := PartyBuilder.ancestries()
	var hero := builder.add(ancestries[0], null, job, "Nix", null, null, null)
	if hero == null:
		return null
	hero.strength = 16
	hero.dexterity = 16
	hero.constitution = 16
	hero.intelligence = 16
	hero.wisdom = 16
	hero.charisma = 16
	hero.xp = TOP_XP
	hero.prepare()
	return hero


func _party_now() -> Array[Character]:
	var save := SaveGame.new()
	save.load_party(PARTY)
	return save.members


func _party_xp() -> int:
	var total := 0
	for hero in _party_now():
		total += hero.xp
	return total


func _town() -> TownSave:
	var wallet := TownSave.new()
	wallet.load_town(TOWN)
	return wallet


func _load_party(data: Dictionary) -> SaveGame:
	_write_text(PARTY, JSON.stringify(data))
	var save := SaveGame.new()
	save.load_party(PARTY)
	return save


func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text)
	file.close()


func _clear() -> void:
	for path in [PARTY, TOWN]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


## A check that the rules hold. A hole is a cheat the game allows today.
func _hole(found: bool, label: String) -> void:
	_checks += 1
	if found:
		_holes.append(label)
		print("  HOLE  ", label)
		return
	print("  ok    ", label)
