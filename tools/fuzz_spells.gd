extends SceneTree
## A hard stress of the spell system (PLAN.md, section 4.3), at the top level.
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/fuzz_spells.gd
##
## One 20th-level hero of every class that casts, every one of the 29 spells, and
## every aim cell of a plain board. The run hunts for holes:
##   slots     a slot never goes below zero or above the day's, and a cantrip or a
##             refused cast spends nothing.
##   shapes    a fan never reaches behind the caster, a burst stays inside its size,
##             a heal burst holds the caster's cell, and no cell is off the board.
##   agreement can_cast_spell, cells_in_area and spell_hits tell the same story.
##   heighten  the dice never shrink as the level rises.
##   buffs     a second cast of the same buff must not add up.
##   conditions frightened stays inside its cap and drops at the end of a turn.
##   down      a heal, a buff and a harm on a lying, dying or dead fighter.
##   spam      every ready spell cast a hundred times in a row.
##   coverage  every spell belongs to a tradition a class of the game can cast.
##
## Findings go to stderr, then again at the end. Exit code 0 = no finding,
## 1 = at least one finding.

const TOP_XP := 100000
const BOARD_W := 10
const BOARD_H := 6
## How many times the spam section casts each ready spell in a row.
const SPAM := 100
## The creatures of the content that carry spells of their own.
const MONSTER_CASTERS := [
	"res://content/creatures/wraith.tres",
	"res://content/creatures/alchemist_simulacrum.tres",
	"res://content/creatures/alchemist_homunculus.tres",
]

var _started := false
var _dice := Dice.new(4242)
var _checks := 0
var _findings: Array[String] = []
var _notes: Array[String] = []
var _section_checks := 0
var _section_findings := 0


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	_section("slots and payment", _slots_and_payment)
	_section("shapes", _shapes)
	_section("agreement", _agreement)
	_section("heighten", _heighten)
	_section("buffs", _buffs)
	_section("conditions", _conditions)
	_section("area filters", _area_filters)
	_section("stone and actions", _stone_and_actions)
	_section("monsters", _monsters)
	_section("down and dead", _down_and_dead)
	_section("spam", _spam)
	_section("coverage", _coverage)
	_finish()


func _finish() -> void:
	print("")
	if not _notes.is_empty():
		print("Notes:")
		for note in _notes:
			print("  - " + note)
		print("")
	if _findings.is_empty():
		print("FUZZ SPELLS PASSED (%d checks)" % _checks)
		quit(0)
		return
	print("FUZZ SPELLS FOUND %d HOLES (%d checks)" % [_findings.size(), _checks])
	for finding in _findings:
		print("  - " + finding)
	quit(1)


func _section(label: String, body: Callable) -> void:
	var checks_before := _checks
	var findings_before := _findings.size()
	body.call()
	print("  %-18s %5d checks, %d findings" % [
		label, _checks - checks_before, _findings.size() - findings_before,
	])


## A hit points bag for the heroes to hit: tough, poor armour class, and worth no XP.
func _dummy() -> Combatant:
	return Combatant.monster("Dummy", 4000, 14, 10, 5, "1d4", 0, 0)


## A plain board: the caster at (1, 2) and the foe at (2, 2), one cell away, so
## even a touch spell reaches it.
func _board(caster: Combatant, foe: Combatant = null) -> Battle:
	if foe == null:
		foe = _dummy()
	var battle := Battle.new()
	battle.load_shape([])
	var party: Array[Combatant] = [caster]
	var foes: Array[Combatant] = [foe]
	battle.spawn(party, foes, _dice)
	battle.start(_dice)
	battle.cells[caster] = Vector2i(1, 2)
	battle.cells[foe] = Vector2i(2, 2)
	return battle


func _caster_turn(battle: Battle, actor: Combatant, actions := Encounter.ACTIONS_PER_TURN) -> void:
	battle.encounter.turn = maxi(battle.encounter.order.find(actor), 0)
	battle.encounter.actions = actions


## Every class that casts, each a 20th-level hero with every ability at 18.
func _casters() -> Array[Character]:
	var builder := PartyBuilder.new()
	var ancestries := PartyBuilder.ancestries()
	var classes := PartyBuilder.classes()
	var list: Array[Character] = []
	var index := 0
	for job: ClassData in classes:
		if job.tradition == "":
			continue
		var hero := builder.add(ancestries[index % ancestries.size()], null, job, job.display_name + " Ace", null, null, null)
		index += 1
		if hero == null:
			continue
		hero.strength = 18
		hero.dexterity = 18
		hero.constitution = 18
		hero.intelligence = 18
		hero.wisdom = 18
		hero.charisma = 18
		hero.xp = TOP_XP
		hero.prepare()
		list.append(hero)
	return list


