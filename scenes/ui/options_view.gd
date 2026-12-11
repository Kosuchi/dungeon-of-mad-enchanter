extends Control
## The options screen: the party rests, saves, loads, quits, and sets its sound and
## its window (PLAN.md, 6.5).
##
## It shows over the game when the player presses Escape.
## The root scene opens and closes it; the screen only says what the player chose.

signal rest_requested
signal save_requested
signal load_requested
signal quit_requested
signal closed

## The window sizes the button steps through, in pixels.
const SIZES := [
	Vector2i(800, 600),
	Vector2i(1024, 600),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]

## True when the party can rest where it stands.
var _can_rest := true
var _size_index := 2

@onready var _note: Label = %Note
@onready var _rest: Button = %RestButton
@onready var _save: Button = %SaveButton
@onready var _load: Button = %LoadButton
@onready var _sound: Button = %SoundButton
@onready var _window: Button = %WindowButton
@onready var _full: Button = %FullButton


func _ready() -> void:
	visible = false
	%RestButton.pressed.connect(func() -> void: rest_requested.emit())
	%SaveButton.pressed.connect(func() -> void: save_requested.emit())
	%LoadButton.pressed.connect(func() -> void: load_requested.emit())
	%QuitButton.pressed.connect(func() -> void: quit_requested.emit())
	%CloseButton.pressed.connect(func() -> void: closed.emit())
	_sound.pressed.connect(_toggle_sound)
	_window.pressed.connect(_cycle_window)
	_full.pressed.connect(_toggle_fullscreen)
	_refresh()


## Shows the options screen. `can_rest` is true where the party can sleep, and
## `can_save` is false before a game is running.
func open(can_rest: bool, can_save: bool) -> void:
	_can_rest = can_rest
	_match_window()
	visible = true
	_rest.visible = can_rest
	_save.disabled = not can_save
	_load.disabled = not can_save
	_note.text = "Escape closes this screen."
	if can_rest:
		_note.text = "The party camps here."
	elif not can_save:
		_note.text = "Start a game to save or load."
	_refresh()


## One line under the title: what just happened.
func say(text: String) -> void:
	_note.text = text


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()


## The size button starts on the window the player has now, when it is listed.
func _match_window() -> void:
	var now := DisplayServer.window_get_size()
	for i in SIZES.size():
		if SIZES[i] == now:
			_size_index = i
			return


## Mutes or unmutes every sound of the game.
func _toggle_sound() -> void:
	AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	_refresh()


## Steps the window through the sizes the game knows. A full screen gives the
## window back first, because a full screen ignores a size.
func _cycle_window() -> void:
	_size_index = (_size_index + 1) % SIZES.size()
	_leave_maximized()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(SIZES[_size_index])
	_refresh()
	_watch(DisplayServer.WINDOW_MODE_WINDOWED, SIZES[_size_index])


## Switches between the window and the whole screen.
func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	var want := DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN
	_leave_maximized()
	DisplayServer.window_set_mode(want)
	_refresh()
	_watch(want, DisplayServer.window_get_size())


## A game held in a panel of the editor keeps the window it is given, so the two
## buttons do nothing there. One frame later, say why.
func _watch(want_mode: int, want_size: Vector2i) -> void:
	await get_tree().process_frame
	var refused := DisplayServer.window_get_mode() != want_mode
	if not refused and want_mode == DisplayServer.WINDOW_MODE_WINDOWED:
		refused = DisplayServer.window_get_size() != want_size
	if refused:
		_note.text = "The editor holds this window. Turn game embedding off, or run the exported game."


## A maximized window ignores a new size or mode, so it goes back to a plain window
## first.
func _leave_maximized() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


## The button labels say what the settings are now.
func _refresh() -> void:
	_sound.text = "Sound: off" if AudioServer.is_bus_mute(0) else "Sound: on"
	_window.text = "Window: %d x %d" % [SIZES[_size_index].x, SIZES[_size_index].y]
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_full.text = "Fullscreen: on" if full else "Fullscreen: off"
