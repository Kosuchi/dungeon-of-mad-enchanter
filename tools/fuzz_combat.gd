extends SceneTree
## Dozens of hard fights for a very high level party, with checks after every action.
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/fuzz_combat.gd
##
## The party is four Level 20 heroes with the best gear the content has: a +3
## potency weapon with a greater striking rune, +3 armour potency, full plate and a
## steel shield for the fighters. Every class of the game leads one party.
##
## The tool tries to break the fight rules:
##   fights  - every encounter file, both hand-made and deep, with many seeds, and
##             random creature packs for the depths 0 to 5.
##   mirror  - a level 20 party against another level 20 party, the hardest fight
##             the rules can hold.
##   probes  - single attacks on the edge cases: a stride into stone, a strike out
##             of reach, a heal at full hit points, a dying hero, both sides down,
##             a burst across a wall, the last spell slot, and the win paid twice.
##
## The invariants after every action:
##   hit points stay between 0 and the maximum, a dead fighter has 0, dying stops
##   at 4, frightened stays 0 or more, actions stay between 0 and 3, every fighter
##   stands on a real cell, no two fighters on their feet share a cell, an area
##   spell only hits fighters that stand on its cells, and a hero and its Character
##   agree on hit points.
##
## An action the rules refuse must change nothing. A fight that does not end within
## 400 turns counts as a finding, and its board is printed.
## Exit code 0 = no finding, 1 = at least one finding.

const MAX_XP := 19000
## The top level of the game: Progression.MAX_LEVEL is 20, at 1,000 XP a level.
const TURNS_MAX := 250
const ACTIONS_MAX := Encounter.ACTIONS_PER_TURN
const ITEM_DIR := "res://content/items/"
const CREATURE_DIR := "res://content/creatures/"
const ENCOUNTER_DIR := "res://content/encounters/"

## One entry a party: each member carries a class, gear and its key ability.
const PARTIES := [
	[
		{"class": "Fighter", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "key": "strength"},
		{"class": "Cleric", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "steel_shield.tres", "key": "wisdom"},
		{"class": "Wizard", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "key": "intelligence"},
		{"class": "Rogue", "weapon": "rapier.tres", "armor": "studded_leather.tres", "shield": "", "key": "dexterity"},
	],
	[
		{"class": "Champion", "weapon": "longsword.tres", "armor": "full_plate.tres", "shield": "steel_shield.tres", "key": "strength"},
		{"class": "Barbarian", "weapon": "greataxe.tres", "armor": "leather_armor.tres", "shield": "", "key": "strength"},
		{"class": "Monk", "weapon": "", "armor": "leather_armor.tres", "shield": "", "key": "dexterity"},
		{"class": "Ranger", "weapon": "longbow.tres", "armor": "studded_leather.tres", "shield": "", "key": "dexterity"},
	],
	[
		{"class": "Wizard", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "key": "intelligence"},
		{"class": "Cleric", "weapon": "mace.tres", "armor": "chain_mail.tres", "shield": "wooden_shield.tres", "key": "wisdom"},
		{"class": "Druid", "weapon": "staff.tres", "armor": "leather_armor.tres", "shield": "", "key": "wisdom"},
		{"class": "Bard", "weapon": "rapier.tres", "armor": "studded_leather.tres", "shield": "", "key": "charisma"},
	],
	[
		{"class": "Sorcerer", "weapon": "dagger.tres", "armor": "leather_armor.tres", "shield": "", "key": "charisma"},
		{"class": "Alchemist", "weapon": "dagger.tres", "armor": "studded_leather.tres", "shield": "", "key": "intelligence"},
		{"class": "Ranger", "weapon": "longbow.tres", "armor": "leather_armor.tres", "shield": "", "key": "dexterity"},
		{"class": "Fighter", "weapon": "greatsword.tres", "armor": "half_plate.tres", "shield": "steel_shield.tres", "key": "strength"},
	],
]

var _failures := 0
var _checks := 0
var _fights := 0
var _turns := 0
var _casts := 0
var _started := false
var _findings: Array[String] = []
var _rng := Dice.new(991)
var _dice := Dice.new(4242)


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var encounters := _encounters()
	print("fuzz_combat: %d encounter files, %d parties of level 20" % [encounters.size(), PARTIES.size()])
	var index := 0
	for party_spec: Array in PARTIES:
		var heroes := _party(party_spec, index)
		_expect(not heroes.is_empty(), "party %d is built" % (index + 1))
		for path in encounters:
			var encounter := load(path) as EncounterData
			if encounter == null:
				continue
			var seed_value: int = 11 + index * 7
			_fight("%s seed %d" % [path.get_file(), seed_value], heroes, encounter.fighters(), encounter.battle_shape, seed_value)
		# Random packs for the depths the dungeon uses, and a hard mirror fight.
		if index < 2:
			for depth in 6:
				for seed_value in [7, 19]:
					_fight("depth %d pack seed %d" % [depth, seed_value], heroes, _pack(depth, seed_value), [], seed_value * 13)
		_fight("mirror party %d" % (index + 1), heroes, _mirror(_party(party_spec, index + 10), index), [], 5 + index)
		index += 1
	_probes()
	_report()