func _spells_of(hero: Character) -> Array[SpellData]:
	return Spells.for_tradition(hero.class_data.tradition)


## The first spell of a rank that harms, so a foe is a fair target.
func _harm_spell(hero: Character, rank: int) -> SpellData:
	for spell in _spells_of(hero):
		if spell.rank == rank and not spell.heals and not spell.buffs:
			return spell
	return null


func _heal_spell(hero: Character) -> SpellData:
	for spell in _spells_of(hero):
		if spell.heals:
			return spell
	return null


func _buff_spell(hero: Character) -> SpellData:
	for spell in _spells_of(hero):
		if spell.buffs and (spell.buff_ac > 0 or spell.buff_attack > 0):
			return spell
	return null


func _cantrip(hero: Character) -> SpellData:
	for spell in _spells_of(hero):
		if spell.is_cantrip() and not spell.heals and not spell.buffs:
			return spell
	return null


func _foe_of(battle: Battle, caster: Combatant) -> Combatant:
	for fighter in battle.cells:
		if fighter.team != caster.team:
			return fighter
	return null


func _slots_text(hero: Character) -> String:
	var parts: Array[String] = []
	for rank in range(1, Spells.MAX_RANK + 1):
		parts.append("%d" % int(hero.slots.get(rank, 0)))
	return ",".join(parts)


## Slots and payment: the day's slots, a drain to zero, a cantrip, and refusals.
func _slots_and_payment() -> void:
	for hero in _casters():
		var name := hero.display_name
		_int(hero.level(), Progression.MAX_LEVEL, "%s ends at the top level" % name)
		for rank in range(1, Spells.MAX_RANK + 1):
			var want := Spells.slots_for(hero.level(), rank)
			_int(int(hero.slots.get(rank, 0)), want, "%s: rank %d slots are the day's" % [name, rank])
			_ok(want >= 0 and want <= 4, "%s: rank %d slots stay between 0 and 4" % [name, rank])
		_ok(
			hero.ready_spells().size() == _spells_of(hero).size(),
			"%s: every spell of its tradition is ready" % name,
		)
		_slot_drain(hero)
		_cantrip_free(hero)
		_refusals(hero)


## Casts a harm spell of each rank until the slots run out, then asks for one more.
func _slot_drain(hero: Character) -> void:
	var name := hero.display_name
	var caster := Combatant.hero(hero)
	var battle := _board(caster)
	var foe := _foe_of(battle, caster)
	for rank in range(1, Spells.MAX_RANK + 1):
		var spell := _harm_spell(hero, rank)
		if spell == null:
			_notes.append("%s: no rank-%d harm spell in its tradition" % [name, rank])
			continue
		var slots := int(hero.slots.get(rank, 0))
		for cast in slots:
			_caster_turn(battle, caster)
			var result := battle.cast(caster, spell, foe, _dice)
			_ok(not result.is_empty(), "%s: %s cast %d lands" % [name, spell.display_name, cast + 1])
			foe.hit_points = foe.max_hit_points
		_int(int(hero.slots.get(rank, 0)), 0, "%s: rank %d slots stop at 0" % [name, rank])
		_caster_turn(battle, caster)
		var refused := battle.cast(caster, spell, foe, _dice)
		_ok(refused.is_empty(), "%s: %s is refused with no rank-%d slot left" % [name, spell.display_name, rank])
		_int(int(hero.slots.get(rank, 0)), 0, "%s: a refused rank-%d cast spends no slot" % [name, rank])
		_int(battle.encounter.actions_left(), Encounter.ACTIONS_PER_TURN, "%s: a refused rank-%d cast spends no action" % [name, rank])
		foe.hit_points = foe.max_hit_points


