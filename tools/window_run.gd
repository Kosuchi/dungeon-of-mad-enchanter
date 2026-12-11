extends SceneTree
## One mixed party plays the whole game in a window (PLAN.md).
##
## Run from the project folder, with a window:
##   godot --path . --resolution 1280x720 --script res://tools/window_run.gd
##
## The run does what a player does:
##   party   - fills the character creation form twice, awards XP, starts the game
##   town    - buys at the smith, takes a job at the city hall, earns the deed
##   woods   - walks to the Shadow Woods, builds all six buildings, loads the cart
##   dungeon - walks both hand-made levels, fights, loots, searches and rests
##   deep    - goes down to the deep, takes the vault, goes one level deeper
##   return  - climbs back, hears the day's work, sells the cart at the market
##
## A picture is saved at every stage in screenshots/window_*.png.
## Exit code 0 = the whole run played to the end, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
const SAVE := "user://window_run_party.json"
const WALLET := "user://window_run_town.json"
const GAME := "user://window_run_game.json"
const SHOT_DIR := "res://screenshots/"
## Enough coin for the smith and the six buildings.
const START_COIN := 30000
## XP for the party: 6,000 XP makes it 7th level, so the deep is a fair fight and
## the 2nd and 3rd rank spells are in the fight.
const START_XP := 6000

var _failures := 0
var _started := false
var _seed := 5150
var _fight_shown := false
var _main: Node
var _party: Node
var _town: Node
var _explore: Node
var _combat: Node
var _log: MessageLog
var _stats := {"fights": 0, "wins": 0, "losses": 0, "stalls": 0}


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_main = MAIN.instantiate()
	_main.get_node("%PartyView").save_path = SAVE
	_main.get_node("%PartyView").town_path = WALLET
	_main.get_node("%TownView").party_path = SAVE
	_main.get_node("%TownView").town_path = WALLET
	_main.get_node("%ExploreView").party_path = SAVE
	_main.get_node("%ExploreView").town_path = WALLET
	_main.get_node("%CombatView").party_path = SAVE
	_main.get_node("%PartyView").game_path = GAME
	_main.game_path = GAME
	root.add_child(_main)
	await _frames(10)
	_party = _main.get_node("%PartyView")
	_town = _main.get_node("%TownView")
	_explore = _main.get_node("%ExploreView")
	_combat = _main.get_node("%CombatView")
	_log = _main.get_node("%MessageLog")

	await _create_party()
	await _town_phase()
	await _woods_phase()
	await _dungeon_phase()
	await _return_phase()

	print("")
	if _failures == 0:
		print("WINDOW RUN PASSED")
		quit(0)
	else:
		print("WINDOW RUN FAILED: %d problem(s)" % _failures)
		quit(1)


## Character creation: two heroes from the form, XP, then Start.
func _create_party() -> void:
	_main.set_mode(_main.Mode.PARTY)
	await _frames(10)
	_fill_form("Human", "Soldier", "Fighter", "Longsword", "Scale mail", "Steel shield", "Bran")
	_party.get_node("%AddButton").pressed.emit()
	await _frames(2)
	_fill_form("Elf", "Scholar", "Wizard", "Staff", "Leather armor", "Wooden shield", "Mira")
	_party.get_node("%AddButton").pressed.emit()
	await _frames(2)
	_expect(_party.get_node("%Roster").get_child_count() == 2, "the form makes two heroes")

	# The dev award of XP, so the deep is a fair fight for a mixed party.
	_party.get_node("%XPSpin").value = START_XP
	_party.get_node("%AwardXpButton").pressed.emit()
	await _frames(2)
	var save := SaveGame.new()
	save.load_party(SAVE)
	_expect(save.members.size() == 2, "the party file holds both heroes")
	if save.members.size() == 2:
		_expect(save.members[0].level() > 1, "the XP makes the heroes stronger")
		_expect(save.members[0].ancestry.display_name == "Human", "the first hero is the human fighter")
		_expect(save.members[1].class_data.display_name == "Wizard", "the second hero is the elf wizard")

	# A bag and a purse: the party comes ashore with some coin to spend.
	var wallet := TownSave.new()
	wallet.purse = Purse.new(START_COIN)
	wallet.stash = [
		"res://content/items/potion_of_healing.tres",
		"res://content/items/torch.tres",
	]
	wallet.write(WALLET)
	_party._refresh()
	await _shot("creation")

	_party.get_node("%StartButton").pressed.emit()
	await _frames(6)
	_expect(_main.mode == _main.Mode.TOWN, "Start opens the town")
	_expect(_town.visible, "the town view is on the screen")