## Every encounter content file, hand-made and deep.
func _encounters() -> Array[String]:
	var list: Array[String] = []
	for name in DirAccess.get_files_at(ENCOUNTER_DIR.trim_suffix("/")):
		if name.ends_with(".tres"):
			list.append(ENCOUNTER_DIR + name)
	list.sort()
	return list


## Four Level 20 heroes. Every party member carries the best gear of the content,
## so the numbers are as high as the game can make them.
func _party(spec: Array, party_index: int) -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var skill_feats := PartyBuilder.skill_feats()
	var party: Array[Character] = []
	for i in spec.size():
		var entry: Dictionary = spec[i]
		var job := _class(classes, String(entry["class"]))
		if job == null:
			_findings.append("the game has no class %s" % String(entry["class"]))
			_failures += 1
			continue
		var hero := builder.add(
			ancestries[i % ancestries.size()],
			null,
			job,
			"%s %d" % [job.display_name, i + 1],
			_item(String(entry["weapon"])),
			_item(String(entry["armor"])),
			_item(String(entry["shield"])),
		)
		if hero == null:
			_findings.append("a party cannot hold a fifth hero")
			_failures += 1
			continue
		hero.strength = 14
		hero.dexterity = 14
		hero.constitution = 16
		hero.intelligence = 14
		hero.wisdom = 14
		hero.charisma = 14
		_set_score(hero, String(entry["key"]), 18)
		hero.xp = MAX_XP + party_index
		# The best runes the content has: a greater striking rune and +3 potency.
		hero.weapon_potency = 3
		hero.weapon_striking = 3
		hero.armor_potency = 3
		var ancestry_feats := PartyBuilder.ancestry_feats(hero.ancestry.display_name)
		if not ancestry_feats.is_empty():
			hero.feats.append(ancestry_feats[0])
		if not skill_feats.is_empty():
			hero.feats.append(skill_feats[i % skill_feats.size()])
		hero.prepare()
		party.append(hero)
		if hero.level() != Progression.MAX_LEVEL:
			_findings.append("%s is level %d at %d XP, not the top level" % [hero.display_name, hero.level(), hero.xp])
			_failures += 1
	return party


func _class(classes: Array[ClassData], wanted: String) -> ClassData:
	for job in classes:
		if job.display_name == wanted:
			return job
	return null


func _item(name: String) -> ItemData:
	if name == "":
		return null
	return load(ITEM_DIR + name) as ItemData


func _set_score(hero: Character, key: String, value: int) -> void:
	match key:
		"strength":
			hero.strength = value
		"dexterity":
			hero.dexterity = value
		"constitution":
			hero.constitution = value
		"intelligence":
			hero.intelligence = value
		"wisdom":
			hero.wisdom = value
		_:
			hero.charisma = value


## A random pack of creatures for a depth: the deeper the level, the more of them
## and the stronger the mix.
func _pack(depth: int, seed_value: int) -> Array[Combatant]:
	var pool: Array[CreatureData] = []
	for name in DirAccess.get_files_at(CREATURE_DIR.trim_suffix("/")):
		if not name.ends_with(".tres"):
			continue
		var creature := load(CREATURE_DIR + name) as CreatureData
		if creature != null:
			pool.append(creature)
	var dice := Dice.new(seed_value * 31 + depth)
	# A creature fits a depth when its hit points scale with it: weak ones first.
	pool.sort_custom(func(a: CreatureData, b: CreatureData) -> bool: return a.hit_points < b.hit_points)
	var lowest := clampi(depth * pool.size() / 7, 0, pool.size() - 1)
	var highest := clampi((depth + 2) * pool.size() / 7, lowest, pool.size() - 1)
	var count := 2 + depth + dice.roll(2)
	var pack: Array[Combatant] = []
	for i in count:
		var pick := lowest + dice.roll(highest - lowest + 1) - 1
		var foe := Combatant.from_creature(pool[pick])
		foe.display_name = "%s %d" % [foe.display_name, i + 1]
		pack.append(foe)
	return pack


## Another Level 20 party, turned against the heroes: the hardest fight the rules
## can hold, with the same gear and the same numbers. The rivals own their own
## heroes, so a wound on one side never touches the other.
func _mirror(heroes: Array[Character], party_index: int) -> Array[Combatant]:
	var foes: Array[Combatant] = []
	for hero in heroes:
		var foe := Combatant.hero(hero)
		foe.team = Combatant.TEAM_ENEMY
		foe.xp_value = 250
		foe.display_name = "Rival " + foe.display_name
		foes.append(foe)
	return foes