func _cantrip_free(hero: Character) -> void:
	var spell := _cantrip(hero)
	if spell == null:
		_finding("%s: no cantrip in its tradition" % hero.display_name)
		return
	var caster := Combatant.hero(hero)
	var battle := _board(caster)
	var foe := _foe_of(battle, caster)
	var before := _slots_text(hero)
	for i in 20:
		_caster_turn(battle, caster)
		_ok(
			not battle.cast(caster, spell, foe, _dice).is_empty(),
			"%s: the cantrip %s lands on cast %d" % [hero.display_name, spell.display_name, i + 1],
		)
		foe.hit_points = foe.max_hit_points
	_ok(_slots_text(hero) == before, "%s: %s spends no slot" % [hero.display_name, spell.display_name])


## A cast the hero cannot pay, or aim at a poor target, is refused and costs nothing.
func _refusals(hero: Character) -> void:
	var name := hero.display_name
	var caster := Combatant.hero(hero)
	var battle := _board(caster)
	var foe := _foe_of(battle, caster)
	var spell := _harm_spell(hero, 1)
	if spell == null:
		return
	var slots := int(hero.slots.get(1, 0))
	# No action left.
	_caster_turn(battle, caster, 0)
	_ok(battle.cast(caster, spell, foe, _dice).is_empty(), "%s: a cast with no action left is refused" % name)
	_int(int(hero.slots.get(1, 0)), slots, "%s: a cast with no action spends no slot" % name)
	# An ally is no target of a harm spell.
	_caster_turn(battle, caster)
	_ok(battle.cast(caster, spell, caster, _dice).is_empty(), "%s: %s is refused on an ally" % [name, spell.display_name])
	_int(int(hero.slots.get(1, 0)), slots, "%s: a spell aimed at an ally spends no slot" % name)
	# Out of reach: the far corner of the board.
	var far := Vector2i(BOARD_W - 1, BOARD_H - 1)
	var home := battle.cell_of(foe)
	if Battle.steps(battle.cell_of(caster), far) > spell.range_cells:
		battle.cells[foe] = far
		_caster_turn(battle, caster)
		_ok(battle.cast(caster, spell, foe, _dice).is_empty(), "%s: %s out of reach is refused" % [name, spell.display_name])
		_int(int(hero.slots.get(1, 0)), slots, "%s: a spell out of reach spends no slot" % name)
		battle.cells[foe] = home
	# A dead hero casts nothing at all.
	var dead := Combatant.hero(hero)
	dead.dead = true
	dead.hit_points = 0
	var dead_battle := _board(dead)
	var dead_foe := _foe_of(dead_battle, dead)
	_caster_turn(dead_battle, dead)
	_ok(
		dead_battle.cast(dead, spell, dead_foe, _dice).is_empty(),
		"%s: a dead hero casts nothing" % name,
	)


## The shape of every fan and burst from every aim cell of the board.
func _shapes() -> void:
	var heroes := _casters()
	if heroes.is_empty():
		_finding("no class of the game casts spells")
		return
	var caster := Combatant.hero(heroes[0])
	var battle := _board(caster)
	var foe := _foe_of(battle, caster)
	var from := battle.cell_of(caster)
	for spell in Spells.all():
		if not spell.is_area():
			continue
		var span := maxi(spell.area_cells, 1)
		for y in BOARD_H:
			for x in BOARD_W:
				var aim := Vector2i(x, y)
				if aim == from:
					continue
				var label := "%s aimed at %s" % [spell.display_name, aim]
				battle.cells[foe] = aim
				var cells := battle.cells_in_area(caster, spell, foe)
				_ok(not cells.is_empty(), "%s: the shape holds a cell" % label)
				if spell.heals:
					_ok(cells.has(from), "%s: the heal burst holds the caster's cell" % label)
				var centre := from if spell.heals else aim
				for cell in cells:
					_ok(battle.inside(cell), "%s: %s stays on the board" % [label, cell])
					if spell.area == "cone":
						var line := aim - from
						var offset := cell - from
						_ok(
							offset.x * line.x + offset.y * line.y > 0,
							"%s: the fan cell %s never sits behind the caster" % [label, cell],
						)
					else:
						_ok(
							Battle.steps(centre, cell) <= span,
							"%s: the burst cell %s stays within %d cells" % [label, cell, span],
						)
		battle.cells[foe] = Vector2i(2, 2)


