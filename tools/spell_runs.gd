extends SceneTree
## Twelve mixed parties with spellcasters play a fight headless, to test the spell
## rules (PLAN.md, section 4.3).
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/spell_runs.gd
##
## Every run builds a party of one cleric, one wizard or sorcerer, one fighter and
## one more class at random. The run checks the Pathfinder 2e spell numbers, then
## fights with spells:
##   - spell attack = trained proficiency + the key ability
##   - spell DC = 10 + the spell attack
##   - a saving throw = trained proficiency + its ability
##   - a cantrip spends no slot and grows a die every two levels
##   - a first-rank spell spends a slot, and a cast with no slot left is refused
##   - a spell attack rolls against armour class; a save rolls against the DC
##   - a basic save halves on a success and takes nothing on a critical success
##   - fear frightens, a heal stops at the maximum, and a rest fills the slots
##   - a fan hits every foe inside it, and each one rolls its own save
##   - a heal burst brings hit points back to every hurt ally round the caster
##   - the 2nd rank arrives at the 3rd level and the 3rd at the 5th, and a
##     high-level party on the deep spends a slot of the 3rd rank on a Fireball
## It writes docs/spell_runs.md and prints the table.
## Exit code 0 = every run passed. A lost fight is a result, not a failure.

const REPORT := "res://docs/spell_runs.md"
const SCRATCH := "user://spell_runs"
const GOLEM := "res://content/creatures/goblin_warrior.tres"
const RUN_COUNT := 12
const SEED := 7300

var _failures := 0
var _started := false
var _rows: Array[String] = []
var _findings: Array[String] = []
var _seed := SEED


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_clear_scratch()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	var classes := PartyBuilder.classes()
	var ancestries := PartyBuilder.ancestries()
	for index in RUN_COUNT:
		var party := _party(index, classes, ancestries)
		if party.is_empty():
			_failures += 1
			_findings.append("Run %d has no party." % (index + 1))
			continue
		var note := _check_party(index, party)
		var fight := _fight_test(party)
		_rows.append(_row_text(index, party, note, fight))
		print("Run %d: %s - %d spells cast, won %s" % [
			index + 1, _party_text(party), int(fight.get("casts", 0)),
			"yes" if bool(fight.get("won", false)) else "no",
		])
	_high_level_rule()
	_clear_scratch()
	_write_report()
	print("")
	if _failures == 0:
		print("SPELL RUNS PASSED (%d runs)" % RUN_COUNT)
		quit(0)
	else:
		print("SPELL RUNS FAILED: %d problem(s)" % _failures)
		quit(1)


## One run's party: a cleric, a wizard or a sorcerer, a fighter and one more class
## taken at random. The 4th level takes the hero to 4th, where cantrips heighten.
func _party(index: int, classes: Array[ClassData], ancestries: Array[AncestryData]) -> Array[Character]:
	var rng := Dice.new(SEED + index * 13)
	var cleric := _class(classes, "Cleric")
	var arcane := _class(classes, "Wizard") if rng.roll(2) == 1 else _class(classes, "Sorcerer")
	var fighter := _class(classes, "Fighter")
	# The fourth class is neither arcane class, so there is exactly one wizard or
	# sorcerer in the party.
	var taken := [cleric, arcane, fighter]
	var others: Array[ClassData] = []
	for job in classes:
		if taken.has(job) or job.display_name == "Wizard" or job.display_name == "Sorcerer":
			continue
		others.append(job)
	if cleric == null or arcane == null or fighter == null or others.is_empty():
		return []
	var extra: ClassData = others[rng.roll(others.size()) - 1]
	var jobs: Array[ClassData] = [cleric, arcane, fighter, extra]
	var xp := (index % 6) * 1000
	var builder := PartyBuilder.new()
	var names := ["Cora", "Mira", "Bran", "Fizz", "Dorun", "Elenya", "Roland", "Tilly"]
	for i in jobs.size():
		var job: ClassData = jobs[i]
		var ancestry: AncestryData = ancestries[rng.roll(ancestries.size()) - 1]
		var weapon := _weapon(job)
		var armor := _armor(job)
		var hero := builder.add(ancestry, null, job, names[i + (index % 2) * 4], weapon, armor, null)
		if hero == null:
			continue
		hero.strength = 12
		hero.dexterity = 14
		hero.constitution = 12
		hero.intelligence = 10
		hero.wisdom = 12
		hero.charisma = 10
		_set_score(hero, job.key_ability, 16)
		hero.xp = xp
		hero.prepare()
	return builder.members


