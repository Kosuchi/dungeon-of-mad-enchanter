extends VBoxContainer
## Character creation (PLAN.md, M1).
##
## Pick a name, an ancestry, a background, a class, gear and the ability boosts.
## The ancestry, the background and the class set most of the scores by the
## Pathfinder 2e rules, and AbilityBuild does the maths. The player picks the
## ancestry's free boosts and the four free boosts, and no two boosts of one step
## may go to the same score.
##
## Up to four heroes. The numbers come from Character, so what the row shows is
## what combat will use. The party is written after every change. A party file
## that cannot be read is left untouched: the screen works in memory, refuses to
## save, and says why in the message log.
##
## The bag at the bottom holds what the party bought or looted. An item goes on a
## hero with Equip (the old piece goes back into the bag) or heals one with Drink.

signal message(text: String, kind: int)
## The player is ready to play: the root scene opens the town at the docks.
signal start_requested
## The player asks for the saved game: the root scene opens where it stopped.
signal load_requested

@onready var _roster: VBoxContainer = %Roster
@onready var _empty: Label = %Empty
@onready var _hint: Label = %Hint
@onready var _name_edit: LineEdit = %NameEdit
@onready var _ancestry_option: OptionButton = %AncestryOption
@onready var _background_option: OptionButton = %BackgroundOption
@onready var _class_option: OptionButton = %ClassOption
@onready var _weapon_option: OptionButton = %WeaponOption
@onready var _armor_option: OptionButton = %ArmorOption
@onready var _shield_option: OptionButton = %ShieldOption
@onready var _ancestry_feat: OptionButton = %AncestryFeatOption
@onready var _skill_feat: OptionButton = %SkillFeatOption
@onready var _score_label: Label = %ScoreLabel
@onready var _ancestry_box: HBoxContainer = %AncestryBoosts
@onready var _free_box: HBoxContainer = %FreeBoosts
@onready var _bag: VBoxContainer = %Bag

## Where the party is stored between runs. Tests point this at a scratch file.
@export var save_path: String = SaveGame.PATH
## Where the saved game is stored. Tests point this at a scratch file.
@export var game_path: String = GameSave.PATH
## Where the bag is kept: the town file holds what the party bought and looted.
@export var town_path: String = TownSave.PATH

var _builder := PartyBuilder.new()
var _save := SaveGame.new()
## False when the file on disk was refused, so it must not be overwritten.
var _save_allowed := true
## One picker per ancestry free boost, and one per free boost.
var _ancestry_picks: Array[OptionButton] = []
var _free_picks: Array[OptionButton] = []
## The index each picker had before the last change, so a clash can be undone.
var _last_index := {}
## The die the forge rolls. Real play wants a random one.
var _dice := Dice.random()


func _ready() -> void:
	_fill(_ancestry_option, PartyBuilder.ancestries())
	_fill(_background_option, PartyBuilder.backgrounds())
	_fill(_class_option, PartyBuilder.classes())
	_fill(_weapon_option, PartyBuilder.weapons())
	_fill(_armor_option, PartyBuilder.armors())
	_fill(_shield_option, PartyBuilder.shields())
	_fill(_skill_feat, PartyBuilder.skill_feats())
	_class_option.item_selected.connect(func(_index: int) -> void: _rebuild_boosts())
	_ancestry_option.item_selected.connect(func(_index: int) -> void: _rebuild_boosts())
	%AddButton.pressed.connect(_on_add)
	%UndoButton.pressed.connect(_on_undo)
	%StartButton.pressed.connect(_on_start)
	%LoadButton.pressed.connect(_on_load)
	%AwardXpButton.pressed.connect(_on_award_xp)
	# Enter in the name field adds the hero, like a form.
	_name_edit.text_submitted.connect(func(_text: String) -> void: _on_add())

	visibility_changed.connect(_on_visibility_changed)
	_save.load_party(save_path)
	_builder.members = _save.members
	_save_allowed = _save.status == SaveGame.Status.OK or _save.status == SaveGame.Status.MISSING
	if not _save_allowed:
		message.emit(
			"Party file not used: %s. New heroes will not be saved." % _save.reason(),
			MessageLog.Kind.WARN,
		)
	_rebuild_boosts()
	_refresh()