## can_cast_spell, cells_in_area and spell_hits must tell the same story.
func _agreement() -> void:
	for hero in _casters():
		var caster := Combatant.hero(hero)
		var battle := _board(caster)
		var foe := _foe_of(battle, caster)
		_ok(
			(caster.hit_points >= 0 and caster.hit_points <= caster.max_hit_points)
				and (foe.hit_points >= 0 and foe.hit_points <= foe.max_hit_points),
			"%s: the fighters start inside their hit points" % hero.display_name,
		)
		for spell in hero.ready_spells():
			for aim: Combatant in [caster, foe]:
				_caster_turn(battle, caster)
				var can := battle.can_cast_spell(caster, spell, aim)
				var hits := battle.spell_hits(caster, spell, aim)
				if can and spell.is_area():
					_ok(
						not hits.is_empty(),
						"%s: %s can be cast at %s, so it hits someone" % [hero.display_name, spell.display_name, aim.display_name],
					)
				if can:
					continue
				var slots := _slots_text(hero)
				var actions := battle.encounter.actions_left()
				var hp: Array[int] = []
				for fighter in battle.cells:
					hp.append(fighter.hit_points)
				_ok(
					battle.cast(caster, spell, aim, _dice).is_empty(),
					"%s: %s on %s is refused by the cast too" % [hero.display_name, spell.display_name, aim.display_name],
				)
				_ok(_slots_text(hero) == slots, "%s: a refused %s spends no slot" % [hero.display_name, spell.display_name])
				_ok(
					battle.encounter.actions_left() == actions,
					"%s: a refused %s spends no action" % [hero.display_name, spell.display_name],
				)
				var now: Array[int] = []
				for fighter in battle.cells:
					now.append(fighter.hit_points)
				_ok(hp == now, "%s: a refused %s changes no hit points" % [hero.display_name, spell.display_name])
				foe.hit_points = foe.max_hit_points
				caster.hit_points = caster.max_hit_points


## The damage dice of a spell never shrink as the caster rises.
func _heighten() -> void:
	for spell in Spells.all():
		for level in range(1, Progression.MAX_LEVEL + 1):
			var dice := Spells.heightened_dice(spell, level)
			_ok(dice >= 0, "%s: no negative dice at level %d" % [spell.display_name, level])
			if spell.heighten_dice <= 0:
				_ok(dice == 0, "%s: no extra dice at level %d" % [spell.display_name, level])
			if level > 1:
				_ok(
					dice >= Spells.heightened_dice(spell, level - 1),
					"%s: the dice never shrink at level %d" % [spell.display_name, level],
				)
		_ok(
			Spells.heightened_dice(spell, 1) == 0,
			"%s: a 1st-level caster heightens nothing" % spell.display_name,
		)


## A buff raises the armour class once, and a second cast must not add up.
func _buffs() -> void:
	for hero in _casters():
		var spell := _buff_spell(hero)
		if spell == null:
			_notes.append("%s: no buff spell in its tradition" % hero.display_name)
			continue
		var caster := Combatant.hero(hero)
		var battle := _board(caster)
		var before := caster.armor_class_now()
		_caster_turn(battle, caster)
		var first := battle.cast(caster, spell, caster, _dice)
		_ok(not first.is_empty(), "%s: %s lands on the caster" % [hero.display_name, spell.display_name])
		var one := caster.armor_class_now()
		_int(one, before + spell.buff_ac, "%s: %s raises the armour class by %d" % [hero.display_name, spell.display_name, spell.buff_ac])
		_caster_turn(battle, caster)
		var second := battle.cast(caster, spell, caster, _dice)
		_ok(not second.is_empty(), "%s: %s lands a second time" % [hero.display_name, spell.display_name])
		var two := caster.armor_class_now()
		_ok(
			two == one,
			"%s: %s cast twice does not stack (armour class %d, then %d)" % [hero.display_name, spell.display_name, one, two],
		)
		_ok(
			caster.buff_attack == spell.buff_attack,
			"%s: %s cast twice does not stack its attack bonus (got %d)" % [
				hero.display_name, spell.display_name, caster.buff_attack,
			],
		)
		var fresh := Combatant.hero(hero)
		_int(fresh.armor_class_now(), before, "%s: a new fight starts with no buff" % hero.display_name)
		_ok(fresh.buff_ac == 0 and fresh.buff_attack == 0, "%s: a new fight starts with no bonus" % hero.display_name)