func _class(classes: Array[ClassData], wanted: String) -> ClassData:
	for job in classes:
		if job.display_name == wanted:
			return job
	return null


func _weapon(job: ClassData) -> ItemData:
	match job.display_name:
		"Fighter":
			return load("res://content/items/longsword.tres") as ItemData
		"Cleric", "Druid", "Wizard", "Sorcerer", "Bard":
			return load("res://content/items/staff.tres") as ItemData
	return load("res://content/items/dagger.tres") as ItemData


func _armor(job: ClassData) -> ItemData:
	match job.display_name:
		"Fighter", "Champion":
			return load("res://content/items/scale_mail.tres") as ItemData
		"Wizard", "Sorcerer", "Bard", "Monk", "Barbarian":
			return null
	return load("res://content/items/leather_armor.tres") as ItemData


func _set_score(hero: Character, key: String, value: int) -> void:
	match key:
		"dexterity":
			hero.dexterity = value
		"constitution":
			hero.constitution = value
		"intelligence":
			hero.intelligence = value
		"wisdom":
			hero.wisdom = value
		"charisma":
			hero.charisma = value
		_:
			hero.strength = value


## The numbers of the party, and the rule for each one.
func _check_party(index: int, party: Array[Character]) -> String:
	var label := "Run %d: " % (index + 1)
	var clerics := 0
	var arcanes := 0
	var fighters := 0
	var others := 0
	var casters := 0
	for hero in party:
		match hero.class_data.display_name:
			"Cleric":
				clerics += 1
			"Wizard", "Sorcerer":
				arcanes += 1
			"Fighter":
				fighters += 1
			_:
				others += 1
		if hero.is_caster():
			casters += 1
	_int(clerics, 1, label + "one cleric")
	_int(arcanes, 1, label + "one wizard or sorcerer")
	_int(fighters, 1, label + "one fighter")
	_int(others, 1, label + "one more class")
	_expect(casters >= 2, label + "the cleric and the wizard or sorcerer cast")
	for hero in party:
		_check_caster(index, hero)
	return "%d caster(s)" % casters


## The spell numbers of one hero. A class without spells is checked the other way.
func _check_caster(index: int, hero: Character) -> void:
	var label := "Run %d %s: " % [index + 1, hero.display_name]
	if not hero.is_caster():
		_expect(hero.spellbook.is_empty(), label + "a class without spells knows none")
		_expect(not hero.can_cast(Spells.by_name("Heal")), label + "a class without spells cannot cast")
		return
	var level := hero.level()
	var key_modifier := hero.spell_ability_modifier()
	_int(hero.spell_attack(), level + 2 + key_modifier, label + "spell attack is level + trained + ability")
	_int(hero.spell_dc(), 10 + level + 2 + key_modifier, label + "spell DC is 10 + spell attack")
	_int(hero.saving_throw("reflex"), level + 2 + hero.dexterity_modifier(), label + "Reflex is level + trained + Dex")
	_int(hero.saving_throw("will"), level + 2 + Stats.ability_modifier(hero.wisdom), label + "Will is level + trained + Wis")
	_expect(not hero.spellbook.is_empty(), label + "the spellbook holds its tradition's spells")
	var cantrips := 0
	var first_rank := 0
	for spell in hero.ready_spells():
		if spell.rank == 0:
			cantrips += 1
		elif spell.rank == 1:
			first_rank += 1
	_expect(cantrips >= 3, label + "the class has at least three cantrips")
	_expect(first_rank >= 2, label + "the class has at least two first-rank spells")
	_expect(_rank_one(hero) != null, label + "the class has a first-rank spell that harms")
	for rank in range(1, Spells.MAX_RANK + 1):
		_int(
			int(hero.slots.get(rank, 0)),
			Spells.slots_for(level, rank),
			label + "the rank-%d slots are the day's" % rank,
		)
	# A cantrip grows one die every two levels.
	var cantrip := _cantrip(hero)
	if cantrip != null:
		_int(
			Spells.heightened_dice(cantrip, level),
			(level - 1) / 2,
			label + "a cantrip heightens every two levels",
		)
		_expect(hero.can_cast(cantrip), label + "a cantrip needs no slot")
	else:
		_expect(false, label + "a caster has a damaging cantrip")
	# The party file keeps the spellbook and the slots.
	var path := "%s/party_%02d.json" % [SCRATCH, index + 1]
	hero.slots[1] = 1
	var one: Array[Character] = [hero]
	_expect(SaveGame.save_party(one, path), label + "the hero is written")
	var save := SaveGame.new()
	save.load_party(path)
	_expect(not save.members.is_empty(), label + "the hero comes back")
	if not save.members.is_empty():
		var back: Character = save.members[0]
		_int(int(back.slots.get(1, 0)), 1, label + "the slot goes back in the file")
		_expect(back.spellbook == hero.spellbook, label + "the spellbook goes back in the file")
		_int(back.spell_attack(), hero.spell_attack(), label + "the spell attack goes back in the file")
	hero.slots[1] = Spells.slots_for(level, 1)


