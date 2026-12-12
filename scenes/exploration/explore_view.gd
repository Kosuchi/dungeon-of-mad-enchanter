extends VBoxContainer
## First-person viewport for the Dungeon mode (PLAN.md, M2).
##
## Up or W steps one cell forward, left and right or A and D turn 90 degrees, Down
## or S takes the stairs to the level below. A closed door opens when the party
## walks into it. The walls are plain unshaded boxes: this proves the level, the
## camera and the movement, not the art. The room name and a small automap tell the
## player where the party is.

const YAW := {
	DungeonWalker.Facing.NORTH: 0.0,
	DungeonWalker.Facing.EAST: -PI / 2,
	DungeonWalker.Facing.SOUTH: PI,
	DungeonWalker.Facing.WEST: PI / 2,
}
const FACING_NAMES := ["north", "east", "south", "west"]
const CELL_SIZE := 1.0

## Narration for the message log: room text, doors, stairs and what just happened.
signal message(text: String, kind: int)
## A fight waits in the room the party just walked into: room index, the fight,
## and the room's own ground as a battle board. A wandering patrol has no room, so
## its shape is empty and the fight uses the shape in its file.
signal fight_found(room: int, encounter: EncounterData, shape: Array)
## The party walked onto the entry stairs of the first level, so it leaves the
## dungeon for the town. The root scene opens the town at the gate.
signal town_gate

const WALL_SHADER := preload("res://scenes/exploration/shaders/stone_wall.gdshader")
const FLOOR_SHADER := preload("res://scenes/exploration/shaders/flagstone.gdshader")
const DOOR_SHADER := preload("res://scenes/exploration/shaders/door_arch.gdshader")
const FRAME_SHADER := preload("res://scenes/exploration/shaders/door_frame.gdshader")
## The models from the Quaternius Modular Dungeons Pack (CC0).
const CHEST_SCENE := preload("res://art/dungeon/chest.glb")
const CHEST_GOLD_SCENE := preload("res://art/dungeon/chest_gold.glb")
const BARREL_SCENE := preload("res://art/dungeon/barrel.glb")
const CRATE_SCENE := preload("res://art/dungeon/crate.glb")
const SKULL_SCENE := preload("res://art/dungeon/skull.glb")
const BUCKET_SCENE := preload("res://art/dungeon/bucket.glb")
const CHAIR_SCENE := preload("res://art/dungeon/chair.glb")
const TABLE_SCENE := preload("res://art/dungeon/table.glb")
const BANNER_SCENE := preload("res://art/dungeon/banner.glb")
const TORCH_SCENE := preload("res://art/dungeon/torch.glb")
const STAIRS_SCENE := preload("res://art/dungeon/stairs.glb")
## The box an up stair takes: a little less than a cell wide, low enough to see over,
## and a little longer than a cell, so the steps read as a stair.
const STAIRS_BOX := Vector3(0.9, 0.5, 1.2)
## The open stair of a stair down. It has no rail, so its steps show when it sinks
## into a hole in the floor.
const STAIRS_OPEN_SCENE := preload("res://art/dungeon/stairs_open.glb")
## A stair down is smaller than its cell, so the dark hole shows round all of it.
const STAIRS_DOWN_BOX := Vector3(0.55, 0.35, 0.75)
## How far below the floor the dark bottom of a stair pit lies.
const PIT_DEPTH := -0.6
## The stone of the dungeon, laid over the light stone of the stair model.
const STAIRS_TINT := Color(0.30, 0.29, 0.27)
## What a room without a hoard may hold.
const PROP_SCENES := [
	BARREL_SCENE,
	CRATE_SCENE,
	SKULL_SCENE,
	BUCKET_SCENE,
	CHAIR_SCENE,
	TABLE_SCENE,
	BANNER_SCENE,
]
## How big a model of the pack may stand, in cells: width, height and depth.
const MODEL_BOX := Vector3(0.6, 0.9, 0.6)
## A skull is small, so it gets a box of its own.
const SKULL_BOX := Vector3(0.3, 0.3, 0.3)
## A barrel stands too tall for the room, so it takes half of the prop box.
const BARREL_BOX := MODEL_BOX * 0.5
## How tall a wall torch hangs, and how high its middle is, in cells.
const TORCH_HEIGHT := 0.5
const TORCH_Y := 0.75

@onready var _world: Node3D = %World
@onready var _camera: Camera3D = %Camera
@onready var _status: Label = %Status
@onready var _room_name: Label = %RoomName
@onready var _map: Automap = %Map
@onready var _lore_panel: PanelContainer = %Lore
@onready var _lore_label: Label = %LoreLabel