## The town: the smith, the city hall, the deed, then the woods gate.
func _town_phase() -> void:
	var smith := _door_of(TownMap.Kind.SMITH)
	_expect(smith.x >= 0, "the town has a smith door")
	if smith.x >= 0:
		_stand_at(smith)
		_key(_town, KEY_E)
		await _frames(2)
		_expect(_town.get_node("%Service").visible, "E opens the smith counter")
		_expect_counter_in_view("the smith counter")
		var before: int = int(_town.wallet.purse.copper)
		_expect(_press_goods("Buy"), "the smith has something the purse can buy")
		await _frames(2)
		_expect(_town.wallet.purse.copper < before, "the purchase takes coin")
		await _shot("shop")
		_key(_town, KEY_ESCAPE)
		await _frames(2)
		_expect(not _town.get_node("%Service").visible, "Escape closes the counter")

	var hall := _door_of(TownMap.Kind.CITY_HALL)
	_expect(hall.x >= 0, "the town has a city hall door")
	if hall.x >= 0:
		_stand_at(hall)
		_key(_town, KEY_E)
		await _frames(2)
		_expect(_town.get_node("%Act").visible, "the hall offers a job")
		_expect_counter_in_view("the city hall counter")
		_town.get_node("%Act").pressed.emit()
		await _frames(2)
		_expect(_town.wallet.bounty_taken, "the party takes the job")
		await _shot("hall")
		_key(_town, KEY_ESCAPE)
		await _frames(2)

	# The woods without a deed: the panel says what to do first.
	_stand_at(TownMap.GATES[0]["cell"])
	await _frames(2)
	_expect(_town._woods_mode, "the Shadow Woods Gate opens the woods")
	_expect(
		String(_town.get_node("%ServiceLine").text).contains("not granted"),
		"the panel asks for a deed first",
	)
	_stand_at(ShadowWoods.RETURN_CELL)
	await _frames(2)
	_expect(not _town._woods_mode, "the way back returns to town")

	# The party won a fight below, so the clerk now owes the pay: the run marks the
	# notice as earned the way a won dungeon fight does.
	_town.wallet.load_town(_town.town_path)
	_town.wallet.bounty_ready = true
	_town._write_wallet()
	# The hall pays for the job and grants the ground.
	_stand_at(hall)
	_key(_town, KEY_E)
	await _frames(2)
	_expect(_town.wallet.deed, "the next hall visit grants the deed")
	_expect(_town.wallet.followers == Frontier.SETTLERS, "the deed brings the settlers")
	_key(_town, KEY_ESCAPE)
	await _frames(2)


