extends Control
## The character sheet (PLAN.md, M7): the numbers of every hero, and the bag the
## party carries, so a hero can put a weapon, a coat or a shield on.
##
## The root scene opens it with C. Keys 1 to 4 choose a hero, and the sheet wears
## the gear itself: the party file and the town file change together, so a bag item
## can never be lost in a failed write. A worn piece can go back in the bag, so the
## party passes gear from hero to hero, and a bag item can be dropped.
##
## It also opens as the loot sheet after a fight leaves goods (`open_loot`), so the
## party hands each new thing to a hero at once.

signal closed
signal message(text: String, kind: int)

## Where the party and the bag live. Tests point these at scratch files.
var party_path := SaveGame.PATH
var town_path := TownSave.PATH

## The slots a worn piece can come off, in the order the sheet lists them.
const SLOTS := [Equipment.Slot.WEAPON, Equipment.Slot.ARMOR, Equipment.Slot.SHIELD]
## The name of each slot, for the rows that take a piece off.
const SLOT_NAMES := {
	Equipment.Slot.WEAPON: "Weapon",
	Equipment.Slot.ARMOR: "Armour",
	Equipment.Slot.SHIELD: "Shield",
}

var _heroes: Array[Character] = []
var _wallet := TownSave.new()
## Which hero the sheet shows, as a place in `_heroes`.
var _index := 0
## The line the loot sheet shows. Empty when the sheet is the plain character sheet.
var _loot := ""

@onready var _title: Label = %Title
@onready var _loot_line: Label = %Loot
@onready var _deck: Label = %Deck
@onready var _body: Label = %Body
@onready var _worn: Label = %WornLabel
@onready var _worn_buttons: VBoxContainer = %Worn
@onready var _bag: VBoxContainer = %Bag
@onready var _coins: Label = %CoinLabel
@onready var _note: Label = %Note


func _ready() -> void:
	visible = false


## Shows the sheet and reads the party and the bag from the disk.
func open() -> void:
	_loot = ""
	_read()
	_index = clampi(_index, 0, maxi(_heroes.size() - 1, 0))
	_note.text = ""
	visible = true
	_refresh()


## Shows the sheet as the loot sheet: it names what the fallen left, so the party can
## hand each thing to a hero at once.
func open_loot(copper: int, items: Array) -> void:
	var paths: Array[String] = []
	for path in items:
		paths.append(String(path))
	open()
	_loot = Sheet.loot_text(copper, paths)
	_refresh()


## The hero the sheet shows now, or null when the party is empty.
func hero() -> Character:
	if _index < 0 or _index >= _heroes.size():
		return null
	return _heroes[_index]


## The line of heroes with the numbers the player presses, the shown one in
## brackets: "[1 Runa]  2 Bel".
func deck_text() -> String:
	if _heroes.is_empty():
		return "The party is empty."
	var parts: Array[String] = []
	for i in _heroes.size():
		var text := "%d %s" % [i + 1, _heroes[i].display_name]
		if i == _index:
			text = "[%s]" % text
		parts.append(text)
	return "  ".join(parts)


## Chooses the hero the player asked for, 1 for the first.
func choose(number: int) -> void:
	if _heroes.is_empty():
		_note.text = "There is no party yet."
		return
	if number < 1 or number > _heroes.size():
		_note.text = "The party has %d hero(es)." % _heroes.size()
		return
	_index = number - 1
	_note.text = ""
	_refresh()


## The hero puts on the bag item at `index`. The old piece goes back in the bag.
func wear(index: int) -> void:
	var who := hero()
	if who == null or index < 0 or index >= _wallet.stash.size():
		return
	var item := load(_wallet.stash[index]) as ItemData
	if item == null or not Equipment.wear_from_bag(who, _wallet.stash, index):
		return
	var said := "%s wears the %s." % [who.display_name, item.display_name]
	if Equipment.over_trained(who, item):
		said += " The class has no training in this armour, so it adds no level bonus."
	if not _write():
		return
	_note.text = said
	message.emit(said, MessageLog.Kind.SYSTEM)
	_refresh()


## The hero takes the piece in `slot` off, and it goes into the bag, so another hero
## can take it.
func take_off(slot: int) -> void:
	var who := hero()
	if who == null:
		return
	var piece := Equipment.take_off(who, slot)
	if piece == null:
		return
	if piece.resource_path == "":
		# Nothing to put in the bag, so the piece goes back on the hero.
		Equipment.equip(who, piece)
		_note.text = "The %s has no file, so the bag cannot hold it." % piece.display_name
		_refresh()
		return
	_wallet.stash.append(piece.resource_path)
	if not _write():
		return
	var said := "%s takes off the %s." % [who.display_name, piece.display_name]
	_note.text = said
	message.emit(said, MessageLog.Kind.SYSTEM)
	_refresh()