var _level: DungeonLevel
var _walker: DungeonWalker
var _talk := DungeonTalk.new()
## Rooms with no goblins left, keyed by level and room index.
var _cleared := {}
## Rooms whose trap has already gone off, keyed by level and room index.
var _sprung := {}
## Rooms whose shrine has already blessed the party, keyed the same way.
var _blessed := {}
## Rooms whose hoard the party has taken, keyed the same way.
var _looted := {}
## Rooms whose hoard the log has already named, keyed the same way.
var _shown_loot := {}
## Rooms the party has searched for a hidden cache, keyed the same way.
var _searched := {}
## The room props, keyed by cell, so a prop on the party's cell can step aside.
var _props: Dictionary[Vector2i, Node3D] = {}
## The stairs cell that already sent the party to town, so arriving on the stairs
## from below does not send it again.
var _town_sent := Vector2i(-1, -1)
## The stair models, keyed by cell, with the pivot that turns them towards the party.
## The level says which of them go down.
var _stairs: Dictionary[Vector2i, Node3D] = {}
## Where the purse and the stash are kept. Tests point this at a scratch file.
var town_path := TownSave.PATH
## The cell the party stood on when it went down, by depth. A generated level has
## no stairs up of its own on the level above, so the way back needs this.
var _came_from := {}
## Where the party is kept. Tests point this at a scratch file.
var party_path := SaveGame.PATH
## Chance that one step in a generated level wakes a wandering monster. Tests set
## it to 1.0 to make a patrol certain.
var wander_chance := 0.04
## The dice of the wandering monsters. The level seed makes them repeatable.
var _wander := RandomNumberGenerator.new()
## The die a search rolls. Real play wants a random one.
var _dice := Dice.random()

var _wall_mesh := BoxMesh.new()
var _wall_material: ShaderMaterial
var _door_material: ShaderMaterial
var _frame_material: ShaderMaterial
var _floor_material: ShaderMaterial
var _prop_material := _flat(Color("2b2924"))
var _water_material := _flat(Color("101a1e"))
var _ceiling_material := _flat(Color("1c1e22"))
## The dark bottom of the pit under a stair down.
var _pit_material := _flat(Color("04050a"))


func _ready() -> void:
	_wall_mesh.size = Vector3(CELL_SIZE, CELL_SIZE, 0.1)
	_wall_material = _shader(WALL_SHADER)
	_door_material = _shader(DOOR_SHADER)
	_frame_material = _shader(FRAME_SHADER)
	_floor_material = _shader(FLOOR_SHADER)
	_enter(0, false)
	# The root scene writes its greeting in _ready(), which runs after this. Speak
	# on the next frame, so the room text lands below the greeting.
	_speak.call_deferred()


## Builds a level and puts the party at its start. The automap starts clean.
func _enter(depth: int, narrate := true, spawn := Vector2i(-1, -1)) -> void:
	_level = DungeonLevel.new(depth)
	_wander.seed = _level.seed + 1
	_walker = DungeonWalker.new(_level, _level.start if spawn.x < 0 else spawn)
	# Face east: the first room is only three cells deep, so a party facing north
	# walks into rock at once.
	_walker.facing = DungeonWalker.Facing.EAST
	_clear_world()
	_map.clear()
	_map.set_level(Vector2i(_level.width, _level.height))
	_map.set_stairs(_level.stairs_up, _level.stairs_down)
	_talk.reset()
	_show_lore()
	_build()
	_apply("", narrate)


## Puts the party on the entry stairs of the first level, as when it walks in from
## the town gate. The arrival counts as already sent, so it does not walk the party
## straight back out.
func enter_from_town() -> void:
	var stairs := DungeonLevel.new(0).stairs_cell(false)
	_town_sent = stairs
	if _level == null or _level.depth != 0:
		_enter(0, true, stairs)
		return
	_walker.cell = stairs
	# Face into the hall, away from the stairs.
	_walker.facing = DungeonWalker.Facing.SOUTH
	_apply("")


## Says where the party is, without moving or turning it.
func _speak() -> void:
	for line in _talk.lines(_level, _walker.cell):
		message.emit(line, MessageLog.Kind.INFO)
	_show_lore()


## The last chronicle piece stays in a small panel, so a player can read it again
## after the message log has scrolled on.
func _show_lore() -> void:
	var piece := _talk.lore()
	_lore_panel.visible = piece != ""
	_lore_label.text = piece


## Keys come in before the interface sees them, so a panel that took the focus can
## never eat an arrow key.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_UP, KEY_W:
			match _walker.step_forward():
				DungeonWalker.Step.OPENED:
					_clear_world()
					_build()
					_apply("The door opens.")
					Sound.play("door")
				DungeonWalker.Step.BLOCKED:
					_apply("Rock is in the way.")
				_:
					_apply()
					_check_wander()
					Sound.play("step")
		KEY_LEFT, KEY_A:
			_walker.turn_left()
			_apply()
		KEY_RIGHT, KEY_D:
			_walker.turn_right()
			_apply()
		KEY_DOWN, KEY_S:
			_take_stairs(true)
		KEY_R:
			_rest()
		KEY_U:
			_take_stairs(false)
		KEY_L:
			_look()
		KEY_T:
			_take_hoard()
		KEY_F:
			_search()
		_:
			return
	get_viewport().set_input_as_handled()