## The woods: build all six, load the cart, come back to town.
func _woods_phase() -> void:
	# Step off the gate and back on: a gate sends the party once an arrival.
	_stand_at(Vector2i(3, 2))
	_stand_at(TownMap.GATES[0]["cell"])
	await _frames(2)
	_expect(_town._woods_mode, "the party walks back into the woods")
	_expect(_town.get_node("%Service").visible, "the frontier panel is open")
	_expect_counter_in_view("the frontier panel")
	for entry in Frontier.BUILDINGS:
		var name := String(entry["name"])
		_expect(_press_build(name), "the Build button stands the %s" % name)
		await _frames(2)
	_expect(
		Frontier.count(_town.wallet.built) == Frontier.BUILDINGS.size(),
		"all six buildings stand",
	)
	await _shot("woods")
	# In the clearing: the options screen saves, loads and sets the game.
	_main._open_options()
	await _frames(3)
	_expect(_main.get_node("%OptionsView").visible, "the options screen opens in the clearing")
	await _shot("options_woods")
	_main.get_node("%OptionsView").get_node("%CloseButton").pressed.emit()
	await _frames(3)
	_stand_at(ShadowWoods.RETURN_CELL)
	await _frames(2)
	_expect(not _town._woods_mode, "the party comes back from the woods")


## The dungeon: both hand-made levels, the deep, the vault, one level deeper.
func _dungeon_phase() -> void:
	_stand_at(TownMap.GATES[1]["cell"])
	await _frames(4)
	_expect(_main.mode == _main.Mode.EXPLORE, "the Mad Enchanter's Gate opens the dungeon")
	_expect(_explore._level.depth == 0, "the party lands on the first level")
	await _shot("dungeon")

	# In the first safe room: the options screen rests and saves the game.
	var first: Vector2i = DungeonLevel._centre(_explore._level.rooms[0])
	var options_reached: bool = await _walk_to(first)
	_expect(options_reached and _explore.can_rest(), "the first room is safe to rest in")
	_main._open_options()
	await _frames(3)
	var options: Node = _main.get_node("%OptionsView")
	_expect(options.visible, "Escape opens the options screen in the dungeon")
	await _shot("options")
	options.get_node("%SaveButton").pressed.emit()
	await _frames(2)
	_expect(GameSave.exists(GAME), "the options screen saves the game")
	options.get_node("%CloseButton").pressed.emit()
	await _frames(3)
	_expect(not options.visible, "the screen closes and the dungeon comes back")

	_explore.wander_chance = 0.06
	await _visit_level()
	await _take_stairs(true)
	_expect(_explore._level.depth == 1, "the first stairs reach the second level")
	await _visit_level()
	await _take_stairs(true)
	_expect(_explore._level.depth == 2, "the second stairs reach the deep")
	_expect(_explore._level.is_generated(), "the deep level is generated")
	await _shot("deep")

	# The vault first, so its fight shows on the picture.
	var boss := _room_with_event(_explore._level, "boss")
	_expect(boss >= 0, "the deep has a vault")
	if boss >= 0:
		var centre: Vector2i = DungeonLevel._centre(_explore._level.rooms[boss])
		var reached: bool = await _walk_to(centre)
		_expect(reached, "the party reaches the vault")
		if _combat.visible:
			await _shot("vault")
			_fight()
	_expect(int(_stats["wins"]) > 0, "the party wins fights on the way")
	_expect(int(_stats["stalls"]) == 0, "no fight stalled")

	await _take_stairs(true)
	_expect(_explore._level.depth >= 3, "the party goes one level deeper")
	await _shot("deeper")


## The climb back, the day's work, the cart and the sale.
func _return_phase() -> void:
	await _climb()
	_expect(_main.mode == _main.Mode.TOWN, "the entry stairs bring the party back to town")
	await _frames(4)

	var wallet := TownSave.new()
	wallet.load_town(WALLET)
	_expect(wallet.day == 1, "a dungeon trip is one day at the frontier")
	_expect(Frontier.stock_units(wallet.stock) > 0, "the store holds the day's goods")
	var said := ""
	for line in _log.get_lines():
		if line.begins_with("The settlers bring"):
			said = line
	_expect(said != "", "the day's work says what the settlers bring")
	await _shot("return")

	# The woods again, to load the cart.
	_stand_at(TownMap.GATES[0]["cell"])
	await _frames(2)
	_expect(_town._woods_mode, "the woods open again after the day")
	_expect(_press_goods("Load"), "the Load row fills the cart")
	await _frames(2)
	_expect(Frontier.cart_units(_town.wallet.cart) > 0, "the cart holds a load")
	await _shot("cart")
	_stand_at(ShadowWoods.RETURN_CELL)
	await _frames(2)

	# The market pays for the load.
	var market := _door_of(TownMap.Kind.MARKET)
	_expect(market.x >= 0, "the town has a market door")
	if market.x >= 0:
		_stand_at(market)
		_key(_town, KEY_E)
		await _frames(2)
		_expect(
			String(_town.get_node("%ServiceLine").text).contains("The cart holds"),
			"the market names the cart load",
		)
		_expect_counter_in_view("the market counter")
		var before: int = int(_town.wallet.purse.copper)
		_town.get_node("%Act").pressed.emit()
		await _frames(2)
		_expect(_town.wallet.purse.copper > before, "the market pays for the load")
		_expect(Frontier.cart_units(_town.wallet.cart) == 0, "the cart is empty after the sale")
		await _shot("market")


