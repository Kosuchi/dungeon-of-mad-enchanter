class_name Battle
extends RefCounted
## A fight on a small grid (PLAN.md, M3).
##
## The Encounter owns the turns and the actions; the Battle owns the board: where
## everyone stands, what a stride costs and what the enemies do on their turn. No
## nodes, so the tests drive it headless.

const STRIDE_COST := 1
const STRIKE_COST := 1
## Standing up from prone costs one action.
const STAND_COST := 1
## A heal is the big action of a turn: two of the three actions.
const HEAL_COST := 2
## How far one shot reaches, in cells. A wall or a shut door on the line stops it.
const SHOT_RANGE := 6
## What one heal brings back: a single d8.
const HEAL_DIE := 8
## Pathfinder 2e dying: death at dying 4, and a recovery check against 10 plus
## the dying value.
const DYING_DEATH := 4
const RECOVERY_BASE_DC := 10

## What a battlefield cell holds. Stone and a shut door stop a fighter; an archway
## is open, so the room it draws is not a cage.
enum Tile { FLOOR, WALL, DOOR, ARCH }

## The eight cells around one, which are also the eight strides.
const STEPS := [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]
## The four cells beside one, not the corners. Only these walls give cover.
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var encounter := Encounter.new()
var width := 10
var height := 6
## Cell -> Tile. Empty means every cell of the board is open floor.
var tiles := {}
## Combatant -> Vector2i.
var cells := {}
## The XP paid out for the win; 0 until the last enemy goes down.
var reward := 0
## The round and turn the attacks below belong to, and how many there are.
var _map_key := Vector2i(-1, -1)
var _strikes_made := 0
## True when the party's Stealth check beat the foes' Perception, so every hero
## acts before every foe in round 1.
var surprise := false
## The log line of the Stealth check, empty when there was no check.
var sneak_note := ""


func add(fighter: Combatant, cell: Vector2i) -> void:
	encounter.combatants.append(fighter)
	cells[fighter] = cell


## Rolls initiative, then lets the party sneak. A Stealth success puts the heroes
## first in round 1; a failure leaves the initiative order as it rolled.
func start(dice: Dice) -> void:
	encounter.start(dice)
	# A fighter that came through an earlier fight heals again in this one, and
	# starts it with no buff.
	for fighter in encounter.combatants:
		fighter.heal_used = false
		fighter.clear_buffs()
	surprise = false
	sneak_note = ""
	var sneak := Stealth.attempt(_team(Combatant.TEAM_PARTY), _team(Combatant.TEAM_ENEMY), dice)
	if sneak.is_empty():
		return
	sneak_note = String(sneak["text"])
	if bool(sneak["surprise"]):
		surprise = true
		encounter.surprise(Combatant.TEAM_PARTY)


## The fighters of one team that are still on their feet.
func _team(team: int) -> Array[Combatant]:
	var list: Array[Combatant] = []
	for fighter in encounter.combatants:
		if fighter.team == team and not fighter.is_down():
			list.append(fighter)
	return list


func cell_of(fighter: Combatant) -> Vector2i:
	return cells.get(fighter, Vector2i(-1, -1))


## Any fighter in the cell, body or not. Two fighters can share a cell when one of
## them is down, so this may return the one that is down. With `only_standing` a
## fighter on its feet is the only answer.
func fighter_at(cell: Vector2i, only_standing := false) -> Combatant:
	for fighter in cells:
		if cells[fighter] != cell:
			continue
		if only_standing and fighter.is_down():
			continue
		return fighter
	return null


## The fighter in the cell who is still on its feet, or null. This is the fighter
## that holds the cell, so nothing may stride into it.
func standing_at(cell: Vector2i) -> Combatant:
	return fighter_at(cell, true)


## True when it is this fighter's turn, the fighter is on its feet, and the turn
## can pay for the action. A fighter at 0 hit points takes no turn, as an
## unconscious character takes none in Pathfinder 2e.
func can_act(fighter: Combatant, cost: int) -> bool:
	if fighter.is_down() or fighter != encounter.current():
		return false
	return encounter.actions_left() >= cost


func inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## What the cell holds. Everything outside the board is a wall.
func tile_at(cell: Vector2i) -> int:
	if not inside(cell):
		return Tile.WALL
	return tiles.get(cell, Tile.FLOOR)


## True when a fighter may stand in the cell: floor or an archway. A door is shut,
## as it is in the dungeon, so it stops a fighter like stone.
func is_open(cell: Vector2i) -> bool:
	var tile := tile_at(cell)
	return tile == Tile.FLOOR or tile == Tile.ARCH


## The armour class the battlefield gives a fighter in a cell. Stone beside it is
## cover: one point for each wall or shut door at its side, two at most. An archway
## is a gap, so a fighter in one has no cover and stands in the open, one point off.
func cover_of(cell: Vector2i) -> int:
	if tile_at(cell) == Tile.ARCH:
		return -1
	var stone := 0
	for side in SIDES:
		var tile := tile_at(cell + side)
		if tile == Tile.WALL or tile == Tile.DOOR:
			stone += 1
	return mini(stone, 2)


## Shapes the board from rows of text, one character a cell: "#" a wall, "D" a
## door, "A" an archway, anything else open floor. An empty list gives the plain
## board the tests use. The rows must be the same length as the widest one.
func load_shape(rows: Array) -> void:
	tiles.clear()
	if rows.is_empty():
		width = 10
		height = 6
		return
	height = rows.size()
	width = 0
	for row in rows:
		width = maxi(width, String(row).length())
	for y in rows.size():
		var row := String(rows[y])
		for x in row.length():
			var tile := Tile.FLOOR
			match row[x]:
				"#":
					tile = Tile.WALL
				"D":
					tile = Tile.DOOR
				"A":
					tile = Tile.ARCH
			tiles[Vector2i(x, y)] = tile


## How far apart the two sides start when the room has the space: five strides, as
## the open test board had, so neither side opens the fight with a free hit.
const SPAWN_GAP := 5


## The floor cells of the largest open ground: every cell has an open way to
## every other, because stone or a closed door splits the board.
func _largest_ground() -> Array[Vector2i]:
	var seen := {}
	var best: Array[Vector2i] = []
	for y in height:
		for x in width:
			var start := Vector2i(x, y)
			if seen.has(start) or tile_at(start) != Tile.FLOOR:
				continue
			var part: Array[Vector2i] = []
			var queue: Array[Vector2i] = [start]
			seen[start] = true
			while not queue.is_empty():
				var cell: Vector2i = queue.pop_front()
				part.append(cell)
				for step in STEPS:
					var next: Vector2i = cell + step
					if seen.has(next) or tile_at(next) != Tile.FLOOR:
						continue
					seen[next] = true
					queue.append(next)
			if part.size() > best.size():
				best = part
	return best


## Places the party on random floor cells of the left half and the foes on random
## cells of the right half, kept apart when the room allows it, so a room does not
## open the same way every fight. Both sides go on one open ground, so a room split
## by a pillar or a wall still has a way for the fight to close.
func spawn(heroes: Array[Combatant], foes: Array[Combatant], dice: Dice) -> void:
	var ground := _largest_ground()
	var left: Array[Vector2i] = []
	var right: Array[Vector2i] = []
	for cell in ground:
		if cell.x * 2 < width:
			left.append(cell)
		else:
			right.append(cell)
	if left.size() < heroes.size():
		left = ground.duplicate()
	var spots := _pick(heroes.size(), left, dice)
	var far: Array[Vector2i] = []
	for cell in right:
		if cell in spots:
			continue
		if _gap(cell, spots) >= SPAWN_GAP:
			far.append(cell)
	if far.size() < foes.size():
		# A small room cannot keep the whole gap: the foes take the cells that are
		# as far from the party as the ground allows, on the right half first.
		far = right.duplicate()
		for cell in spots:
			far.erase(cell)
		if far.size() < foes.size():
			far = ground.duplicate()
			for cell in spots:
				far.erase(cell)
		far.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _gap(a, spots) > _gap(b, spots))
	var home := _pick(foes.size(), far, dice)
	for i in mini(heroes.size(), spots.size()):
		add(heroes[i], spots[i])
	for i in mini(foes.size(), home.size()):
		add(foes[i], home[i])