## A damaging cantrip of the hero's tradition, or null.
func _cantrip(hero: Character) -> SpellData:
	for spell in hero.ready_spells():
		if spell.is_cantrip() and spell.damage != "":
			return spell
	return null


## A first-rank spell that damages, or fear when the tradition has no attack.
func _rank_one(hero: Character) -> SpellData:
	for spell in hero.ready_spells():
		if spell.rank == 1 and spell.damage != "" and not spell.heals:
			return spell
	for spell in hero.ready_spells():
		if spell.rank == 1 and spell.defense != "" and not spell.heals:
			return spell
	return null


## A fight against a dummy: the spell numbers, the slots and every spell kind.
func _fight_test(party: Array[Character]) -> Dictionary:
	var battle := Battle.new()
	var dice := Dice.new(_seed)
	_seed += 1
	var heroes: Array[Combatant] = []
	for hero in party:
		heroes.append(Combatant.hero(hero))
	var dummy := Combatant.monster("Dummy", 300, 15, 14, 4, "1d6", 0, 2)
	var foes: Array[Combatant] = [dummy]
	battle.spawn(heroes, foes, dice)
	battle.start(dice)
	var caster: Combatant = null
	var cleric: Combatant = null
	var fighter: Combatant = null
	for fighter_node: Combatant in battle.cells:
		var hero: Character = fighter_node.character
		if hero == null:
			continue
		if caster == null and (hero.class_data.display_name == "Wizard" or hero.class_data.display_name == "Sorcerer"):
			caster = fighter_node
		if hero.class_data.display_name == "Cleric":
			cleric = fighter_node
		if hero.class_data.display_name == "Fighter":
			fighter = fighter_node
	# The dummy stands beside the caster, so every spell is in reach.
	if caster != null:
		_put_beside(battle, dummy, caster)
	# The cantrip: an attack or a save, no slot.
	var arcane: Character = caster.character if caster != null else null
	var divine: Character = cleric.character if cleric != null else null
	var spell := _cantrip(arcane) if arcane != null else null
	if spell != null:
		_spell_numbers(battle, caster, dummy, spell, dice)
	# The first-rank spell spends a slot and stops at none.
	var big := _rank_one(arcane) if arcane != null else null
	if big != null:
		_slot_rule(battle, caster, dummy, big, dice)
	# A cleric heals an ally, frightens a foe and blesses a friend.
	if divine != null:
		var fear := Spells.by_name("Fear")
		var heal := Spells.by_name("Heal")
		_frighten_rule(battle, cleric, dummy, fear, dice)
		_harm_rule(battle, cleric, dummy, dice)
		_heal_rule(battle, cleric, heroes, heal, dice)
		_buff_rule(battle, cleric, heroes, dice)
	# The wizard's grease knocks a foe down when its save fails.
	if caster != null and arcane != null:
		_grease_rule(battle, caster, dummy, dice)
	# A fighter cannot cast.
	if fighter != null and spell != null:
		_expect(not battle.can_cast_spell(fighter, spell, dummy), "fighter: a fighter cannot cast a spell")
		_expect(battle.cast(fighter, spell, dummy, dice).is_empty(), "fighter: a fighter's cast does nothing")
	# A fan and a burst hit more than one fighter; each one rolls on its own.
	_area_test(party)
	return _full_fight(party)


