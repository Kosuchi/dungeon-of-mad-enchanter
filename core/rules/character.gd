class_name Character
extends RefCounted
## A player character: data, choices and XP in, numbers out (PLAN.md, M1).
##
## Every number here comes from Stats or Progression. This class only says which
## inputs to give them: which armour is worn, which rank the class grants, which
## scores and XP the hero has.

## The dice of a knee, an elbow or a head butt. These stay the same for every
## class; only the fist can be raised by a class feature.
const BODY_DICE := "1d4"

var display_name: String = ""
var xp: int = 0
## Damage is stored instead of current HP, so a level up raises current HP by the
## same amount it raises the maximum.
var damage_taken: int = 0

var ancestry: AncestryData
var background: BackgroundData
var class_data: ClassData
## The ancestry feat and the skill feat the hero took at 1st level.
var feats: Array[FeatData] = []
var worn_armor: ItemData = null
var shield: ItemData = null
var weapon: ItemData = null
## Runes etched on the gear (PLAN.md, M5). A potency rune adds to the attack roll,
## a striking rune adds a damage die, and an armour potency rune adds to armour
## class. The rune is kept here, not on the item file, so one hero's enchantment
## never changes the item for the next hero.
var weapon_potency: int = 0
var weapon_striking: int = 0
var armor_potency: int = 0

## The spells the hero knows, by their SpellData file path. A class with no
## tradition has none.
var spellbook: Array[String] = []
## Rank -> spell slots left today. A cantrip never spends one.
var slots: Dictionary = {}

var strength: int = 10
var dexterity: int = 10
var constitution: int = 10
var intelligence: int = 10
var wisdom: int = 10
var charisma: int = 10


## The level the XP buys, 1 to 20.
func level() -> int:
	return Progression.level_for_xp(xp)


func dexterity_modifier() -> int:
	return Stats.ability_modifier(dexterity)


func constitution_modifier() -> int:
	return Stats.ability_modifier(constitution)


## Proficiency with the armour that is worn. Untrained means no level bonus.
func armor_proficiency() -> int:
	var category := "unarmored" if worn_armor == null else worn_armor.armor_category
	return Progression.proficiency_at(xp, class_data.armor_rank(category))


## The armour class a shrine's guard adds. It holds until the next fight.
var guard: int = 0


func armor_class() -> int:
	var armor_stats: Dictionary = {} if worn_armor == null else worn_armor.armor_stats
	var shield_bonus: int = 0 if shield == null else shield.shield_bonus
	return guard + armor_potency + Stats.armor_class(
		dexterity_modifier(), armor_proficiency(), armor_stats, shield_bonus
	)


func max_hit_points() -> int:
	return Stats.max_hit_points(
		ancestry.hit_points, class_data.hit_points, constitution_modifier(), level()
	)


func current_hit_points() -> int:
	return maxi(max_hit_points() - damage_taken, 0)


func take_damage(amount: int) -> void:
	damage_taken += amount


## The ability modifier one Strike adds. A finesse weapon uses the better of
## Strength and Dexterity, and so does an unarmed strike of a class that strikes
## with its body, like a monk's martial strike.
func strike_modifier() -> int:
	var strength_modifier := Stats.ability_modifier(strength)
	var finesse := weapon != null and weapon.finesse
	var unarmed := weapon == null and class_data != null and class_data.finesse_strikes
	if finesse or unarmed:
		return maxi(strength_modifier, dexterity_modifier())
	return strength_modifier


## The attack roll with the weapon in hand: training, the strike modifier and the
## potency rune.
func strike_attack() -> int:
	return Progression.proficiency_at(xp, Stats.Rank.TRAINED) + strike_modifier() + weapon_potency


## The dice of the hero's fist. A class feature can raise it: the monk's Lethal
## Fist makes it 1d6. A hand without a weapon strikes with this.
func unarmed_dice() -> String:
	if class_data != null and Strike.parse_dice(class_data.fist_dice) != Vector2i.ZERO:
		return class_data.fist_dice
	return BODY_DICE


