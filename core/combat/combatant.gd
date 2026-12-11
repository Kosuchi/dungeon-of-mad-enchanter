class_name Combatant
extends RefCounted
## One fighter in an encounter (PLAN.md, M3).
##
## A hero wraps its Character; a monster is plain numbers. The encounter only needs
## a name, a team, hit points, an armour class and a Dexterity modifier, so both
## kinds take their turn the same way.

const TEAM_PARTY := 0
const TEAM_ENEMY := 1

var display_name: String = ""
var team: int = TEAM_PARTY
var initiative: int = 0
var hit_points: int = 1
var max_hit_points: int = 1
var armor_class: int = 10
var dexterity_modifier: int = 0
## What the fighter swings with: attack bonus, damage dice and a flat bonus.
var attack_bonus: int = 0
var damage_dice: String = "1d4"
var damage_modifier: int = 0
## True when that weapon shoots, so the fighter can make a ranged Strike.
var ranged: bool = false
## The Perception modifier. A hero takes it from its skills, a monster from its
## creature file, and Stealth.dc_of turns it into the DC to sneak past.
var perception: int = 0
## The three saving throws. A hero takes them from its Character; a monster is
## trained at its own level, because the creature files do not carry saves yet.
var fortitude: int = 0
var reflex: int = 0
var will: int = 0
## The spell numbers. A hero takes them from its Character; a monster from its
## creature file. The spells a monster may cast, each one once a fight, and the
## marks of the ones it has used.
var spell_attack: int = 0
var spell_dc: int = 10
var spell_modifier: int = 0
var spells: Array[SpellData] = []
var spell_used: Dictionary = {}
## The bonuses a spell gave this fighter, until the fight ends.
var buff_ac: int = 0
var buff_attack: int = 0
## The buff spells already on this fighter, by file path, as a set. A second cast
## of a spell on this list gives nothing more, so a buff never stacks with itself.
var buff_spells: Dictionary = {}
## What the party earns when this fighter goes down. Heroes are worth nothing.
var xp_value: int = 0
## The hero behind this fighter, or null for a monster.
var character: Character = null
## Pathfinder 2e dying: 0 while the hero is up, or 1 to 3 while it is dying. A
## monster does not use this: it is simply down at 0 hit points.
var dying: int = 0
## True once the hero is dead. Death comes at dying 4.
var dead: bool = false
## True once this fighter has used the Heal action in this fight. One heal a
## fight, so two fighters cannot mend each other for ever.
var heal_used: bool = false
## Pathfinder 2e conditions (PLAN.md, M3). Flat-footed takes 2 off the armour
## class, prone takes 2 off the attack roll and leaves the fighter flat-footed,
## and frightened N takes N off the attack roll and drops by 1 each turn.
var flat_footed: bool = false
var prone: bool = false
var frightened: int = 0


## A fighter for a party member. Hit points and armour class come from the hero.
static func hero(member: Character) -> Combatant:
	var fighter := Combatant.new()
	fighter.display_name = member.display_name
	fighter.character = member
	fighter.max_hit_points = member.max_hit_points()
	fighter.hit_points = member.current_hit_points()
	fighter.armor_class = member.armor_class()
	fighter.dexterity_modifier = member.dexterity_modifier()
	# Trained with a weapon: level + 2, plus the strike modifier. That is a
	# Pathfinder 2e attack roll with the weapon rank fixed at trained for now, and a
	# finesse weapon adds the better of Strength and Dexterity.
	fighter.attack_bonus = member.strike_attack()
	fighter.damage_dice = member.strike_dice()
	fighter.damage_modifier = member.strike_modifier()
	fighter.ranged = member.weapon != null and member.weapon.ranged
	fighter.perception = Skills.modifier(member, Skills.PERCEPTION)
	fighter.fortitude = member.saving_throw("fortitude")
	fighter.reflex = member.saving_throw("reflex")
	fighter.will = member.saving_throw("will")
	fighter.spell_attack = member.spell_attack()
	fighter.spell_dc = member.spell_dc()
	fighter.spell_modifier = member.spell_ability_modifier()
	return fighter