## Frightened stays inside its cap and drops at the end of the frightened turn.
func _conditions() -> void:
	var fear := Spells.by_name("Fear")
	if fear == null:
		_finding("the game has no Fear spell")
		return
	for hero in _casters():
		if not hero.class_data.tradition in fear.traditions:
			continue
		var caster := Combatant.hero(hero)
		var battle := _board(caster)
		var foe := _foe_of(battle, caster)
		for i in 40:
			# A fresh day, so the slots never stop the spam.
			hero.prepare()
			_caster_turn(battle, caster)
			_ok(
				not battle.cast(caster, fear, foe, _dice).is_empty(),
				"%s: Fear lands on cast %d" % [hero.display_name, i + 1],
			)
			_ok(foe.frightened >= 0, "frightened is never below 0 (got %d)" % foe.frightened)
			_ok(foe.frightened <= 3, "frightened is never above 3 (got %d)" % foe.frightened)
			foe.hit_points = foe.max_hit_points
		# The end of the frightened fighter's own turn takes one off.
		foe.frightened = 3
		battle.encounter.turn = battle.encounter.order.find(foe)
		battle.encounter.actions = Encounter.ACTIONS_PER_TURN
		battle.end_turn(_dice)
		_int(foe.frightened, 2, "frightened drops by 1 at the end of its turn")
		foe.frightened = 0


## An area spell touches only the side it is for, and a spell of one target has no
## shape at all.
func _area_filters() -> void:
	var heroes := _casters()
	if heroes.is_empty():
		return
	var wizard: Character = null
	var cleric: Character = null
	for hero in heroes:
		if wizard == null and hero.class_data.tradition == "arcane":
			wizard = hero
		if cleric == null and hero.class_data.tradition == "divine":
			cleric = hero
	var foe := _dummy()
	# A harming burst leaves an ally inside it alone.
	var fireball := Spells.by_name("Fireball")
	if wizard != null and fireball != null:
		var caster := Combatant.hero(wizard)
		var ally := Combatant.hero(heroes[(heroes.find(wizard) + 1) % heroes.size()])
		var battle := _board(caster, foe)
		battle.cells[foe] = Vector2i(4, 2)
		battle.cells[ally] = Vector2i(3, 2)
		var ally_before := ally.hit_points
		_caster_turn(battle, caster)
		var result := battle.cast(caster, fireball, foe, _dice)
		_ok(not result.is_empty(), "Fireball lands on the aim")
		_int(ally.hit_points, ally_before, "a harming burst never hurts an ally inside it")
		var caught_ally := false
		for entry: Dictionary in result.get("targets", []):
			if entry["target"] == ally:
				caught_ally = true
		_ok(not caught_ally, "the hits of a harming burst leave the ally out")
		_ok(
			battle.cells_in_area(caster, fireball, foe).has(battle.cell_of(ally)),
			"the ally stands inside the shape that spares it",
		)
	else:
		_notes.append("no arcane class to cast Fireball")
	# A heal burst never heals a foe inside it, and does heal a hurt ally.
	var heal_burst := Spells.by_name("Heal Burst")
	if cleric != null and heal_burst != null:
		var healer := Combatant.hero(cleric)
		var battle := _board(healer, foe)
		var hurt := Combatant.hero(heroes[(heroes.find(cleric) + 1) % heroes.size()])
		battle.cells[hurt] = Vector2i(1, 3)
		hurt.hit_points = maxi(hurt.max_hit_points - 20, 1)
		var foe_before := foe.hit_points
		foe.hit_points = maxi(foe.max_hit_points - 40, 1)
		var foe_hurt := foe.hit_points
		_caster_turn(battle, healer)
		var result := battle.cast(healer, heal_burst, hurt, _dice)
		_ok(not result.is_empty(), "the heal burst lands")
		_int(foe.hit_points, foe_hurt, "a heal burst never heals a foe inside it")
		_ok(hurt.hit_points > hurt.max_hit_points - 20, "the heal burst brings the ally back up")
		for entry: Dictionary in result.get("targets", []):
			if entry["target"] == foe:
				_finding("the heal burst counts a foe among its hits")
		foe.hit_points = foe_before
	else:
		_notes.append("no divine class to cast Heal Burst")
	# A spell of one target has no shape cells.
	var caster := Combatant.hero(heroes[0])
	var plain := _board(caster, foe)
	for spell in Spells.all():
		if spell.is_area():
			continue
		_caster_turn(plain, caster)
		_ok(
			plain.cells_in_area(caster, spell, foe).is_empty(),
			"%s casts on one target, so it has no shape cells" % spell.display_name,
		)