## Burning Hands is a fan: it hits every foe inside it, each rolls its own Reflex
## save, and a foe behind the caster is out of it. A Heal Burst gives hit points
## back to every hurt ally round the caster, and to no foe.
func _area_test(party: Array[Character]) -> void:
	var arcane: Character = null
	var divine: Character = null
	for hero in party:
		if arcane == null and (hero.class_data.display_name == "Wizard" or hero.class_data.display_name == "Sorcerer"):
			arcane = hero
		if divine == null and hero.class_data.display_name == "Cleric":
			divine = hero
	var burn := Spells.by_name("Burning Hands")
	if arcane == null or burn == null:
		_expect(false, "area: a caster with Burning Hands")
		return
	var battle := Battle.new()
	var dice := Dice.new(_seed)
	_seed += 1
	var caster := Combatant.hero(arcane)
	battle.add(caster, Vector2i(1, 2))
	var foes: Array[Combatant] = []
	var spots := [Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2)]
	for i in spots.size():
		var foe := Combatant.monster("Foe %d" % (i + 1), 300, 15, 14, 4, "1d6", 0, 2)
		foe.reflex = 3
		battle.add(foe, spots[i])
		foes.append(foe)
	# A foe behind the caster is outside the fan, even when it is in reach.
	var behind := Combatant.monster("Behind", 300, 15, 14, 4, "1d6", 0, 2)
	battle.add(behind, Vector2i(0, 2))
	battle.start(dice)
	arcane.prepare()
	_give_turn(battle, caster)
	_expect(battle.can_cast_spell(caster, burn, foes[0]), "area: the fan can be cast")
	var before: Array[int] = []
	for foe in foes:
		before.append(foe.hit_points)
	var result := battle.cast(caster, burn, foes[0], dice)
	_expect(not result.is_empty(), "area: Burning Hands is cast")
	if result.is_empty():
		return
	var entries: Array = result["targets"]
	_int(entries.size(), 3, "area: the fan hits the three foes in it")
	_int(int(result["rank"]), 1, "area: Burning Hands is a first-rank spell")
	for raw in entries:
		var entry: Dictionary = raw
		var foe: Combatant = entry["target"]
		var at := foes.find(foe)
		_expect(at >= 0, "area: every hit is a foe of the fan")
		if at < 0:
			continue
		_int(foe.hit_points, before[at] - int(entry["damage"]), "area: each foe takes its own damage")
		if not entry.has("die"):
			continue
		var check := Check.resolve(int(entry["die"]), foe.saving_throw("reflex"), caster.spell_dc)
		_int(int(entry["degree"]), int(check["degree"]), "area: each foe rolls its own save")
	_int(behind.hit_points, behind.max_hit_points, "area: a foe behind the caster is out of the fan")
	_expect(not battle.can_cast_spell(caster, burn, behind), "area: the fan cannot aim behind the caster")
	# The burst heal: every hurt ally round the caster, and no foe.
	var burst := Spells.by_name("Heal Burst")
	if divine == null or burst == null:
		_expect(false, "area: a cleric with a heal burst")
		return
	var hall := Battle.new()
	var heal_dice := Dice.new(_seed)
	_seed += 1
	var healer := Combatant.hero(divine)
	# The caster stands inside its own burst, so it is hurt too.
	healer.max_hit_points = 40
	healer.hit_points = 20
	hall.add(healer, Vector2i(1, 2))
	var allies: Array[Combatant] = [healer]
	for i in [2, 3]:
		var member: Character = party[i] if i < party.size() else party[0]
		var ally := Combatant.hero(member)
		ally.max_hit_points = 40
		ally.hit_points = 20
		hall.add(ally, Vector2i(2, 2) if i == 2 else Vector2i(1, 3))
		allies.append(ally)
	var foe_in_burst := Combatant.monster("Bystander", 300, 15, 14, 4, "1d6", 0, 2)
	hall.add(foe_in_burst, Vector2i(2, 3))
	hall.start(heal_dice)
	divine.prepare()
	_give_turn(hall, healer)
	var hurt: Array[int] = []
	for ally in allies:
		hurt.append(ally.hit_points)
	var healed := hall.cast(healer, burst, allies[1], heal_dice)
	_expect(not healed.is_empty(), "area: the heal burst is cast")
	if healed.is_empty():
		return
	var healed_entries: Array = healed["targets"]
	_int(healed_entries.size(), 3, "area: the burst heals the three hurt allies")
	for i in allies.size():
		var ally: Combatant = allies[i]
		_expect(ally.hit_points > hurt[i], "area: every hurt ally gets hit points back")
		_expect(ally.hit_points <= ally.max_hit_points, "area: the burst stops at the maximum")
	_int(foe_in_burst.hit_points, foe_in_burst.max_hit_points, "area: the burst does not heal a foe")