## Takes the stairs down or up. The party lands on the other level's stairs of the
## opposite kind, so the two levels stay joined. Below the hand-made levels every
## step down goes into a generated level, and the way up comes back to the cell
## the party left.
func _take_stairs(down: bool) -> void:
	var here := _walker.cell
	if down and not _level.is_stairs_down(here):
		_apply("There are no stairs down here.")
		return
	if not down and not _level.is_stairs_up(here):
		_apply("There are no stairs up here.")
		return
	if not down and _level.depth == 0:
		# The entry stairs are the way out of the dungeon.
		town_gate.emit()
		return
	var depth := _level.depth + (1 if down else -1)
	if depth < 0:
		_apply("The stairs end here.")
		return
	var landing := DungeonLevel.new(depth).stairs_cell(not down)
	if down:
		_came_from[depth] = here
	elif _came_from.has(_level.depth):
		landing = _came_from[_level.depth]
	_enter(depth, true, landing)
	# The party stands on the stairs it came up by: that is not a walk out of town.
	_town_sent = _walker.cell


func _apply(notice: String = "", narrate := true) -> void:
	var cell := _walker.cell
	_camera.position = Vector3(cell.x + 0.5, 0.5, cell.y + 0.5)
	_camera.rotation = Vector3(0.0, YAW[_walker.facing], 0.0)
	for spot in _props:
		_props[spot].visible = spot != cell
	_turn_stairs(cell)
	var text := "Level %d. Cell %d,%d facing %s. %s ahead." % [
		_level.depth + 1,
		cell.x,
		cell.y,
		FACING_NAMES[_walker.facing],
		_ahead_text(),
	]
	if _level.is_stairs_down(cell):
		text += " Stairs down here. Press Down or S."
	elif _level.is_stairs_up(cell):
		text += " Stairs up here. Press U."
	var room := _level.room_at(cell)
	if room >= 0 and not _searched.has(_spot(room)):
		text += " Press F to search the room."
	if notice != "":
		text += " " + notice
	_status.text = text
	_room_name.text = _level.place_name(cell)
	_map.show_party(cell, _walker.facing)
	_reveal_around(cell)
	if narrate:
		_speak()
	if notice != "":
		message.emit(notice, MessageLog.Kind.SYSTEM)
	_check_hoard(narrate)
	_check_trap()
	_check_shrine()
	_check_fight()
	_check_town_gate()


## The role of a room, as the treasure table names it. The room's event is what the
## level kept, so a vault pays like a vault and a plain hall like a hall.
func _role_of(room: int) -> int:
	match _level.room_event(room):
		"boss":
			return DungeonGen.Role.BOSS
		"treasure":
			return DungeonGen.Role.TREASURE
		"guardroom":
			return DungeonGen.Role.GUARDROOM
		"trade":
			return DungeonGen.Role.TRADE
		_:
			return DungeonGen.Role.HALL


## True when the level gave the room a hoard: a chest stood on its middle.
func _room_has_chest(room: int) -> bool:
	return Treasure.has_loot(_role_of(room), _level.seed, room)


## True when the room still holds a hoard the party has not taken.
func _has_loot(room: int) -> bool:
	return room >= 0 and not _looted.has(_spot(room)) and _room_has_chest(room)


## The first time the party stands in a room with a hoard, the log says so. A
## silent entry, as when the view starts, says nothing.
func _check_hoard(narrate: bool) -> void:
	if not narrate:
		return
	var room := _level.room_at(_walker.cell)
	if room < 0 or not _has_loot(room) or _shown_loot.has(_spot(room)):
		return
	_shown_loot[_spot(room)] = true
	var hoard := Treasure.hoard(_level.depth, _level.seed, room, _role_of(room))
	if String(hoard["text"]) == "":
		return
	message.emit("%s Press T to take it." % hoard["text"], MessageLog.Kind.INFO)


## Takes what the room holds: the coin to the purse and the items to the bag, in
## the town file, so the shops can sell them back.
func _take_hoard() -> void:
	var room := _level.room_at(_walker.cell)
	if room < 0 or not _has_loot(room):
		message.emit("There is nothing here to take.", MessageLog.Kind.INFO)
		return
	var hoard := Treasure.hoard(_level.depth, _level.seed, room, _role_of(room))
	_looted[_spot(room)] = true
	var save := TownSave.new()
	save.load_town(town_path)
	save.purse.add(int(hoard["copper"]))
	for path in hoard["items"]:
		save.stash.append(String(path))
	save.write(town_path)
	message.emit(String(hoard["reward"]), MessageLog.Kind.SYSTEM)
	Sound.play("coin")
	_clear_world()
	_build()
	_apply("")