## The dice of a knee, an elbow or a head butt: 1d4 for every hero.
func body_dice() -> String:
	return BODY_DICE


## The damage dice of one Strike, with the striking rune's extra dice: a longsword
## with a striking rune rolls 2d8.
func strike_dice() -> String:
	var notation := unarmed_dice() if weapon == null else weapon.damage
	var roll := Strike.parse_dice(notation)
	if roll == Vector2i.ZERO:
		return notation
	return "%dd%d" % [roll.x * (weapon_striking + 1), roll.y]


## Damage for one Strike with the weapon in hand. A hero with no weapon strikes
## with the fist's dice.
func strike_damage(dice: Dice) -> int:
	return Strike.damage(dice, weapon, strike_modifier(), unarmed_dice(), weapon_striking + 1)


## True when the class casts spells at all.
func is_caster() -> bool:
	return class_data != null and class_data.tradition != ""


## The ability modifier the class casts from: its key ability.
func spell_ability_modifier() -> int:
	if class_data == null:
		return 0
	match class_data.key_ability:
		"strength":
			return Stats.ability_modifier(strength)
		"dexterity":
			return dexterity_modifier()
		"constitution":
			return constitution_modifier()
		"intelligence":
			return Stats.ability_modifier(intelligence)
		"wisdom":
			return Stats.ability_modifier(wisdom)
		_:
			return Stats.ability_modifier(charisma)


## The spell attack modifier: trained proficiency plus the spell ability.
func spell_attack() -> int:
	return Progression.proficiency_at(xp, Stats.Rank.TRAINED) + spell_ability_modifier()


## The spell save DC: 10 plus the spell attack modifier, as Pathfinder 2e has it.
func spell_dc() -> int:
	return 10 + spell_attack()


## A saving throw: every hero is trained in all three, and the ability joins it.
## Fortitude is Constitution, Reflex Dexterity and Will Wisdom.
func saving_throw(kind: String) -> int:
	var bonus := Progression.proficiency_at(xp, Stats.Rank.TRAINED)
	match kind:
		"fortitude":
			return bonus + constitution_modifier()
		"reflex":
			return bonus + dexterity_modifier()
		"will":
			return bonus + Stats.ability_modifier(wisdom)
	return bonus


## The most slots of one rank the hero has in a day.
func max_slots(rank: int) -> int:
	return Spells.slots_for(level(), rank) if is_caster() else 0


## The spells the hero knows, loaded from the spellbook.
func ready_spells() -> Array[SpellData]:
	var list: Array[SpellData] = []
	for path in spellbook:
		var spell := Spells.from_path(path)
		if spell != null:
			list.append(spell)
	return list


## True when the hero may cast the spell now: the tradition holds it, and a spell
## above a cantrip has a slot left.
func can_cast(spell: SpellData) -> bool:
	if not is_caster() or spell == null or not spell.in_tradition(class_data.tradition):
		return false
	if spell.rank <= 0:
		return true
	return int(slots.get(spell.rank, 0)) > 0


## Spends one slot of the rank. A cantrip spends nothing and always works.
func spend_slot(rank: int) -> bool:
	if rank <= 0:
		return true
	if int(slots.get(rank, 0)) <= 0:
		return false
	slots[rank] = int(slots[rank]) - 1
	return true


## Readies the day's spells: the hero learns its tradition's list and every slot
## is full. A night's rest calls this, and so does a new hero. A prepared caster
## would pick the day's spells here; for now its whole list is ready.
func prepare() -> void:
	spellbook = []
	slots.clear()
	if not is_caster():
		return
	spellbook = Spells.paths_for(class_data.tradition)
	for rank in range(1, Spells.MAX_RANK + 1):
		slots[rank] = max_slots(rank)


## The names of the feats, for the roster and the log.
func feat_names() -> String:
	if feats.is_empty():
		return "none"
	var names: Array[String] = []
	for feat in feats:
		names.append(feat.display_name)
	return ", ".join(names)
