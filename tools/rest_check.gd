extends SceneTree
## Headless test: the party rests and heals between fights (PLAN.md, M5).
##
## Run from the project folder:
##   godot --headless --script res://tools/rest_check.gd
##
## It damages a party, rests in the quiet Entry Hall, walks into a passage where no
## rest is allowed, fights in the Guard Room, and rests in the cleared room. Each
## step reads the party file, which is where the wounds live between fights.
## Exit code 0 = pass, 1 = at least one wrong result.

const MAIN := preload("res://scenes/main.tscn")
## The test writes its own party, so it needs its own file.
const SAVE := "user://rest_check_party.json"

var _failures := 0
var _started := false
var _lines: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var party := _party(14)
	_expect(SaveGame.save_party(party, SAVE), "the damaged party is written")

	var main := MAIN.instantiate()
	root.add_child(main)  # runs _ready() on every view
	var explore: Node = main.get_node("%ExploreView")
	var combat: Node = main.get_node("%CombatView")
	explore.party_path = SAVE
	combat.party_path = SAVE
	explore.message.connect(func(text: String, _kind: int) -> void: _lines.append(text))
	main.set_mode(main.Mode.EXPLORE)

	# A quiet room: rest brings everyone back to full.
	_key(explore, KEY_R)
	_expect(_last().contains("rests"), "resting in the Entry Hall is allowed")
	_int(_damage(), 0, "the party is at full hit points after the rest")

	# Nothing to heal: the rest is refused with a plain line.
	_key(explore, KEY_R)
	_expect(_last() == "The party is not hurt.", "a second rest with no wound says so")

	# A passage is no place to rest, and the wound stays.
	_damage_party(9)
	_face(explore, DungeonWalker.Facing.SOUTH)
	_key(explore, KEY_UP)
	_key(explore, KEY_UP)
	_expect(explore._level.room_at(explore._walker.cell) < 0, "the party stands in a passage")
	_key(explore, KEY_R)
	_expect(_last().contains("passage"), "a passage refuses a rest")
	_int(_damage(), 9, "the wound stays when the rest is refused")

	# Back to the Entry Hall, then east into the Guard Room for a fight.
	_face(explore, DungeonWalker.Facing.NORTH)
	_key(explore, KEY_UP)
	_key(explore, KEY_UP)
	_face(explore, DungeonWalker.Facing.EAST)
	var walked := 0
	while walked < 8 and not combat.visible:
		_key(explore, KEY_UP)
		walked += 1
	_expect(combat.visible, "walking east starts the Guard Room fight")
	if not combat.visible:
		print("")
		quit(1)
		return

	# A fight holds the screen, so the rest key cannot reach the dungeon view.
	_key(explore, KEY_R)
	_int(_damage(), 9, "there is no rest while a fight runs")
	_expect(not explore.visible, "the dungeon stays out of sight during the fight")

	# Win it, then rest in the room that is now clear.
	for fighter in combat.battle.cells:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(99)
	combat._after_action()
	_expect(not combat.visible and explore.visible, "the party is back in the dungeon")
	_key(explore, KEY_R)
	_expect(_last().contains("rests"), "resting in the cleared room is allowed")
	_int(_damage(), 0, "the cleared room brings the party back to full")

	# A hero at 0 hit points is healed by a rest like any other wound.
	_damage_party(99)
	_key(explore, KEY_R)
	_int(_damage(), 0, "a hero at 0 hit points is healed by the rest")

	_clear_save()
	print("")
	if _failures == 0:
		print("REST CHECK PASSED")
		quit(0)
	else:
		print("REST CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _party(damage: int) -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	var weapon := PartyBuilder.weapons()[0]
	var heroes: Array[Character] = []
	for i in 2:
		var hero := builder.add(ancestry, null, job, "Hero %d" % (i + 1), weapon)
		hero.damage_taken = damage
		heroes.append(hero)
	return heroes


## The wounds of the party as the file keeps them: the highest damage of the two.
func _damage() -> int:
	var save := SaveGame.new()
	save.load_party(SAVE)
	var worst := 0
	for hero in save.members:
		worst = maxi(worst, hero.damage_taken)
	return worst


func _damage_party(amount: int) -> void:
	var save := SaveGame.new()
	save.load_party(SAVE)
	for hero in save.members:
		hero.damage_taken = amount
	SaveGame.save_party(save.members, SAVE)


func _last() -> String:
	return "" if _lines.is_empty() else _lines[-1]


func _face(explore: Node, want: int) -> void:
	var turns := 0
	while explore._walker.facing != want and turns < 4:
		_key(explore, KEY_RIGHT)
		turns += 1


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


func _clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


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