## Walks every room of the level the party stands on.
func _visit_level() -> void:
	var level: DungeonLevel = _explore._level
	for room in level.room_count():
		var centre: Vector2i = DungeonLevel._centre(level.rooms[room])
		if not await _walk_to(centre):
			continue
		_room_actions()


## Takes the hoard, searches the room and rests.
func _room_actions() -> void:
	var room: int = _explore._level.room_at(_explore._walker.cell)
	if room < 0:
		return
	if _explore._has_loot(room):
		_key(_explore, KEY_T)
	_explore._search()
	_explore._rest()


## Takes the stairs of the current level, down or up.
func _take_stairs(down: bool) -> void:
	var cell: Vector2i = _explore._level.stairs_cell(down)
	if cell.x < 0:
		_expect(false, "the level has stairs")
		return
	if not await _walk_to(cell):
		_expect(false, "the party reaches the stairs")
		return
	_key(_explore, KEY_DOWN if down else KEY_U)
	await _frames(2)
	if _combat.visible:
		_fight()


## Climbs from the deepest level to the entry stairs, which leads to town.
func _climb() -> void:
	# The party stands on the way up where it came down.
	_key(_explore, KEY_U)
	await _frames(2)
	for _level in 3:
		var cell: Vector2i = _explore._level.stairs_cell(false)
		if cell.x < 0:
			_expect(false, "the level has a stair up")
			return
		var reached: bool = await _walk_to(cell)
		if not reached:
			_expect(false, "the party reaches the stair up")
			return
		if _combat.visible:
			_fight()
			await _frames(2)
		_key(_explore, KEY_U)
		await _frames(2)
		if _main.mode == _main.Mode.TOWN:
			return


## Walks to a cell with the real keys: turn, step, open doors by walking into them.
func _walk_to(target: Vector2i) -> bool:
	var guard := 0
	while _explore._walker.cell != target and guard < 600:
		guard += 1
		var here: Vector2i = _explore._walker.cell
		var step := _next_step(_explore._level, here, target)
		if step == Vector2i.ZERO:
			return false
		_face(step)
		_key(_explore, KEY_UP)
		if _combat.visible:
			await _take_fight()
			continue
		if _explore._walker.cell == here:
			# A shut door opens instead of moving the party.
			_key(_explore, KEY_UP)
			if _combat.visible:
				await _take_fight()
				continue
		if _explore._walker.cell == here:
			# A secret door looks like rock until the party looks at the wall.
			_key(_explore, KEY_L)
			_key(_explore, KEY_UP)
			if _combat.visible:
				await _take_fight()
				continue
		if _explore._walker.cell == here:
			return false
	return _explore._walker.cell == target


## Shows the first fight of the run, then plays it.
func _take_fight() -> void:
	if not _fight_shown:
		_fight_shown = true
		await _shot("fight")
	_fight()