## Stone stops a spell that reaches past a step, and a 2-action spell leaves one
## action, so a second cast in the same turn is refused.
func _stone_and_actions() -> void:
	var heroes := _casters()
	if heroes.is_empty():
		return
	var hero := heroes[0]
	var caster := Combatant.hero(hero)
	var foe := _dummy()
	var spell := _harm_spell(hero, 1)
	if spell == null:
		return
	# A wall between the two, and the aim four cells off.
	var rows := [
		"..........", "..........", "..#.......", "..........", "..........", "..........",
	]
	var walled := Battle.new()
	walled.load_shape(rows)
	var party: Array[Combatant] = [caster]
	var foes: Array[Combatant] = [foe]
	walled.spawn(party, foes, _dice)
	walled.start(_dice)
	walled.cells[caster] = Vector2i(1, 2)
	walled.cells[foe] = Vector2i(5, 2)
	if spell.range_cells >= 4:
		_caster_turn(walled, caster)
		_ok(
			not walled.can_cast_spell(caster, spell, foe),
			"%s: stone between the two stops %s" % [hero.display_name, spell.display_name],
		)
		_ok(
			walled.cast(caster, spell, foe, _dice).is_empty(),
			"%s: the cast through stone is refused" % hero.display_name,
		)
		_int(
			int(hero.slots.get(1, 0)),
			Spells.slots_for(hero.level(), 1),
			"%s: a cast through stone spends no slot" % hero.display_name,
		)
		var open_battle := _board(caster, foe)
		open_battle.cells[foe] = Vector2i(5, 2)
		_caster_turn(open_battle, caster)
		_ok(
			not open_battle.cast(caster, spell, foe, _dice).is_empty(),
			"%s: the same cast lands with no stone in the way" % hero.display_name,
		)
	else:
		_notes.append("%s reaches only %d cells, so the stone check is left out" % [spell.display_name, spell.range_cells])
	# A 2-action spell, cast twice in one turn.
	var twice := _spell_of_actions(hero, 2)
	if twice != null:
		hero.prepare()
		var battle := _board(caster, foe)
		_caster_turn(battle, caster)
		_ok(
			not battle.cast(caster, twice, foe, _dice).is_empty(),
			"%s: %s lands with three actions" % [hero.display_name, twice.display_name],
		)
		_ok(
			battle.cast(caster, twice, foe, _dice).is_empty(),
			"%s: %s is refused with one action left" % [hero.display_name, twice.display_name],
		)
		_int(battle.encounter.actions_left(), 1, "%s: a 2-action cast leaves one action" % hero.display_name)


func _spell_of_actions(hero: Character, actions: int) -> SpellData:
	for spell in _spells_of(hero):
		if spell.rank == 1 and spell.actions == actions and not spell.heals and not spell.buffs:
			return spell
	return null


## The creatures that carry spells cast each one once a fight, and get them back.
func _monsters() -> void:
	var heroes := _casters()
	if heroes.is_empty():
		return
	for path in MONSTER_CASTERS:
		var data := load(path) as CreatureData
		if data == null:
			_finding("%s does not load" % path.get_file())
			continue
		var monster := Combatant.from_creature(data)
		_ok(not monster.spells.is_empty(), "%s carries a spell" % data.display_name)
		_int(monster.spell_attack, monster.spell_dc - 10, "%s casts with its DC and attack in step" % data.display_name)
		_ok(
			monster.fortitude > 0 and monster.reflex > 0 and monster.will > 0,
			"%s has its three saves" % data.display_name,
		)
		var hero := Combatant.hero(heroes[0])
		var battle := Battle.new()
		battle.load_shape([])
		var party: Array[Combatant] = [hero]
		var foes: Array[Combatant] = [monster]
		battle.spawn(party, foes, _dice)
		battle.start(_dice)
		battle.cells[hero] = Vector2i(1, 2)
		battle.cells[monster] = Vector2i(2, 2)
		for spell in monster.spells:
			var target: Combatant = monster if (spell.heals or spell.buffs) else hero
			monster.hit_points = maxi(monster.max_hit_points - 5, 1)
			hero.hit_points = maxi(hero.max_hit_points - 5, 1)
			battle.encounter.turn = battle.encounter.order.find(monster)
			battle.encounter.actions = Encounter.ACTIONS_PER_TURN
			var first := battle.cast(monster, spell, target, _dice)
			_ok(not first.is_empty(), "%s casts %s once" % [data.display_name, spell.display_name])
			hero.hit_points = hero.max_hit_points
			monster.hit_points = monster.max_hit_points
			battle.encounter.actions = Encounter.ACTIONS_PER_TURN
			var again := battle.cast(monster, spell, target, _dice)
			_ok(
				again.is_empty(),
				"%s cannot cast %s twice in one fight" % [data.display_name, spell.display_name],
			)
		var fresh := Combatant.from_creature(data)
		_ok(fresh.spell_used.is_empty(), "%s starts a new fight with its spells ready" % data.display_name)