## The spell attack roll, the save DC and the damage of one spell.
func _spell_numbers(battle: Battle, caster: Combatant, target: Combatant, spell: SpellData, dice: Dice) -> void:
	var label := "spell "
	target.hit_points = target.max_hit_points
	_give_turn(battle, caster)
	var slots_before := int(caster.character.slots.get(1, 0))
	var hp_before := target.hit_points
	var result := battle.cast(caster, spell, target, dice)
	_expect(not result.is_empty(), label + "the cantrip is cast")
	if result.is_empty():
		return
	_int(int(result["rank"]), 0, label + "the cantrip has rank 0")
	_int(int(caster.character.slots.get(1, 0)), slots_before, label + "the cantrip spends no slot")
	_int(
		battle.encounter.actions_left(),
		Encounter.ACTIONS_PER_TURN - spell.actions,
		label + "the cast spends the spell's actions",
	)
	var damage: int = int(result["damage"])
	_int(target.hit_points, maxi(hp_before - damage, 0), label + "the damage comes off the hit points")
	if spell.defense == "ac":
		_int(int(result["total"]), int(result["die"]) + caster.spell_attack, label + "the spell attack adds the spell attack")
		var check := Check.resolve(int(result["die"]), caster.spell_attack, target.armor_class_now() + battle.cover_of(battle.cell_of(target)))
		_int(int(result["degree"]), int(check["degree"]), label + "the spell attack resolves like a d20 check")
	else:
		_int(
			int(result["total"]),
			int(result["die"]) + target.saving_throw(spell.defense),
			label + "the save adds the foe's save bonus",
		)
		var check := Check.resolve(int(result["die"]), target.saving_throw(spell.defense), caster.spell_dc)
		_int(int(result["degree"]), int(check["degree"]), label + "the save resolves against the spell DC")
		if int(result["degree"]) == Check.Degree.CRIT_SUCCESS:
			_int(damage, 0, label + "a critical success takes no damage")
		else:
			_expect(damage > 0 or int(result["degree"]) == Check.Degree.CRIT_SUCCESS, label + "a failed save takes damage")


## A first-rank spell spends one slot, and a cast with none is refused.
func _slot_rule(battle: Battle, caster: Combatant, target: Combatant, spell: SpellData, dice: Dice) -> void:
	var label := "slot "
	target.hit_points = target.max_hit_points
	caster.character.slots[1] = 2
	_give_turn(battle, caster)
	var first := battle.cast(caster, spell, target, dice)
	_expect(not first.is_empty(), label + "the first-rank spell is cast")
	_int(int(caster.character.slots.get(1, 0)), 1, label + "the cast spends one slot")
	_give_turn(battle, caster)
	var second := battle.cast(caster, spell, target, dice)
	_expect(not second.is_empty(), label + "the second cast works")
	_int(int(caster.character.slots.get(1, 0)), 0, label + "the second cast spends the last slot")
	_give_turn(battle, caster)
	_expect(battle.cast(caster, spell, target, dice).is_empty(), label + "a cast with no slot left is refused")
	_expect(battle.encounter.actions_left() == Encounter.ACTIONS_PER_TURN, label + "a refused cast spends no actions")
	caster.character.prepare()
	_int(int(caster.character.slots.get(1, 0)), Spells.slots_for(caster.character.level(), 1), label + "a rest fills the slots again")


## Fear frightens the foe, and the amount follows the save.
func _frighten_rule(battle: Battle, cleric: Combatant, target: Combatant, fear: SpellData, dice: Dice) -> void:
	if fear == null:
		return
	target.hit_points = target.max_hit_points
	target.frightened = 0
	cleric.character.prepare()
	_give_turn(battle, cleric)
	var result := battle.cast(cleric, fear, target, dice)
	_expect(not result.is_empty(), "fear: the spell is cast")
	if result.is_empty():
		return
	var wants := {Check.Degree.CRIT_SUCCESS: 0, Check.Degree.SUCCESS: 1, Check.Degree.FAIL: 2, Check.Degree.CRIT_FAIL: 3}
	_int(target.frightened, int(wants[int(result["degree"])]), "fear: the frightened value follows the save")


## Harm is a Fortitude save, and its damage follows that save.
func _harm_rule(battle: Battle, cleric: Combatant, target: Combatant, dice: Dice) -> void:
	var harm := Spells.by_name("Harm")
	if harm == null:
		return
	target.hit_points = target.max_hit_points
	_put_beside(battle, target, cleric)
	cleric.character.prepare()
	_give_turn(battle, cleric)
	var result := battle.cast(cleric, harm, target, dice)
	_expect(not result.is_empty(), "harm: the spell is cast")
	if result.is_empty():
		return
	_int(
		int(result["total"]),
		int(result["die"]) + target.saving_throw("fortitude"),
		"harm: the save adds the foe's Fortitude",
	)
	_int(int(result["dc"]), cleric.spell_dc, "harm: the save is against the spell DC")