## F: search the room for a hidden cache. The best Perception in the party rolls
## against the room's DC, and the coin goes into the purse. One search a room.
func _search() -> void:
	var room := _level.room_at(_walker.cell)
	if room < 0:
		message.emit("There is nothing to search in a passage.", MessageLog.Kind.INFO)
		return
	if _searched.has(_spot(room)):
		message.emit("The room has been searched.", MessageLog.Kind.INFO)
		return
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		message.emit("There is no party to search the room.", MessageLog.Kind.INFO)
		return
	_searched[_spot(room)] = true
	var hero := Search.best_eye(save.members)
	var result := Search.search(hero, _level.depth, room, _level.seed, _dice)
	if int(result.get("copper", 0)) > 0:
		var wallet := TownSave.new()
		wallet.load_town(town_path)
		wallet.purse.add(int(result["copper"]))
		wallet.write(town_path)
		Sound.play("coin")
	message.emit(String(result.get("text", "")), MessageLog.Kind.SYSTEM)
	_apply("", false)


## True when the party may rest where it stands: in a room with no foe left.
func can_rest() -> bool:
	var room := _level.room_at(_walker.cell)
	if room < 0:
		return false
	return _level.encounter_at(room) == null or _cleared.has(_spot(room))


## Resting: a room with no foe left is safe, and the party heals to full there.
## Free and repeatable, so one bad fight does not end the whole trip. Returns the
## line it speaks, which the options screen shows when it calls the rest.
func _rest() -> String:
	var room := _level.room_at(_walker.cell)
	if room < 0:
		message.emit("There is no room to rest in a passage.", MessageLog.Kind.INFO)
		return "There is no room to rest in a passage."
	if _level.encounter_at(room) != null and not _cleared.has(_spot(room)):
		message.emit("Foes are still in this room. There is no rest here.", MessageLog.Kind.INFO)
		return "Foes are still in this room. There is no rest here."
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		message.emit("There is no party to rest here.", MessageLog.Kind.INFO)
		return "There is no party to rest here."
	var hurt := 0
	for hero in save.members:
		if hero.damage_taken > 0:
			hurt += 1
		hero.damage_taken = 0
		# A rest readies the day's spells again for every caster.
		hero.prepare()
	SaveGame.save_party(save.members, party_path)
	if hurt == 0:
		message.emit("The party is not hurt.", MessageLog.Kind.INFO)
		return "The party is not hurt."
	message.emit("The party rests. Everyone is at full hit points.", MessageLog.Kind.SYSTEM)
	return "The party rests. Everyone is at full hit points."


## The party's place and what it has done there, as plain values for the saved
## game file. The options screen calls it when the player saves.
func snapshot() -> Dictionary:
	var came := {}
	for depth in _came_from:
		var cell: Vector2i = _came_from[depth]
		came[str(depth)] = [cell.x, cell.y]
	return {
		"depth": _level.depth,
		"cell": [_walker.cell.x, _walker.cell.y],
		"facing": _walker.facing,
		"cleared": _cleared.duplicate(),
		"sprung": _sprung.duplicate(),
		"blessed": _blessed.duplicate(),
		"looted": _looted.duplicate(),
		"searched": _searched.duplicate(),
		"came_from": came,
	}


## True when the state describes a dungeon room this game can open. The options
## screen checks it before a load writes over the party and the town files.
func can_resume(state: Dictionary) -> bool:
	var depth := int(state.get("depth", -1))
	return depth >= 0 and depth <= DungeonLevel.MAX_DEPTH


## Puts the party back where a saved game stopped, with the rooms it had cleared,
## sprung, blessed, looted and searched. False when the place cannot be opened.
func resume(state: Dictionary) -> bool:
	if not can_resume(state):
		return false
	var depth := int(state.get("depth", 0))
	_level = DungeonLevel.new(depth)
	_wander.seed = _level.seed + 1
	var cell := _pair(state.get("cell", []))
	if not _level.is_open(cell):
		cell = _level.start
	_walker = DungeonWalker.new(_level, cell)
	_walker.facing = (int(state.get("facing", DungeonWalker.Facing.EAST)) + 4) % 4
	_cleared = _flags(state.get("cleared", {}))
	_sprung = _flags(state.get("sprung", {}))
	_blessed = _flags(state.get("blessed", {}))
	_looted = _flags(state.get("looted", {}))
	_searched = _flags(state.get("searched", {}))
	_shown_loot.clear()
	_came_from = {}
	var came: Dictionary = state.get("came_from", {})
	for key in came:
		var from := _pair(came[key])
		if from.x >= 0:
			_came_from[int(key)] = from
	# Standing on the entry stairs after a load is not a walk out of the town.
	_town_sent = Vector2i(-1, -1)
	if _level.depth == 0 and _level.is_stairs_up(_walker.cell):
		_town_sent = _walker.cell
	_clear_world()
	_map.clear()
	_map.set_level(Vector2i(_level.width, _level.height))
	_map.set_stairs(_level.stairs_up, _level.stairs_down)
	_talk.reset()
	_show_lore()
	_build()
	_apply("", true)
	return true