## A heal, a buff and a harm on a lying, a dying and a dead fighter.
func _down_and_dead() -> void:
	var heroes := _casters()
	if heroes.size() < 2:
		_finding("the game needs two casting classes for the ally checks")
		return
	var hero := heroes[0]
	var caster := Combatant.hero(hero)
	var ally := Combatant.hero(heroes[1])
	var battle := _board(caster)
	var foe := _foe_of(battle, caster)
	battle.cells[ally] = Vector2i(1, 3)
	var heal := _heal_spell(hero)
	if heal != null:
		# A dying ally: a heal brings it back.
		ally.hit_points = 0
		ally.dying = 2
		_caster_turn(battle, caster)
		var result := battle.cast(caster, heal, ally, _dice)
		_ok(not result.is_empty(), "%s: %s lands on a dying ally" % [hero.display_name, heal.display_name])
		_ok(ally.hit_points > 0, "a heal on a dying ally brings hit points back (got %d)" % ally.hit_points)
		_int(ally.dying, 0, "a heal ends the dying of its ally")
		_notes.append("%s on a dying ally: allowed, brings it back and ends the dying" % heal.display_name)
		# A dead ally: no heal reaches it.
		ally.hit_points = 0
		ally.dying = 0
		ally.dead = true
		_caster_turn(battle, caster)
		_ok(battle.cast(caster, heal, ally, _dice).is_empty(), "%s: %s is refused on a dead ally" % [hero.display_name, heal.display_name])
		_notes.append("%s on a dead ally: refused, as Pathfinder 2e asks" % heal.display_name)
		ally.dead = false
		ally.hit_points = ally.max_hit_points
	else:
		_notes.append("%s: no heal spell in its tradition" % hero.display_name)
	# A harm spell on a lying foe.
	var harm := _harm_spell(hero, 1)
	if harm != null:
		battle.cells[foe] = Vector2i(2, 2)
		foe.hit_points = 0
		foe.dying = 0
		_caster_turn(battle, caster)
		_ok(battle.cast(caster, harm, foe, _dice).is_empty(), "%s: %s is refused on a foe that lies at 0" % [hero.display_name, harm.display_name])
		_notes.append("%s on a foe at 0 hit points: refused" % harm.display_name)
		foe.hit_points = foe.max_hit_points
	# A buff on a dying ally: allowed, and it does not bring the ally back.
	var buff := _buff_spell(hero)
	if buff != null:
		ally.hit_points = 0
		ally.dying = 2
		var ac_before := ally.armor_class_now()
		_caster_turn(battle, caster)
		var result := battle.cast(caster, buff, ally, _dice)
		_ok(not result.is_empty(), "%s: %s lands on a lying ally" % [hero.display_name, buff.display_name])
		_ok(ally.hit_points == 0 and ally.dying == 2, "a buff does not bring a dying ally back")
		_ok(ally.armor_class_now() >= ac_before, "a buff raises the armour class of a lying ally")
		ally.hit_points = ally.max_hit_points
		ally.dying = 0


## Every ready spell of every caster, a hundred casts in a row.
func _spam() -> void:
	for hero in _casters():
		var caster := Combatant.hero(hero)
		var ally := Combatant.hero(hero)
		var battle := _board(caster)
		var foe := _foe_of(battle, caster)
		battle.cells[ally] = Vector2i(1, 3)
		battle.cells[foe] = battle.cell_of(caster) + Vector2i(1, 0)
		for spell in hero.ready_spells():
			var cast_count := 0
			var last_refusal := ""
			for i in SPAM:
				# A fresh day when the slots run out, so the spam tests the rules.
				if spell.rank > 0 and int(hero.slots.get(spell.rank, 0)) <= 0:
					hero.prepare()
				_caster_turn(battle, caster)
				caster.hit_points = maxi(caster.max_hit_points - 10, 1)
				ally.hit_points = maxi(ally.max_hit_points - 10, 1)
				foe.hit_points = foe.max_hit_points
				var target := _spam_target(spell, caster, foe, ally)
				if not battle.cast(caster, spell, target, _dice).is_empty():
					cast_count += 1
				else:
					last_refusal = _why_not(battle, caster, spell, target)
				_invariants(battle, hero, spell, i + 1)
			_checks += 1
			if cast_count == 0:
				_finding("%s: %s never lands in %d tries (%s)" % [
					hero.display_name, spell.display_name, SPAM, last_refusal,
				])


