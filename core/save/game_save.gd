class_name GameSave
extends RefCounted
## Where the party stopped, so a saved game opens there (PLAN.md, 6.5).
##
## The party file holds the heroes and the town file holds the purse, the bag and
## the frontier. This file holds the rest: the mode, the place and what the party
## has already done there. It is JSON, and every value in it is plain so a player
## can read it.

const PATH := "user://game.json"
const VERSION := 1

enum Status { OK, MISSING, CORRUPT, NEWER }

var status: Status = Status.MISSING
## The saved state: `mode`, and the place the mode needs.
var state := {}


## Reads the file into `state`. A missing file is no saved game, and a damaged
## one is reported instead of guessed at.
func load_game(path: String = PATH) -> void:
	state = {}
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
		status = Status.NEWER
		return
	if typeof(data.get("state", {})) != TYPE_DICTIONARY:
		status = Status.CORRUPT
		return
	state = data.get("state", {})
	status = Status.OK


## Plain words for the options note. Empty when the load was fine.
func reason() -> String:
	match status:
		Status.MISSING:
			return "There is no saved game yet."
		Status.CORRUPT:
			return "The saved game is damaged or from another version."
		Status.NEWER:
			return "The saved game comes from a newer version of the game."
		_:
			return ""


## Writes the state. False when the file cannot be opened.
static func save_game(state: Dictionary, path: String = PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": VERSION, "state": state}, "\t"))
	file.close()
	return true


## True when a saved game waits on the disk.
static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


## File endings of the pair write: the new pair waits in `.new` files, and a
## `.swap` marker says the pair is on its way onto the disk.
const SUFFIX_NEW := ".new"
const SUFFIX_MARK := ".swap"


## Writes the party and the town as one step, so a failed write cannot leave one
## file new and one old. Both texts go to `.new` files first; only when both are
## on the disk does either old file give way. A failure keeps the old pair, and a
## half-done swap stays marked for `repair()` at the next start.
static func write_files(party: String, town: String, party_path: String, town_path: String) -> bool:
	var party_new := party_path + SUFFIX_NEW
	var town_new := town_path + SUFFIX_NEW
	if not _store(party_new, party) or not _store(town_new, town):
		_remove(party_new)
		_remove(town_new)
		return false
	if not _store(party_path + SUFFIX_MARK, "1"):
		_remove(party_new)
		_remove(town_new)
		return false
	if not _replace(party_new, party_path) or not _replace(town_new, town_path):
		return false
	_remove(party_path + SUFFIX_MARK)
	return true


## Finishes a pair write that stopped halfway, so one new file and one old file
## cannot stay on the disk. A start calls it before any view reads them.
static func repair(party_path: String, town_path: String) -> void:
	if not FileAccess.file_exists(party_path + SUFFIX_MARK):
		return
	_replace(party_path + SUFFIX_NEW, party_path)
	_replace(town_path + SUFFIX_NEW, town_path)
	_remove(party_path + SUFFIX_MARK)


## A text file on the disk. False when it cannot be opened or written.
static func _store(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var error := file.get_error()
	file.close()
	return error == OK


## Puts a `.new` file in the place of its old file.
static func _replace(from: String, to: String) -> bool:
	if not FileAccess.file_exists(from):
		return false
	var dir := DirAccess.open(from.get_base_dir())
	if dir == null:
		return false
	if dir.file_exists(to.get_file()):
		dir.remove(to.get_file())
	return dir.rename(from.get_file(), to.get_file()) == OK


static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Deletes the file, so a test starts with no saved game.
static func clear(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
