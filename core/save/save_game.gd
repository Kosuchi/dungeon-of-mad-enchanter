class_name SaveGame
extends RefCounted
## Reads and writes the party as JSON (PLAN.md, section 6.5).
##
## Loading is an instance call so it can say why it refused: `status` holds the
## reason and `members` holds what came back. Resources are stored as their file
## paths, so a hero points at the same ancestry, class and item files after a
## restart. A hero whose content file has moved is skipped instead of crashing.

enum Status { OK, MISSING, CORRUPT, NEWER }

const PATH := "user://party.json"
const VERSION := 1

var status: Status = Status.MISSING
var members: Array[Character] = []


## Reads the party into `members` and sets `status`. Callers that get anything
## other than OK or MISSING must not write over the file: it holds data this
## version does not understand.
func load_party(path: String = PATH) -> void:
	members = []
	if not FileAccess.file_exists(path):
		status = Status.MISSING
		return
	# JSON.new().parse() returns an error code instead of printing to the log, so a
	# damaged file is handled quietly like any other status.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		status = Status.CORRUPT
		return
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		status = Status.CORRUPT
		return
	var version := int(data.get("version", 0))
	if version > VERSION:
		status = Status.NEWER
		return
	var entries = data.get("members", [])
	if version != VERSION or typeof(entries) != TYPE_ARRAY:
		status = Status.CORRUPT
		return
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var hero := _from_dict(entry)
		if hero != null:
			members.append(hero)
	status = Status.OK


## Plain words for the message log. Empty when the load was fine.
func reason() -> String:
	match status:
		Status.MISSING:
			return "there is no party file yet"
		Status.CORRUPT:
			return "the party file is damaged or from another version"
		Status.NEWER:
			return "the party file comes from a newer version of the game"
		_:
			return ""


## Writes the party. False when the file cannot be opened.
static func save_party(members: Array[Character], path: String = PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(data_text(members))
	file.close()
	return true


## The party as text, for a write that keeps the party and the town in step.
static func data_text(members: Array[Character]) -> String:
	return JSON.stringify(data_of(members), "\t")


## The party as the party file holds it. The saved game keeps this, so a load
## brings the heroes back as they were and not as the file looks later.
static func data_of(members: Array[Character]) -> Dictionary:
	var entries := []
	for hero in members:
		entries.append(_to_dict(hero))
	return {"version": VERSION, "members": entries}


## Heroes from data the saved game holds.
static func from_data(data: Dictionary) -> Array[Character]:
	var members: Array[Character] = []
	var entries = data.get("members", [])
	if typeof(entries) != TYPE_ARRAY:
		return members
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var hero := _from_dict(entry)
		if hero != null:
			members.append(hero)
	return members


static func _to_dict(hero: Character) -> Dictionary:
	var scores := {
		"strength": hero.strength,
		"dexterity": hero.dexterity,
		"constitution": hero.constitution,
		"intelligence": hero.intelligence,
		"wisdom": hero.wisdom,
		"charisma": hero.charisma,
	}
	return {
		"name": hero.display_name,
		"xp": hero.xp,
		"damage": hero.damage_taken,
		"guard": hero.guard,
		"scores": scores,
		"ancestry": _path_of(hero.ancestry),
		"background": _path_of(hero.background),
		"class": _path_of(hero.class_data),
		"armor": _path_of(hero.worn_armor),
		"shield": _path_of(hero.shield),
		"weapon": _path_of(hero.weapon),
		"feats": _paths_of(hero.feats),
		"weapon_potency": hero.weapon_potency,
		"weapon_striking": hero.weapon_striking,
		"armor_potency": hero.armor_potency,
		"spellbook": hero.spellbook,
		"slots": _slots_of(hero),
	}


static func _from_dict(data: Dictionary) -> Character:
	var ancestry := _load_path(String(data.get("ancestry", ""))) as AncestryData
	var background := _load_path(String(data.get("background", ""))) as BackgroundData
	var class_data := _load_path(String(data.get("class", ""))) as ClassData
	if ancestry == null or class_data == null:
		return null
	var hero := Character.new()
	hero.display_name = String(data.get("name", ""))
	hero.xp = int(data.get("xp", 0))
	hero.damage_taken = int(data.get("damage", 0))
	hero.guard = int(data.get("guard", 0))
	hero.ancestry = ancestry
	hero.background = background
	hero.class_data = class_data
	hero.worn_armor = _load_path(String(data.get("armor", ""))) as ItemData
	hero.shield = _load_path(String(data.get("shield", ""))) as ItemData
	hero.weapon = _load_path(String(data.get("weapon", ""))) as ItemData
	hero.weapon_potency = int(data.get("weapon_potency", 0))
	hero.weapon_striking = int(data.get("weapon_striking", 0))
	hero.armor_potency = int(data.get("armor_potency", 0))
	for path in data.get("spellbook", []):
		if typeof(path) == TYPE_STRING and Spells.from_path(String(path)) != null:
			hero.spellbook.append(String(path))
	var slots: Dictionary = data.get("slots", {})
	for rank in slots:
		var number := int(rank)
		if number < 1 or number > Spells.MAX_RANK:
			continue
		hero.slots[number] = maxi(int(slots[rank]), 0)
	for path in data.get("feats", []):
		var feat := _load_path(String(path)) as FeatData
		if feat != null:
			hero.feats.append(feat)
	var scores: Dictionary = data.get("scores", {})
	hero.strength = int(scores.get("strength", 10))
	hero.dexterity = int(scores.get("dexterity", 10))
	hero.constitution = int(scores.get("constitution", 10))
	hero.intelligence = int(scores.get("intelligence", 10))
	hero.wisdom = int(scores.get("wisdom", 10))
	hero.charisma = int(scores.get("charisma", 10))
	# A hand-edited file gives no free power: the damage counter stays between 0 and
	# the maximum, and no rank holds more slots than the level allows.
	hero.damage_taken = clampi(hero.damage_taken, 0, hero.max_hit_points())
	for rank in hero.slots:
		hero.slots[rank] = clampi(int(hero.slots[rank]), 0, hero.max_slots(int(rank)))
	return hero


## The slots as JSON keeps them: rank numbers become text keys in the file.
static func _slots_of(hero: Character) -> Dictionary:
	var slots := {}
	for rank in hero.slots:
		slots[str(rank)] = int(hero.slots[rank])
	return slots


static func _path_of(data: Resource) -> String:
	return data.resource_path if data != null else ""


static func _paths_of(data_list: Array) -> Array:
	var paths := []
	for data in data_list:
		if data != null and data.resource_path != "":
			paths.append(data.resource_path)
	return paths


static func _load_path(path: String) -> Resource:
	return load(path) if path != "" else null