## One fight from the first turn to the end, with checks after every turn.
func _fight(label: String, heroes: Array[Character], foes: Array[Combatant], rows: Array, seed_value: int) -> void:
	if heroes.is_empty() or foes.is_empty():
		_findings.append("%s: no fighters" % label)
		_failures += 1
		return
	var battle := Battle.new()
	var party: Array[Combatant] = []
	for hero in heroes:
		party.append(Combatant.hero(hero))
	battle.load_shape(rows)
	battle.spawn(party, foes, Dice.new(seed_value))
	battle.start(Dice.new(seed_value + 1))
	_fights += 1
	_check(battle, label)
	var dice := Dice.new(seed_value + 2)
	var turns := 0
	while not battle.encounter.is_over() and turns < TURNS_MAX:
		var actor := battle.encounter.current()
		if actor == null:
			break
		turns += 1
		_turns += 1
		if actor.team == Combatant.TEAM_PARTY:
			_hero_turn(battle, actor, dice, label)
		else:
			_enemy_turn(battle, dice, label)
		_check(battle, "%s turn %d" % [label, turns])
	print("  [%d] %s: %d turns, %s" % [
		_fights, label, turns, battle.outcome() if battle.outcome() != "" else "no end",
	])
	if not battle.encounter.is_over():
		_stall(battle, label, turns)
	elif battle.outcome() == "victory":
		# The win is paid once, and only once, whatever calls settle again.
		var paid: int = battle.settle()
		var again: int = battle.settle()
		_expect(paid == again and paid > 0, "%s: the win is paid one time" % label)
	_check_reward(battle, label)


## One hero turn: a random plan, so every path of the rules is walked.
func _hero_turn(battle: Battle, actor: Combatant, dice: Dice, label: String) -> void:
	var guard := 0
	while battle.can_act(actor, 1) and not battle.encounter.is_over() and guard < 20:
		guard += 1
		var before := _stamp(battle)
		match _rng.roll(8):
			1, 2:
				_try_stride(battle, actor, before, label)
			3, 4:
				_try_strike(battle, actor, dice, before, label)
			5:
				_try_shoot(battle, actor, dice, before, label)
			6:
				_try_heal(battle, actor, dice, before, label)
			7:
				_try_cast(battle, actor, dice, before, label)
			_:
				if not battle.stand(actor):
					break
	var checks: Array[Dictionary] = battle.end_turn(dice)
	for check: Dictionary in checks:
		_expect(check.has("dying") and check.has("dc"), "%s: a recovery check says what it did" % label)


func _enemy_turn(battle: Battle, dice: Dice, label: String) -> void:
	var before := _stamp(battle)
	var result: Dictionary = battle.enemy_turn(dice)
	if result.is_empty():
		# An enemy turn with no reachable hero still ends the turn and spends nothing.
		return
	_expect(result.has("strikes") and result.has("casts"), "%s: an enemy turn says what it did" % label)
	for cast: Dictionary in result.get("casts", []):
		_expect(cast.has("spell") and bool(cast.get("done", false)), "%s: an enemy spell was cast" % label)
		_casts += 1
	for hit: Dictionary in result.get("strikes", []):
		_expect(bool(hit.get("done", false)), "%s: every enemy strike says it was made" % label)
		_expect(int(hit.get("damage", 0)) >= 0, "%s: an enemy strike never does negative damage" % label)


## A stride to a random neighbour. A refused stride must leave the fight as it was.
func _try_stride(battle: Battle, actor: Combatant, before: String, label: String) -> void:
	var from := battle.cell_of(actor)
	var step: Vector2i = Battle.STEPS[_rng.roll(Battle.STEPS.size()) - 1]
	var to := from + step
	if battle.stride(actor, to):
		if battle.cell_of(actor) != to:
			_bug("%s: a stride did not move the fighter" % label)
		if not battle.inside(to) or not battle.is_open(to):
			_bug("%s: a stride landed on a cell that is not open ground (%s)" % [label, to])
		if Battle.steps(from, to) != 1:
			_bug("%s: a stride went more than one cell" % label)
		_expect(battle.encounter.actions_left() <= ACTIONS_MAX - Battle.STRIDE_COST, "%s: a stride spends one action" % label)
	else:
		_same(before, battle, "%s: a refused stride changed the fight" % label)