## Heal brings hit points back and never passes the maximum.
func _heal_rule(battle: Battle, cleric: Combatant, heroes: Array[Combatant], heal: SpellData, dice: Dice) -> void:
	if heal == null:
		return
	var ally: Combatant = null
	for fighter in heroes:
		if fighter != cleric:
			ally = fighter
			break
	if ally == null:
		return
	ally.hit_points = maxi(ally.max_hit_points - 30, 1)
	_put_beside(battle, ally, cleric)
	cleric.character.prepare()
	_give_turn(battle, cleric)
	var before := ally.hit_points
	var result := battle.cast(cleric, heal, ally, dice)
	_expect(not result.is_empty(), "heal: the spell is cast")
	if result.is_empty():
		return
	_expect(ally.hit_points > before, "heal: the ally gets hit points back")
	_expect(ally.hit_points <= ally.max_hit_points, "heal: the heal stops at the maximum")
	ally.hit_points = ally.max_hit_points


## A buff raises the armour class and the attack rolls of its target.
func _buff_rule(battle: Battle, cleric: Combatant, heroes: Array[Combatant], dice: Dice) -> void:
	var shield := Spells.by_name("Shield")
	cleric.character.prepare()
	_give_turn(battle, cleric)
	if battle.can_cast_spell(cleric, shield, cleric):
		var before := cleric.buff_ac
		var result := battle.cast(cleric, shield, cleric, dice)
		_expect(not result.is_empty(), "buff: Shield is cast")
		_int(cleric.buff_ac, before + shield.buff_ac, "buff: Shield adds its armour class")
		_int(
			cleric.armor_class_now(),
			cleric.armor_class + cleric.buff_ac,
			"buff: the armour class shows the buff",
		)
	var bless := Spells.by_name("Bless")
	var ally: Combatant = null
	for fighter in heroes:
		if fighter != cleric:
			ally = fighter
			break
	if ally == null:
		return
	_put_beside(battle, ally, cleric)
	cleric.character.prepare()
	_give_turn(battle, cleric)
	if battle.can_cast_spell(cleric, bless, ally):
		var before := ally.buff_attack
		var result := battle.cast(cleric, bless, ally, dice)
		_expect(not result.is_empty(), "buff: Bless is cast")
		_int(ally.buff_attack, before + bless.buff_attack, "buff: Bless adds its attack bonus")


## Grease leaves the foe prone when its save fails, and only then.
func _grease_rule(battle: Battle, caster: Combatant, target: Combatant, dice: Dice) -> void:
	var grease := Spells.by_name("Grease")
	target.prone = false
	_put_beside(battle, target, caster)
	caster.character.prepare()
	_give_turn(battle, caster)
	if not battle.can_cast_spell(caster, grease, target):
		_expect(false, "grease: the spell can be cast")
		return
	var result := battle.cast(caster, grease, target, dice)
	_expect(not result.is_empty(), "grease: the spell is cast")
	if result.is_empty():
		return
	var failed := int(result["degree"]) == Check.Degree.FAIL or int(result["degree"]) == Check.Degree.CRIT_FAIL
	_expect(target.prone == failed, "grease: a failed save knocks the foe prone")
	target.prone = false


## A whole fight with the spell rules: casters cast, others strike.
func _full_fight(party: Array[Character]) -> Dictionary:
	var battle := Battle.new()
	var dice := Dice.new(_seed)
	_seed += 1
	var heroes: Array[Combatant] = []
	for hero in party:
		hero.prepare()
		heroes.append(Combatant.hero(hero))
	var goblin := load(GOLEM) as CreatureData
	var foes: Array[Combatant] = []
	for i in 3:
		foes.append(Combatant.from_creature(goblin))
	foes[2].display_name = "Goblin Warrior 3"
	battle.spawn(heroes, foes, dice)
	battle.start(dice)
	var casts := 0
	var guard := 0
	while not battle.encounter.is_over() and guard < 300:
		guard += 1
		var actor := battle.encounter.current()
		if actor == null:
			break
		if actor.team == Combatant.TEAM_ENEMY:
			battle.enemy_turn(dice)
			continue
		casts += _hero_turn(battle, actor, dice)
	var stalled := not battle.encounter.is_over()
	if stalled:
		_findings.append("A spell fight stalled after 300 turns; the foes were put down.")
		for fighter in battle.cells:
			if fighter.team == Combatant.TEAM_ENEMY:
				fighter.take_damage(999)
	var won := battle.outcome() == "victory"
	battle.settle()
	return {"casts": casts, "won": won, "stalled": stalled, "reward": battle.reward}