## A cell from a saved [x, y] pair, or (-1, -1).
static func _pair(value) -> Vector2i:
	if typeof(value) != TYPE_ARRAY or value.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(value[0]), int(value[1]))


## The rooms a save marks, as a dictionary of string keys that are true.
static func _flags(value) -> Dictionary:
	var flags := {}
	if typeof(value) != TYPE_DICTIONARY:
		return flags
	for key in value:
		if typeof(key) == TYPE_STRING and bool(value[key]):
			flags[String(key)] = true
	return flags


## A trap in a room goes off the first time the party walks in. It hurts, but it
## does not kill: every hero keeps one hit point, so a trap never ends the trip.
func _check_trap() -> void:
	var room := _level.room_at(_walker.cell)
	if room < 0 or _level.room_event(room) != "trap" or _sprung.has(_spot(room)):
		return
	_sprung[_spot(room)] = true
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		message.emit("A flagstone sinks under the party's feet.", MessageLog.Kind.WARN)
		return
	var hurt := 0
	for hero in save.members:
		var left := hero.current_hit_points() - 1
		if left <= 0:
			continue
		var wound := mini(2, left)
		hero.take_damage(wound)
		hurt += wound
	SaveGame.save_party(save.members, party_path)
	if hurt == 0:
		message.emit("A flagstone sinks. Needles stab from the wall, and miss.", MessageLog.Kind.WARN)
		return
	message.emit(
		"A flagstone sinks. Needles stab from the wall. The party takes %d damage." % hurt,
		MessageLog.Kind.WARN,
	)


## The shrine in a room blesses the party the first time it walks in, just after
## the party hears the year it was raised. The blessing fits the people that
## raised it (DungeonHistory.blessing): a mend, or a guard that holds until the
## next fight. It comes once.
func _check_shrine() -> void:
	var room := _level.room_at(_walker.cell)
	if room < 0 or _level.room_event(room) != "shrine" or _blessed.has(_spot(room)):
		return
	_blessed[_spot(room)] = true
	var save := SaveGame.new()
	save.load_party(party_path)
	if save.status != SaveGame.Status.OK or save.members.is_empty():
		return
	var holder := _level.room_holder(room)
	var blessing := DungeonHistory.blessing(holder)
	var heal := int(blessing["heal"])
	var guard := int(blessing["guard"])
	var healed := 0
	for hero in save.members:
		var wound := mini(heal, hero.damage_taken)
		if wound > 0:
			hero.damage_taken -= wound
			healed += wound
		if guard > 0:
			hero.guard = guard
	SaveGame.save_party(save.members, party_path)
	var said := "The shrine of %s blesses the party." % holder
	var word := String(blessing["word"])
	if word != "":
		said += " " + word
	if healed > 0:
		said += " The party heals %d hit points." % healed
	if guard > 0:
		said += " The guard adds %d to armour class until the next fight." % guard
	if healed == 0 and guard == 0:
		said += " Nothing ails the party."
	message.emit(said, MessageLog.Kind.SYSTEM)


## A deep level is not safe to cross: a step can wake a patrol. The landing on the
## stairs up is safe, so a party is never ambushed the moment it arrives.
func _check_wander() -> void:
	if not _level.is_generated() or not is_visible_in_tree():
		return
	if _level.is_stairs_up(_walker.cell):
		return
	if _wander.randf() >= wander_chance:
		return
	var fight := Wandering.make(_level.depth, _wander)
	if fight == null or fight.size() == 0:
		return
	fight_found.emit(-1, fight, [])


## A fight in a room starts the first time the party walks in.
func _check_fight() -> void:
	var room := _level.room_at(_walker.cell)
	if room < 0 or _cleared.has(_spot(room)):
		return
	var encounter := _level.encounter_at(room)
	if encounter != null and encounter.size() > 0:
		fight_found.emit(room, encounter, _level.room_shape(room))


