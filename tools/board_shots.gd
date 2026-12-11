extends SceneTree
## Takes one picture of every encounter board, with the room name in the title, so
## the shapes can be compared by eye. Throwaway tool: run it with a window.
##
##   godot --path . --resolution 1280x720 --script res://tools/board_shots.gd
##
## The pictures go to `screenshots/boards/`. Nothing else in the game changes: the
## party file is a scratch file and the fights are never played.

const MAIN := preload("res://scenes/main.tscn")
const OUT := "res://screenshots/boards"
const SAVE := "user://board_shots_party.json"

var _started := false
var _main: Node
var _combat: Node


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_main = MAIN.instantiate()
	root.add_child(_main)
	await process_frame
	_combat = _main.get_node("%CombatView")
	_combat.party_path = SAVE
	_main.set_mode(_main.Mode.EXPLORE)
	# Only the board in the picture: the dungeon, the log and the words are not needed.
	_main.get_node("%ExploreView").hide()
	_main.get_node("%MessageLog").hide()
	_combat.get_node("%Roster").hide()
	_combat.get_node("%Hint").hide()
	# A tall panel, so the board is drawn big enough to compare shapes in a sheet.
	_combat.get_node("BoardBox").size_flags_vertical = Control.SIZE_EXPAND_FILL

	var fights := []
	for depth in 2:
		var level := DungeonLevel.new(depth)
		for room in level.room_count():
			var fight := level.encounter_at(room)
			if fight != null:
				fights.append({"name": level.room_name(room), "fight": fight})

	var index := 0
	for entry in fights:
		index += 1
		_combat.visible = true
		_combat.start_encounter(entry["fight"], Dice.new(index))
		await process_frame
		await process_frame
		_combat.get_node("%Title").text = "%s   %d x %d" % [
			entry["name"], _combat.battle.width, _combat.battle.height,
		]
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var slug := String(entry["name"]).to_lower().replace("'", "").replace(" ", "_")
		var path := "%s/%02d_%s.png" % [OUT, index, slug]
		image.save_png(path)
		print("  shot  ", path)
		_combat.visible = false
		await process_frame

	print("BOARD SHOTS DONE: %d pictures" % index)
	quit(0)