## How far the nearest of the cells is from one cell.
func _gap(cell: Vector2i, cells: Array[Vector2i]) -> int:
	var near := 99
	for other in cells:
		near = mini(near, steps(cell, other))
	return near


## `count` cells taken at random from the list, all different.
func _pick(count: int, cells: Array[Vector2i], dice: Dice) -> Array[Vector2i]:
	var pool := cells.duplicate()
	var picked: Array[Vector2i] = []
	while picked.size() < count and not pool.is_empty():
		var index := dice.roll(pool.size()) - 1
		picked.append(pool[index])
		pool.remove_at(index)
	return picked


## One cell in any of the eight directions is one stride, diagonals included, so a
## hero can close on a foe the same way a strike reaches. Open floor only, and no
## two fighters on their feet in one cell. A fighter who is down does not block the
## cell, so anyone may stride over a body. Only the fighter whose turn it is can move.
func can_stride(fighter: Combatant, to: Vector2i) -> bool:
	if not can_act(fighter, STRIDE_COST) or fighter.prone:
		return false
	if not is_open(to) or standing_at(to) != null:
		return false
	return steps(cell_of(fighter), to) == 1


func stride(fighter: Combatant, to: Vector2i) -> bool:
	if not can_stride(fighter, to):
		return false
	encounter.spend(STRIDE_COST)
	cells[fighter] = to
	return true


## Stands a prone fighter up, for one action. False when it is not its turn or it
## is not prone; nothing is spent then.
func stand(fighter: Combatant) -> bool:
	if not fighter.prone or not can_act(fighter, STAND_COST):
		return false
	encounter.spend(STAND_COST)
	fighter.prone = false
	return true


## Why a heal is refused now, or "" when it goes ahead: no hero or foe, a dead
## hero, an enemy, a hero at full hit points, a turn that cannot pay, an ally out
## of reach, a fallen hero with a fighter on its feet in the same cell, where
## standing up would put two fighters in one cell, or a healer that has spent its
## one heal. The fight screen says the reason.
func heal_refusal(healer: Combatant, target: Combatant) -> String:
	if healer == null or target == null or target.is_dead() or target.team != healer.team:
		return "target"
	if target.hit_points >= target.max_hit_points:
		return "full"
	if not can_act(healer, HEAL_COST):
		return "actions"
	if steps(cell_of(healer), cell_of(target)) > 1:
		return "reach"
	if target.is_down() and standing_at(cell_of(target)) != null:
		return "held"
	if healer.heal_used:
		return "spent"
	return ""


## Heals an ally in reach: two actions, a d8 of hit points, and one heal a fight
## for the healer. A hero who is dying stops dying and comes back at 1 hit point
## or more, which is the way out of lying at 0. An empty dictionary when
## `heal_refusal` names a reason, and then nothing is spent.
func heal(healer: Combatant, target: Combatant, dice: Dice) -> Dictionary:
	if heal_refusal(healer, target) != "":
		return {}

	encounter.spend(HEAL_COST)
	healer.heal_used = true
	var was_dying := target.dying
	return {
		"done": true,
		"healer": healer,
		"target": target,
		"gained": target.heal(dice.roll(HEAL_DIE)),
		"dying_before": was_dying,
		"dying": target.dying,
	}


## True when the spell may be cast at the target now: the caster has the spell
## ready, the turn can pay its actions, the target is in reach and the line is
## clear. A buff or a heal needs a living ally, and a heal needs one that is hurt;
## a harming spell needs a foe.
func can_cast_spell(caster: Combatant, spell: SpellData, target: Combatant) -> bool:
	if caster == null or spell == null or target == null:
		return false
	if not has_spell(caster, spell) or not can_act(caster, spell.actions):
		return false
	var gap := steps(cell_of(caster), cell_of(target))
	if gap > spell.range_cells:
		return false
	if gap > 1 and not shot_is_clear(cell_of(caster), cell_of(target)):
		return false
	if spell.is_area():
		# The aim must be a foe of a harming spell, or an ally of a heal, and the
		# shape must hold at least one fighter.
		if spell.heals:
			if target.team != caster.team or target.is_dead():
				return false
		elif target.team == caster.team:
			return false
		return not spell_hits(caster, spell, target).is_empty()
	if spell.buffs:
		return target.team == caster.team and not target.is_dead()
	if spell.heals:
		return target.team == caster.team and not target.is_dead() and target.hit_points < target.max_hit_points
	return target.team != caster.team and not target.is_down()