## A strike at a foe within reach, else at the nearest foe, which must be refused.
func _try_strike(battle: Battle, actor: Combatant, dice: Dice, before: String, label: String) -> void:
	var target := _nearest_foe(battle, actor)
	if target == null:
		return
	var gap := Battle.steps(battle.cell_of(actor), battle.cell_of(target))
	var result := battle.strike(actor, target, dice)
	if result.is_empty():
		_same(before, battle, "%s: a refused strike changed the fight" % label)
		if gap == 1 and not target.is_down():
			_bug("%s: a strike at a foe one cell away was refused" % label)
		return
	_expect(gap == 1, "%s: a strike only lands from one cell away" % label)
	_expect(int(result["damage"]) >= 0, "%s: a strike never does negative damage" % label)
	_expect(int(result.get("penalty", 0)) <= 0 and int(result.get("penalty", 0)) >= -10, "%s: the attack penalty stays between 0 and -10" % label)


## A shot at the nearest foe, which must be refused when the line is not clear.
func _try_shoot(battle: Battle, actor: Combatant, dice: Dice, before: String, label: String) -> void:
	var target := _nearest_foe(battle, actor)
	if target == null:
		return
	var result := battle.shoot(actor, target, dice)
	if result.is_empty():
		_same(before, battle, "%s: a refused shot changed the fight" % label)
		if battle.can_shoot(actor, target):
			_bug("%s: a shot the rules allow was refused" % label)
		return
	_expect(bool(result.get("shot", false)), "%s: a shot says it was a shot" % label)


## A heal of a hurt ally. A heal at full hit points must be refused and cost nothing.
func _try_heal(battle: Battle, actor: Combatant, dice: Dice, before: String, label: String) -> void:
	var target := _hurt_ally(battle, actor)
	if target == null:
		return
	var result := battle.heal(actor, target, dice)
	if result.is_empty():
		_same(before, battle, "%s: a refused heal changed the fight" % label)
		return
	_expect(int(result["gained"]) > 0, "%s: a heal brings hit points back" % label)
	_expect(target.hit_points <= target.max_hit_points, "%s: a heal never passes the maximum" % label)


## A random spell at a random fighter, from a hero or from a monster.
func _try_cast(battle: Battle, actor: Combatant, dice: Dice, before: String, label: String) -> void:
	var spells: Array[SpellData] = []
	if actor.character != null:
		spells = actor.character.ready_spells()
	else:
		spells = actor.spells
	if spells.is_empty():
		return
	var spell: SpellData = spells[_rng.roll(spells.size()) - 1]
	var fighters: Array[Combatant] = []
	for fighter in battle.cells:
		fighters.append(fighter)
	if fighters.is_empty():
		return
	var target: Combatant = fighters[_rng.roll(fighters.size()) - 1]
	var rank: int = spell.rank
	var slots_before := _slots(actor, rank)
	var area := battle.cells_in_area(actor, spell, target)
	var hits := battle.spell_hits(actor, spell, target)
	if battle.can_cast_spell(actor, spell, target):
		for cell in area:
			if not battle.inside(cell):
				_bug("%s: a spell area holds a cell off the board (%s)" % [label, cell])
		if spell.is_area():
			for fighter in hits:
				if not area.has(battle.cell_of(fighter)):
					_bug("%s: a spell hits %s who stands outside its cells" % [label, fighter.display_name])
	var result := battle.cast(actor, spell, target, dice)
	if result.is_empty():
		_same(before, battle, "%s: a refused cast of %s changed the fight" % [label, spell.display_name])
		if rank > 0 and _slots(actor, rank) != slots_before:
			_bug("%s: a refused cast of %s spent a slot" % [label, spell.display_name])
		return
	_casts += 1
	_expect(int(result.get("rank", -1)) == rank, "%s: a cast says its rank" % label)
	_expect(not result.get("targets", []).is_empty(), "%s: a cast says who it hit" % label)
	if rank > 0 and actor.character != null:
		if _slots(actor, rank) != slots_before - 1:
			_bug("%s: a cast of %s did not spend exactly one slot of rank %d" % [label, spell.display_name, rank])
	for entry: Dictionary in result.get("targets", []):
		var fighter: Combatant = entry["target"]
		if fighter.hit_points > fighter.max_hit_points:
			_bug("%s: %s of %s is above its maximum" % [label, fighter.display_name, spell.display_name])
		if fighter.team == Combatant.TEAM_PARTY and fighter.character != null:
			if fighter.hit_points != fighter.character.current_hit_points():
				_bug("%s: %s disagrees with its hero after %s" % [label, fighter.display_name, spell.display_name])


