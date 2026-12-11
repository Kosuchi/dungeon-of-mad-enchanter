extends SceneTree
## Headless test: monster saving throws, spells and spell-like abilities (PLAN.md, M4).
##
## Run from the project folder:
##   godot --headless --script res://tools/monster_check.gd
##
## Every creature file must give its three saves, and its spells must load with a
## spell DC. The check then builds a fight: a wraith casts Fear, the simulacrum
## casts Magic Missile, a hero's Daze rolls against a goblin's own Reflex, and the
## monster turn casts a spell by itself. A monster spell works once a fight and
## needs no slot.
## Exit code 0 = pass, 1 = at least one wrong result.

const CREATURE_DIR := "res://content/creatures"
const WRAITH := "res://content/creatures/wraith.tres"
const SIMULACRUM := "res://content/creatures/alchemist_simulacrum.tres"
const GOBLIN := "res://content/creatures/goblin_warrior.tres"

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_check_files()
	_check_wraith()
	_check_simulacrum()
	_check_hero_save()
	_check_ai()
	print("")
	if _failures == 0:
		print("MONSTER CHECK PASSED")
		quit(0)
	else:
		print("MONSTER CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## Every creature carries its saves, and every spell it knows loads.
func _check_files() -> void:
	for file in DirAccess.get_files_at(CREATURE_DIR):
		var name := file.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var data := load(CREATURE_DIR.path_join(name)) as CreatureData
		if data == null:
			_expect(false, "%s loads" % name)
			continue
		var fighter := Combatant.from_creature(data)
		_int(fighter.fortitude, data.fortitude, "%s: the Fortitude save comes from the file" % name)
		_int(fighter.reflex, data.reflex, "%s: the Reflex save comes from the file" % name)
		_int(fighter.will, data.will, "%s: the Will save comes from the file" % name)
		_int(fighter.spells.size(), data.spells.size(), "%s: the spells load" % name)
		_expect(
			data.spells.is_empty() or fighter.spell_attack == data.spell_dc - 10,
			"%s: the spell attack comes from the spell DC" % name,
		)


## The wraith casts Fear: the hero's Will saves against the wraith's DC, and the
## spell works only once.
func _check_wraith() -> void:
	var battle := Battle.new()
	var dice := Dice.new(31)
	var wizard := _wizard()
	var hero := Combatant.hero(wizard)
	var wraith := Combatant.from_creature(load(WRAITH) as CreatureData)
	battle.spawn([hero] as Array[Combatant], [wraith] as Array[Combatant], dice)
	battle.start(dice)
	_beside(battle, wraith, hero)
	_turn(battle, wraith)
	var fear := Spells.by_name("Fear")
	_expect(battle.has_spell(wraith, fear), "the wraith knows Fear")
	_expect(wraith.character == null, "the wraith is a monster, not a hero")
	var result := battle.cast(wraith, fear, hero, dice)
	_expect(not result.is_empty(), "the wraith casts Fear")
	if not result.is_empty():
		_int(int(result["total"]), int(result["die"]) + hero.will, "the hero's Will makes the save")
		_int(int(result["dc"]), wraith.spell_dc, "the save is against the wraith's spell DC")
		var check := Check.resolve(int(result["die"]), hero.will, wraith.spell_dc)
		_int(int(result["degree"]), int(check["degree"]), "the save resolves like a d20 check")
		var wants := {
			Check.Degree.CRIT_SUCCESS: 0, Check.Degree.SUCCESS: 1,
			Check.Degree.FAIL: 2, Check.Degree.CRIT_FAIL: 3,
		}
		_int(hero.frightened, int(wants[int(result["degree"])]), "the frightened value follows the save")
		_expect(wraith.spell_used.has(fear.resource_path), "the spell is marked used")
		_turn(battle, wraith)
		_expect(not battle.can_cast_spell(wraith, fear, hero), "a monster spell works once a fight")


## The simulacrum casts Magic Missile: it always hits, and needs no slot.
func _check_simulacrum() -> void:
	var battle := Battle.new()
	var dice := Dice.new(37)
	var hero := Combatant.hero(_wizard())
	var simulacrum := Combatant.from_creature(load(SIMULACRUM) as CreatureData)
	battle.spawn([hero] as Array[Combatant], [simulacrum] as Array[Combatant], dice)
	battle.start(dice)
	_beside(battle, simulacrum, hero)
	_turn(battle, simulacrum)
	var missile := Spells.by_name("Magic Missile")
	var before := hero.hit_points
	var result := battle.cast(simulacrum, missile, hero, dice)
	_expect(not result.is_empty(), "the simulacrum casts Magic Missile")
	if not result.is_empty():
		_expect(not result.has("die"), "Magic Missile needs no roll")
		_expect(int(result["damage"]) > 0, "Magic Missile deals damage")
		_int(hero.hit_points, maxi(before - int(result["damage"]), 0), "the damage comes off the hero")


## A hero's Daze rolls against the goblin's own Reflex save.
func _check_hero_save() -> void:
	var battle := Battle.new()
	var dice := Dice.new(41)
	var wizard := _wizard()
	var hero := Combatant.hero(wizard)
	var data := load(GOBLIN) as CreatureData
	var goblin := Combatant.from_creature(data)
	battle.spawn([hero] as Array[Combatant], [goblin] as Array[Combatant], dice)
	battle.start(dice)
	_beside(battle, goblin, hero)
	_turn(battle, hero)
	var daze := Spells.by_name("Daze")
	_expect(battle.has_spell(hero, daze), "the wizard knows Daze")
	var result := battle.cast(hero, daze, goblin, dice)
	_expect(not result.is_empty(), "the wizard casts Daze")
	if not result.is_empty():
		_int(int(result["total"]), int(result["die"]) + data.will, "the goblin's own Will makes the save")
		_int(int(result["dc"]), hero.spell_dc, "the goblin saves against the wizard's DC")


## The monster turn casts a spell on its own.
func _check_ai() -> void:
	var battle := Battle.new()
	var dice := Dice.new(43)
	var hero := Combatant.hero(_wizard())
	var wraith := Combatant.from_creature(load(WRAITH) as CreatureData)
	battle.spawn([hero] as Array[Combatant], [wraith] as Array[Combatant], dice)
	battle.start(dice)
	_beside(battle, wraith, hero)
	_turn(battle, wraith)
	var result := battle.enemy_turn(dice)
	var casts: Array = result.get("casts", [])
	_expect(not casts.is_empty(), "the wraith's turn casts a spell by itself")
	if not casts.is_empty():
		var cast: Dictionary = casts[0]
		_expect(cast["caster"] == wraith, "the spell comes from the wraith")
		_expect(hero.frightened > 0 or hero.hit_points < hero.max_hit_points, "the spell touches the hero")


func _wizard() -> Character:
	var builder := PartyBuilder.new()
	var job: ClassData = PartyBuilder.classes()[0]
	for entry in PartyBuilder.classes():
		if entry.display_name == "Wizard":
			job = entry
	var hero := builder.add(PartyBuilder.ancestries()[0], null, job, "Mira", null, null, null)
	hero.intelligence = 16
	hero.xp = 2000
	hero.prepare()
	return hero


func _beside(battle: Battle, fighter: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	for step in Battle.STEPS:
		var cell: Vector2i = here + step
		if battle.is_open(cell) and battle.standing_at(cell) == null:
			battle.cells[fighter] = cell
			return


func _turn(battle: Battle, fighter: Combatant) -> void:
	var at: int = battle.encounter.order.find(fighter)
	if at < 0:
		return
	battle.encounter.turn = at
	battle.encounter.actions = Encounter.ACTIONS_PER_TURN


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