## True when the caster may still cast this spell today: a hero has it ready and a
## slot for it, and a monster carries it and has not spent it in this fight.
func has_spell(caster: Combatant, spell: SpellData) -> bool:
	if caster.character != null:
		return caster.character.can_cast(spell)
	if caster.spell_used.has(spell.resource_path):
		return false
	for known in caster.spells:
		if known.resource_path == spell.resource_path:
			return true
	return false


## A hero spends a slot; a monster marks the spell used for the rest of the fight.
func _spend_spell(caster: Combatant, spell: SpellData) -> void:
	if caster.character != null:
		caster.character.spend_slot(spell.rank)
		return
	caster.spell_used[spell.resource_path] = true


## The cells of a fan from one cell towards another, up to a reach: the aim line
## splits the fan, so every cell of it is within 45 degrees of that line. A wall
## or a shut door between the caster and a cell stops the flame there.
func cone_cells(from: Vector2i, to: Vector2i, reach: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var aim := Vector2i(to.x - from.x, to.y - from.y)
	if aim == Vector2i.ZERO:
		return out
	var unit := Vector2(aim).normalized()
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var gap := steps(from, cell)
			if gap < 1 or gap > reach:
				continue
			var offset := Vector2(cell.x - from.x, cell.y - from.y)
			var forward := offset.dot(unit)
			var side := absf(offset.x * unit.y - offset.y * unit.x)
			if forward <= 0.0 or side > forward:
				continue
			if not shot_is_clear(from, cell):
				continue
			out.append(cell)
	return out


## The cells of an area spell: a fan from the caster towards the aim, or a circle.
## A harming burst rounds the aim; a heal burst rounds the caster, as an emanation.
func cells_in_area(caster: Combatant, spell: SpellData, target: Combatant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if target == null or not spell.is_area():
		return out
	if spell.area == "cone":
		return cone_cells(cell_of(caster), cell_of(target), spell.range_cells)
	var centre := cell_of(caster) if spell.heals else cell_of(target)
	var reach := maxi(spell.area_cells, 1)
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if steps(centre, cell) <= reach:
				out.append(cell)
	return out


## The fighters one cast hits: the aim alone, or every fighter of its side inside
## the shape. A heal reaches hurt allies, and a harming spell foes on their feet.
func spell_hits(caster: Combatant, spell: SpellData, target: Combatant) -> Array[Combatant]:
	var list: Array[Combatant] = []
	if not spell.is_area():
		if target != null:
			list.append(target)
		return list
	for cell in cells_in_area(caster, spell, target):
		var fighter := standing_at(cell)
		if fighter == null:
			continue
		if spell.heals:
			if fighter.team != caster.team or fighter.is_dead():
				continue
			if fighter.hit_points >= fighter.max_hit_points:
				continue
		elif spell.buffs:
			if fighter.team != caster.team or fighter.is_dead():
				continue
		elif fighter.team == caster.team or fighter.is_down():
			continue
		list.append(fighter)
	return list


## One spell: the actions it asks for, then a slot when it is not a cantrip, then
## one roll for every fighter it hits. A single-target spell hits only its target;
## an area spell hits every fighter inside its shape, and each rolls its own save.
## Returns what happened, with one entry for each hit under "targets".
func cast(caster: Combatant, spell: SpellData, target: Combatant, dice: Dice) -> Dictionary:
	if not can_cast_spell(caster, spell, target):
		return {}
	var hits := spell_hits(caster, spell, target)
	if hits.is_empty():
		return {}
	encounter.spend(spell.actions)
	_spend_spell(caster, spell)
	var level := 1 if caster.character == null else caster.character.level()
	var entries: Array[Dictionary] = []
	for fighter in hits:
		entries.append(_resolve_spell(caster, spell, fighter, level, dice))
	var first: Dictionary = entries[0]
	var result := {
		"done": true,
		"spell": spell,
		"caster": caster,
		"target": first["target"],
		"aim": target,
		"actions": spell.actions,
		"rank": spell.rank,
		"heal": spell.heals,
		"targets": entries,
	}
	if spell.is_area():
		result["area"] = spell.area
	# The first hit stands at the top too, so a single-target cast reads as before.
	for key in first:
		result[key] = first[key]
	return result


## One fighter inside a cast: a buff, a heal, a spell attack against the armour
## class, a spell that always works, or a save against the spell DC with the damage
## and the condition that follow. The win is paid as it comes.
func _resolve_spell(caster: Combatant, spell: SpellData, target: Combatant, level: int, dice: Dice) -> Dictionary:
	var entry := {"target": target}
	if spell.buffs:
		# A buff counts once a fight: a second cast of the same spell adds nothing.
		entry["buffs"] = target.add_buff(spell)
		entry["degree"] = Check.Degree.SUCCESS
		return entry
	if spell.heals:
		entry["gained"] = target.heal(_spell_heal(spell, dice))
		return entry
	if spell.defense == "ac":
		var cover := cover_of(cell_of(target))
		var target_ac := target.armor_class_now() + cover
		entry["dc"] = target_ac
		var check := Check.roll(dice, caster.spell_attack + caster.buff_attack + caster.attack_penalty(), target_ac)
		var degree: int = check["degree"]
		var damage := 0
		if degree == Check.Degree.SUCCESS or degree == Check.Degree.CRIT_SUCCESS:
			damage = _spell_damage(caster, spell, level, dice)
			if degree == Check.Degree.CRIT_SUCCESS:
				damage *= 2
			target.take_damage(damage)
			_pay_reward()
		return _spell_result(entry, check, degree, damage, target)
	if spell.defense == "":
		# A spell that always works, such as magic missile.
		var damage := _spell_damage(caster, spell, level, dice)
		target.take_damage(damage)
		_pay_reward()
		entry["degree"] = Check.Degree.SUCCESS
		entry["damage"] = damage
		entry["down"] = target.is_down()
		return entry
	entry["dc"] = caster.spell_dc
	var check := Check.roll(dice, target.saving_throw(spell.defense), caster.spell_dc)
	var degree: int = check["degree"]
	var damage := _spell_damage(caster, spell, level, dice)
	match degree:
		Check.Degree.CRIT_SUCCESS:
			damage = 0
		Check.Degree.SUCCESS:
			damage = damage / 2
		Check.Degree.CRIT_FAIL:
			damage *= 2
	if damage > 0:
		target.take_damage(damage)
		_pay_reward()
	if spell.condition == "frightened":
		match degree:
			Check.Degree.CRIT_FAIL:
				target.frighten(3)
			Check.Degree.FAIL:
				target.frighten(2)
			Check.Degree.SUCCESS:
				target.frighten(1)
		entry["frightened"] = target.frightened
	if spell.condition == "prone" and (degree == Check.Degree.FAIL or degree == Check.Degree.CRIT_FAIL):
		target.knock_prone()
	return _spell_result(entry, check, degree, damage, target)


## The damage of one spell, with the dice the caster's level adds and the spell's
## own bonus. The spellcasting ability modifier is added once, never per die.
func _spell_damage(caster: Combatant, spell: SpellData, level: int, dice: Dice) -> int:
	var roll := Strike.parse_dice(spell.damage)
	if roll == Vector2i.ZERO:
		return 0
	var total := 0
	for i in roll.x + Spells.heightened_dice(spell, level):
		total += dice.roll(roll.y)
	total += spell.flat_bonus
	if spell.add_modifier:
		total += caster.spell_modifier
	return maxi(total, 0)


## What a heal brings back: its dice and its flat bonus.
func _spell_heal(spell: SpellData, dice: Dice) -> int:
	var roll := Strike.parse_dice(spell.damage)
	var total := spell.heal_bonus
	for i in roll.x:
		total += dice.roll(roll.y)
	return maxi(total, 0)


func _spell_result(result: Dictionary, check: Dictionary, degree: int, damage: int, target: Combatant) -> Dictionary:
	result["die"] = check["die"]
	result["total"] = check["total"]
	result["degree"] = degree
	result["damage"] = damage
	result["down"] = target.is_down()
	return result


## The Pathfinder 2e multiple attack penalty for a Strike now: 0, then -5, then
## -10 for the rest of the turn. A stride does not reset it; a new turn does.
func map_penalty(fighter: Combatant) -> int:
	if fighter != encounter.current():
		return 0
	if _map_key != Vector2i(encounter.round, encounter.turn):
		return 0
	return -mini(_strikes_made * 5, 10)


## One melee Strike: an action, a target next to the attacker, a d20 against the
## armour class, then damage on a hit. A critical hit doubles the damage. The
## second and later strikes of a turn take the multiple attack penalty. Returns
## what happened, so the caller can write the line in the log.
func strike(attacker: Combatant, target: Combatant, dice: Dice) -> Dictionary:
	if target == null or target.is_down():
		return {}
	if steps(cell_of(attacker), cell_of(target)) != 1:
		return {}
	return _hit(attacker, target, dice)


## One ranged Strike: an action, an enemy within shot range, and a straight line
## between the two that crosses no wall and no shut door. An archway is open, so a
## shot goes through it. The shot rolls, hits and damages like a melee strike.
func shoot(attacker: Combatant, target: Combatant, dice: Dice) -> Dictionary:
	if not can_shoot(attacker, target):
		return {}
	var result := _hit(attacker, target, dice)
	if not result.is_empty():
		result["shot"] = true
	return result


## True when a shot can reach: the attacker's weapon shoots, the enemy is in range,
## and the line between them is clear.
func can_shoot(attacker: Combatant, target: Combatant) -> bool:
	if not attacker.ranged or target == null or target.is_down() or target.team == attacker.team:
		return false
	var from := cell_of(attacker)
	var to := cell_of(target)
	return steps(from, to) <= SHOT_RANGE and shot_is_clear(from, to)


## The cell on the straight line between two cells that stops a shot: stone or a shut
## door, or (-1, -1) when no cell stops it. An archway does not stop it, and the two
## end cells do not count.
func line_block_cell(from: Vector2i, to: Vector2i) -> Vector2i:
	var span := steps(from, to)
	for i in range(1, span):
		var part := float(i) / float(span)
		var cell := Vector2i(
			roundi(lerpf(float(from.x), float(to.x), part)),
			roundi(lerpf(float(from.y), float(to.y), part)),
		)
		var tile := tile_at(cell)
		if tile == Tile.WALL or tile == Tile.DOOR:
			return cell
	return Vector2i(-1, -1)


## The tile of that cell: stone or a shut door, or -1 when the line is clear.
func line_block(from: Vector2i, to: Vector2i) -> int:
	var cell := line_block_cell(from, to)
	return -1 if cell.x < 0 else tile_at(cell)


## True when the straight line between two cells crosses no wall and no shut door.
## The two end cells do not count, so a fighter in a doorway can be the target.
func shot_is_clear(from: Vector2i, to: Vector2i) -> bool:
	return line_block(from, to) < 0


## The roll and the damage of one hit, from a melee strike or from a shot. The cover
## of the battlefield adds to the armour class of the target.
func _hit(attacker: Combatant, target: Combatant, dice: Dice) -> Dictionary:
	if not can_act(attacker, STRIKE_COST):
		return {}

	encounter.spend(STRIKE_COST)
	var penalty := map_penalty(attacker)
	var cover := cover_of(cell_of(target))
	var target_ac := target.armor_class_now() + cover
	var check := Check.roll(dice, attacker.attack_bonus + attacker.buff_attack + penalty + attacker.attack_penalty(), target_ac)
	_count_strike(attacker)
	var degree: int = check["degree"]
	var damage := 0
	if degree == Check.Degree.SUCCESS or degree == Check.Degree.CRIT_SUCCESS:
		damage = _roll_damage(attacker, dice)
		if degree == Check.Degree.CRIT_SUCCESS:
			damage *= 2
		target.take_damage(damage)
		_pay_reward()
	return {
		"done": true,
		"shot": false,
		"target": target,
		"penalty": penalty,
		"cover": cover,
		"target_ac": target_ac,
		"die": check["die"],
		"total": check["total"],
		"degree": degree,
		"damage": damage,
		"down": target.is_down(),
	}


## What an enemy does with its three actions: it strides towards the nearest hero
## until it is beside one, then strikes. It keeps striking while it has actions and
## a hero is up, so the multiple attack penalty counts as it does for a hero. The
## turn ends when the actions are spent or no way to a hero is open. Returns the
## last Strike with every Strike under "strikes", so the log can name each one.
## The recovery checks of dying heroes the turn order passes are under "recovery".
func enemy_turn(dice: Dice) -> Dictionary:
	var actor := encounter.current()
	if actor == null or actor.team == Combatant.TEAM_PARTY:
		return {}
	var hits: Array[Dictionary] = []
	var casts: Array[Dictionary] = []
	var target := _nearest_hero(actor)
	var guard := 0
	while target != null and can_act(actor, STRIDE_COST) and guard < Encounter.ACTIONS_PER_TURN + 1:
		guard += 1
		var cast_result := _cast_enemy_spell(actor, dice)
		if not cast_result.is_empty():
			casts.append(cast_result)
			target = _nearest_hero(actor)
			continue
		if steps(cell_of(actor), cell_of(target)) > 1:
			var before := cell_of(actor)
			_step_towards(actor, cell_of(target))
			if cell_of(actor) == before:
				break
			continue
		var hit := strike(actor, target, dice)
		if hit.is_empty():
			break
		hits.append(hit)
		if target.is_down():
			target = _nearest_hero(actor)
	var result := {}
	if not hits.is_empty():
		result = hits[hits.size() - 1].duplicate()
	result["strikes"] = hits
	result["casts"] = casts
	result["recovery"] = end_turn(dice)
	return result


## The first spell the monster can cast now. A monster only harms: it has no
## slots, and each of its spells works once a fight.
func _cast_enemy_spell(actor: Combatant, dice: Dice) -> Dictionary:
	for spell in actor.spells:
		if spell.heals or spell.buffs or not can_act(actor, spell.actions):
			continue
		var target := _spell_hero(actor, spell)
		if target == null:
			continue
		return cast(actor, spell, target, dice)
	return {}


## The nearest hero a monster's spell can reach, or null.
func _spell_hero(actor: Combatant, spell: SpellData) -> Combatant:
	var best: Combatant = null
	var near := 999
	for fighter in cells:
		if not can_cast_spell(actor, spell, fighter):
			continue
		var gap := steps(cell_of(actor), cell_of(fighter))
		if gap < near:
			near = gap
			best = fighter
	return best


## Counts one strike for the multiple attack penalty, and starts again when the
## turn moves on.
func _count_strike(attacker: Combatant) -> void:
	var key := Vector2i(encounter.round, encounter.turn)
	if _map_key != key:
		_map_key = key
		_strikes_made = 0
	_strikes_made += 1


## The XP the party earns for the win: the value of every enemy that is down.
func xp_reward() -> int:
	var total := 0
	for fighter in cells:
		if fighter.team == Combatant.TEAM_ENEMY and fighter.is_down():
			total += fighter.xp_value
	return total


## Pays the win if the fight is over, and returns the reward. Safe to call any
## number of times: the XP is paid once.
func settle() -> int:
	_pay_reward()
	return reward


## Ends the turn. Every dying hero that the turn order passes over makes its
## recovery check, as Pathfinder 2e asks. Returns what each check did, for the log.
func end_turn(dice: Dice) -> Array[Dictionary]:
	# Frightened drops by 1 at the end of the frightened fighter's turn.
	var ending := encounter.current()
	if ending != null and ending.frightened > 0:
		ending.frightened -= 1
	encounter.end_turn()
	var checks: Array[Dictionary] = []
	for fighter in encounter.passed:
		var check := recovery_check(fighter, dice)
		if not check.is_empty():
			checks.append(check)
	return checks


## A dying hero's recovery check: a flat d20 against 10 plus its dying value. A
## success lowers the value by 1, a critical success by 2, a failure raises it by
## 1, and a critical failure kills. A value of 4 is death. Returns what happened,
## or an empty dictionary for a fighter that is not dying.
func recovery_check(fighter: Combatant, dice: Dice) -> Dictionary:
	if not fighter.is_dying():
		return {}
	var before := fighter.dying
	var dc := RECOVERY_BASE_DC + before
	var check := Check.roll(dice, 0, dc)
	match check["degree"]:
		Check.Degree.CRIT_SUCCESS:
			fighter.dying = maxi(before - 2, 0)
		Check.Degree.SUCCESS:
			fighter.dying = maxi(before - 1, 0)
		Check.Degree.CRIT_FAIL:
			fighter.dying = DYING_DEATH
		_:
			fighter.dying = before + 1
	if fighter.dying >= DYING_DEATH:
		fighter.dying = DYING_DEATH
		fighter.dead = true
	return {
		"fighter": fighter,
		"total": check["total"],
		"dc": dc,
		"degree": check["degree"],
		"dying": fighter.dying,
		"dead": fighter.dead,
	}


## Pays the win into each hero's Character the first time the last enemy goes down.
## Each hero gets the full amount. A defeat pays nothing.
func _pay_reward() -> void:
	if reward != 0 or outcome() != "victory":
		return
	reward = xp_reward()
	for fighter in encounter.order:
		if fighter.character != null:
			fighter.character.xp += reward


## "victory" when every enemy is down, "defeat" when every hero is down, and ""
## while both sides still have a fighter up.
func outcome() -> String:
	match encounter.winner():
		Combatant.TEAM_PARTY:
			return "victory"
		Combatant.TEAM_ENEMY:
			return "defeat"
	return ""


## One stride along the shortest open way to the target, so a pillar or a wall
## does not stop the chase.
func _step_towards(actor: Combatant, target: Vector2i) -> void:
	var step := first_step(cell_of(actor), target)
	if step != Vector2i(-1, -1):
		stride(actor, step)


## The first cell of the shortest open way from one cell to another, or (-1, -1)
## when the way is shut. A fighter on its feet blocks a cell, except the one the
## step aims for.
func first_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to or not is_open(to):
		return Vector2i(-1, -1)
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(to):
		var cell: Vector2i = queue.pop_front()
		for step in STEPS:
			var next: Vector2i = cell + step
			if came.has(next) or not is_open(next):
				continue
			if next != to and standing_at(next) != null:
				continue
			came[next] = cell
			queue.append(next)
	if not came.has(to):
		return Vector2i(-1, -1)
	var walk := to
	while came[walk] != from:
		walk = came[walk]
	return walk


## The damage of one hit, rolled from the attacker's dice plus its flat bonus.
func _roll_damage(attacker: Combatant, dice: Dice) -> int:
	var roll := Strike.parse_dice(attacker.damage_dice)
	var total := 0
	for i in roll.x:
		total += dice.roll(roll.y)
	return maxi(total + attacker.damage_modifier, 0)


## The nearest hero the foe can walk to, or the nearest one when no way is open.
## A hero boxed in behind an ally is nearer but unreachable, so the foe goes for the
## hero it can reach instead of standing still for the rest of the fight.
func _nearest_hero(actor: Combatant) -> Combatant:
	var best: Combatant = null
	var best_distance := 1000
	var reachable: Combatant = null
	var reachable_distance := 1000
	for fighter in cells:
		if fighter.team != Combatant.TEAM_PARTY or fighter.is_down():
			continue
		var gap := steps(cell_of(actor), cells[fighter])
		if gap < best_distance:
			best_distance = gap
			best = fighter
		if gap < reachable_distance and first_step(cell_of(actor), cells[fighter]) != Vector2i(-1, -1):
			reachable_distance = gap
			reachable = fighter
	return reachable if reachable != null else best


## How many strides lie between two cells when diagonals count as one step. One step
## is melee reach, and it is the distance a fighter has to close.
static func steps(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
