extends SceneTree
## Headless test of the battle board and the combat screen (PLAN.md, M3).
##
## Run from the project folder:
##   godot --headless --script res://tools/battle_check.gd
##
## It checks strides, the action cost, the goblin turn, then loads the real combat
## screen and strides a hero with a real key.
##
## Exit code 0 = pass, 1 = at least one wrong result.

const CombatScene := preload("res://scenes/combat/combat_view.tscn")


## A dice that always shows the same face, so a recovery check is predictable.
class FixedDice extends Dice:
	var face := 10

	func _init() -> void:
		super(0)

	func d20() -> int:
		return face

	func roll(sides: int) -> int:
		return mini(face, sides)

var _failures := 0
var _started := false


## False keeps the tree running: the screen check waits for a frame.
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var battle := Battle.new()
	var hero := Combatant.monster("Hero", 20, 15, 12)
	hero.team = Combatant.TEAM_PARTY
	hero.initiative = 20
	var goblin := Combatant.monster("Goblin", 8, 15, 14)
	goblin.initiative = 10
	battle.add(hero, Vector2i(1, 2))
	battle.add(goblin, Vector2i(8, 2))
	battle.start(Dice.new(5))
	# Put the turn on the hero, so the test does not depend on the roll.
	hero.initiative = 99
	goblin.initiative = 1
	battle.encounter.sort_order()
	battle.encounter.turn = 0

	_expect(battle.cell_of(hero) == Vector2i(1, 2), "the board knows where the hero stands")
	_expect(battle.fighter_at(Vector2i(8, 2)) == goblin, "the board knows where the goblin stands")
	_expect(battle.fighter_at(Vector2i(4, 4)) == null, "an empty cell holds nobody")

	# Strides: one cell, one action, your turn only.
	_expect(battle.stride(hero, Vector2i(2, 2)), "the hero strides one cell")
	_int(battle.encounter.actions_left(), 2, "a stride costs one action")
	_expect(not battle.stride(hero, Vector2i(4, 2)), "a stride is one cell only")
	_expect(not battle.stride(hero, Vector2i(2, 2)), "no two fighters share a cell")
	_expect(not battle.stride(goblin, Vector2i(7, 2)), "only the fighter whose turn it is strides")

	# A stride goes diagonally too, for the same one action.
	var diag := Battle.new()
	var walker := Combatant.monster("Walker", 20, 15, 12)
	walker.team = Combatant.TEAM_PARTY
	diag.add(walker, Vector2i(2, 2))
	diag.start(Dice.new(1))
	diag.encounter.turn = 0
	_expect(diag.stride(walker, Vector2i(3, 3)), "a hero strides diagonally")
	_int(diag.encounter.actions_left(), 2, "a diagonal stride costs one action")
	_expect(diag.stride(walker, Vector2i(4, 4)), "a second diagonal stride is fine")
	_expect(not diag.stride(walker, Vector2i(6, 6)), "a stride is one cell, diagonals too")
	_expect(not diag.stride(walker, Vector2i(6, 5)), "a stride is one cell, not a knight's move")

	# A fighter who is down does not block the cell.
	var over := Battle.new()
	var standing := Combatant.monster("Standing", 20, 12, 10)
	standing.team = Combatant.TEAM_PARTY
	var body := Combatant.monster("Body", 8, 12, 10)
	over.add(standing, Vector2i(2, 2))
	over.add(body, Vector2i(3, 2))
	over.start(Dice.new(2))
	standing.initiative = 30
	body.initiative = 1
	over.encounter.sort_order()
	over.encounter.turn = 0
	_expect(not over.stride(standing, Vector2i(3, 2)), "a fighter on its feet blocks the cell")
	body.take_damage(99)
	_expect(over.stride(standing, Vector2i(3, 2)), "a hero strides onto a body")
	_int(over.encounter.actions_left(), 2, "striding over a body costs one action")

	# A cell with a fighter on its feet stays blocked, even with a body in it too.
	var stack := Battle.new()
	var under := Combatant.monster("Under", 8, 12, 10)
	under.team = Combatant.TEAM_PARTY
	var top := Combatant.monster("Top", 20, 12, 10)
	top.team = Combatant.TEAM_PARTY
	var intruder := Combatant.monster("Intruder", 20, 12, 12)
	stack.add(under, Vector2i(2, 2))
	stack.add(top, Vector2i(2, 2))
	stack.add(intruder, Vector2i(3, 2))
	stack.start(Dice.new(9))
	intruder.initiative = 30
	top.initiative = 20
	under.initiative = 1
	stack.encounter.sort_order()
	stack.encounter.turn = 0
	under.take_damage(99)
	_expect(stack.fighter_at(Vector2i(2, 2)) == under, "the body can be the fighter in the cell")
	_expect(stack.standing_at(Vector2i(2, 2)) == top, "the fighter on its feet holds the cell")
	_expect(
		not stack.stride(intruder, Vector2i(2, 2)),
		"a hero cannot stride in under a fighter on its feet",
	)
	_int(stack.encounter.actions_left(), 3, "the refused stride costs nothing")
	_int(over.encounter.actions_left(), 2, "striding over a body costs one action")

	# A goblin walks over a body the same way, in a corridor where the body's cell is
	# the only way through.
	var walk_over := Battle.new()
	walk_over.load_shape(["#######", "#.....#", "#######"])
	var target := Combatant.monster("Target", 20, 12, 10)
	target.team = Combatant.TEAM_PARTY
	var fallen_foe := Combatant.monster("Fallen Foe", 8, 12, 10)
	var chaser := Combatant.monster("Chaser", 20, 12, 12, 30, "1d6", 2)
	walk_over.add(target, Vector2i(4, 1))
	walk_over.add(fallen_foe, Vector2i(2, 1))
	walk_over.add(chaser, Vector2i(1, 1))
	walk_over.start(Dice.new(3))
	chaser.initiative = 30
	target.initiative = 20
	fallen_foe.initiative = 1
	walk_over.encounter.sort_order()
	walk_over.encounter.turn = 0
	fallen_foe.take_damage(99)
	walk_over.enemy_turn(Dice.new(3))
	_expect(walk_over.cell_of(chaser) == Vector2i(3, 1), "a goblin strides over a body and closes in")
	_expect(
		target.hit_points < target.max_hit_points,
		"a goblin closes in and strikes with its last action",
	)
	_expect(battle.stride(hero, Vector2i(3, 2)), "a second stride is fine")
	_expect(battle.stride(hero, Vector2i(4, 2)), "a third stride uses the last action")
	_int(battle.encounter.actions_left(), 0, "three strides use the turn")
	_expect(not battle.stride(hero, Vector2i(5, 2)), "a fourth stride is refused")

	# A fighter at 0 hit points takes no turn: no stride, no strike, no heal.
	over.encounter.turn = over.encounter.order.find(body)
	over.encounter.actions = 3
	_expect(not over.can_act(body, Battle.STRIDE_COST), "a fighter at 0 hit points takes no turn")
	_expect(not over.stride(body, Vector2i(4, 2)), "a fighter at 0 hit points cannot stride")
	_int(over.encounter.actions_left(), 3, "the refused stride costs nothing")

	# The goblin closes in and its turn ends.
	battle.encounter.end_turn()
	_expect(battle.encounter.current() == goblin, "the goblin's turn comes round")
	battle.enemy_turn(Dice.new(3))
	_expect(battle.cell_of(goblin) != Vector2i(8, 2), "the goblin moves towards the hero")
	_expect(battle.encounter.current() == hero, "the goblin's turn is over at once")

	# Strikes: one action, a d20 against the armour class, damage on a hit.
	var fight := Battle.new()
	var knight := Combatant.monster("Knight", 20, 15, 12, 30, "1d8", 3)
	knight.team = Combatant.TEAM_PARTY
	var foe := Combatant.monster("Foe", 40, 15, 12)
	fight.add(knight, Vector2i(2, 2))
	fight.add(foe, Vector2i(3, 2))
	fight.start(Dice.new(11))
	knight.initiative = 30
	foe.initiative = 1
	fight.encounter.sort_order()
	fight.encounter.turn = 0

	var hit := fight.strike(knight, foe, Dice.new(4))
	_expect(hit.get("done", false), "the strike happens")
	_int(fight.encounter.actions_left(), 2, "a strike costs one action")
	_int(hit["total"], hit["die"] + knight.attack_bonus, "the total is the die plus the attack bonus")
	_expect(hit["degree"] == Check.Degree.CRIT_SUCCESS, "a big attack bonus makes a critical hit")
	_int(foe.max_hit_points - foe.hit_points, hit["damage"], "the foe loses the damage")
	_expect(not foe.is_down(), "the foe is still up after one hit")
	_expect(hit["damage"] % 2 == 0, "a critical hit doubles the damage")

	# A hopeless attacker misses, and a miss does nothing.
	knight.attack_bonus = -30
	var miss := fight.strike(knight, foe, Dice.new(4))
	_expect(miss.get("done", false), "the second strike still happens")
	_expect(miss["degree"] == Check.Degree.CRIT_FAIL, "a hopeless attack is a critical failure")
	_int(miss["damage"], 0, "a miss does no damage")

	# The multiple attack penalty: full bonus, then -5, then -10, and a new turn
	# starts it again.
	var swing := Battle.new()
	var swinger := Combatant.monster("Swinger", 20, 15, 12, 30, "1d6", 0)
	swinger.team = Combatant.TEAM_PARTY
	var dummy := Combatant.monster("Dummy", 200, 10, 10)
	swing.add(swinger, Vector2i(2, 2))
	swing.add(dummy, Vector2i(3, 2))
	swing.start(Dice.new(11))
	swinger.initiative = 30
	dummy.initiative = 1
	swing.encounter.sort_order()
	swing.encounter.turn = 0
	_int(swing.map_penalty(swinger), 0, "the first strike of a turn has no penalty")
	var first_swing := swing.strike(swinger, dummy, Dice.new(4))
	_int(first_swing["penalty"], 0, "the first strike carries no penalty")
	_int(
		first_swing["total"], first_swing["die"] + swinger.attack_bonus,
		"the first strike uses the full bonus",
	)
	_int(swing.map_penalty(swinger), -5, "a second strike is at -5")
	var second_swing := swing.strike(swinger, dummy, Dice.new(4))
	_int(second_swing["penalty"], -5, "the second strike carries -5")
	_int(
		second_swing["total"], second_swing["die"] + swinger.attack_bonus - 5,
		"the second strike loses five",
	)
	_int(swing.map_penalty(swinger), -10, "a third strike is at -10")
	var third_swing := swing.strike(swinger, dummy, Dice.new(4))
	_int(third_swing["penalty"], -10, "the third strike carries -10")
	_int(swing.encounter.actions_left(), 0, "three strikes use the turn")
	swing.encounter.end_turn()
	swing.encounter.end_turn()
	_expect(swing.encounter.current() == swinger, "the hero's turn comes round again")
	_int(swing.map_penalty(swinger), 0, "a new turn starts the penalty again")

	foe.take_damage(99)
	_expect(not fight.strike(knight, foe, Dice.new(4)).get("done", false), "a downed foe is not struck")

	# A foe two cells away is out of reach, and a refused strike costs nothing.
	var far := Battle.new()
	var duelist := Combatant.monster("Knight", 20, 15, 12, 30)
	duelist.team = Combatant.TEAM_PARTY
	var distant := Combatant.monster("Foe", 8, 15, 12)
	far.add(duelist, Vector2i(1, 1))
	far.add(distant, Vector2i(4, 1))
	far.start(Dice.new(11))
	duelist.initiative = 30
	distant.initiative = 1
	far.encounter.sort_order()
	far.encounter.turn = 0
	_expect(not far.strike(duelist, distant, Dice.new(4)).get("done", false), "a foe out of reach is not struck")
	_int(far.encounter.actions_left(), 3, "a refused strike costs nothing")
	_int(far.map_penalty(duelist), 0, "a refused strike does not start the penalty")

	# Pathfinder 2e dying: a hero at 0 hit points is dying 1, death comes at dying
	# 4, and each turn brings one recovery check.
	var hurt_fight := Battle.new()
	var wounded := Combatant.monster("Wounded", 6, 12, 10)
	wounded.team = Combatant.TEAM_PARTY
	var club := Combatant.monster("Club", 20, 12, 12, 30, "1d6", 5)
	hurt_fight.add(wounded, Vector2i(1, 1))
	hurt_fight.add(club, Vector2i(1, 2))
	hurt_fight.start(Dice.new(2))
	club.initiative = 30
	wounded.initiative = 1
	hurt_fight.encounter.sort_order()
	hurt_fight.encounter.turn = 0
	_int(wounded.dying, 0, "a hero on its feet is not dying")
	var club_hit := hurt_fight.strike(club, wounded, Dice.new(2))
	_expect(club_hit.get("done", false), "the blow lands")
	_int(wounded.hit_points, 0, "the hero is at 0 hit points")
	_int(wounded.dying, 1, "a hero at 0 hit points is dying 1")
	_expect(wounded.is_dying(), "the hero is dying")
	_expect(not wounded.is_dead(), "the hero is not dead yet")

	# A success lowers the dying value by 1. At 0 the hero stops dying but stays down.
	var steady := FixedDice.new()
	steady.face = 15
	var good := hurt_fight.recovery_check(wounded, steady)
	_int(good["degree"], Check.Degree.SUCCESS, "a 15 against DC 11 is a success")
	_int(wounded.dying, 0, "a success lowers dying by one")
	_expect(not wounded.is_dying(), "at dying 0 the hero stops dying")
	_expect(wounded.is_down(), "the hero is still at 0 hit points")
	_expect(
		hurt_fight.recovery_check(wounded, steady).is_empty(),
		"a hero who stopped dying checks no more",
	)

	# A failure raises it by 1.
	wounded.dying = 1
	var weak := FixedDice.new()
	weak.face = 5
	var bad := hurt_fight.recovery_check(wounded, weak)
	_int(bad["degree"], Check.Degree.FAIL, "a 5 against DC 11 is a failure")
	_int(wounded.dying, 2, "a failure raises dying by one")

	# A critical failure is death.
	var fumble := FixedDice.new()
	fumble.face = 1
	var fatal := hurt_fight.recovery_check(wounded, fumble)
	_int(fatal["degree"], Check.Degree.CRIT_FAIL, "a natural 1 is a critical failure")
	_expect(wounded.is_dead(), "a critical failure kills the hero")
	_expect(fatal["dead"], "the check says the hero is dead")

	# Death also comes at dying 4, which a failure reaches from dying 3.
	var fading := Combatant.monster("Fading", 6, 12, 10)
	fading.team = Combatant.TEAM_PARTY
	fading.take_damage(6)
	_int(fading.dying, 1, "the second hero is dying 1")
	fading.dying = 3
	var last_gasp := hurt_fight.recovery_check(fading, weak)
	_int(last_gasp["dying"], 4, "a failure at dying 3 is dying 4")
	_expect(fading.is_dead(), "dying 4 is death")

	# A monster at 0 hit points is only down.
	var beast := Combatant.monster("Beast", 4, 10, 10)
	beast.take_damage(99)
	_expect(beast.is_down() and not beast.is_dying(), "a monster at 0 hit points is not dying")

	# The turn order brings the check: the dying hero is skipped, and pays for it.
	var round_fight := Battle.new()
	var standing_hero := Combatant.monster("Standing", 20, 14, 12)
	standing_hero.team = Combatant.TEAM_PARTY
	var fallen_hero := Combatant.monster("Fallen", 6, 14, 10)
	fallen_hero.team = Combatant.TEAM_PARTY
	var menace := Combatant.monster("Menace", 20, 12, 8)
	round_fight.add(standing_hero, Vector2i(1, 1))
	round_fight.add(fallen_hero, Vector2i(1, 2))
	round_fight.add(menace, Vector2i(8, 5))
	round_fight.start(Dice.new(4))
	standing_hero.initiative = 30
	fallen_hero.initiative = 20
	menace.initiative = 1
	round_fight.encounter.sort_order()
	round_fight.encounter.turn = 0
	fallen_hero.take_damage(99)
	var checks := round_fight.end_turn(steady)
	_int(checks.size(), 1, "the turn order brings one recovery check")
	_expect(checks[0]["fighter"] == fallen_hero, "the dying hero makes the check")
	_int(fallen_hero.dying, 0, "the check's success is applied")

	# Healing: a stable hero at 0 hit points comes back, and a heal costs two actions.
	var ward := Battle.new()
	var medic := Combatant.monster("Medic", 20, 12, 10)
	medic.team = Combatant.TEAM_PARTY
	var patient2 := Combatant.monster("Patient", 20, 12, 10)
	patient2.team = Combatant.TEAM_PARTY
	var threat := Combatant.monster("Threat", 20, 12, 10)
	ward.add(medic, Vector2i(2, 2))
	ward.add(patient2, Vector2i(3, 2))
	ward.add(threat, Vector2i(8, 5))
	ward.start(Dice.new(5))
	medic.initiative = 30
	patient2.initiative = 20
	threat.initiative = 1
	ward.encounter.sort_order()
	ward.encounter.turn = 0
	patient2.take_damage(patient2.max_hit_points)
	_int(patient2.dying, 1, "the patient is dying at 0 hit points")
	var settle_dice := FixedDice.new()
	settle_dice.face = 15
	ward.recovery_check(patient2, settle_dice)
	_int(patient2.dying, 0, "a recovery success stops the dying")
	_int(patient2.hit_points, 0, "and the hero still lies at 0 hit points")
	var mended := ward.heal(medic, patient2, FixedDice.new())
	_expect(mended.get("done", false), "the heal happens")
	_int(mended["gained"], 8, "a heal gives a full d8")
	_int(patient2.hit_points, 8, "the hero is back on its feet")
	_expect(not patient2.is_down(), "the healed hero is not down")
	_int(mended["dying_before"], 0, "the heal started from a stable hero")
	_int(ward.encounter.actions_left(), 1, "a heal costs two actions")
	_expect(ward.heal(medic, patient2, FixedDice.new()).is_empty(), "one action left is not enough")

	# A hero heals once a fight, however many actions are left.
	ward.encounter.actions = 3
	_expect(ward.heal(medic, patient2, FixedDice.new()).is_empty(), "a hero heals once a fight")
	_int(ward.encounter.actions_left(), 3, "a refused heal costs nothing")

	# Refusals: out of reach, an enemy, a full hero, a dead hero.
	ward.encounter.actions = 3
	var distant_ally := Combatant.monster("Distant", 20, 12, 10)
	distant_ally.team = Combatant.TEAM_PARTY
	distant_ally.take_damage(5)
	ward.add(distant_ally, Vector2i(7, 5))
	_expect(ward.heal(medic, distant_ally, FixedDice.new()).is_empty(), "an ally out of reach is not healed")
	_expect(ward.heal(medic, threat, FixedDice.new()).is_empty(), "an enemy is not healed")
	ward.encounter.actions = 3
	var corpse := Combatant.monster("Corpse", 20, 12, 10)
	corpse.team = Combatant.TEAM_PARTY
	corpse.take_damage(20)
	var end_dice := FixedDice.new()
	end_dice.face = 1
	ward.recovery_check(corpse, end_dice)
	_expect(corpse.is_dead(), "the corpse is a dead hero")
	ward.add(corpse, Vector2i(2, 3))
	_expect(ward.heal(medic, corpse, FixedDice.new()).is_empty(), "a dead hero is not healed")
	_int(ward.encounter.actions_left(), 3, "a refused heal costs nothing")

	# Healing never goes past the maximum, and a full hero is refused. The medic
	# heals again as if the fight were new, so these checks stand on their own.
	medic.heal_used = false
	patient2.heal(6)
	ward.encounter.actions = 3
	ward.heal(medic, patient2, FixedDice.new())
	_int(patient2.hit_points, patient2.max_hit_points, "healing stops at the maximum")
	_expect(ward.heal(medic, patient2, FixedDice.new()).is_empty(), "a hero at full hit points is not healed")

	# A fallen hero is not raised into a cell a fighter on its feet holds.
	var pinned := Battle.new()
	var fallen_patient := Combatant.monster("Fallen patient", 6, 12, 10)
	fallen_patient.team = Combatant.TEAM_PARTY
	var over_it := Combatant.monster("Over it", 20, 12, 10)
	var rescuer := Combatant.monster("Rescuer", 20, 12, 10)
	rescuer.team = Combatant.TEAM_PARTY
	pinned.add(fallen_patient, Vector2i(2, 2))
	pinned.add(over_it, Vector2i(8, 5))
	pinned.add(rescuer, Vector2i(3, 2))
	pinned.start(Dice.new(8))
	fallen_patient.take_damage(99)
	pinned.cells[over_it] = Vector2i(2, 2)
	pinned.encounter.turn = pinned.encounter.order.find(rescuer)
	pinned.encounter.actions = 3
	_expect(
		pinned.heal_refusal(rescuer, fallen_patient) == "held",
		"a heal has no room under a fighter on its feet",
	)
	_expect(pinned.heal(rescuer, fallen_patient, FixedDice.new()).is_empty(), "the heal of a pinned hero is refused")
	_int(pinned.encounter.actions_left(), 3, "the refused heal costs nothing")

	# A hero built from a Character keeps the party screen in step.
	var sheet_hero := Character.new()
	sheet_hero.display_name = "Sheet"
	sheet_hero.ancestry = PartyBuilder.ancestries()[0]
	sheet_hero.class_data = PartyBuilder.classes()[0]
	sheet_hero.weapon = PartyBuilder.weapons()[0]
	var sheet_fighter := Combatant.hero(sheet_hero)
	var sheet_battle := Battle.new()
	var sheet_medic := Combatant.monster("Sheet Medic", 20, 12, 10)
	sheet_medic.team = Combatant.TEAM_PARTY
	sheet_battle.add(sheet_medic, Vector2i(2, 2))
	sheet_battle.add(sheet_fighter, Vector2i(3, 2))
	sheet_battle.start(Dice.new(3))
	sheet_medic.initiative = 30
	sheet_fighter.initiative = 1
	sheet_battle.encounter.sort_order()
	sheet_battle.encounter.turn = 0
	sheet_fighter.take_damage(sheet_fighter.max_hit_points - 4)
	_int(sheet_hero.damage_taken, sheet_fighter.max_hit_points - 4, "the hero carries the damage")
	sheet_battle.heal(sheet_medic, sheet_fighter, FixedDice.new())
	# The hero was left at 4 hit points, and a heal brings 8 back.
	var healed_to := mini(sheet_fighter.max_hit_points, 4 + 8)
	_int(sheet_fighter.hit_points, healed_to, "the sheet hero gains the heal")
	_int(
		sheet_hero.damage_taken, sheet_fighter.max_hit_points - healed_to,
		"the Character's damage goes down with the heal",
	)

	# Conditions: flat-footed takes 2 off the armour class, prone takes 2 off the
	# attack roll and leaves the fighter flat-footed, and frightened N takes N off
	# the attack roll and drops by 1 at the end of the turn.
	var skirmish := Battle.new()
	var striker := Combatant.monster("Striker", 20, 15, 12, 5, "1d6", 0)
	striker.team = Combatant.TEAM_PARTY
	var target2 := Combatant.monster("Target", 40, 15, 10)
	skirmish.add(striker, Vector2i(2, 2))
	skirmish.add(target2, Vector2i(3, 2))
	skirmish.start(Dice.new(6))
	striker.initiative = 30
	target2.initiative = 1
	skirmish.encounter.sort_order()
	skirmish.encounter.turn = 0

	var even := FixedDice.new()
	even.face = 8
	var plain := skirmish.strike(striker, target2, even)
	_int(plain["target_ac"], 15, "a plain foe keeps its armour class")
	_int(plain["total"], 8 + striker.attack_bonus, "the total is the die plus the attack bonus")
	_expect(plain["degree"] == Check.Degree.FAIL, "a 13 against AC 15 is a miss")

	# Flat-footed: the same roll hits, because the armour class is 2 lower.
	# A new round for each strike below, so the multiple attack penalty stays out.
	skirmish.encounter.round += 1
	skirmish.encounter.actions = 3
	target2.flat_footed = true
	var dropped := skirmish.strike(striker, target2, even)
	_int(dropped["target_ac"], 13, "flat-footed takes 2 off the armour class")
	_expect(dropped["degree"] == Check.Degree.SUCCESS, "a 13 against AC 13 is a hit")

	# Prone: the fighter takes 2 off its own attack roll.
	skirmish.encounter.round += 1
	skirmish.encounter.actions = 3
	target2.flat_footed = false
	striker.prone = true
	_int(striker.attack_penalty(), -2, "prone costs 2 on the attack roll")
	var flat_swing := skirmish.strike(striker, target2, even)
	_expect(flat_swing["degree"] == Check.Degree.FAIL, "a prone hero misses at 13 against AC 15")
	striker.flat_footed = true
	_int(striker.attack_penalty(), -2, "prone and flat-footed cost the same 2 once")
	striker.flat_footed = false

	# A prone foe is flat-footed as well.
	target2.knock_prone()
	_int(target2.armor_class_now(), 13, "a prone foe is flat-footed")
	target2.prone = false
	_int(target2.armor_class_now(), 15, "standing back up restores the armour class")

	# Frightened N: N off the attack roll, and 1 less at the end of each turn.
	striker.prone = false
	skirmish.encounter.round += 1
	skirmish.encounter.actions = 3
	striker.frighten(2)
	_int(striker.attack_penalty(), -2, "frightened 2 costs 2 on the attack roll")
	var scared := skirmish.strike(striker, target2, even)
	_expect(scared["degree"] == Check.Degree.FAIL, "a frightened hero misses at 13 against AC 15")
	striker.frighten(1)
	_int(striker.frightened, 2, "a lower frightened value does not replace a higher one")
	skirmish.end_turn(FixedDice.new())
	_int(striker.frightened, 1, "frightened drops by 1 at the end of the turn")
	skirmish.end_turn(FixedDice.new())
	_int(striker.frightened, 1, "another fighter's turn does not lower it")

	# A prone hero cannot stride until it stands, and standing costs one action.
	skirmish.encounter.turn = 0
	skirmish.encounter.actions = 3
	striker.prone = true
	_expect(not skirmish.stride(striker, Vector2i(2, 3)), "a prone hero cannot stride")
	_expect(skirmish.stand(striker), "a prone hero stands up")
	_int(skirmish.encounter.actions_left(), 2, "standing costs one action")
	_expect(not striker.prone, "standing takes the prone away")
	_expect(skirmish.stride(striker, Vector2i(2, 3)), "a hero on its feet strides again")
	_expect(not skirmish.stand(striker), "a hero on its feet has nothing to stand from")

	# A goblin already beside a hero strikes, and then its turn is over.
	var melee := Battle.new()
	var lone := Combatant.monster("Lone", 100, 12, 10)
	lone.team = Combatant.TEAM_PARTY
	var brute := Combatant.monster("Brute", 20, 12, 12, 30, "1d6", 2)
	melee.add(lone, Vector2i(2, 2))
	melee.add(brute, Vector2i(3, 3))
	melee.start(Dice.new(2))
	brute.initiative = 30
	lone.initiative = 1
	melee.encounter.sort_order()
	melee.encounter.turn = 0
	var ai := melee.enemy_turn(Dice.new(9))
	_expect(ai.get("done", false), "a goblin beside a hero strikes")
	_expect(lone.hit_points < lone.max_hit_points, "the hero takes the damage")
	_int((ai.get("strikes", []) as Array).size(), 3, "a goblin beside a hero strikes three times")
	_expect(melee.encounter.current() == lone, "the goblin's turn is over after its three actions")

	# A goblin strides diagonally to close in, the same way a hero does.
	var chase := Battle.new()
	var prey := Combatant.monster("Prey", 20, 12, 10)
	prey.team = Combatant.TEAM_PARTY
	var hunter := Combatant.monster("Hunter", 20, 12, 12)
	chase.add(prey, Vector2i(1, 1))
	chase.add(hunter, Vector2i(5, 5))
	chase.start(Dice.new(4))
	hunter.initiative = 30
	prey.initiative = 1
	chase.encounter.sort_order()
	chase.encounter.turn = 0
	chase.enemy_turn(Dice.new(3))
	_expect(chase.cell_of(hunter) == Vector2i(2, 2), "a goblin strides three times to the hero's side")

	# A foe goes for the hero it can reach, not the nearer one boxed in behind an
	# ally. The boxed hero is two steps away and has no open way; the gate hero is
	# three steps away and has one.
	var boxed := Battle.new()
	boxed.load_shape(["#######", "#....E#", "#.B####", "###A###", "#######"])
	var boxed_hero := Combatant.monster("Boxed", 20, 12, 10)
	boxed_hero.team = Combatant.TEAM_PARTY
	var gate_hero := Combatant.monster("Gate", 20, 12, 10)
	gate_hero.team = Combatant.TEAM_PARTY
	var seeker := Combatant.monster("Seeker", 20, 12, 12)
	boxed.add(boxed_hero, Vector2i(3, 3))
	boxed.add(gate_hero, Vector2i(2, 2))
	boxed.add(seeker, Vector2i(5, 1))
	boxed.start(Dice.new(8))
	seeker.initiative = 30
	gate_hero.initiative = 20
	boxed_hero.initiative = 1
	boxed.encounter.sort_order()
	boxed.encounter.turn = 0
	boxed.enemy_turn(Dice.new(3))
	_expect(
		boxed.cell_of(seeker) == Vector2i(3, 1),
		"a goblin walks to the hero it can reach, not the boxed one",
	)

	# The nearest hero is the one that takes the fewest strides, diagonals included:
	# the diagonal hero is two strides away, the straight one three, though in plain
	# east-west and north-south steps they are four and three.
	var pick := Battle.new()
	var near_straight := Combatant.monster("Straight", 20, 12, 10)
	near_straight.team = Combatant.TEAM_PARTY
	var near_diagonal := Combatant.monster("Diagonal", 20, 12, 10)
	near_diagonal.team = Combatant.TEAM_PARTY
	var picker := Combatant.monster("Picker", 20, 12, 12)
	pick.add(near_straight, Vector2i(5, 3))
	pick.add(near_diagonal, Vector2i(4, 5))
	pick.add(picker, Vector2i(2, 3))
	pick.start(Dice.new(10))
	picker.initiative = 30
	near_straight.initiative = 20
	near_diagonal.initiative = 10
	pick.encounter.sort_order()
	pick.encounter.turn = 0
	pick.enemy_turn(Dice.new(3))
	_expect(
		pick.cell_of(picker) == Vector2i(3, 4),
		"a goblin goes for the hero that is fewer strides away",
	)
	_int(
		Battle.steps(pick.cell_of(picker), pick.cell_of(near_diagonal)),
		1,
		"the goblin closes on the diagonal hero",
	)

	# A blocked diagonal gives way to a straight step.
	var blocked := Battle.new()
	var stand := Combatant.monster("Stand", 20, 12, 10)
	stand.team = Combatant.TEAM_PARTY
	var wall := Combatant.monster("Wall", 20, 12, 12)
	var walker2 := Combatant.monster("Walker2", 20, 12, 12)
	blocked.add(stand, Vector2i(1, 1))
	blocked.add(wall, Vector2i(4, 4))
	blocked.add(walker2, Vector2i(5, 5))
	blocked.start(Dice.new(8))
	walker2.initiative = 30
	wall.initiative = 20
	stand.initiative = 1
	blocked.encounter.sort_order()
	blocked.encounter.turn = 0
	blocked.enemy_turn(Dice.new(3))
	_expect(blocked.cell_of(walker2) != Vector2i(5, 5), "a goblin still moves when the diagonal is taken")

	# One side down ends the battle, and a fallen fighter is skipped in turn order.
	var last := Battle.new()
	var victor := Combatant.monster("Victor", 20, 15, 12, 30, "1d8", 5)
	victor.team = Combatant.TEAM_PARTY
	var doomed := Combatant.monster("Doomed", 4, 10, 10)
	doomed.xp_value = 30
	last.add(victor, Vector2i(1, 1))
	last.add(doomed, Vector2i(2, 1))
	last.start(Dice.new(5))
	victor.initiative = 30
	doomed.initiative = 1
	last.encounter.sort_order()
	last.encounter.turn = 0
	_expect(last.outcome() == "", "a fight with both sides up is not over")
	_expect(not last.encounter.is_over(), "the encounter is still on")
	_int(last.xp_reward(), 0, "no XP is on offer while a goblin stands")
	last.strike(victor, doomed, Dice.new(1))
	_expect(doomed.is_down(), "the strike puts the last goblin down")
	_int(last.xp_reward(), 30, "a downed goblin is worth its XP")
	_int(last.reward, 30, "the battle pays the win into the reward")
	_expect(last.outcome() == "victory", "a fight with every goblin down is a victory")
	_expect(last.encounter.is_over(), "the encounter is over")
	last.encounter.end_turn()
	_expect(last.encounter.is_over(), "no turn comes round after the last goblin")

	# The other way: a goblin that puts the last hero down wins the fight.
	var lost := Battle.new()
	var fallen := Combatant.monster("Fallen", 6, 12, 10)
	fallen.team = Combatant.TEAM_PARTY
	var killer := Combatant.monster("Killer", 20, 12, 12, 30, "1d8", 5)
	lost.add(fallen, Vector2i(1, 1))
	lost.add(killer, Vector2i(1, 2))
	lost.start(Dice.new(7))
	killer.initiative = 30
	fallen.initiative = 1
	lost.encounter.sort_order()
	lost.encounter.turn = 0
	var blow := lost.enemy_turn(Dice.new(2))
	_expect(blow.get("done", false), "the goblin strikes the last hero")
	_expect(lost.outcome() == "defeat", "a fight with every hero down is a defeat")

	# Turn order skips a hero who is down.
	var skip := Battle.new()
	var first := Combatant.monster("First", 20, 15, 12)
	first.team = Combatant.TEAM_PARTY
	var hurt := Combatant.monster("Hurt", 6, 15, 12)
	hurt.team = Combatant.TEAM_PARTY
	var late := Combatant.monster("Late", 20, 15, 12)
	skip.add(first, Vector2i(1, 1))
	skip.add(hurt, Vector2i(1, 2))
	skip.add(late, Vector2i(8, 5))
	skip.start(Dice.new(6))
	first.initiative = 30
	hurt.initiative = 20
	late.initiative = 10
	skip.encounter.sort_order()
	skip.encounter.turn = 0
	hurt.take_damage(99)
	skip.encounter.end_turn()
	_expect(skip.encounter.current() == late, "a downed hero is skipped in the turn order")
	_int(skip.encounter.round, 1, "the round is still the first")

	# The real screen: a title with the round, and a key that strides.
	var view := CombatScene.instantiate()
	var said: Array[String] = []
	view.message.connect(func(text: String, _kind: int) -> void: said.append(text))
	# A scratch party file, so the test never touches the player's own party.
	var scratch := "user://battle_check_party.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	view.party_path = scratch
	root.add_child(view)
	await process_frame
	var guard_room := load("res://content/encounters/guard_room.tres") as EncounterData
	view.start_encounter(guard_room, Dice.new(7))
	_expect(view.get_node("%Title").text.begins_with("Round "), "the screen shows the round")
	# The Stealth line comes first when the party sneaks, so the battle line is
	# among the first two.
	var battle_line := false
	for i in mini(said.size(), 2):
		if String(said[i]).contains("against 3 foes"):
			battle_line = true
	_expect(battle_line, "the log says a battle started")

	_expect(
		view._icons.size() == view.battle.encounter.combatants.size(),
		"every fighter has a battle icon",
	)
	var icons_ok := true
	for fighter in view.battle.encounter.combatants:
		if view._icons.get(fighter) == null:
			icons_ok = false
	_expect(icons_ok, "the icons are real pictures")

	var actor: Combatant = view.battle.encounter.current()
	_expect(actor != null and actor.team == Combatant.TEAM_PARTY, "the heroes act first or right after the goblins")
	var before: Vector2i = view.battle.cell_of(actor)
	var actions_before: int = view.battle.encounter.actions_left()
	_key(view, KEY_RIGHT)
	_expect(view.battle.cell_of(actor) == before + Vector2i(1, 0), "the right key strides the hero east")
	_int(view.battle.encounter.actions_left(), actions_before - 1, "the screen spends the action")
	_expect(view.get_node("%Hint").text.contains("actions left"), "the hint counts the actions")

	# The screen names the recovery check and the death in the log.
	var patient := Combatant.monster("Patient", 10, 12, 10)
	patient.team = Combatant.TEAM_PARTY
	patient.take_damage(10)
	said.clear()
	view._say_recovery(Battle.new().recovery_check(patient, FixedDice.new()))
	_expect(
		said.size() == 1 and said[0].contains("recovery check") and said[0].contains("a failure"),
		"the log says a recovery check failed",
	)
	said.clear()
	var doomed_hero := Combatant.monster("Doomed", 10, 12, 10)
	doomed_hero.team = Combatant.TEAM_PARTY
	doomed_hero.take_damage(10)
	var killer_roll := FixedDice.new()
	killer_roll.face = 1
	view._say_recovery(Battle.new().recovery_check(doomed_hero, killer_roll))
	_expect(
		said.any(func(line: String) -> bool: return line.contains("dies")),
		"the log says a hero dies",
	)

	# The heal key: a wounded ally beside the acting hero comes back. The starting
	# cells are random, so the other hero is moved beside the acting one first.
	var healer: Combatant = view.battle.encounter.current()
	var neighbour: Combatant = null
	var other: Combatant = null
	for fighter in view.battle.cells:
		if fighter == healer or fighter.team != Combatant.TEAM_PARTY:
			continue
		other = fighter
		if Battle.steps(view.battle.cell_of(healer), view.battle.cell_of(fighter)) <= 1:
			neighbour = fighter
			break
	if neighbour == null and other != null:
		for step in Battle.STEPS:
			var to: Vector2i = view.battle.cell_of(healer) + step
			if view.battle.is_open(to) and view.battle.fighter_at(to) == null:
				view.battle.cells[other] = to
				neighbour = other
				break
	_expect(neighbour != null, "a wounded ally can stand beside the acting hero")
	if neighbour != null:
		neighbour.take_damage(neighbour.max_hit_points - 1)
		var hp_before := neighbour.hit_points
		said.clear()
		_key(view, KEY_H)
		_expect(neighbour.hit_points > hp_before, "the heal key brings hit points back")
		_expect(
			said.any(func(line: String) -> bool: return line.contains("heals")),
			"the log says the heal",
		)

	# The log names the conditions that moved the numbers.
	var noted_attacker := Combatant.monster("Noted", 10, 12, 10)
	noted_attacker.team = Combatant.TEAM_PARTY
	var noted_target := Combatant.monster("Marked", 10, 12, 10)
	noted_target.knock_prone()
	said.clear()
	view._say_strike(noted_attacker, {
		"target": noted_target,
		"total": 9,
		"target_ac": 10,
		"degree": Check.Degree.SUCCESS,
		"damage": 3,
		"down": false,
		"penalty": 0,
		"cover": 1,
	})
	_expect(said.size() == 1 and said[0].contains("flat-footed"), "the log says the foe is flat-footed")
	_expect(said[0].contains("cover +1"), "the log says the cover")
	# A fighter in an archway has no cover, and the log says so.
	said.clear()
	var in_gap := Combatant.monster("In the gap", 10, 12, 10)
	view._say_strike(noted_attacker, {
		"target": in_gap,
		"total": 9,
		"target_ac": 9,
		"degree": Check.Degree.SUCCESS,
		"damage": 3,
		"down": false,
		"penalty": 0,
		"cover": -1,
	})
	_expect(
		said.size() == 1 and said[0].contains("in an archway, -1"),
		"the log says the target stands in an archway",
	)
	# A shot reads differently in the log.
	said.clear()
	view._say_strike(noted_attacker, {
		"target": in_gap,
		"total": 12,
		"target_ac": 12,
		"degree": Check.Degree.SUCCESS,
		"damage": 3,
		"down": false,
		"penalty": 0,
		"cover": 0,
		"shot": true,
	})
	_expect(said.size() == 1 and said[0].contains("shoots at"), "the log says the shot")

	# A shut door on the line: the F key says what keeps the shot back, and the walk
	# says the same thing about that door.
	# A scratch party with the longbow, so the shooter's range comes from the item
	# data and no test sets the mark by hand.
	var bow_path := "user://battle_check_bow_party.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bow_path))
	var bow_builder := PartyBuilder.new()
	bow_builder.add(
		PartyBuilder.ancestries()[0],
		null,
		PartyBuilder.classes()[0],
		"Bow",
		load("res://content/items/longbow.tres") as ItemData,
	)
	SaveGame.save_party(bow_builder.members, bow_path)
	var shut_view := CombatScene.instantiate()
	var shut_said: Array[String] = []
	shut_view.message.connect(func(text: String, _kind: int) -> void: shut_said.append(text))
	shut_view.party_path = bow_path
	root.add_child(shut_view)
	await process_frame
	var cellar := load("res://content/encounters/cellar.tres") as EncounterData
	shut_view.start_encounter(cellar, Dice.new(3))
	var shut: Battle = shut_view.battle
	var shooter: Combatant = null
	var prey3: Combatant = null
	for fighter in shut.cells:
		if fighter.team == Combatant.TEAM_PARTY and shooter == null:
			shooter = fighter
		elif fighter.team != Combatant.TEAM_PARTY and prey3 == null:
			prey3 = fighter
	_expect(shooter.ranged, "the longbow makes the shooter ranged")
	shut.cells.clear()
	shut.cells[shooter] = Vector2i(5, 1)
	shut.cells[prey3] = Vector2i(5, 3)
	var free_cells: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 3), Vector2i(7, 4)]
	var spare := 0
	for fighter in shut.encounter.order:
		if fighter == shooter or fighter == prey3:
			continue
		if spare < free_cells.size():
			shut.cells[fighter] = free_cells[spare]
			spare += 1
	shut.encounter.turn = shut.encounter.order.find(shooter)
	shut.encounter.actions = 3
	shut_view._refresh()
	_key(shut_view, KEY_F)
	_expect(
		shut_said.any(func(text: String) -> bool: return text.contains("A shut door stops the shot at")),
		"the log says a shut door stops the shot",
	)
	_expect(not shut.can_stride(shooter, Vector2i(5, 2)), "the same door stops the stride")
	# The board keeps that line, so the rule shows without the log.
	_expect(
		shut_view._shot_mark.get("from", Vector2i(-1, -1)) == Vector2i(5, 1)
			and 			shut_view._shot_mark.get("to", Vector2i(-1, -1)) == Vector2i(5, 3)
			and shut_view._shot_mark.get("block", Vector2i(-1, -1)) == Vector2i(5, 2),
		"the board draws the line to the shut door",
	)

	# Out of range comes first: seven cells away is out of reach, and the log does not
	# blame the stone that stands in the same line.
	shut.load_shape(["##########", "#...##...#", "#........#", "##########"])
	shut.cells.clear()
	shut.cells[shooter] = Vector2i(1, 1)
	shut.cells[prey3] = Vector2i(8, 1)
	var far_cells: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2), Vector2i(7, 2)]
	spare = 0
	for fighter in shut.encounter.order:
		if fighter == shooter or fighter == prey3:
			continue
		if spare < far_cells.size():
			shut.cells[fighter] = far_cells[spare]
			spare += 1
	shut.encounter.turn = shut.encounter.order.find(shooter)
	shut.encounter.actions = 3
	shut_said.clear()
	shut_view._refresh()
	_key(shut_view, KEY_F)
	_expect(
		shut_said.any(func(text: String) -> bool: return text.contains("stands 7 cells away")),
		"the log names the distance when the foe is out of range",
	)
	_expect(
		not shut_said.any(func(text: String) -> bool: return text.contains("Stone stops")),
		"the log does not blame the stone for a range miss",
	)
	_expect(shut_view._shot_mark.is_empty(), "the board draws no line for a range miss")

	# The roster names the conditions, and T stands a prone hero up.
	view.battle.encounter.actions = 3
	var stander: Combatant = view.battle.encounter.current()
	stander.knock_prone()
	view._refresh()
	_expect(view.get_node("%Roster").text.contains("prone"), "the roster says a hero is prone")
	said.clear()
	_key(view, KEY_T)
	_expect(not stander.prone, "the T key stands a prone hero up")
	_int(view.battle.encounter.actions_left(), 2, "standing costs the screen one action")
	_expect(
		said.any(func(line: String) -> bool: return line.contains("stands up")),
		"the log says the hero stands up",
	)

	# One side down ends the fight, and the log says so one time only.
	said.clear()
	var party: Array[Combatant] = []
	var xp_before: Array[int] = []
	for fighter in view.battle.cells:
		if fighter.team == Combatant.TEAM_PARTY:
			party.append(fighter)
			xp_before.append(fighter.character.xp)
		else:
			fighter.take_damage(99)
	view._after_action()
	view._after_action()
	var wins := said.filter(func(line: String) -> bool: return line.begins_with("Victory"))
	_int(wins.size(), 1, "the log says victory one time")

	# The win pays XP, and each hero keeps it.
	var xp_lines := said.filter(func(line: String) -> bool: return line.contains("experience points"))
	_int(xp_lines.size(), 1, "the log says the party gained XP one time")
	_expect(
		xp_lines[0] == "The party gains 90 experience points.",
		"three goblins of 30 XP add up to 90",
	)
	var paid := true
	for i in party.size():
		if party[i].character.xp != xp_before[i] + 90:
			paid = false
	_expect(paid, "every hero gains the same award")
	_expect(FileAccess.file_exists(scratch), "the party file keeps the XP")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bow_path))
	_expect(view.get_node("%Title").text == "The heroes win.", "the title says the heroes win")
	_expect(view.get_node("%Hint").text == "The fight is over.", "the hint says the fight is over")

	print("")
	if _failures == 0:
		print("BATTLE CHECK PASSED")
		quit(0)
	else:
		print("BATTLE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _key(view: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._input(event)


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