## A fight pays XP into the party file, so the list is read again when the screen
## comes back. The screen writes after every change, so nothing here is lost.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree() or not _save_allowed:
		return
	_save.load_party(save_path)
	if _save.status == SaveGame.Status.OK or _save.status == SaveGame.Status.MISSING:
		_builder.members = _save.members
		_refresh()


## The game begins: a party of at least one hero is needed first.
func _on_start() -> void:
	if _builder.members.is_empty():
		message.emit("Add at least one hero before the game starts.", MessageLog.Kind.WARN)
		return
	start_requested.emit()


## Loads the saved game. The button is disabled when there is no saved game, so
## this only speaks when a file is there but cannot be read.
func _on_load() -> void:
	if not GameSave.exists(game_path):
		message.emit("There is no saved game yet.", MessageLog.Kind.WARN)
		return
	load_requested.emit()


## Keeps each pickable data object on its own button entry, so no separate array
## has to stay in step with the option index.
func _fill(option: OptionButton, list: Array) -> void:
	for data in list:
		option.add_item(data.display_name)
		option.set_item_metadata(option.item_count - 1, data)


## The pickers are built again when the ancestry or the class changes: the
## ancestry decides how many free boosts it grants, and the class decides which
## score the defaults favour.
func _rebuild_boosts() -> void:
	for child in _ancestry_box.get_children():
		_ancestry_box.remove_child(child)
		child.queue_free()
	for child in _free_box.get_children():
		_free_box.remove_child(child)
		child.queue_free()
	_ancestry_picks.clear()
	_free_picks.clear()
	_last_index.clear()

	var ancestry: AncestryData = _ancestry_option.get_selected_metadata()
	var class_data: ClassData = _class_option.get_selected_metadata()
	var fixed: Array = [] if ancestry == null else ancestry.boosts
	var order := AbilityBuild.default_order(class_data)

	var ancestry_count := 0 if ancestry == null else maxi(ancestry.free_boosts, 0)
	var ancestry_defaults := _defaults(order, fixed, ancestry_count)
	for i in ancestry_count:
		var option := _picker(_ancestry_box, "AncestryBoost%d" % (i + 1))
		option.item_selected.connect(func(_index: int) -> void: _on_pick(option, _ancestry_picks, fixed))
		_select_ability(option, ancestry_defaults[i])
		_ancestry_picks.append(option)
	# Empty slots keep an ancestry picker as wide as a free boost picker, so the
	# two rows line up.
	for i in AbilityBuild.FREE_BOOSTS - ancestry_count:
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_ancestry_box.add_child(gap)

	var free_defaults := _defaults(order, [], AbilityBuild.FREE_BOOSTS)
	for i in AbilityBuild.FREE_BOOSTS:
		var option := _picker(_free_box, "FreeBoost%d" % (i + 1))
		option.item_selected.connect(func(_index: int) -> void: _on_pick(option, _free_picks, []))
		_select_ability(option, free_defaults[i])
		_free_picks.append(option)

	for option in _ancestry_picks + _free_picks:
		_last_index[option] = option.selected
	_fill_ancestry_feats()
	_refresh_scores()


## The ancestry feats of the ancestry on the form. Pathfinder 2e lets a 1st-level
## hero take one ancestry feat and one skill feat.
func _fill_ancestry_feats() -> void:
	_ancestry_feat.clear()
	var ancestry: AncestryData = _ancestry_option.get_selected_metadata()
	if ancestry == null:
		return
	for feat in PartyBuilder.ancestry_feats(ancestry.display_name):
		_ancestry_feat.add_item(feat.display_name)
		_ancestry_feat.set_item_metadata(_ancestry_feat.item_count - 1, feat)


