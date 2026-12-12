class_name TownSave
extends RefCounted
## The party's coin, the items it carries and the city hall's bounty (PLAN.md, M4).
##
## The party file holds the heroes; this file holds what they own. Both views read
## it before they trade and write it after, so the town and the dungeon agree on
## the purse and on the job on the notice board. JSON, so a player can read it.

const PATH := "user://town.json"
const VERSION := 5

enum Status { OK, MISSING, CORRUPT }

var status: Status = Status.MISSING
var purse := Purse.new()
## Item file paths, in the order the party got them.
var stash: Array[String] = []
## Which notice the city hall offers, and whether the party has taken it. One
## bounty stands at a time.
var bounty_index := 0
var bounty_taken := false
## True when the party won a fight below since it took the notice. The clerk pays
## for work done, so a party that only walks in and out of the hall is paid nothing.
var bounty_ready := false
## The frontier in the Shadow Woods (PLAN.md, M5): the deed the council grants, the
## settlers who come with it, and the buildings that stand.
var deed := false
var followers := 0
var built: Array[String] = []
## The days of work done at the frontier, the material in its store and the load
## in the cart (PLAN.md, M5). Keys are material ids from `Frontier.MATERIALS`.
var day := 0
var stock := {}
var cart := {}
## The party's share of each town business it has bought into, in percent. The key
## is the building kind as its number as a string; `Enterprise` reads and adds.
var shares := {}
## The shifts worked at the docks today. The way home from the dungeon starts a
## new day, so the party may work once between two trips below.
var shifts := 0


## Reads the file into this object. A missing file is an empty purse, and a
## damaged one is reported instead of guessed at.
func load_town(path: String = PATH) -> void:
	purse = Purse.new()
	stash = []
	bounty_index = 0
	bounty_taken = false
	bounty_ready = false
	deed = false
	followers = 0
	built = []
	day = 0
	stock = {}
	cart = {}
	shares = {}
	shifts = 0
	if not FileAccess.file_exists(path):
		status = Status.MISSING
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		status = Status.CORRUPT
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		status = Status.CORRUPT
		return
	var data: Dictionary = json.data
	if int(data.get("version", 0)) > VERSION:
		status = Status.CORRUPT
		return
	_read(data)


## Reads the purse, the bag and the frontier from data the saved game holds. The
## saved game keeps this, so a load brings them back as they were, not as the
## file looks later.
func from_data(data: Dictionary) -> void:
	purse = Purse.new()
	stash = []
	bounty_index = 0
	bounty_taken = false
	bounty_ready = false
	deed = false
	followers = 0
	built = []
	day = 0
	stock = {}
	cart = {}
	shares = {}
	shifts = 0
	_read(data)


## The values of one town file, either read from a file or from a saved game.
func _read(data: Dictionary) -> void:
	purse = Purse.new(int(data.get("copper", 0)))
	for entry in data.get("stash", []):
		if typeof(entry) != TYPE_STRING:
			continue
		var path_of_item := String(entry)
		if ResourceLoader.exists(path_of_item):
			stash.append(path_of_item)
	bounty_index = maxi(int(data.get("bounty_index", 0)), 0)
	bounty_taken = bool(data.get("bounty_taken", false))
	bounty_ready = bool(data.get("bounty_ready", false))
	deed = bool(data.get("deed", false))
	followers = maxi(int(data.get("followers", 0)), 0)
	for entry in data.get("built", []):
		if typeof(entry) == TYPE_STRING:
			built.append(String(entry))
	day = maxi(int(data.get("day", 0)), 0)
	stock = _units(data.get("stock", {}))
	cart = _units(data.get("cart", {}))
	shares = _units(data.get("shares", {}))
	shifts = maxi(int(data.get("shifts", 0)), 0)
	status = Status.OK


## A material table from the file: string ids and whole units above zero.
func _units(value) -> Dictionary:
	var table := {}
	if typeof(value) != TYPE_DICTIONARY:
		return table
	for id in value:
		var units := int(value[id])
		if typeof(id) == TYPE_STRING and units > 0:
			table[String(id)] = units
	return table


## The purse, the bag, the frontier and the shares as the town file holds them.
func data() -> Dictionary:
	return {
		"version": VERSION,
		"copper": purse.copper,
		"stash": stash,
		"bounty_index": bounty_index,
		"bounty_taken": bounty_taken,
		"bounty_ready": bounty_ready,
		"deed": deed,
		"followers": followers,
		"built": built,
		"day": day,
		"stock": stock,
		"cart": cart,
		"shares": shares,
		"shifts": shifts,
	}


## The town as text, for a write that keeps the party and the town in step.
func text() -> String:
	return JSON.stringify(data(), "\t")


## Writes the purse, the stash and the bounty. False when the file cannot be
## opened.
func write(path: String = PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text())
	file.close()
	return true


## Deletes the file, so a run starts with an empty purse.
static func clear(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