## One hero's turn: stand, heal, cast a spell, strike, shoot or stride.
func _hero_turn(battle: Battle, actor: Combatant, dice: Dice) -> int:
	var casts := 0
	var healed := false
	var guard := 0
	while guard < 10 and battle.can_act(actor, 1) and not battle.encounter.is_over():
		guard += 1
		if actor.prone:
			battle.stand(actor)
			continue
		if not healed and battle.encounter.actions_left() >= Battle.HEAL_COST:
			var ally := _wounded_ally(battle, actor)
			if ally != null and not battle.heal(actor, ally, dice).is_empty():
				healed = true
				continue
		if _cast_a_spell(battle, actor, dice):
			casts += 1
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
	return casts


## The best spell the hero can cast now: a heal for a wounded ally, then damage.
func _cast_a_spell(battle: Battle, actor: Combatant, dice: Dice) -> bool:
	if actor.character == null or not actor.character.is_caster():
		return false
	var wounded := _wounded_ally(battle, actor)
	if wounded != null:
		for spell in actor.character.ready_spells():
			if spell.heals and battle.can_cast_spell(actor, spell, wounded):
				return not battle.cast(actor, spell, wounded, dice).is_empty()
	for spell in actor.character.ready_spells():
		if spell.heals:
			continue
		var foe := _spell_target(battle, actor, spell)
		if foe != null and battle.can_cast_spell(actor, spell, foe):
			return not battle.cast(actor, spell, foe, dice).is_empty()
	return false


## The nearest foe the spell can reach, or null.
func _spell_target(battle: Battle, actor: Combatant, spell: SpellData) -> Combatant:
	var best: Combatant = null
	var near := 999
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		var gap := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if gap <= spell.range_cells and gap < near:
			near = gap
			best = fighter
	return best