## The entry stairs of the first level lead back to town. Walking onto them leaves
## the dungeon, the way the gate in the town wall leads in. A party that comes up
## from the level below lands on the same cell, so that arrival does not count.
func _check_town_gate() -> void:
	if _level.depth != 0 or not _level.is_stairs_up(_walker.cell):
		_town_sent = Vector2i(-1, -1)
		return
	if _town_sent == _walker.cell:
		return
	_town_sent = _walker.cell
	town_gate.emit()


## The room has no goblins left, so walking in again starts no fight. A deep level
## counts as cleared at its boss room, and the council then grants the ground in
## the Shadow Woods, the same way a job done at the city hall does.
func clear_room(room: int) -> void:
	_cleared[_spot(room)] = true
	if _level.depth < 1 or _level.room_event(room) != "boss":
		return
	var wallet := TownSave.new()
	wallet.load_town(town_path)
	# A party with no town file yet still gets the ground; a damaged one is left alone.
	if wallet.status == TownSave.Status.CORRUPT:
		return
	var said := Frontier.grant(wallet)
	if said == "":
		return
	wallet.write(town_path)
	message.emit(said, MessageLog.Kind.SYSTEM)


func _spot(room: int) -> String:
	return "%d:%d" % [_level.depth, room]


## Says what the party sees on the cell ahead. A search finds a secret door and
## stands it open; the well in the Great Hall is the other object worth a look.
func _look() -> void:
	var next := _walker.ahead()
	if _level.is_secret_door(next) and _level.open_secret(next):
		_clear_world()
		_build()
		_apply("A block turns aside. A hidden door stands open.")
		return
	var prop := _level.prop_at(next)
	if prop.is_empty():
		message.emit("Nothing here worth a closer look.", MessageLog.Kind.INFO)
		return
	message.emit(prop["look"], MessageLog.Kind.INFO)


## What the party looks at: floor, a door, an object or rock.
func _ahead_text() -> String:
	var next := _walker.ahead()
	var prop := _level.prop_at(next)
	if not prop.is_empty():
		return "A %s" % prop["name"]
	if _level.is_closed_door(next):
		return "A closed door"
	return "Open floor" if _level.is_open(next) else "Rock"


## The party sees its own cell and every open cell beside it, so walls and
## corridors fill in as it walks.
func _reveal_around(cell: Vector2i) -> void:
	_map.reveal(cell)
	for step in DungeonWalker.STEP.values():
		if _level.is_open(cell + step):
			_map.reveal(cell + step)


## The floor of every open cell, one tile at a time, so the cell of a stair down is a
## hole. The flagstone shader reads the world position, so the tiles join without a
## seam.
func _add_floor() -> void:
	for y in _level.height:
		for x in _level.width:
			var cell := Vector2i(x, y)
			if not _level.is_open(cell):
				continue
			if _level.is_stairs_down(cell):
				_add_tile(cell, PIT_DEPTH, _pit_material)
			else:
				_add_tile(cell, 0.0, _floor_material)


## One flagstone tile of one cell, at a height.
func _add_tile(cell: Vector2i, high: float, material: Material) -> void:
	var tile := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(CELL_SIZE, CELL_SIZE)
	tile.mesh = mesh
	tile.material_override = material
	tile.position = Vector3(cell.x + 0.5, high, cell.y + 0.5)
	_world.add_child(tile)


## One box for every side of an open cell that faces a wall or a door, plus a floor
## with a hole under each stair down, and a ceiling for the level.
func _build() -> void:
	_add_floor()
	_add_plane(_level.width, _level.height, CELL_SIZE, _ceiling_material, true)
	for y in _level.height:
		for x in _level.width:
			var cell := Vector2i(x, y)
			if _level.is_stairs(cell):
				_add_stairs(cell, _level.is_stairs_down(cell))
			if _level.has_prop(cell):
				_add_prop(cell)
			if not _level.is_open(cell):
				continue
			var room := _level.room_at(cell)
			if room >= 0 and cell == _room_centre(room) and _has_loot(room):
				_add_chest(cell, room)
			for step in DungeonWalker.STEP.values():
				var neighbour: Vector2i = cell + step
				if _level.is_closed_door(neighbour):
					_add_wall(cell, step, _door_material)
				elif _level.kind(neighbour) == DungeonLevel.Cell.OPEN_DOOR:
					_add_wall(cell, step, _frame_material)
				elif not _level.is_open(neighbour):
					_add_wall(cell, step, _wall_material)
	for room in _level.room_count():
		var spot := _prop_cell(room)
		# A room that was made with a chest keeps its bare middle when the chest is
		# gone, so a barrel never takes the chest's place.
		if not _room_has_chest(room):
			_add_furniture(spot, room)
		_add_torch(spot)


func _clear_world() -> void:
	_props.clear()
	_stairs.clear()
	for child in _world.get_children():
		_world.remove_child(child)
		child.queue_free()


