class_name ForgeList
extends RefCounted
## The forge rows, built once for both screens (PLAN.md, M5).
##
## The smith's counter and the party screen show the same recipe list: a row an
## item, its Crafting DC, the materials and a Craft button. The caller says which
## purse pays and what a press does, so the two screens cannot drift apart.


## Adds one row an item to `into`. `on_craft` is called with the recipe when its
## button is pressed, and the button is greyed when the purse cannot pay.
static func build(into: VBoxContainer, purse: Purse, on_craft: Callable) -> void:
	for recipe in Crafting.recipes():
		var item := load(String(recipe["item"])) as ItemData
		if item == null:
			continue
		var materials := Crafting.cost(recipe)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var label := Label.new()
		label.text = "%s - Crafting against DC %d, %s in materials" % [
			item.display_name, int(recipe["dc"]), Treasure.coins_text(materials),
		]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var make := Button.new()
		make.text = "Craft"
		make.focus_mode = Control.FOCUS_NONE
		# The counter's small type, so a recipe row stays one line tall.
		make.add_theme_font_size_override("font_size", 12)
		make.disabled = not purse.can_pay(materials)
		make.pressed.connect(func() -> void: on_craft.call(recipe))
		row.add_child(make)
		into.add_child(row)