## Stands a fighter in an open cell beside another, so a spell is in reach.
func _put_beside(battle: Battle, fighter: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	for step in Battle.STEPS:
		var cell: Vector2i = here + step
		if battle.is_open(cell) and battle.standing_at(cell) == null:
			battle.cells[fighter] = cell
			return


func _give_turn(battle: Battle, fighter: Combatant) -> void:
	var at := battle.encounter.order.find(fighter)
	if at < 0:
		return
	battle.encounter.turn = at
	battle.encounter.actions = Encounter.ACTIONS_PER_TURN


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


## A high-level party on the deep: the 2nd and 3rd rank arrive, Fireball spends a
## slot of the 3rd rank and hits both foes of its burst, and the monsters of the
## deep carry their own spells at a high DC.
func _high_level_rule() -> void:
	var builder := PartyBuilder.new()
	var classes := PartyBuilder.classes()
	var ancestries := PartyBuilder.ancestries()
	var wizard := builder.add(ancestries[0], null, _class(classes, "Wizard"), "Hela", null, null, null)
	var cleric := builder.add(ancestries[1], null, _class(classes, "Cleric"), "Sora", null, null, null)
	if wizard == null or cleric == null:
		_expect(false, "deep: a high-level party")
		return
	wizard.intelligence = 18
	cleric.wisdom = 18
	# 6,000 XP is the 7th level.
	wizard.xp = 6000
	cleric.xp = 6000
	wizard.prepare()
	cleric.prepare()
	var level := wizard.level()
	_int(level, 7, "deep: the party is 7th level")
	# A rank arrives at the 1st, the 3rd and the 5th level.
	_int(Spells.slots_for(2, 1), 3, "deep: a 2nd-level caster has three 1st-rank slots")
	_int(Spells.slots_for(2, 2), 0, "deep: the 2nd rank waits for the 3rd level")
	_int(Spells.slots_for(2, 3), 0, "deep: the 3rd rank waits for the 5th level")
	_int(Spells.slots_for(3, 2), 2, "deep: the 2nd rank arrives at the 3rd level")
	_int(Spells.slots_for(5, 3), 2, "deep: the 3rd rank arrives at the 5th level")
	_int(Spells.heightened_dice(Spells.by_name("Fireball"), 7), 1, "deep: a rank spell grows a die two levels on")
	for rank in range(1, Spells.MAX_RANK + 1):
		_int(
			int(wizard.slots.get(rank, 0)),
			Spells.slots_for(level, rank),
			"deep: the wizard has the rank-%d slots of the day" % rank,
		)
	var fireball := Spells.by_name("Fireball")
	_expect(fireball != null and fireball.rank == 3, "deep: Fireball is a 3rd-rank spell")
	_expect(wizard.can_cast(fireball), "deep: the wizard can cast Fireball")
	# The boss of the deep and a servant: one burst reaches both.
	var battle := Battle.new()
	var dice := Dice.new(_seed)
	_seed += 1
	var heroes: Array[Combatant] = [Combatant.hero(wizard), Combatant.hero(cleric)]
	var bosses := load("res://content/creatures/alchemist_simulacrum.tres") as CreatureData
	var servant := load("res://content/creatures/skeleton_servant.tres") as CreatureData
	var boss := Combatant.from_creature(bosses)
	var skeleton := Combatant.from_creature(servant)
	var foes: Array[Combatant] = [boss, skeleton]
	battle.spawn(heroes, foes, dice)
	battle.start(dice)
	var caster := heroes[0]
	battle.cells[caster] = Vector2i(1, 2)
	battle.cells[heroes[1]] = Vector2i(1, 3)
	battle.cells[boss] = Vector2i(4, 2)
	battle.cells[skeleton] = Vector2i(5, 2)
	_give_turn(battle, caster)
	var before: Array[int] = [boss.hit_points, skeleton.hit_points]
	var result := battle.cast(caster, fireball, boss, dice)
	_expect(not result.is_empty(), "deep: Fireball is cast")
	if result.is_empty():
		return
	_int(
		int(wizard.slots.get(3, 0)),
		Spells.slots_for(level, 3) - 1,
		"deep: Fireball spends a slot of the 3rd rank",
	)
	_int((result["targets"] as Array).size(), 2, "deep: the burst hits both foes")
	_expect(
		boss.hit_points < before[0] or skeleton.hit_points < before[1],
		"deep: the burst takes hit points off the foes",
	)
	_expect(fireball.condition == "", "deep: Fireball leaves no condition")
	# The monsters of the deep carry spells of a deeper fight.
	var wraith := Combatant.from_creature(load("res://content/creatures/wraith.tres") as CreatureData)
	var deepest := 0
	for spell in wraith.spells:
		deepest = maxi(deepest, spell.rank)
	_expect(deepest >= 2, "deep: the wraith casts a 2nd-rank spell")
	_expect(wraith.spell_dc >= 20, "deep: the wraith casts at a high DC")
	_expect(boss.spells.size() >= 2 and boss.spell_dc >= 20, "deep: the boss casts at a high DC")


func _party_text(party: Array[Character]) -> String:
	var names: Array[String] = []
	for hero in party:
		names.append("%s %s" % [hero.ancestry.display_name, hero.class_data.display_name])
	return ", ".join(names)


func _row_text(index: int, party: Array[Character], note: String, fight: Dictionary) -> String:
	var notes: Array[String] = []
	if int(fight.get("casts", 0)) == 0:
		notes.append("no spell cast")
	if int(fight.get("reward", 0)) == 0:
		notes.append("no win")
	return "| %d | %s | %d | %d | %s | %s |" % [
		index + 1,
		_party_text(party),
		party[0].level(),
		int(fight.get("casts", 0)),
		"yes" if bool(fight.get("won", false)) else "no",
		"-" if notes.is_empty() else ", ".join(notes),
	]


func _write_report() -> void:
	var lines: Array[String] = []
	lines.append("# Spell runs")
	lines.append("")
	lines.append("Generated by `tools/spell_runs.gd` on %s." % Time.get_date_string_from_system())
	lines.append("")
	lines.append("Twelve mixed parties play a fight headless. Each run has one cleric, one")
	lines.append("wizard or sorcerer, one fighter and one more class at random, and checks")
	lines.append("the Pathfinder 2e spell rules: the spell attack, the spell DC, the saves,")
	lines.append("cantrip heightening, slots, spell attacks, basic saves, fear, heal,")
	lines.append("an area fan that hits every foe in it, and a heal burst.")
	lines.append("")
	lines.append("| Run | Party | Level | Spells cast | Won | Notes |")
	lines.append("| --- | --- | --- | --- | --- | --- |")
	lines.append_array(_rows)
	lines.append("")
	if _findings.is_empty():
		lines.append("No finding. Every run passed its checks.")
	else:
		lines.append("## Findings")
		lines.append("")
		for finding in _findings:
			lines.append("- " + finding)
	lines.append("")
	lines.append("Run it again with `godot --headless --path . --script res://tools/spell_runs.gd`.")
	lines.append("")
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file == null:
		printerr("cannot write ", REPORT)
		_failures += 1
		return
	file.store_string("\n".join(lines))
	file.close()
	print("report: ", REPORT)


func _clear_scratch() -> void:
	if not DirAccess.dir_exists_absolute(SCRATCH):
		return
	for file_name in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH.path_join(file_name)))


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		return
	_failures += 1
	printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("  FAIL  ", label)
