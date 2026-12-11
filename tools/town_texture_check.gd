extends SceneTree
## Checks the CC0 town art: four textures load at a usable size, the three town
## shaders load, and the materials bind each shader to its texture.
##
## Run from the project folder:
##   godot --headless --path . --script res://tools/town_texture_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

const TOWN_DIR := "res://art/town/"
const TEXTURES := ["wall.jpg", "door.jpg", "street.jpg", "roof.jpg"]
const SHADERS := ["town_wall.gdshader", "town_door.gdshader", "town_street.gdshader"]
const MATERIALS := [
	"town_wall_material.tres", "town_door_material.tres", "town_street_material.tres",
]
const SHADER_DIR := "res://scenes/exploration/shaders/"
const CREDITS := "res://art/town/CREDITS.md"
## A pixel size below this makes a wall blurry in the first-person view.
const MIN_SIDE := 256

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	for file in TEXTURES:
		var texture := load(TOWN_DIR + file) as Texture2D
		if texture == null:
			_expect(false, "%s loads as a texture" % file)
			continue
		var width := texture.get_width()
		var height := texture.get_height()
		_expect(
			width >= MIN_SIDE and height >= MIN_SIDE,
			"%s is %d x %d pixels" % [file, width, height],
		)
	for file in SHADERS:
		_expect(load(SHADER_DIR + file) is Shader, "%s loads as a shader" % file)
	for file in MATERIALS:
		var material := load(TOWN_DIR + file) as ShaderMaterial
		var bound := material != null and material.shader != null
		if bound:
			bound = material.get_shader_parameter("tex") is Texture2D
		_expect(bound, "%s binds its texture" % file)

	# The licence must be easy to prove: the credits file names it in words.
	var credits := FileAccess.get_file_as_string(CREDITS)
	_expect(credits.contains("CC0 1.0"), "CREDITS.md names the licence")
	_expect(credits.contains("ambientcg.com"), "CREDITS.md names the source")
	print("  note  licence: CC0 1.0 from ambientCG (see art/town/CREDITS.md)")

	print("")
	if _failures == 0:
		print("TOWN TEXTURE CHECK PASSED")
		quit(0)
	else:
		print("TOWN TEXTURE CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
