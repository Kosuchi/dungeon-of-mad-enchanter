extends SceneTree
## Headless test of combat order (PLAN.md, M3).
##
## Run from the project folder:
##   godot --headless --script res://tools/combat_check.gd
##
## Covers initiative, the turn order, the three-action turn and the end of a fight.
## The dice are seeded, so the run is the same every time.
##
## Exit code 0 = pass, 1 = at least one wrong result.

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	# Four heroes and three goblins.
	var encounter := Encounter.new()
	var ancestry := PartyBuilder.ancestries()[0]
	var job := PartyBuilder.classes()[0]
	for i in 4:
		var member := Character.new()
		member.display_name = "Hero %d" % (i + 1)
		member.ancestry = ancestry
		member.class_data = job
		member.dexterity = 12 + i * 2
		encounter.combatants.append(Combatant.hero(member))
	for i in 3:
		encounter.combatants.append(Combatant.monster("Goblin %d" % (i + 1), 8, 15, 14))

	encounter.start(Dice.new(7))
	_int(encounter.order.size(), 7, "every fighter is in the order")
	_int(encounter.round, 1, "the fight starts in round 1")
	_expect(encounter.current() == encounter.order[0], "the first fighter acts first")
	_expect(_is_sorted(encounter.order), "the order runs from the highest initiative down")
	_expect(encounter.actions_left() == 3, "a turn starts with three actions")

	# Three actions, and no more.
	_expect(encounter.spend(), "the first action costs one")
	_expect(encounter.spend(2), "two more actions fit")
	_expect(encounter.actions_left() == 0, "the turn is used up")
	_expect(not encounter.spend(), "a fourth action is refused")
	_expect(encounter.actions_left() == 0, "a refused action spends nothing")

	# The turn passes on, and the round goes up after the last fighter.
	var first := encounter.order[0]
	encounter.end_turn()
	_expect(encounter.current() == encounter.order[1], "the next fighter takes the turn")
	_expect(encounter.actions_left() == 3, "the new turn has three actions again")
	for i in encounter.order.size() - 1:
		encounter.end_turn()
	_int(encounter.round, 2, "after every fighter has acted the round goes up")
	_expect(encounter.current() == first, "round 2 starts with the same fighter")

	# A tie goes to the higher Dexterity, and then to the party.
	var tie := Encounter.new()
	var quick_party := Combatant.monster("Quick party", 10, 12, 16)
	quick_party.team = Combatant.TEAM_PARTY
	var slow_enemy := Combatant.monster("Slow enemy", 10, 12, 12)
	var quick_enemy := Combatant.monster("Quick enemy", 10, 12, 16)
	tie.combatants = [slow_enemy, quick_enemy, quick_party]
	for fighter in tie.combatants:
		fighter.initiative = 12
	tie.sort_order()
	_expect(tie.order[0] == quick_party, "on a full tie the party goes first")
	_expect(tie.order[1] == quick_enemy, "the quicker fighter comes next")

	# Downed fighters are skipped, and one team left standing ends the fight.
	_expect(not encounter.is_over(), "the fight is not over while both sides stand")
	for fighter in encounter.order:
		if fighter.team == Combatant.TEAM_ENEMY:
			fighter.take_damage(fighter.max_hit_points)
	_expect(encounter.is_over(), "the fight ends when a team is down")
	_int(encounter.winner(), Combatant.TEAM_PARTY, "the party wins")

	# With every fighter down on both sides the fight is over, and the party lost.
	var wipe := Encounter.new()
	var fallen_hero := Combatant.monster("Fallen hero", 10, 12, 10)
	fallen_hero.team = Combatant.TEAM_PARTY
	var fallen_foe := Combatant.monster("Fallen foe", 10, 12, 10)
	wipe.combatants = [fallen_hero, fallen_foe]
	wipe.sort_order()
	fallen_hero.take_damage(10)
	fallen_foe.take_damage(10)
	_expect(wipe.is_over(), "a fight with every fighter down is over")
	_int(wipe.winner(), Combatant.TEAM_ENEMY, "the party that fell has lost the fight")
	_int(Encounter.new().winner(), -1, "a fight with nobody in it has no winner")

	var skipped := Encounter.new()
	var hero := Combatant.monster("Hero", 10, 12, 12)
	hero.team = Combatant.TEAM_PARTY
	var goblin := Combatant.monster("Goblin", 10, 12, 10)
	goblin.initiative = 5
	hero.initiative = 20
	skipped.combatants = [hero, goblin]
	skipped.sort_order()
	skipped.round = 1
	skipped.end_turn()
	_expect(skipped.current() == goblin, "the next fighter takes the turn")
	goblin.take_damage(10)
	skipped.end_turn()
	_expect(skipped.current() == hero, "a downed fighter is skipped")

	# A hero's wounds reach the Character behind it.
	var hurt := Character.new()
	hurt.display_name = "Hurt"
	hurt.ancestry = ancestry
	hurt.class_data = job
	var hurt_fighter := Combatant.hero(hurt)
	_int(hurt_fighter.hit_points, hurt.max_hit_points(), "a hero starts at full hit points")
	hurt_fighter.take_damage(4)
	_int(hurt.damage_taken, 4, "the Character remembers the damage")
	_int(hurt_fighter.hit_points, hurt.max_hit_points() - 4, "the fighter loses the same")

	# Damage past 0 sends the hero only the hit points the fighter lost.
	hurt.damage_taken = 0
	hurt_fighter.hit_points = hurt_fighter.max_hit_points
	hurt_fighter.take_damage(hurt_fighter.max_hit_points + 30)
	_int(hurt.damage_taken, hurt.max_hit_points(), "overkill counts the hit points lost, not the blow")
	_int(hurt_fighter.heal(3), 3, "a heal of 3 brings 3 back")
	_int(hurt_fighter.hit_points, hurt.current_hit_points(), "the fighter and the hero agree after overkill")

	print("")
	if _failures == 0:
		print("COMBAT CHECK PASSED")
		quit(0)
	else:
		print("COMBAT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _is_sorted(order: Array) -> bool:
	for i in range(1, order.size()):
		if order[i - 1].initiative < order[i].initiative:
			return false
	return true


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