func _add_wall(cell: Vector2i, step: Vector2i, material: Material) -> void:
	var wall := MeshInstance3D.new()
	wall.mesh = _wall_mesh
	wall.material_override = material
	# A door needs to know which way its panel runs and where its middle is.
	if material == _door_material or material == _frame_material:
		var own := (material as ShaderMaterial).duplicate() as ShaderMaterial
		own.set_shader_parameter("axis", 0 if step.x == 0 else 1)
		own.set_shader_parameter("centre", cell.x + 0.5 if step.x == 0 else cell.y + 0.5)
		wall.material_override = own
	wall.position = Vector3(
		cell.x + 0.5 + step.x * 0.5,
		CELL_SIZE * 0.5,
		cell.y + 0.5 + step.y * 0.5,
	)
	if step.x != 0:
		wall.rotation.y = PI / 2
	_world.add_child(wall)


## The centre cell of a room, where the chest or the prop stands.
func _room_centre(room: int) -> Vector2i:
	var rect: Rect2i = _level.rooms[room]
	return rect.position + Vector2i(
		floori(float(rect.size.x) / 2.0), floori(float(rect.size.y) / 2.0)
	)


## A chest on the middle of a room that still holds a hoard: the gold chest in the
## vault and the master's room, the plain one elsewhere.
func _add_chest(cell: Vector2i, room: int) -> void:
	var gold := _role_of(room) in [DungeonGen.Role.TREASURE, DungeonGen.Role.BOSS]
	_add_model(CHEST_GOLD_SCENE if gold else CHEST_SCENE, cell)


## A cell of the room that touches a wall, so a prop stands out of the way and not
## in the middle.
func _prop_cell(room: int) -> Vector2i:
	var rect: Rect2i = _level.rooms[room]
	var cells: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not _level.is_open(cell) or _level.is_stairs(cell) or _level.has_prop(cell):
				continue
			for step in DungeonWalker.STEP.values():
				if not _level.is_open(cell + step):
					cells.append(cell)
					break
	if cells.is_empty():
		return _room_centre(room)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%d:%d" % [_level.seed, room])
	return cells[dice.randi_range(0, cells.size() - 1)]


## A torch on the wall beside a cell, so the room has some light.
func _add_torch(cell: Vector2i) -> void:
	for step in DungeonWalker.STEP.values():
		if _level.is_open(cell + step):
			continue
		var torch := TORCH_SCENE.instantiate() as Node3D
		_world.add_child(torch)
		torch.scale = Vector3.ONE * (TORCH_HEIGHT / _mesh_box(torch).size.y)
		# The torch hangs just off the wall face, so its bracket touches the wall.
		torch.position = Vector3(
			cell.x + 0.5 + step.x * 0.45, TORCH_Y, cell.y + 0.5 + step.y * 0.45
		)
		torch.rotation.y = atan2(-float(step.x), -float(step.y))
		_unshade(torch)
		_add_glow(torch.position + Vector3(0.0, TORCH_HEIGHT * 0.45, 0.0))
		return


## A soft round glow at a flame, so a torch reads as light in a room with none.
func _add_glow(at: Vector3) -> void:
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	glow.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = _glow_texture()
	glow.material_override = material
	glow.position = at
	_world.add_child(glow)


## The round patch of warm light, built once and shared by every torch.
static var _glow: GradientTexture2D


## A round patch of warm light that fades to nothing at its edge.
static func _glow_texture() -> GradientTexture2D:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1.0, 0.62, 0.2, 0.5))
		gradient.set_color(1, Color(1.0, 0.62, 0.2, 0.0))
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	return _glow