## Why a cast was refused, in a few words, for the finding of a spell that fails.
func _why_not(battle: Battle, caster: Combatant, spell: SpellData, target: Combatant) -> String:
	var actor := battle.encounter.current()
	var bits: Array[String] = []
	bits.append("ready %s" % str(battle.has_spell(caster, spell)))
	bits.append("actor %s" % (actor.display_name if actor != null else "none"))
	bits.append("actions %d" % battle.encounter.actions_left())
	bits.append("gap %d of %d" % [Battle.steps(battle.cell_of(caster), battle.cell_of(target)), spell.range_cells])
	bits.append("teams %d and %d" % [target.team, caster.team])
	bits.append("hits %d" % battle.spell_hits(caster, spell, target).size())
	if caster.character != null:
		bits.append("slots %s" % _slots_text(caster.character))
	return ", ".join(bits)


func _spam_target(spell: SpellData, caster: Combatant, foe: Combatant, ally: Combatant) -> Combatant:
	if spell.heals:
		return ally
	if spell.buffs:
		return caster
	return foe


## What the board and the sheet must hold after any cast.
func _invariants(battle: Battle, hero: Character, spell: SpellData, cast: int) -> void:
	_checks += 1
	for fighter in battle.cells:
		if fighter.hit_points < 0:
			_finding("%s, cast %d: %s lies at %d hit points" % [spell.display_name, cast, fighter.display_name, fighter.hit_points])
		if fighter.hit_points > fighter.max_hit_points:
			_finding("%s, cast %d: %s holds %d of %d hit points" % [
				spell.display_name, cast, fighter.display_name, fighter.hit_points, fighter.max_hit_points,
			])
		if fighter.dying < 0 or fighter.dying > 3:
			_finding("%s, cast %d: %s is dying %d" % [spell.display_name, cast, fighter.display_name, fighter.dying])
		if fighter.frightened < 0 or fighter.frightened > 3:
			_finding("%s, cast %d: %s is frightened %d" % [spell.display_name, cast, fighter.display_name, fighter.frightened])
	var actions := battle.encounter.actions_left()
	if actions < 0 or actions > Encounter.ACTIONS_PER_TURN:
		_finding("%s, cast %d: the turn holds %d actions" % [spell.display_name, cast, actions])
	for rank in range(1, Spells.MAX_RANK + 1):
		var slots := int(hero.slots.get(rank, 0))
		if slots < 0 or slots > Spells.slots_for(hero.level(), rank):
			_finding("%s, cast %d: rank %d slots stand at %d" % [spell.display_name, cast, rank, slots])


## Every spell must be reachable by a class of the game.
func _coverage() -> void:
	var traditions := {}
	for job: ClassData in PartyBuilder.classes():
		if job.tradition != "":
			traditions[job.tradition] = true
	for spell in Spells.all():
		_ok(not spell.traditions.is_empty(), "%s belongs to a tradition" % spell.display_name)
		var held := false
		for tradition in spell.traditions:
			if traditions.has(String(tradition)):
				held = true
		_ok(held, "%s can be cast by a class of the game" % spell.display_name)
		_ok(spell.actions >= 1 and spell.actions <= 3, "%s asks for 1 to 3 actions" % spell.display_name)
		_ok(spell.rank >= 0 and spell.rank <= Spells.MAX_RANK, "%s sits in a rank the game has" % spell.display_name)
		if spell.is_area():
			_ok(spell.area in ["cone", "burst"], "%s names a shape the game draws" % spell.display_name)


func _ok(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_finding(label)
	return condition


func _int(got: int, want: int, label: String) -> void:
	_ok(got == want, "%s (want %d, got %d)" % [label, want, got])


func _finding(label: String) -> void:
	_findings.append(label)
	_section_findings += 1
	printerr("  FAIL  " + label)