## The invariants of the fight, checked after every action.
func _check(battle: Battle, where: String) -> void:
	_checks += 1
	var actions := battle.encounter.actions_left()
	if actions < 0 or actions > ACTIONS_MAX:
		_bug("%s: the turn holds %d actions" % [where, actions])
	var seen := {}
	for fighter in battle.cells:
		var cell := battle.cell_of(fighter)
		if not battle.inside(cell):
			_bug("%s: %s stands off the board at %s" % [where, fighter.display_name, cell])
		if fighter.hit_points > fighter.max_hit_points:
			_bug("%s: %s has %d of %d hit points" % [where, fighter.display_name, fighter.hit_points, fighter.max_hit_points])
		if fighter.hit_points < 0:
			_bug("%s: %s has %d hit points" % [where, fighter.display_name, fighter.hit_points])
		if fighter.dying > Battle.DYING_DEATH:
			_bug("%s: %s is dying %d" % [where, fighter.display_name, fighter.dying])
		if fighter.dead and fighter.hit_points != 0:
			_bug("%s: dead %s holds %d hit points" % [where, fighter.display_name, fighter.hit_points])
		if not fighter.dead and fighter.dying >= Battle.DYING_DEATH:
			_bug("%s: %s is dying %d and not dead" % [where, fighter.display_name, fighter.dying])
		if fighter.frightened < 0:
			_bug("%s: %s is frightened %d" % [where, fighter.display_name, fighter.frightened])
		if fighter.character != null:
			if fighter.character.damage_taken < 0:
				_bug("%s: %s took negative damage" % [where, fighter.display_name])
			if fighter.hit_points != fighter.character.current_hit_points():
				_bug("%s: %s has %d hit points and its hero %d" % [
					where, fighter.display_name, fighter.hit_points, fighter.character.current_hit_points(),
				])
		if fighter.is_down():
			continue
		if seen.has(cell):
			_bug("%s: %s and %s share cell %s" % [where, seen[cell], fighter.display_name, cell])
		seen[cell] = fighter.display_name
	if battle.reward < 0:
		_bug("%s: the win is worth %d XP" % [where, battle.reward])


func _check_reward(battle: Battle, label: String) -> void:
	if battle.reward < 0:
		_bug("%s: the win is worth %d XP" % [label, battle.reward])
	if battle.outcome() != "victory" and battle.reward > 0:
		_bug("%s: a fight that was not won paid %d XP" % [label, battle.reward])