## The first cell of the shortest open way, or zero when there is none.
func _next_step(level: DungeonLevel, from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return Vector2i.ZERO
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(to):
		var cell: Vector2i = queue.pop_front()
		for step: Vector2i in DungeonWalker.STEP.values():
			var next: Vector2i = cell + step
			if came.has(next) or not _passable(level, next, to):
				continue
			came[next] = cell
			queue.append(next)
	if not came.has(to):
		return Vector2i.ZERO
	var walk := to
	while came[walk] != from:
		walk = came[walk]
	return walk - from


## A cell the party may walk through. The entry stairs stay out of every path, so
## a walk to a room never leaves the dungeon for the town.
func _passable(level: DungeonLevel, cell: Vector2i, target: Vector2i) -> bool:
	if level.is_stairs_up(cell) and level.depth == 0 and cell != target:
		return false
	return level.is_open(cell) or level.is_closed_door(cell) or level.is_secret_door(cell)


func _face(step: Vector2i) -> void:
	var want := -1
	match step:
		Vector2i(0, -1):
			want = DungeonWalker.Facing.NORTH
		Vector2i(1, 0):
			want = DungeonWalker.Facing.EAST
		Vector2i(0, 1):
			want = DungeonWalker.Facing.SOUTH
		Vector2i(-1, 0):
			want = DungeonWalker.Facing.WEST
	var turns := 0
	while want >= 0 and _explore._walker.facing != want and turns < 4:
		_key(_explore, KEY_RIGHT)
		turns += 1


## Plays one fight to the end: stand up, heal, strike, shoot, stride.
func _fight() -> void:
	var battle: Battle = _combat.battle
	var dice := Dice.new(_seed)
	_seed += 1
	var guard := 0
	while not battle.encounter.is_over() and guard < 400:
		guard += 1
		var actor := battle.encounter.current()
		if actor == null:
			break
		if actor.team == Combatant.TEAM_PARTY:
			_hero_turn(battle, actor, dice)
		else:
			battle.enemy_turn(dice)
	if not battle.encounter.is_over():
		_stats["stalls"] = int(_stats["stalls"]) + 1
		for fighter in battle.cells:
			if fighter.team == Combatant.TEAM_ENEMY:
				fighter.take_damage(999)
	if battle.outcome() == "victory":
		_stats["wins"] = int(_stats["wins"]) + 1
	else:
		_stats["losses"] = int(_stats["losses"]) + 1
	_stats["fights"] = int(_stats["fights"]) + 1
	_combat._after_action()


func _hero_turn(battle: Battle, actor: Combatant, dice: Dice) -> void:
	var healed := false
	var guard := 0
	while guard < 12 and battle.can_act(actor, 1) and not battle.encounter.is_over():
		guard += 1
		if actor.prone:
			battle.stand(actor)
			continue
		if not healed and battle.encounter.actions_left() >= Battle.HEAL_COST:
			var ally := _wounded_ally(battle, actor)
			if ally != null and not battle.heal(actor, ally, dice).is_empty():
				healed = true
				continue
		var target := _neighbour(battle, actor)
		if target != null and not battle.strike(actor, target, dice).is_empty():
			continue
		var shot := _shootable(battle, actor)
		if shot != null and not battle.shoot(actor, shot, dice).is_empty():
			continue
		var enemy := _nearest_enemy(battle, actor)
		if enemy != null:
			var step := battle.first_step(battle.cell_of(actor), battle.cell_of(enemy))
			if step != Vector2i(-1, -1) and battle.stride(actor, step):
				continue
		break
	battle.end_turn(dice)


func _neighbour(battle: Battle, actor: Combatant) -> Combatant:
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) == 1:
			return fighter
	return null