## One ability picker with the six scores on it.
func _picker(box: HBoxContainer, node_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ability in AbilityBuild.ABILITIES:
		option.add_item(String(ability).capitalize())
		option.set_item_metadata(option.item_count - 1, ability)
	box.add_child(option)
	return option


## `count` scores from `order`, skipping the scores in `used`.
func _defaults(order: Array[String], used: Array, count: int) -> Array[String]:
	var picks: Array[String] = []
	for ability in order:
		if picks.size() >= count:
			break
		if used.has(ability) or picks.has(ability):
			continue
		picks.append(ability)
	return picks


## A boost may not land on a score that already has one from the same step, so a
## clash puts the picker back where it was.
func _on_pick(option: OptionButton, group: Array[OptionButton], fixed: Array) -> void:
	var ability := String(option.get_selected_metadata())
	var clash := fixed.has(ability)
	for other in group:
		if other != option and String(other.get_selected_metadata()) == ability:
			clash = true
	if clash:
		option.select(int(_last_index.get(option, 0)))
		_hint.text = "Each boost must go to a different score."
		return
	_last_index[option] = option.selected
	_refresh_scores()


func _select_ability(option: OptionButton, ability: String) -> void:
	for i in option.item_count:
		if String(option.get_item_metadata(i)) == ability:
			option.select(i)
			return


func _ancestry_free() -> Array[String]:
	var picks: Array[String] = []
	for option in _ancestry_picks:
		picks.append(String(option.get_selected_metadata()))
	return picks


func _free_boosts() -> Array[String]:
	var picks: Array[String] = []
	for option in _free_picks:
		picks.append(String(option.get_selected_metadata()))
	return picks


## The scores the next hero will have, from the picks on the screen.
func _refresh_scores() -> void:
	var ancestry: AncestryData = _ancestry_option.get_selected_metadata()
	var background: BackgroundData = _background_option.get_selected_metadata()
	var class_data: ClassData = _class_option.get_selected_metadata()
	_score_label.text = AbilityBuild.line(
		AbilityBuild.scores(ancestry, background, class_data, _ancestry_free(), _free_boosts())
	)


func _on_add() -> void:
	var ancestry: AncestryData = _ancestry_option.get_selected_metadata()
	var background: BackgroundData = _background_option.get_selected_metadata()
	var class_data: ClassData = _class_option.get_selected_metadata()
	var hero := _builder.add(
		ancestry,
		background,
		class_data,
		_name(),
		_weapon_option.get_selected_metadata(),
		_armor_option.get_selected_metadata(),
		_shield_option.get_selected_metadata(),
	)
	if hero == null:
		_hint.text = "The party is full. Take one back first."
		return
	AbilityBuild.apply(hero, ancestry, background, class_data, _ancestry_free(), _free_boosts())
	hero.feats.clear()
	for feat in [_ancestry_feat.get_selected_metadata(), _skill_feat.get_selected_metadata()]:
		if feat is FeatData:
			hero.feats.append(feat as FeatData)
	_name_edit.text = ""
	_write()
	_refresh()


func _on_undo() -> void:
	_builder.remove_last()
	_write()
	_refresh()


## The party's way to gain XP while there is no combat yet.
func _on_award_xp() -> void:
	var amount := int(%XPSpin.value)
	if amount <= 0 or _builder.members.is_empty():
		return
	var leveled := _builder.award_xp(amount)
	message.emit("%d XP goes to the party." % amount, MessageLog.Kind.SYSTEM)
	for hero in leveled:
		message.emit(
			"%s reached level %d." % [hero.display_name, hero.level()],
			MessageLog.Kind.SYSTEM,
		)
	_write()
	_refresh()


## Writes the party, unless the file on disk was refused. A refused file may hold
## heroes this version cannot read, and an empty party would destroy them.
func _write() -> void:
	if not _save_allowed:
		return
	if not SaveGame.save_party(_builder.members, save_path):
		message.emit("Could not write the party file.", MessageLog.Kind.WARN)


func _name() -> String:
	var typed := _name_edit.text.strip_edges()
	if typed != "":
		return typed
	return "Hero %d" % (_builder.members.size() + 1)


func _refresh() -> void:
	# remove_child as well as queue_free: a freed row stays a child until the end
	# of the frame, so two refreshes in one frame would double the list.
	for row in _roster.get_children():
		_roster.remove_child(row)
		row.queue_free()
	for hero in _builder.members:
		_roster.add_child(_row(hero))
	_empty.visible = _builder.members.is_empty()
	var hint := "%d of %d heroes." % [_builder.members.size(), PartyBuilder.MAX_SIZE]
	if not _save_allowed:
		hint += " Not saving: the party file could not be read."
	_hint.text = hint
	# A saved game must be on the disk for the button to do anything.
	%LoadButton.disabled = not GameSave.exists(game_path)
	_refresh_scores()
	_refresh_bag()


func _row(hero: Character) -> Label:
	var row := Label.new()
	# The row is long, so it wraps inside the panel instead of pushing it wide,
	# and a small font keeps more heroes in sight on a small window.
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_theme_font_size_override("font_size", 13)
	var background := "" if hero.background == null else " " + hero.background.display_name
	row.text = "%s - %s%s %s   Level %d   XP %d   AC %d   HP %d of %d   Strike %s   Gear: %s   %s   Feats: %s   Trained: %s" % [
		hero.display_name,
		hero.ancestry.display_name,
		background,
		hero.class_data.display_name,
		hero.level(),
		hero.xp,
		hero.armor_class(),
		hero.current_hit_points(),
		hero.max_hit_points(),
		_strike_text(hero),
		_gear_text(hero),
		AbilityBuild.line(AbilityBuild.of(hero)),
		hero.feat_names(),
		", ".join(Skills.trained(hero)),
	]
	return row


func _strike_text(hero: Character) -> String:
	# A finesse weapon and the monk's unarmed strike show the better modifier, a
	# monk's Lethal Fist shows its 1d6, and a striking rune shows its extra dice.
	return "%s%+d" % [hero.strike_dice(), hero.strike_modifier()]


## What the hero wears, so a swap shows on the roster at once.
func _gear_text(hero: Character) -> String:
	var parts: Array[String] = []
	if hero.weapon != null:
		parts.append(hero.weapon.display_name + _weapon_runes(hero))
	if hero.worn_armor != null:
		var armor := hero.worn_armor.display_name
		if hero.armor_potency > 0:
			armor += " +%d" % hero.armor_potency
		parts.append(armor)
	if hero.shield != null:
		parts.append(hero.shield.display_name)
	return "nothing" if parts.is_empty() else ", ".join(parts)


## The runes on the weapon, as the roster shows them: "+1 striking".
func _weapon_runes(hero: Character) -> String:
	var parts: Array[String] = []
	if hero.weapon_potency > 0:
		parts.append("+%d" % hero.weapon_potency)
	if hero.weapon_striking == 1:
		parts.append("striking")
	elif hero.weapon_striking > 1:
		parts.append("greater striking")
	return "" if parts.is_empty() else " " + " ".join(parts)


## The bag: one row an item, with a hero to give it to and one button. A potion is
## drunk, a weapon, armour or shield is worn, a rune is etched; anything else waits.
func _refresh_bag() -> void:
	for row in _bag.get_children():
		_bag.remove_child(row)
		row.queue_free()
	var wallet := TownSave.new()
	wallet.load_town(town_path)
	if wallet.stash.is_empty():
		_bag.add_child(_bag_text("The bag is empty. Buy from a counter or take a hoard."))
		return
	for path in wallet.stash:
		if not ResourceLoader.exists(path):
			continue
		var item := load(path) as ItemData
		if item == null:
			continue
		_bag.add_child(_bag_row(String(path), item))
	_refresh_forge(wallet)


## True when the bag holds a toolkit, so a hero can work the forge here.
func _has_toolkit(wallet: TownSave) -> bool:
	for path in wallet.stash:
		if not ResourceLoader.exists(path):
			continue
		var item := load(path) as ItemData
		if item != null and item.toolkit:
			return true
	return false


## The forge on the party screen: a toolkit in the bag shows the same recipe list
## the smith's counter shows, and the same Crafting check. One picker says which
## hero works it.
func _refresh_forge(wallet: TownSave) -> void:
	if not _has_toolkit(wallet) or _builder.members.is_empty():
		return
	_bag.add_child(_bag_text(""))
	_bag.add_child(_bag_text("Work the forge: a toolkit in the bag is enough."))
	var who := OptionButton.new()
	for hero in _builder.members:
		who.add_item(hero.display_name)
	_bag.add_child(who)
	ForgeList.build(_bag, wallet.purse, func(recipe: Dictionary) -> void: _craft(recipe, who.selected))


## One attempt at the forge from the party screen: the materials leave the purse,
## the hero rolls Crafting, and a success puts the item in the bag.
func _craft(recipe: Dictionary, hero_index: int) -> void:
	if hero_index < 0 or hero_index >= _builder.members.size():
		return
	var wallet := TownSave.new()
	wallet.load_town(town_path)
	if not _has_toolkit(wallet):
		message.emit("The bag holds no toolkit. The forge needs one.", MessageLog.Kind.WARN)
		return
	var hero: Character = _builder.members[hero_index]
	var result := Crafting.craft(hero, recipe, wallet.purse, _dice)
	if result.is_empty():
		return
	if bool(result.get("done", false)) and bool(result["made"]):
		wallet.stash.append(String(result["path"]))
	wallet.write(town_path)
	var kind := MessageLog.Kind.SYSTEM if bool(result.get("made", false)) else MessageLog.Kind.WARN
	message.emit(Crafting.say(hero, result), kind)
	_refresh()


func _bag_text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _bag_row(path: String, item: ItemData) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var slot := Equipment.slot_of(item)
	var label := _bag_text("%s - %s (%s)" % [item.display_name, Treasure.coins_text(item.price_cp), _use_note(item, slot)])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if slot == Equipment.Slot.NONE or _builder.members.is_empty():
		return row
	var who := OptionButton.new()
	for hero in _builder.members:
		who.add_item(hero.display_name)
	row.add_child(who)
	var use := Button.new()
	match slot:
		Equipment.Slot.POTION:
			use.text = "Drink"
		Equipment.Slot.RUNE:
			use.text = "Etch"
		_:
			use.text = "Equip"
	use.focus_mode = Control.FOCUS_NONE
	use.pressed.connect(func() -> void: _use(path, who.selected, use.text))
	row.add_child(use)
	return row


func _use_note(item: ItemData, slot: int) -> String:
	if item.toolkit:
		return "toolkit: lets a hero work the forge"
	match slot:
		Equipment.Slot.POTION:
			return "heals %d hit points" % item.heal
		Equipment.Slot.WEAPON:
			return "weapon %s" % item.damage
		Equipment.Slot.ARMOR:
			return "armour"
		Equipment.Slot.SHIELD:
			return "shield +%d" % item.shield_bonus
		Equipment.Slot.RUNE:
			return "rune: %s" % Equipment.rune_note(item)
		_:
			return "not worn or drunk"


## Gives one bag item to one hero: a potion is drunk, a weapon, armour or a shield
## is worn and the old piece goes into the bag. Both files are written, so the
## counter and the fight see the change.
func _use(path: String, hero_index: int, action: String) -> void:
	if hero_index < 0 or hero_index >= _builder.members.size():
		return
	if not ResourceLoader.exists(path):
		return
	var item := load(path) as ItemData
	if item == null:
		return
	var hero: Character = _builder.members[hero_index]
	var wallet := TownSave.new()
	wallet.load_town(town_path)
	var at := wallet.stash.find(path)
	if at < 0:
		return
	if action == "Drink":
		var healed := Equipment.drink(hero, item)
		if healed <= 0:
			message.emit("%s is not hurt. The potion stays in the bag." % hero.display_name, MessageLog.Kind.INFO)
			return
		wallet.stash.remove_at(at)
		_write()
		wallet.write(town_path)
		message.emit(
			"%s drinks the %s and heals %d hit points." % [hero.display_name, item.display_name, healed],
			MessageLog.Kind.SYSTEM,
		)
	elif Equipment.slot_of(item) == Equipment.Slot.RUNE:
		if not Equipment.apply_rune(hero, item):
			message.emit(
				"%s cannot take the %s. It needs the right gear in that slot, and a stronger rune already there stays." % [
					hero.display_name, item.display_name,
				],
				MessageLog.Kind.WARN,
			)
			return
		wallet.stash.remove_at(at)
		_write()
		wallet.write(town_path)
		message.emit(
			"%s etches the %s. Armour class %d, strike %s." % [
				hero.display_name, item.display_name, hero.armor_class(), _strike_text(hero),
			],
			MessageLog.Kind.SYSTEM,
		)
	elif Equipment.can_wear(item):
		var old := Equipment.equip(hero, item)
		wallet.stash.remove_at(at)
		if old != null and old.resource_path != "":
			wallet.stash.append(old.resource_path)
		_write()
		wallet.write(town_path)
		message.emit(
			"%s takes the %s. Armour class %d, strike %s." % [
				hero.display_name, item.display_name, hero.armor_class(), _strike_text(hero),
			],
			MessageLog.Kind.SYSTEM,
		)
		if Equipment.over_trained(hero, item):
			message.emit(
				"%s is not trained in %s armour. The %s can still be worn, but the class adds no armour training to it." % [
					hero.class_data.display_name, item.armor_category, item.display_name,
				],
				MessageLog.Kind.WARN,
			)
	else:
		message.emit("The %s is not worn or drunk." % item.display_name, MessageLog.Kind.INFO)
		return
	_refresh()