## The edge cases, one small fight each.
func _probes() -> void:
	var heroes := _party(PARTIES[0], 0)
	var one := heroes[0]

	# A stride into stone, onto a shut door, and two cells away.
	var walled := [".....", "..#..", "....."]
	var wall_fight := _battle(heroes, _pack(2, 5), walled, 101)
	var mover: Combatant = wall_fight.encounter.current()
	for probe in [Vector2i(2, 1), Vector2i(4, 4), Vector2i(-1, 0), Vector2i(9, 9)]:
		var before := _stamp(wall_fight)
		var moved: bool = wall_fight.stride(mover, probe)
		if moved and not wall_fight.is_open(probe):
			_bug("probe: a stride landed on stone or a shut door at %s" % probe)
		if not moved:
			_same(before, wall_fight, "probe: a refused stride changed the fight")

	# A strike at a foe two cells away, and a shot past the range.
	var far_fight := _battle(heroes, _pack(1, 9), [], 202)
	var far_actor: Combatant = far_fight.encounter.current()
	if far_actor != null and far_actor.team == Combatant.TEAM_PARTY:
		for foe in far_fight.cells:
			if foe.team != Combatant.TEAM_ENEMY:
				continue
			if Battle.steps(far_fight.cell_of(far_actor), far_fight.cell_of(foe)) != 1:
				var before := _stamp(far_fight)
				if not far_fight.strike(far_actor, foe, _dice).is_empty():
					_bug("probe: a strike landed from more than one cell away")
				_same(before, far_fight, "probe: a refused strike at range changed the fight")
			if Battle.steps(far_fight.cell_of(far_actor), far_fight.cell_of(foe)) > Battle.SHOT_RANGE:
				var before := _stamp(far_fight)
				if not far_fight.shoot(far_actor, foe, _dice).is_empty():
					_bug("probe: a shot reached past its range")
				_same(before, far_fight, "probe: a refused shot changed the fight")

	# A heal at full hit points, a heal of a foe, a heal out of reach.
	var heal_fight := _battle(heroes, _pack(1, 9), [], 303)
	var healer: Combatant = heal_fight.encounter.current()
	if healer != null:
		for other in heal_fight.cells:
			if other == healer or other.team != healer.team or other.is_dead():
				continue
			if other.hit_points >= other.max_hit_points:
				var before := _stamp(heal_fight)
				if not heal_fight.heal(healer, other, _dice).is_empty():
					_bug("probe: a heal of an ally at full hit points was allowed")
				_same(before, heal_fight, "probe: a refused heal changed the fight")
		for foe in heal_fight.cells:
			if foe.team == healer.team:
				continue
			var before := _stamp(heal_fight)
			if not heal_fight.heal(healer, foe, _dice).is_empty():
				_bug("probe: a heal of a foe was allowed")
			_same(before, heal_fight, "probe: a heal of a foe changed the fight")

	# Standing up when the hero is not prone.
	var stand_fight := _battle(heroes, _pack(1, 5), [], 404)
	var on_feet: Combatant = stand_fight.encounter.current()
	if on_feet != null:
		var before := _stamp(stand_fight)
		if stand_fight.stand(on_feet):
			_bug("probe: a hero who is not prone stood up")
		_same(before, stand_fight, "probe: a refused stand changed the fight")

	# The turn cannot pay: a 3-action spell with one action left is refused.
	var tight := _battle(heroes, _pack(1, 5), [], 505)
	tight.encounter.actions = 1
	var caster: Combatant = tight.encounter.current()
	if caster != null and caster.character != null:
		for spell in caster.character.ready_spells():
			if spell.actions <= 1:
				continue
			var before := _stamp(tight)
			var target := _any_foe(tight, caster)
			if target != null and not tight.cast(caster, spell, target, _dice).is_empty():
				_bug("probe: %s was cast with one action left" % spell.display_name)
			_same(before, tight, "probe: a cast the turn cannot pay changed the fight")
			break

	# Every spell of a tradition, cast until the slots run out: the last one is refused.
	var slot_fight := _battle(heroes, _pack(1, 5), [], 606)
	var slot_actor: Combatant = null
	for fighter in slot_fight.cells:
		if fighter.character != null and fighter.character.is_caster() and fighter == slot_fight.encounter.current():
			slot_actor = fighter
	if slot_actor != null:
		var rank_one: SpellData = null
		for spell in slot_actor.character.ready_spells():
			if spell.rank == 1:
				rank_one = spell
				break
		if rank_one != null:
			var target := _any_foe(slot_fight, slot_actor)
			var casts := 0
			while casts < 20 and target != null:
				slot_fight.encounter.actions = ACTIONS_MAX
				# Stand the caster beside the foe, so the range never refuses the cast.
				_stand_beside(slot_fight, slot_actor, target)
				if slot_fight.cast(slot_actor, rank_one, target, _dice).is_empty():
					break
				casts += 1
				target = _any_foe(slot_fight, slot_actor)
			var most: int = Spells.slots_for(Progression.MAX_LEVEL, 1)
			_expect(casts == most, "probe: a caster casts its rank-one spell %d times, not %d" % [most, casts])
			if casts > 0:
				_expect(int(slot_actor.character.slots.get(1, -1)) == 0, "probe: the rank-one slots are spent")

	# A monster casts its spell once a fight.
	var monster_fight := _battle([one], _pack(5, 21), [], 707)
	for fighter in monster_fight.cells:
		if fighter.team != Combatant.TEAM_ENEMY or fighter.spells.is_empty():
			continue
		monster_fight.encounter.turn = monster_fight.encounter.order.find(fighter)
		monster_fight.encounter.actions = ACTIONS_MAX
		var spell: SpellData = fighter.spells[0]
		var hero := _any_foe(monster_fight, fighter)
		if hero == null:
			continue
		if monster_fight.cast(fighter, spell, hero, _dice).is_empty():
			continue
		monster_fight.encounter.actions = ACTIONS_MAX
		var before := _stamp(monster_fight)
		if not monster_fight.cast(fighter, spell, hero, _dice).is_empty():
			_bug("probe: %s cast %s a second time in one fight" % [fighter.display_name, spell.display_name])
		_same(before, monster_fight, "probe: a repeated monster spell changed the fight")
		break

	# A burst across stone: does the flame pass a wall?
	var wall_burst := _battle(heroes, [], [".......", "...#...", "......."], 808)
	var others: Array[Combatant] = []
	for fighter in wall_burst.cells:
		others.append(fighter)
	if others.size() >= 2:
		var thrower: Combatant = others[0]
		var behind: Combatant = others[1]
		var spell := Spells.by_name("Fireball")
		if spell != null:
			wall_burst.cells[thrower] = Vector2i(3, 0)
			wall_burst.cells[behind] = Vector2i(3, 2)
			if wall_burst.spell_hits(thrower, spell, behind).has(behind):
				_findings.append("hole: Fireball reaches %s behind a wall of stone, with no line of effect" % behind.display_name)
	# A hero takes more damage than it has hit points, and is healed after.
	# The hero's damage counter must count only the hit points the fighter lost.
	var overkill := _battle([one], _pack(1, 5), [], 1212)
	var victim: Combatant = null
	for fighter in overkill.cells:
		if fighter.character != null:
			victim = fighter
			break
	if victim != null:
		victim.character.damage_taken = 0
		victim.hit_points = victim.max_hit_points
		victim.take_damage(victim.max_hit_points + 30)
		var brought := victim.heal(3)
		_expect(brought > 0, "probe: a heal of a hero at 0 hit points brings hit points back")
		if victim.hit_points != victim.character.current_hit_points():
			_bug(
				"probe: %d points of damage on %d hit points raise the hero's damage counter, "
				% [victim.max_hit_points + 30, victim.max_hit_points]
				+ "so a heal of 3 leaves the fighter at %d and the party screen at %d"
				% [victim.hit_points, victim.character.current_hit_points()])

	# A down hero whosen cell a foe steps into, then healed: two fighters on one cell.
	var stack := _battle(heroes, _pack(1, 5), [], 1313)
	var fallen_hero: Combatant = null
	var helper: Combatant = null
	var enemy: Combatant = null
	for fighter in stack.cells:
		if fighter.team == Combatant.TEAM_PARTY and fallen_hero == null:
			fallen_hero = fighter
		elif fighter.team == Combatant.TEAM_PARTY and helper == null:
			helper = fighter
		elif fighter.team == Combatant.TEAM_ENEMY:
			enemy = fighter
	if fallen_hero != null and helper != null and enemy != null:
		fallen_hero.hit_points = 0
		fallen_hero.dying = 1
		_stand_beside(stack, enemy, fallen_hero)
		var into := stack.cell_of(fallen_hero)
		stack.cells[enemy] = into
		_stand_beside(stack, helper, fallen_hero)
		stack.encounter.turn = stack.encounter.order.find(helper)
		stack.encounter.actions = ACTIONS_MAX
		var healed: Dictionary = stack.heal(helper, fallen_hero, _dice)
		if not healed.is_empty() and stack.standing_at(into) != null:
			var second := stack.fighter_at(into, true)
			if second != null and second != stack.standing_at(into):
				_bug("probe: a heal of a down hero lets %s and %s share cell %s" % [
					second.display_name, stack.standing_at(into).display_name, into,
				])

	# A hero at 0 hit points is unconscious in Pathfinder 2e: it takes no turn.
	var down_fight := _battle(heroes, _pack(1, 5), [], 1414)
	var downed: Combatant = null
	for fighter in down_fight.cells:
		if fighter.character != null:
			downed = fighter
			break
	if downed != null:
		downed.hit_points = 0
		downed.dying = 1
		down_fight.encounter.turn = down_fight.encounter.order.find(downed)
		down_fight.encounter.actions = ACTIONS_MAX
		if down_fight.can_act(downed, 1):
			_findings.append(
				"hole: a hero at 0 hit points still takes its turn (can_act true, %d actions)"
				% down_fight.encounter.actions_left()
			)
			_failures += 1

	# Both sides down at once: does the fight end?
	var both := _battle([one], _pack(1, 5), [], 909)
	for fighter in both.cells:
		fighter.hit_points = 0
	if both.outcome() == "" and not both.encounter.is_over():
		_findings.append(
			"hole: with every fighter down on both sides, outcome() is empty, so the "
			+ "fight is never over and never pays")
		_failures += 1
	# An action count the turn cannot hold.
	var spend_fight := _battle([one], _pack(1, 5), [], 1010)
	spend_fight.encounter.actions = 1
	if spend_fight.encounter.spend(-1):
		_bug("probe: the turn spent a negative number of actions")
	if spend_fight.encounter.spend(2):
		_bug("probe: the turn spent two actions when it had one")
	if spend_fight.encounter.actions_left() != 1:
		_bug("probe: a refused spend still took actions")
	# A dying hero that no one heals dies in the end.
	var dying_fight := _battle([one], _pack(1, 5), [], 1111)
	var fallen: Combatant = null
	for fighter in dying_fight.cells:
		if fighter.character != null:
			fallen = fighter
			break
	if fallen != null:
		fallen.hit_points = 0
		fallen.dying = 1
		var ever_dead := false
		for rounds in 40:
			var check: Dictionary = dying_fight.recovery_check(fallen, Dice.new(rounds))
			if fallen.dead != bool(check.get("dead", false)):
				_bug("probe: a recovery check and the hero disagree on death")
			if fallen.dying > Battle.DYING_DEATH:
				_bug("probe: a dying hero reached dying %d" % fallen.dying)
			if fallen.dead and fallen.dying != Battle.DYING_DEATH:
				_bug("probe: a dead hero is dying %d" % fallen.dying)
			if fallen.dead:
				ever_dead = true
				break
			if not fallen.is_dying():
				break
		_expect(
			ever_dead or not fallen.is_dying(),
			"probe: a dying hero either dies or stops dying",
		)
		if dying_fight.recovery_check(fallen, _dice).has("fighter"):
			if not fallen.is_dying():
				_bug("probe: a recovery check ran on a hero that is not dying")