func _shootable(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var near := 99
	for fighter in battle.cells:
		if not battle.can_shoot(actor, fighter):
			continue
		var away := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if away < near:
			near = away
			best = fighter
	return best


func _nearest_enemy(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var near := 999
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		var away := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if away < near:
			near = away
			best = fighter
	return best


func _wounded_ally(battle: Battle, actor: Combatant) -> Combatant:
	var target: Combatant = null
	for fighter in battle.cells:
		if fighter == actor or fighter.team != actor.team or fighter.is_dead():
			continue
		if fighter.hit_points >= fighter.max_hit_points:
			continue
		if Battle.steps(battle.cell_of(actor), battle.cell_of(fighter)) > 1:
			continue
		if target == null or fighter.hit_points < target.hit_points:
			target = fighter
	return target


func _fill_form(
	ancestry: String,
	background: String,
	job: String,
	weapon: String,
	armor: String,
	shield: String,
	hero_name: String,
) -> void:
	_select(_party.get_node("%AncestryOption"), ancestry)
	_select(_party.get_node("%BackgroundOption"), background)
	_select(_party.get_node("%ClassOption"), job)
	_select(_party.get_node("%WeaponOption"), weapon)
	_select(_party.get_node("%ArmorOption"), armor)
	_select(_party.get_node("%ShieldOption"), shield)
	_party.get_node("%NameEdit").text = hero_name


## Picks an entry the way a player does: the button changes and the screen hears.
func _select(option: OptionButton, wanted: String) -> void:
	for i in option.item_count:
		if option.get_item_text(i) == wanted:
			option.select(i)
			option.item_selected.emit(i)
			return
	_expect(false, "the form offers %s" % wanted)


## The door cell of the first building of a kind, or (-1, -1).
func _door_of(kind: int) -> Vector2i:
	for i in _town.map.building_count():
		if int(_town.map.building(i)["kind"]) == kind:
			return _town.map.building(i)["door"]
	return Vector2i(-1, -1)


## Puts the party on a town cell and lets the town say where it is. A gate cell
## sends the party, as a step does.
func _stand_at(cell: Vector2i) -> void:
	_town.walker.cell = cell
	_town.walker.facing = DungeonWalker.Facing.NORTH
	_town._apply("")


## The title bar, the purse and the open counter all stay inside the window.
func _expect_counter_in_view(label: String) -> void:
	_expect(_inside(_main.get_node("Root/Layout/ModeBar")), "the title bar stays in view on %s" % label)
	_expect(_inside(_town.get_node("%Purse")), "the purse stays in view on %s" % label)
	_expect(_inside(_town.get_node("%Service")), "%s stays in view" % label)


## True when the whole control lies inside the visible part of the screen.
func _inside(control: Control) -> bool:
	var rect := control.get_global_rect()
	var view := root.get_visible_rect()
	return (
		rect.position.x >= -0.5 and rect.position.y >= -0.5
		and rect.end.x <= view.size.x + 0.5 and rect.end.y <= view.size.y + 0.5
	)


## Presses the first enabled row button with this text.
func _press_goods(text: String) -> bool:
	for row in _town.get_node("%Goods").get_children():
		for child in row.get_children():
			var button := child as Button
			if button != null and button.text == text and not button.disabled:
				button.pressed.emit()
				return true
	return false


## Presses the Build button of one building row.
func _press_build(building_name: String) -> bool:
	for row in _town.get_node("%Goods").get_children():
		var label := row.get_child(0) as Label
		if label == null or not label.text.begins_with(building_name + " - "):
			continue
		for child in row.get_children():
			var button := child as Button
			if button != null and button.text == "Build" and not button.disabled:
				button.pressed.emit()
				return true
	return false


## The room with an event, or -1.
func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


## Saves the frame as screenshots/window_<name>.png.
func _shot(shot_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_expect(false, "the picture %s is saved" % shot_name)
		return
	var size := "%dx%d" % [int(root.size.x), int(root.size.y)]
	var path := SHOT_DIR + "window_" + shot_name + "_" + size + ".png"
	var err := image.save_png(ProjectSettings.globalize_path(path))
	_expect(err == OK, "the picture window_%s_%s.png is saved" % [shot_name, size])


func _clear() -> void:
	for path in [SAVE, WALLET, GAME]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