## Throws a bag item away. The bag belongs to the party, so the hero shown does not
## matter.
func drop(index: int) -> void:
	if index < 0 or index >= _wallet.stash.size():
		return
	var path := _wallet.stash[index]
	var item := load(path) as ItemData
	var said := "The party leaves the %s behind." % ("item" if item == null else item.display_name)
	_wallet.stash.remove_at(index)
	if not _write():
		return
	_note.text = said
	message.emit(said, MessageLog.Kind.SYSTEM)
	_refresh()


## Writes the party and the bag as one pair. False, with the sheet read again, when
## the files cannot be written.
func _write() -> bool:
	if GameSave.write_files(SaveGame.data_text(_heroes), _wallet.text(), party_path, town_path):
		return true
	_note.text = "The files cannot be written. Nothing changed."
	_read()
	_refresh()
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			choose(int(key.keycode) - int(KEY_1) + 1)
		KEY_C, KEY_ESCAPE:
			closed.emit()
		_:
			return
	get_viewport().set_input_as_handled()


func _read() -> void:
	var save := SaveGame.new()
	save.load_party(party_path)
	_heroes = save.members
	_wallet = TownSave.new()
	_wallet.load_town(town_path)


func _refresh() -> void:
	var who := hero()
	_title.text = "Loot" if _loot != "" else "Character sheet"
	_loot_line.text = _loot
	_loot_line.visible = _loot != ""
	_deck.text = deck_text()
	_body.text = "There is no hero in the party." if who == null else Sheet.text(who)
	_worn.text = "" if who == null else Sheet.gear_text(who)
	_coins.text = "Purse %s" % _wallet.purse.text()
	_fill_worn()
	_fill_bag()
	_focus_first()


## Puts the focus on the first button, so the arrows and Enter work a button without
## a mouse. The game is played with keys, so the sheet is too.
func _focus_first() -> void:
	if not visible:
		return
	for row in _worn_buttons.get_children() + _bag.get_children():
		for child in row.get_children():
			if child is Button:
				child.grab_focus()
				return


## A Take off button for every piece the shown hero wears, so the party can pass it
## on to another hero.
func _fill_worn() -> void:
	for child in _worn_buttons.get_children():
		_worn_buttons.remove_child(child)
		child.queue_free()
	var who := hero()
	if who == null:
		return
	for slot in SLOTS:
		var piece := _worn_in(who, slot)
		if piece == null:
			continue
		var row := _row_in(_worn_buttons, "%s: %s" % [SLOT_NAMES[slot], piece.display_name])
		var button := _button("Take off")
		button.pressed.connect(take_off.bind(slot))
		row.add_child(button)


## The piece the hero wears in `slot`, or null.
func _worn_in(who: Character, slot: int) -> ItemData:
	match slot:
		Equipment.Slot.WEAPON:
			return who.weapon
		Equipment.Slot.ARMOR:
			return who.worn_armor
		Equipment.Slot.SHIELD:
			return who.shield
	return null


## The bag, with an Equip button on every row the shown hero can wear, and a Drop
## button on every row.
func _fill_bag() -> void:
	for child in _bag.get_children():
		_bag.remove_child(child)
		child.queue_free()
	var who := hero()
	if _wallet.stash.is_empty():
		_row("The bag is empty.")
		return
	for i in _wallet.stash.size():
		var path := _wallet.stash[i]
		if not ResourceLoader.exists(path):
			continue
		var item := load(path) as ItemData
		if item == null:
			continue
		var tail := "" if item.price_cp <= 0 else " - %s" % Treasure.coins_text(item.price_cp)
		var row := _row("%s%s" % [item.display_name, tail])
		if who != null and Equipment.can_wear(item):
			var equip := _button("Equip")
			equip.pressed.connect(wear.bind(i))
			row.add_child(equip)
		var leave := _button("Drop")
		leave.pressed.connect(drop.bind(i))
		row.add_child(leave)


func _row(text: String) -> HBoxContainer:
	return _row_in(_bag, text)


func _row_in(parent: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	parent.add_child(row)
	return row


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 12)
	return button