## Barrels and crates fill some rooms that hold no hoard, so the floor is not bare.
func _add_furniture(cell: Vector2i, room: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%d:%d" % [_level.seed, room])
	if dice.randf() < 0.33:
		return
	var scene: PackedScene = PROP_SCENES[dice.randi_range(0, PROP_SCENES.size() - 1)]
	var box := MODEL_BOX
	if scene == SKULL_SCENE:
		box = SKULL_BOX
	elif scene == BARREL_SCENE:
		box = BARREL_BOX
	var model := _add_model(scene, cell, box)
	# A small turn, so the props do not all face the same way.
	model.rotation.y = dice.randf_range(-PI / 4.0, PI / 4.0)
	_props[cell] = model


## A model of the pack on a cell: scaled to fit `box_size` and standing on the floor.
## The dungeon has no light, so its materials are made unshaded.
func _add_model(scene: PackedScene, cell: Vector2i, box_size := MODEL_BOX) -> Node3D:
	var model := scene.instantiate() as Node3D
	_world.add_child(model)
	var box := _mesh_box(model)
	var fit := minf(
		box_size.x / box.size.x, minf(box_size.y / box.size.y, box_size.z / box.size.z)
	)
	# A small model keeps its own size, so a bucket stays a bucket.
	var scale := minf(fit, 1.0)
	model.scale = Vector3.ONE * scale
	model.position = Vector3(cell.x + 0.5, -box.position.y * scale, cell.y + 0.5)
	_unshade(model)
	return model


## The box round every mesh under a node, in the world.
func _mesh_box(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		var part: AABB = mesh_node.global_transform * mesh_node.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## The dungeon draws with unshaded materials, so the model's own materials are
## copied into unshaded ones that keep their colour. A `tint` tones the light stone
## of the pack down to the stone of the dungeon.
func _unshade(node: Node, tint := Color.WHITE) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null:
				continue
			var flat := source.duplicate() as StandardMaterial3D
			flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			flat.cull_mode = BaseMaterial3D.CULL_DISABLED
			flat.albedo_color = flat.albedo_color * tint
			mesh_node.set_surface_override_material(i, flat)


## The well: a stone ring with dark water in it.
func _add_prop(cell: Vector2i) -> void:
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.34
	ring_mesh.bottom_radius = 0.36
	ring_mesh.height = 0.40
	ring_mesh.radial_segments = 12
	ring.mesh = ring_mesh
	ring.material_override = _prop_material
	ring.position = Vector3(cell.x + 0.5, 0.20, cell.y + 0.5)
	_world.add_child(ring)

	var water := MeshInstance3D.new()
	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = 0.30
	water_mesh.bottom_radius = 0.30
	water_mesh.height = 0.02
	water_mesh.radial_segments = 12
	water.mesh = water_mesh
	water.material_override = _water_material
	# Just above the cap of the ring, so it reads as a dark hole in the top.
	water.position = Vector3(cell.x + 0.5, 0.41, cell.y + 0.5)
	_world.add_child(water)


## One flight of the pack on a stair cell (PLAN.md, M4). The flight turns to the
## party. A stair up climbs away from it, and stands on the floor. A stair down puts
## its top tread at the floor line and falls away into the hole of its cell, so the
## party looks down the steps.
func _add_stairs(cell: Vector2i, down: bool) -> void:
	var model := (STAIRS_OPEN_SCENE if down else STAIRS_SCENE).instantiate() as Node3D
	# The model's middle sits off its own origin, so it hangs under a pivot that is
	# put on the cell centre. The pivot turns, and the flight stays on its cell. The
	# box is measured while the pivot stands at the origin, so it is the model's own.
	var pivot := Node3D.new()
	_world.add_child(pivot)
	pivot.add_child(model)
	var box := _mesh_box(model)
	var room := STAIRS_DOWN_BOX if down else STAIRS_BOX
	var fit := minf(room.x / box.size.x, minf(room.y / box.size.y, room.z / box.size.z))
	# The open stair is small at its own size, so it may grow to fill its cell.
	var fit_scale := minf(fit, 2.5)
	var middle := box.position + box.size * 0.5
	model.scale = Vector3.ONE * fit_scale
	model.position = Vector3(
		-middle.x * fit_scale,
		(-box.size.y * fit_scale) if down else -box.position.y * fit_scale,
		-middle.z * fit_scale,
	)
	_unshade(model, STAIRS_TINT)
	pivot.position = Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)
	_stairs[cell] = pivot


## The stairs face the party, so the steps read from where it stands: a stair down
## puts its top tread nearest, and the steps fall away under the floor; a stair up
## turns round, so its steps climb away. Standing on the stairs keeps their turn.
func _turn_stairs(party_cell: Vector2i) -> void:
	for spot in _stairs:
		if spot == party_cell:
			continue
		var facing := _facing_of(party_cell - spot)
		if facing < 0:
			continue
		var down := _level.is_stairs_down(spot)
		var pivot: Node3D = _stairs[spot]
		pivot.rotation.y = YAW[facing] + (0.0 if down else PI)


## The facing that looks from one cell towards another. The longer side wins, so a
## party off a straight line still turns the stairs.
func _facing_of(offset: Vector2i) -> int:
	if offset == Vector2i.ZERO:
		return -1
	if absi(offset.x) >= absi(offset.y):
		return DungeonWalker.Facing.EAST if offset.x > 0 else DungeonWalker.Facing.WEST
	return DungeonWalker.Facing.SOUTH if offset.y > 0 else DungeonWalker.Facing.NORTH


func _add_plane(columns: int, rows: int, y: float, material: Material, face_down: bool) -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(columns * CELL_SIZE, rows * CELL_SIZE)
	plane.mesh = mesh
	plane.material_override = material
	plane.position = Vector3(columns * CELL_SIZE * 0.5, y, rows * CELL_SIZE * 0.5)
	if face_down:
		plane.rotation = Vector3(PI, 0.0, 0.0)
	_world.add_child(plane)


static func _shader(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material