func _battle(heroes: Array[Character], foes: Array[Combatant], rows: Array, seed_value: int) -> Battle:
	var battle := Battle.new()
	var party: Array[Combatant] = []
	for hero in heroes:
		party.append(Combatant.hero(hero))
	var list: Array[Combatant] = []
	for foe in foes:
		list.append(foe)
	battle.load_shape(rows)
	battle.spawn(party, list, Dice.new(seed_value))
	battle.start(Dice.new(seed_value + 1))
	return battle


func _nearest_foe(battle: Battle, actor: Combatant) -> Combatant:
	var best: Combatant = null
	var near := 999
	for fighter in battle.cells:
		if fighter.team == actor.team or fighter.is_down():
			continue
		var gap := Battle.steps(battle.cell_of(actor), battle.cell_of(fighter))
		if gap < near:
			near = gap
			best = fighter
	return best


func _any_foe(battle: Battle, actor: Combatant) -> Combatant:
	for fighter in battle.cells:
		if fighter.team != actor.team and not fighter.is_down():
			return fighter
	return null


## Moves a fighter to an open cell beside another.
func _stand_beside(battle: Battle, mover: Combatant, other: Combatant) -> void:
	var here := battle.cell_of(other)
	for step: Vector2i in Battle.STEPS:
		var cell: Vector2i = here + step
		if not battle.is_open(cell):
			continue
		var held := battle.standing_at(cell)
		if held != null and held != mover:
			continue
		battle.cells[mover] = cell
		return


