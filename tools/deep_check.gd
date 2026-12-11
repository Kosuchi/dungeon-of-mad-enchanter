extends SceneTree
## Headless check of a deep level's history, its trap and its boss (PLAN.md, "The
## deep").
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/deep_check.gd
##
## It writes a party, walks into a deep level, reads the chronicle, springs a trap,
## and fights the Simulacrum in the boss room.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The trap and the fight save the party, so this run gets its own file.
const SAVE := "user://deep_check_party.json"
## Clearing the boss room grants the woods ground, so the purse gets its own file.
const WALLET := "user://deep_check_town.json"

var _failures := 0
var _started := false
var _lines: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	_clear_save()
	_expect(SaveGame.save_party(_party(), SAVE), "the party is written")
	var main := MAIN.instantiate()
	root.add_child(main)  # runs _ready() on every view
	var explore: Node = main.get_node("%ExploreView")
	var combat: Node = main.get_node("%CombatView")
	explore.party_path = SAVE
	explore.town_path = WALLET
	combat.party_path = SAVE
	explore.message.connect(func(text: String, _kind: int) -> void: _lines.append(text))
	main.set_mode(main.Mode.EXPLORE)
	await process_frame
	var lore_panel: PanelContainer = explore.get_node("%Lore")
	var lore_label: Label = explore.get_node("%LoreLabel")
	_expect(not lore_panel.visible, "a hand-made level shows no lore panel")

	# The chronicle is read out when the party first stands on the deep level.
	explore._enter(2, true)
	await process_frame
	var story: Array[String] = explore._level.chronicle()
	_expect(story.size() >= 4, "the deep level has a chronicle")
	_expect(story[0].begins_with("Year 1."), "the chronicle starts at the founding")
	_expect(_lines.has(story[0]), "the founding is read out on arrival")
	_expect(lore_panel.visible, "the lore panel shows on the deep level")
	_expect(
		lore_label.text == story[0],
		"the lore panel keeps the founding year (panel \"%s\", story \"%s\")" % [lore_label.text, story[0]],
	)
	_expect(not _lines.has(story[-1]), "the seal waits at the vault")

	# A people's year waits at its shrine, not at the gate.
	var shrine := _room_with_event(explore._level, "shrine")
	_expect(shrine >= 0, "the deep level has a shrine")
	if shrine >= 0:
		var shrine_year: Array[String] = explore._level.chronicle_at(shrine)
		_expect(shrine_year.size() == 1, "the shrine has one year to tell")
		if shrine_year.size() > 0:
			_expect(not _lines.has(shrine_year[0]), "the shrine's year waits at the shrine")

	# A trap room hurts the party once, and never kills.
	var trap := _room_with_event(explore._level, "trap")
	_expect(trap >= 0, "the deep level has a trap room")
	if trap >= 0:
		var centre: Vector2i = DungeonLevel._centre(explore._level.rooms[trap])
		explore._enter(2, false, centre)
		await process_frame
		_int(_damage(), 2, "the trap hurts every hero")
		_expect(_last().contains("Needles"), "the trap says what it did")
		explore._enter(2, false, centre)
		await process_frame
		_int(_damage(), 2, "the trap does not go off twice")

	# The shrine blesses the party when it first hears its year, in the way of the
	# people that raised it. The blessing comes once.
	if shrine >= 0:
		var shrine_year: Array[String] = explore._level.chronicle_at(shrine)
		var holder: String = explore._level.room_holder(shrine)
		var blessing := DungeonHistory.blessing(holder)
		var heal := int(blessing["heal"])
		var guard := int(blessing["guard"])
		explore._enter(2, true, DungeonLevel._centre(explore._level.rooms[shrine]))
		await process_frame
		if shrine_year.size() > 0:
			_expect(_lines.has(shrine_year[0]), "the shrine's year is told at the shrine")
			_expect(lore_label.text == shrine_year[0], "the lore panel keeps the shrine's year")
		_expect(_last().contains("blesses"), "the shrine says it blessed the party")
		_expect(_last().contains(holder), "the blessing names the people that raised the shrine")
		if heal > 0:
			_int(_damage(), 0, "the shrine of %s heals the party" % holder)
		if guard > 0:
			_int(_guard(), guard, "the shrine of %s sets a guard of %d" % [holder, guard])
			_expect(_last().contains("armour class"), "the guard says what it does")
		# Hurt one hero again: the second visit gives nothing.
		var hurt := SaveGame.new()
		hurt.load_party(SAVE)
		hurt.members[0].take_damage(2)
		SaveGame.save_party(hurt.members, SAVE)
		var marked := _damage()
		explore._enter(2, false, DungeonLevel._centre(explore._level.rooms[shrine]))
		await process_frame
		_int(_damage(), marked, "the shrine blesses only once")
		if guard > 0:
			_int(_guard(), guard, "the guard is set once")

	# A step in a deep level can wake a patrol. The chance is set to 1 so the check
	# does not wait for the dice.
	explore.wander_chance = 1.0
	explore._enter(2, false)
	await process_frame
	var way := _way_out(explore._level, explore._walker.cell)
	_expect(way != Vector2i.ZERO, "the landing has a way out")
	if way != Vector2i.ZERO:
		_face(explore, way)
		_key(explore, KEY_UP)  # a shut door opens
		await process_frame
		_key(explore, KEY_UP)  # the party steps through
		await process_frame
		_expect(combat.visible, "a step wakes a wandering patrol")
		if combat.visible:
			var patrol: Array[String] = []
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					patrol.append(fighter.display_name)
			_expect(patrol.size() > 0, "the patrol has fighters (%s)" % ", ".join(patrol))
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					fighter.take_damage(99)
			combat._after_action()
			await process_frame

	# The boss room holds the Simulacrum, and the fight starts when the party walks in.
	var boss := _room_with_event(explore._level, "boss")
	_expect(boss >= 0, "the deep level has a boss room")
	if boss >= 0:
		var centre: Vector2i = DungeonLevel._centre(explore._level.rooms[boss])
		explore._enter(2, true, centre)
		await process_frame
		_expect(combat.visible, "walking into the vault starts the fight")
		_expect(_lines.has(story[-1]), "the seal is told at the vault")
		# The board is the ground of the room the party crossed, not the shape in
		# the encounter file.
		var vault_rows: Array[String] = explore._level.room_shape(boss)
		_expect(
			not vault_rows.is_empty()
			and combat.battle.width == String(vault_rows[0]).length()
			and combat.battle.height == vault_rows.size(),
			"the vault fight happens on the room's own ground (%dx%d)" % [
				combat.battle.width, combat.battle.height,
			],
		)
		if combat.visible:
			var names: Array[String] = []
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					names.append(fighter.display_name)
			_expect(
				names.has("Enchanter's Simulacrum"),
				"the boss is the Simulacrum (%s)" % ", ".join(names),
			)
			for fighter in combat.battle.cells:
				if fighter.team == Combatant.TEAM_ENEMY:
					fighter.take_damage(99)
			combat._after_action()
			await process_frame
			_expect(not combat.visible, "the fight ends when the Simulacrum is down")

	# The Wardens' shrine gives no healing: it sets a guard, and the next fight
	# takes the guard away.
	var warden := _warden_depth()
	_expect(warden >= 0, "a deep level has a shrine of the Glass Wardens")
	if warden >= 0:
		var warden_level := DungeonLevel.new(warden)
		var warden_shrine := _room_with_event(warden_level, "shrine")
		var hurt := SaveGame.new()
		hurt.load_party(SAVE)
		hurt.members[0].take_damage(4)
		SaveGame.save_party(hurt.members, SAVE)
		var before := _damage()
		explore._enter(warden, true, DungeonLevel._centre(warden_level.rooms[warden_shrine]))
		await process_frame
		_int(_guard(), 2, "the Wardens' shrine sets a guard of 2")
		_int(_damage(), before, "the Wardens' shrine heals nothing")
		_expect(_last().contains("armour class"), "the Wardens' blessing says what the guard does")
		var warded := SaveGame.new()
		warded.load_party(SAVE)
		var warded_ac := warded.members[0].armor_class()
		warded.members[0].guard = 0
		_int(warded_ac, warded.members[0].armor_class() + 2, "the guard shows in the hero's armour class")
		# Walk into the vault: the fight keeps the guard's bonus and then drops it.
		var boss_room := _room_with_event(warden_level, "boss")
		explore._enter(warden, false, DungeonLevel._centre(warden_level.rooms[boss_room]))
		await process_frame
		_int(_guard(), 0, "the next fight takes the guard")
		var kept := false
		for fighter in combat.battle.cells:
			if fighter.character != null and fighter.character.display_name == "Hero 1":
				kept = fighter.armor_class == warded_ac
		_expect(kept, "the fight keeps the guard's bonus")

	_clear_save()
	print("")
	if _failures == 0:
		print("DEEP CHECK PASSED")
		quit(0)
	else:
		print("DEEP CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _party() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	var weapon := PartyBuilder.weapons()[0]
	var heroes: Array[Character] = []
	for i in 2:
		heroes.append(builder.add(ancestry, null, job, "Hero %d" % (i + 1), weapon))
	return heroes


## A depth whose shrine the Glass Wardens raised, or -1.
func _warden_depth() -> int:
	for depth in range(2, 30):
		var level := DungeonLevel.new(depth)
		var shrine := _room_with_event(level, "shrine")
		if shrine >= 0 and level.room_holder(shrine) == "the Glass Wardens":
			return depth
	return -1


## The room with an event, or -1.
func _room_with_event(level: DungeonLevel, event: String) -> int:
	for room in level.room_count():
		if level.room_event(room) == event:
			return room
	return -1


## The guard the first hero carries.
func _guard() -> int:
	var save := SaveGame.new()
	save.load_party(SAVE)
	if save.members.is_empty():
		return 0
	return save.members[0].guard


## The wounds of the party as the file keeps them: the highest damage of the two.
func _damage() -> int:
	var save := SaveGame.new()
	save.load_party(SAVE)
	var worst := 0
	for hero in save.members:
		worst = maxi(worst, hero.damage_taken)
	return worst


func _last() -> String:
	return "" if _lines.is_empty() else _lines[-1]


## The way out of a room: a door beside the party if there is one, else the first
## open cell.
func _way_out(level: DungeonLevel, cell: Vector2i) -> Vector2i:
	for step: Vector2i in DungeonWalker.STEP.values():
		if level.is_closed_door(cell + step):
			return step
	for step: Vector2i in DungeonWalker.STEP.values():
		if level.is_open(cell + step):
			return step
	return Vector2i.ZERO


## Turns the party to look along `step`.
func _face(explore: Node, step: Vector2i) -> void:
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
	while want >= 0 and explore._walker.facing != want and turns < 4:
		_key(explore, KEY_RIGHT)
		turns += 1


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _clear_save() -> void:
	for path in [SAVE, WALLET]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