## A fighter that is only numbers, such as a goblin.
static func monster(
	fighter_name: String,
	hit_points: int,
	armor_class: int,
	dexterity: int = 10,
	attack_bonus: int = 5,
	damage_dice: String = "1d6",
	damage_modifier: int = 0,
	perception: int = 0,
) -> Combatant:
	var fighter := Combatant.new()
	fighter.display_name = fighter_name
	fighter.team = TEAM_ENEMY
	fighter.max_hit_points = hit_points
	fighter.hit_points = hit_points
	fighter.armor_class = armor_class
	fighter.dexterity_modifier = Stats.ability_modifier(dexterity)
	fighter.attack_bonus = attack_bonus
	fighter.damage_dice = damage_dice
	fighter.damage_modifier = damage_modifier
	fighter.perception = perception
	# The creature files have no saves yet, so a monster is trained at its own
	# level: +2 to Fortitude and Will, and Reflex with its Dexterity.
	fighter.fortitude = 2
	fighter.reflex = 2 + fighter.dexterity_modifier
	fighter.will = 2
	return fighter


## A fighter from a creature content file (content/creatures/).
static func from_creature(creature: CreatureData) -> Combatant:
	var fighter := monster(
		creature.display_name,
		creature.hit_points,
		creature.armor_class,
		creature.dexterity,
		creature.attack_bonus,
		creature.damage,
		creature.damage_modifier,
		creature.perception,
	)
	fighter.xp_value = creature.xp_value
	fighter.fortitude = creature.fortitude
	fighter.reflex = creature.reflex
	fighter.will = creature.will
	fighter.spell_dc = creature.spell_dc
	fighter.spell_attack = creature.spell_dc - 10
	for path in creature.spells:
		var spell := Spells.from_path(String(path))
		if spell != null:
			fighter.spells.append(spell)
	return fighter


func is_down() -> bool:
	return hit_points <= 0


## One saving throw modifier: "fortitude", "reflex" or "will".
func saving_throw(kind: String) -> int:
	match kind:
		"fortitude":
			return fortitude
		"reflex":
			return reflex
		"will":
			return will
	return 0


## The armour class a strike has to beat, with the flat-footed penalty. A prone
## fighter is flat-footed as well.
func armor_class_now() -> int:
	return armor_class + buff_ac - (2 if flat_footed or prone else 0)


## Gives the bonus of a buff spell, once. A second cast of the same spell gives
## nothing more, so each buff counts one time a fight. Returns true when this
## cast gave the bonus, and false when the buff was already on.
func add_buff(spell: SpellData) -> bool:
	if spell == null:
		return false
	var key := spell.resource_path if spell.resource_path != "" else spell.display_name
	if buff_spells.has(key):
		return false
	buff_spells[key] = true
	buff_ac += spell.buff_ac
	buff_attack += spell.buff_attack
	return true


## A new fight starts with no buff: the bonuses last until the fight ends.
func clear_buffs() -> void:
	buff_spells.clear()
	buff_ac = 0
	buff_attack = 0


## What the conditions take off this fighter's attack roll: -2 while prone, and
## -N while frightened N.
func attack_penalty() -> int:
	return -(2 if prone else 0) - frightened


## Knocked down: prone, and therefore flat-footed as well.
func knock_prone() -> void:
	prone = true


## Frightened N. A higher value replaces a lower one; it does not add up.
func frighten(value: int) -> void:
	frightened = maxi(frightened, value)


## True while the hero is at 0 hit points and not yet dead.
func is_dying() -> bool:
	return dying > 0 and not dead


func is_dead() -> bool:
	return dead


## Healing: brings hit points back, never past the maximum, and stops the dying.
## Returns how many hit points came back. A dead hero cannot be healed.
func heal(amount: int) -> int:
	if dead or amount <= 0:
		return 0
	var before := hit_points
	hit_points = mini(max_hit_points, hit_points + amount)
	if hit_points > 0:
		dying = 0
	var gained := hit_points - before
	if character != null and gained > 0:
		character.damage_taken = maxi(character.damage_taken - gained, 0)
	return gained


## Takes damage. A hero's Character remembers it too, so the party screen agrees.
## Only the hit points the fighter really lost reach the hero, so damage past 0
## never pushes the hero's counter past its maximum.
## A hero that reaches 0 hit points is dying 1; a monster is only down.
func take_damage(amount: int) -> void:
	var taken := maxi(amount, 0)
	var lost := mini(taken, maxi(hit_points, 0))
	hit_points = maxi(hit_points - taken, 0)
	if character != null and lost > 0:
		character.take_damage(lost)
	if hit_points == 0 and dying == 0 and not dead and team == TEAM_PARTY:
		dying = 1