func _hurt_ally(battle: Battle, actor: Combatant) -> Combatant:
	var list: Array[Combatant] = []
	for fighter in battle.cells:
		if fighter == actor or fighter.team != actor.team or fighter.is_dead():
			continue
		if fighter.hit_points >= fighter.max_hit_points:
			continue
		list.append(fighter)
	if list.is_empty():
		return null
	return list[_rng.roll(list.size()) - 1]


func _slots(actor: Combatant, rank: int) -> int:
	if rank <= 0 or actor.character == null:
		return 0
	return int(actor.character.slots.get(rank, 0))


## What a refusal must leave alone: the actions, the win, the places and the hit
## points. A short text, because the fuzz stamps this after every action.
func _stamp(battle: Battle) -> String:
	var parts := PackedStringArray()
	parts.append(str(battle.encounter.actions_left()) + "/" + str(battle.reward))
	for fighter in battle.cells:
		var cell := battle.cell_of(fighter)
		parts.append("%d,%d,%d" % [cell.x, cell.y, fighter.hit_points])
	return " ".join(parts)


func _same(before: String, battle: Battle, what: String) -> void:
	if before == _stamp(battle):
		return
	_bug(what)


func _bug(what: String) -> void:
	_failures += 1
	_findings.append("bug: " + what)


func _expect(condition: bool, what: String) -> void:
	_checks += 1
	if condition:
		return
	_bug(what)


## A fight that never ends: print the board, so the cause is plain.
func _stall(battle: Battle, label: String, turns: int) -> void:
	_failures += 1
	_findings.append("stall: %s did not end after %d turns" % [label, turns])
	print("  the stalled fight %s, after %d turns:" % [label, turns])
	for fighter in battle.cells:
		print("    %s: %d/%d hit points, AC %d, attack %+d, prone %s, dying %d, dead %s, frightened %d, at %s" % [
			fighter.display_name, fighter.hit_points, fighter.max_hit_points, fighter.armor_class_now(),
			fighter.attack_bonus, fighter.prone, fighter.dying, fighter.dead, fighter.frightened,
			battle.cell_of(fighter),
		])
	print("  board of the stalled fight %s:" % label)
	for y in battle.height:
		var row := ""
		for x in battle.width:
			var cell := Vector2i(x, y)
			var mark := "#"
			if battle.is_open(cell):
				mark = "."
			elif battle.tile_at(cell) == Battle.Tile.DOOR:
				mark = "D"
			elif battle.tile_at(cell) == Battle.Tile.ARCH:
				mark = "A"
			var fighter := battle.standing_at(cell)
			if fighter != null:
				mark = "H" if fighter.team == Combatant.TEAM_PARTY else "E"
			row += mark
		print("    " + row)


func _report() -> void:
	print("")
	print("fuzz_combat: %d fights, %d turns, %d spells cast, %d checks, %d findings" % [
		_fights, _turns, _casts, _checks, _findings.size(),
	])
	if not _findings.is_empty():
		print("")
		var counted := {}
		for finding in _findings:
			counted[finding] = int(counted.get(finding, 0)) + 1
		for finding in counted:
			print("  %dx %s" % [int(counted[finding]), finding])
	print("")
	if _failures == 0 and _findings.is_empty():
		print("FUZZ COMBAT PASSED (%d fights, %d checks)" % [_fights, _checks])
		quit(0)
	else:
		print("FUZZ COMBAT FOUND %d PROBLEMS" % _findings.size())
		quit(1)
